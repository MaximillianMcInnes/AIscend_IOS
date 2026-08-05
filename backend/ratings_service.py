"""Firestore/Storage implementation of the ratings lifecycle and transactions."""

from __future__ import annotations

import hashlib
import json
import logging
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

from firebase_admin import firestore
from fastapi import HTTPException
from google.cloud.firestore import SERVER_TIMESTAMP, Increment

from backend.ratings_config import COLLECTIONS, CONFIG
from backend.ratings_engine import confidence_tier, elo_update, integrity_assessment, league_for_rating, leaderboard_projections, select_pair
from backend.ratings_images import process_rating_image
from backend.scan_jobs import _bucket, _firestore_client

SUBMISSIONS = COLLECTIONS.submissions
COMPARISONS = COLLECTIONS.comparisons
VOTES = COLLECTIONS.votes
REPORTS = COLLECTIONS.reports
BLOCKS = COLLECTIONS.blocks
PUBLIC = COLLECTIONS.public_submissions
LEADERBOARD = COLLECTIONS.leaderboard_entries
SNAPSHOTS = COLLECTIONS.leaderboard_snapshots
AUDIT = COLLECTIONS.audit_events
IDEMPOTENCY = COLLECTIONS.idempotency
METRICS = COLLECTIONS.operational_metrics
UNIQUE_VOTERS = COLLECTIONS.unique_voters
EXPOSURE_METRICS = COLLECTIONS.exposure_metrics
MODERATION_QUEUE = COLLECTIONS.moderation_queue
USERS = "Users"

logger = logging.getLogger("aiscend.ratings")


class RatingsError(ValueError):
    pass


def profile_defaults(uid: str) -> dict[str, Any]:
    league = league_for_rating(CONFIG.baseline)
    return {
        "schemaVersion": CONFIG.schema_version,
        "userId": uid, "ratingsEnabled": True, "onboardingCompleted": False,
        "currentRating": CONFIG.baseline, "confidenceTier": "unrated",
        "league": league, "validComparisons": 0,
        "activePhotoVersion": None, "photoUpdatedAt": None, "nextPhotoChangeAt": None,
        "previousSubmissionIds": [], "totalVotesCast": 0, "validVotesCast": 0,
        "skippedComparisons": 0, "votingAccuracyWeight": 1.0, "trustScore": 1.0,
        "blockedUserIds": [], "hiddenSubmissionIds": [],
        "rankingPoolIds": ["global"],
        "privacySettings": {"showExactRating": True, "showLeaderboardPosition": True, "showVoteCount": True, "showRatingHistory": True, "allowProfileDiscovery": True},
        "notificationSettings": {"ratingMilestones": True, "leaderboardChanges": True, "moderationUpdates": True, "weeklySummary": True},
        "accountStanding": "good", "createdAt": datetime.now(UTC), "updatedAt": datetime.now(UTC),
    }


class RatingsService:
    def __init__(self, db: Any | None = None, bucket: Any | None = None) -> None:
        self.db = db or _firestore_client()
        self.bucket = bucket or _bucket()

    def profile_ref(self, uid: str) -> Any:
        return self.db.collection(USERS).document(uid).collection("private").document("ratingsProfile")

    def get_profile(self, uid: str) -> dict[str, Any]:
        snap = self.profile_ref(uid).get()
        if snap.exists:
            return snap.to_dict() or profile_defaults(uid)
        profile = profile_defaults(uid)
        self.profile_ref(uid).set(profile)
        return profile

    def initiate_submission(self, uid: str, visibility: str, consent_version: str, idempotency_key: str | None = None) -> dict[str, Any]:
        if idempotency_key:
            cached = self._idempotent_get(uid, "initiate", idempotency_key)
            if cached: return cached
        profile = self.get_profile(uid)
        if profile.get("accountStanding") in {"submission_suspended", "banned"}:
            raise RatingsError("submission_not_allowed")
        submission_id = str(uuid.uuid4())
        original = f"ratings/{uid}/{submission_id}/{secrets.token_urlsafe(18)}/original.jpg"
        now = datetime.now(UTC)
        submission = {
            "schemaVersion": CONFIG.schema_version,
            "id": submission_id, "ownerUserId": uid, "status": "pending_upload", "visibility": visibility,
            "createdAt": now, "updatedAt": now, "originalImageStoragePath": original,
            "activePhotoVersion": 1, "photoUpdatedAt": None, "nextPhotoChangeAt": None,
            "imageValidation": {"passed": False, "faceDetected": False, "faceCount": 0, "validatorVersion": "ratings-image-v1"},
            "moderation": {"decision": "pending", "reasonCodes": [], "moderationVersion": "ratings-moderation-v1"},
            "ageEligibility": {"status": "unverified"}, "consentVersion": consent_version, "consentAcceptedAt": now,
            "currentRating": CONFIG.baseline, "provisionalRating": CONFIG.baseline, "completedComparisons": 0,
            "wins": 0, "losses": 0, "skips": 0, "uniqueVoterCount": 0, "voterIds": [],
            "confidenceTier": "unrated", "leaderboardEligible": False, "rankingPoolIds": ["global", *[pool for pool in profile.get("rankingPoolIds", []) if str(pool).startswith("region:")]],
            "algorithmVersion": CONFIG.version, "leagueVersion": CONFIG.league_version,
            "league": league_for_rating(CONFIG.baseline),
            "reportCount": 0, "riskFlags": [], "recentExposureCount": 0,
        }
        self.db.collection(SUBMISSIONS).document(submission_id).set(submission)
        self.profile_ref(uid).set({**profile, "onboardingCompleted": True, "lastSubmissionAt": now, "updatedAt": now}, merge=True)
        self._audit("rating_submission_initiated", uid, submission_id)
        result = {"submissionId": submission_id, "uploadStoragePath": original, "requiredMetadata": {"uid": uid, "kind": "ratings_original", "submissionId": submission_id}}
        if idempotency_key: self._idempotent_put(uid, "initiate", idempotency_key, result)
        return result

    def complete_upload(self, uid: str, submission_id: str, idempotency_key: str) -> dict[str, Any]:
        cached = self._idempotent_get(uid, f"complete:{submission_id}", idempotency_key)
        if cached: return cached
        ref = self.db.collection(SUBMISSIONS).document(submission_id)
        snap = ref.get()
        if not snap.exists: raise RatingsError("submission_not_found")
        submission = snap.to_dict() or {}
        if submission.get("ownerUserId") != uid: raise RatingsError("submission_not_owned")
        if submission.get("status") != "pending_upload": raise RatingsError("invalid_submission_state")
        ref.update({"status": "processing", "updatedAt": SERVER_TIMESTAMP})
        blob = self.bucket.blob(submission["originalImageStoragePath"])
        if not blob.exists():
            ref.update({"status": "pending_upload", "updatedAt": SERVER_TIMESTAMP})
            raise RatingsError("upload_not_found")
        blob.reload()
        raw = blob.download_as_bytes()
        self._audit("rating_upload_completed", uid, submission_id)
        self._metric("uploadsCompleted")
        duplicate = self._duplicate_exists(submission_id, hashlib.sha256(raw).hexdigest())
        try:
            processed = process_rating_image(raw, blob.content_type or "", duplicate=duplicate)
        except HTTPException as exc:
            reason = str(exc.detail)
            result = {
                "submissionId": submission_id,
                "status": "rejected",
                "imageValidation": {"passed": False, "rejectionReason": reason},
                "moderation": {"decision": "rejected", "reasonCodes": [reason], "moderationVersion": "ratings-moderation-v1"},
                "ageEligibility": {"status": "unverified"},
            }
            ref.update({**result, "updatedAt": SERVER_TIMESTAMP})
            self._audit("rating_image_validation_failed", uid, submission_id, {"reason": reason})
            self._audit("rating_submission_rejected", uid, submission_id, {"reason": reason})
            self._metric("uploadValidationFailures")
            self._idempotent_put(uid, f"complete:{submission_id}", idempotency_key, result)
            return result
        if not duplicate and self._perceptual_duplicate_exists(submission_id, processed.perceptual_hash):
            processed = process_rating_image(raw, blob.content_type or "", duplicate=True)
        display_path = submission["originalImageStoragePath"].replace("original.jpg", "processed.jpg")
        thumb_path = submission["originalImageStoragePath"].replace("original.jpg", "thumbnail.jpg")
        moderation_path = submission["originalImageStoragePath"].replace("original.jpg", "moderation.jpg")
        self._upload_private(display_path, processed.display_bytes)
        self._upload_private(thumb_path, processed.thumbnail_bytes)
        self._upload_private(moderation_path, processed.moderation_bytes)
        validation = processed.validation.model_dump(by_alias=True)
        moderation = processed.moderation
        age = processed.age_eligibility
        approved = validation["passed"] and moderation["decision"] == "approved" and age["status"] == "eligible"
        rejected = not validation["passed"] or moderation["decision"] == "rejected" or age["status"] == "ineligible"
        state = "active" if approved else ("rejected" if rejected else "pending_moderation")
        now = datetime.now(UTC)
        update = {
            "status": state, "processedImageStoragePath": display_path, "thumbnailStoragePath": thumb_path,
            "moderationImageStoragePath": moderation_path, "imageWidth": processed.width, "imageHeight": processed.height,
            "rawUploadHash": hashlib.sha256(raw).hexdigest(), "imageHash": processed.sha256, "perceptualHash": processed.perceptual_hash, "faceCount": validation["faceCount"],
            "faceBoundingBox": processed.face_box, "imageValidation": validation, "moderation": moderation,
            "ageEligibility": age, "updatedAt": now, "activatedAt": now if approved else None,
            "leaderboardEligible": False,
        }
        ref.update(update)
        self._metric("uploadValidationPasses" if validation["passed"] else "uploadValidationFailures")
        if approved:
            self.profile_ref(uid).set({"activeSubmissionId": submission_id, "updatedAt": now}, merge=True)
            self.db.collection(PUBLIC).document(submission_id).set({"id": submission_id, "status": "active", "confidenceTier": "unrated", "activeSince": now})
            self._audit("rating_submission_approved", uid, submission_id)
        elif rejected:
            if moderation["decision"] == "rejected": self._metric("moderationRejections")
            if not validation["passed"]: self._audit("rating_image_validation_failed", uid, submission_id, {"reason": validation.get("rejectionReason")})
            self._audit("rating_submission_rejected", uid, submission_id)
        else:
            self.db.collection(MODERATION_QUEUE).document(submission_id).set({"id": submission_id, "submissionId": submission_id, "moderationImageStoragePath": moderation_path, "status": "queued", "reasonCodes": list(moderation.get("reasonCodes", [])), "createdAt": now, "updatedAt": now})
        result = {"submissionId": submission_id, "status": state, "imageValidation": validation, "moderation": moderation, "ageEligibility": age}
        self._idempotent_put(uid, f"complete:{submission_id}", idempotency_key, result)
        return result

    def get_owned_submission(self, uid: str, submission_id: str) -> dict[str, Any]:
        snap = self.db.collection(SUBMISSIONS).document(submission_id).get()
        if not snap.exists or (snap.to_dict() or {}).get("ownerUserId") != uid: raise RatingsError("submission_not_found")
        submission = snap.to_dict() or {}
        result = dict(submission)
        if submission.get("processedImageStoragePath"):
            result["displayImageURL"] = self._signed_url(submission["processedImageStoragePath"])
        if submission.get("thumbnailStoragePath"):
            result["thumbnailURL"] = self._signed_url(submission["thumbnailStoragePath"])
        return result

    def set_visibility(self, uid: str, submission_id: str, visibility: str, key: str) -> dict[str, Any]:
        cached = self._idempotent_get(uid, f"visibility:{submission_id}", key)
        if cached: return cached
        submission = self.get_owned_submission(uid, submission_id)
        if submission.get("status") in {"deleted", "removed"}: raise RatingsError("invalid_submission_state")
        now = datetime.now(UTC)
        self.db.collection(SUBMISSIONS).document(submission_id).update({"visibility": visibility, "updatedAt": now})
        result = {"submissionId": submission_id, "status": submission.get("status"), "visibility": visibility}
        self._idempotent_put(uid, f"visibility:{submission_id}", key, result)
        self._audit("rating_visibility_updated", uid, submission_id, {"visibility": visibility})
        return result

    def set_privacy(self, uid: str, settings: dict[str, bool]) -> dict[str, Any]:
        profile = self.get_profile(uid)
        profile["privacySettings"] = settings
        profile["updatedAt"] = datetime.now(UTC)
        self.profile_ref(uid).set(profile, merge=True)
        active_id = profile.get("activeSubmissionId")
        if active_id:
            self.db.collection(SUBMISSIONS).document(active_id).set({"privacyProjection": settings, "updatedAt": datetime.now(UTC)}, merge=True)
        self._audit("rating_privacy_updated", uid, active_id or uid)
        return {"privacySettings": settings}

    def block_submission_owner(self, uid: str, submission_id: str) -> dict[str, Any]:
        snap = self.db.collection(SUBMISSIONS).document(submission_id).get()
        if not snap.exists: raise RatingsError("submission_not_found")
        owner_uid = (snap.to_dict() or {}).get("ownerUserId")
        if not owner_uid or owner_uid == uid: raise RatingsError("block_not_allowed")
        return self.block_user(uid, owner_uid)

    def set_submission_state(self, uid: str, submission_id: str, target: str, key: str) -> dict[str, Any]:
        cached = self._idempotent_get(uid, f"state:{submission_id}:{target}", key)
        if cached: return cached
        submission = self.get_owned_submission(uid, submission_id)
        allowed = {"paused": {"active"}, "active": {"paused"}, "deleted": {"pending_upload", "processing", "pending_moderation", "active", "paused", "rejected", "removed"}}
        if submission.get("status") not in allowed[target]: raise RatingsError("invalid_submission_state")
        now = datetime.now(UTC)
        fields = {"status": target, "updatedAt": now}
        fields[{"paused": "pausedAt", "active": "activatedAt", "deleted": "deletedAt"}[target]] = now
        self.db.collection(SUBMISSIONS).document(submission_id).update(fields)
        self.db.collection(PUBLIC).document(submission_id).delete()
        self._delete_leaderboard_entries(submission_id)
        if target == "deleted":
            for path in (submission.get("originalImageStoragePath"), submission.get("processedImageStoragePath"), submission.get("thumbnailStoragePath"), submission.get("moderationImageStoragePath")):
                self._delete_blob(path)
            profile = self.get_profile(uid)
            previous = list(dict.fromkeys([*profile.get("previousSubmissionIds", []), submission_id]))
            profile_update: dict[str, Any] = {"previousSubmissionIds": previous, "updatedAt": now}
            if profile.get("activeSubmissionId") == submission_id: profile_update["activeSubmissionId"] = firestore.DELETE_FIELD
            self.profile_ref(uid).set(profile_update, merge=True)
        elif target == "active":
            self.db.collection(PUBLIC).document(submission_id).set({"id": submission_id, "status": "active", "confidenceTier": submission.get("confidenceTier", "unrated"), "activeSince": now})
        event = {"deleted": "rating_submission_deleted", "paused": "rating_submission_paused", "active": "rating_submission_resumed"}[target]
        self._audit(event, uid, submission_id)
        if target == "deleted": self._metric("deletionsCompleted")
        result = {"submissionId": submission_id, "status": target}
        self._idempotent_put(uid, f"state:{submission_id}:{target}", key, result)
        return result

    def issue_comparison(self, uid: str) -> dict[str, Any]:
        profile = self.get_profile(uid)
        if profile.get("accountStanding") in {"voting_suspended", "banned"}: raise RatingsError("voting_not_allowed")
        candidates = [snap.to_dict() or {} for snap in self.db.collection(SUBMISSIONS).where("status", "==", "active").limit(250).stream()]
        recent = list(self.db.collection(COMPARISONS).where("voterUserId", "==", uid).order_by("issuedAt", direction=firestore.Query.DESCENDING).limit(CONFIG.recent_comparison_limit).stream())
        recent_ids: set[str] = set(profile.get("hiddenSubmissionIds", []))
        pairs: set[str] = set()
        for snap in recent:
            data = snap.to_dict() or {}
            recent_ids.update((data.get("submissionAId", ""), data.get("submissionBId", "")))
            pairs.add("|".join(sorted((data.get("submissionAId", ""), data.get("submissionBId", "")))))
        reverse_blocks = {snap.to_dict().get("blockerUserId") for snap in self.db.collection(BLOCKS).where("blockedUserId", "==", uid).stream()}
        blocked_owners = set(profile.get("blockedUserIds", [])) | {value for value in reverse_blocks if value}
        a, b, quality = select_pair(uid, candidates, blocked_owners, recent_ids, pairs)
        now = datetime.now(UTC); comparison_id = str(uuid.uuid4()); nonce = secrets.token_urlsafe(32)
        comparison = {"id": comparison_id, "voterUserId": uid, "submissionAId": a["id"], "submissionBId": b["id"], "issuedAt": now, "expiresAt": now + timedelta(seconds=CONFIG.comparison_ttl_seconds), "poolId": "global", "algorithmVersion": CONFIG.version, "status": "issued", "matchQualityScore": quality, "ratingDistanceAtIssue": abs(float(a["currentRating"]) - float(b["currentRating"])), "nonceHash": hashlib.sha256(nonce.encode()).hexdigest()}
        self.db.collection(COMPARISONS).document(comparison_id).set(comparison)
        for item in (a, b):
            self.db.collection(SUBMISSIONS).document(item["id"]).update({"recentExposureCount": Increment(1), "lastShownAt": now})
            self.db.collection(EXPOSURE_METRICS).document(item["id"]).set({"submissionId": item["id"], "shown": Increment(1), "updatedAt": now}, merge=True)
        self._audit("rating_comparison_issued", uid, comparison_id)
        self._metric("comparisonsIssued")
        return {"comparisonId": comparison_id, "submissionA": self._comparison_projection(a), "submissionB": self._comparison_projection(b), "expiresAt": comparison["expiresAt"], "nonce": nonce, "algorithmVersion": CONFIG.version}

    def record_vote(self, uid: str, comparison_id: str, selected_id: str | None, skipped: bool, nonce: str, idempotency_key: str, response_ms: int | None = None, skip_reason: str | None = None, app_check_valid: bool = True) -> dict[str, Any]:
        idem_id = self._idempotency_id(uid, f"vote:{comparison_id}", idempotency_key)
        refs = {"comparison": self.db.collection(COMPARISONS).document(comparison_id), "idem": self.db.collection(IDEMPOTENCY).document(idem_id), "profile": self.profile_ref(uid)}
        transaction = self.db.transaction()

        @firestore.transactional
        def apply(txn: Any) -> dict[str, Any]:
            idem = refs["idem"].get(transaction=txn)
            if idem.exists: return (idem.to_dict() or {})["result"]
            comparison_snap = refs["comparison"].get(transaction=txn)
            if not comparison_snap.exists: raise RatingsError("comparison_not_found")
            comparison = comparison_snap.to_dict() or {}
            now = datetime.now(UTC)
            if comparison.get("voterUserId") != uid: raise RatingsError("comparison_not_owned")
            if comparison.get("status") != "issued": raise RatingsError("comparison_already_used")
            if comparison.get("expiresAt") <= now: raise RatingsError("comparison_expired")
            if comparison.get("nonceHash") != hashlib.sha256(nonce.encode()).hexdigest(): raise RatingsError("invalid_nonce")
            ids = (comparison["submissionAId"], comparison["submissionBId"])
            if not skipped and selected_id not in ids: raise RatingsError("invalid_selection")
            a_ref = self.db.collection(SUBMISSIONS).document(ids[0]); b_ref = self.db.collection(SUBMISSIONS).document(ids[1])
            a_snap = a_ref.get(transaction=txn); b_snap = b_ref.get(transaction=txn)
            a = a_snap.to_dict() or {}; b = b_snap.to_dict() or {}
            if a.get("status") != "active" or b.get("status") != "active": raise RatingsError("inactive_submission")
            if uid in {a.get("ownerUserId"), b.get("ownerUserId")}: raise RatingsError("own_submission")
            profile_snap = refs["profile"].get(transaction=txn); profile = profile_snap.to_dict() or profile_defaults(uid)
            if a.get("ownerUserId") in profile.get("blockedUserIds", []) or b.get("ownerUserId") in profile.get("blockedUserIds", []): raise RatingsError("blocked_user")
            integrity, weight, flags = integrity_assessment({"responseTimeMs": response_ms, "compromisedAppCheck": not app_check_valid})
            vote_id = str(uuid.uuid4())
            if skipped:
                update = None
            else:
                update = elo_update(float(a["currentRating"]), float(b["currentRating"]), int(a.get("completedComparisons", 0)), int(b.get("completedComparisons", 0)), 1.0 if selected_id == ids[0] else 0.0, weight)
            vote = self._vote_record(vote_id, uid, comparison, selected_id, skipped, skip_reason, response_ms, integrity.value, flags, weight, a, b, update, now)
            txn.set(self.db.collection(VOTES).document(vote_id), vote)
            txn.update(refs["comparison"], {"status": "skipped" if skipped else "completed", "completedAt": now})
            if update and weight > 0:
                self._transaction_rating_update(txn, a_ref, b_ref, a, b, selected_id, ids, update, uid, vote_id, now)
            txn.set(refs["profile"], {"userId": uid, "totalVotesCast": Increment(1), "validVotesCast": Increment(0 if skipped or weight == 0 else 1), "skippedComparisons": Increment(1 if skipped else 0), "lastVoteAt": now, "updatedAt": now}, merge=True)
            result = {"voteId": vote_id, "integrityStatus": integrity.value, "voteWeightApplied": weight, "ratingDeltaA": 0 if not update else update["deltaA"], "ratingDeltaB": 0 if not update else update["deltaB"], "algorithmVersion": CONFIG.version}
            txn.set(refs["idem"], {"uid": uid, "scope": f"vote:{comparison_id}", "result": result, "createdAt": now})
            return result
        try:
            result = apply(transaction)
        except RatingsError as exc:
            if str(exc) in {"comparison_already_used", "comparison_expired", "invalid_nonce"}:
                self._audit("rating_vote_rejected", uid, comparison_id, {"reason": str(exc)})
                self._metric("duplicateOrInvalidVoteRejections")
            raise
        except Exception:
            self._metric("eloTransactionFailures")
            raise
        event = "rating_vote_accepted" if result["integrityStatus"] == "accepted" else "rating_vote_downweighted"
        self._audit(event, uid, result["voteId"], {"weight": result["voteWeightApplied"]})
        if result["integrityStatus"] != "accepted":
            self._audit("rating_integrity_flag_created", uid, result["voteId"], {"status": result["integrityStatus"]})
        if not skipped and result["voteWeightApplied"] > 0:
            self._audit("rating_elo_updated", uid, result["voteId"], {"deltaA": result["ratingDeltaA"], "deltaB": result["ratingDeltaB"]})
        self._metric("comparisonsSkipped" if skipped else "comparisonsCompleted")
        if response_ms is not None:
            self._metric("voteResponseTimeMsTotal", response_ms)
            self._metric("voteResponseTimeSamples")
            upper_bound = next((value for value in (350, 500, 1_000, 2_000, 5_000, 10_000) if response_ms <= value), "over10000")
            self._metric(f"voteResponseMsBucket_{upper_bound}")
        self.db.collection(UNIQUE_VOTERS).document(f"{datetime.now(UTC):%Y-%m-%d}_{hashlib.sha256(uid.encode()).hexdigest()}").set({"date": f"{datetime.now(UTC):%Y-%m-%d}", "voterHash": hashlib.sha256(uid.encode()).hexdigest()}, merge=True)
        return result

    def create_report(self, uid: str, submission_id: str, category: str, details: str | None) -> dict[str, Any]:
        submission = self.db.collection(SUBMISSIONS).document(submission_id).get().to_dict() or {}
        if not submission: raise RatingsError("submission_not_found")
        report_id = str(uuid.uuid4()); now = datetime.now(UTC)
        self.db.collection(REPORTS).document(report_id).set({"id": report_id, "reporterUserId": uid, "submissionId": submission_id, "reportedUserId": submission.get("ownerUserId"), "category": category, "details": details, "createdAt": now, "status": "open"})
        self.db.collection(SUBMISSIONS).document(submission_id).update({"reportCount": Increment(1)})
        self.profile_ref(uid).set({"hiddenSubmissionIds": firestore.ArrayUnion([submission_id]), "updatedAt": now}, merge=True)
        self._audit("rating_report_created", uid, report_id)
        self._metric("reportsCreated")
        return {"reportId": report_id, "status": "open"}

    def block_user(self, uid: str, blocked_uid: str) -> dict[str, Any]:
        if uid == blocked_uid: raise RatingsError("cannot_block_self")
        self.profile_ref(uid).set({"blockedUserIds": firestore.ArrayUnion([blocked_uid]), "updatedAt": SERVER_TIMESTAMP}, merge=True)
        block_id = hashlib.sha256(f"{uid}:{blocked_uid}".encode()).hexdigest()
        self.db.collection(BLOCKS).document(block_id).set({"id": block_id, "blockerUserId": uid, "blockedUserId": blocked_uid, "createdAt": SERVER_TIMESTAMP})
        return {"blockedUserId": blocked_uid, "blocked": True}

    def history(self, uid: str, limit: int = 100) -> list[dict[str, Any]]:
        profile = self.get_profile(uid); submission_id = profile.get("activeSubmissionId")
        if not submission_id: return []
        return [snap.to_dict() or {} for snap in self.db.collection(SUBMISSIONS).document(submission_id).collection("ratingHistory").order_by("occurredAt", direction=firestore.Query.DESCENDING).limit(min(limit, 200)).stream()]

    def leaderboard(self, pool_id: str, limit: int, cursor: int = 0) -> list[dict[str, Any]]:
        query = self.db.collection(LEADERBOARD).where("poolId", "==", pool_id).order_by("position").offset(max(cursor, 0)).limit(min(limit, 100))
        rows: list[dict[str, Any]] = []
        for snap in query.stream():
            row = snap.to_dict() or {}
            submission = self.db.collection(SUBMISSIONS).document(row.get("submissionId", "")).get().to_dict() or {}
            if submission.get("status") != "active" or submission.get("moderation", {}).get("decision") != "approved":
                continue
            rows.append({**row, "displayImageURL": self._signed_url(submission["processedImageStoragePath"]), "thumbnailURL": self._signed_url(submission["thumbnailStoragePath"])})
        return rows

    def rebuild_leaderboards(self) -> dict[str, Any]:
        now = datetime.now(UTC); snapshot_id = str(uuid.uuid4())
        submissions = [snap.to_dict() or {} for snap in self.db.collection(SUBMISSIONS).where("status", "==", "active").stream()]
        pools = leaderboard_projections(submissions, now)
        for snap in self.db.collection(LEADERBOARD).stream():
            snap.reference.delete()
        batch = self.db.batch(); pending = 0; count = 0
        counts = {key: 0 for key in pools}
        source_by_id = {item["id"]: item for item in submissions}
        for pool_id, rows in pools.items():
            for row in rows:
                source = source_by_id[row["submissionId"]]
                privacy = self.get_profile(source["ownerUserId"]).get("privacySettings", {})
                if not privacy.get("allowProfileDiscovery", True) or not privacy.get("showLeaderboardPosition", True):
                    continue
                entry = {"id": f"{pool_id}_{row['submissionId']}", **row, "poolId": pool_id, "calculatedAt": now, "snapshotId": snapshot_id}
                if not privacy.get("showExactRating", True): entry.pop("rating", None)
                if not privacy.get("showVoteCount", True): entry.pop("completedComparisons", None)
                batch.set(self.db.collection(LEADERBOARD).document(entry["id"]), entry)
                count += 1; counts[pool_id] += 1; pending += 1
                if pending >= 450:
                    batch.commit(); batch = self.db.batch(); pending = 0
        batch.set(self.db.collection(SNAPSHOTS).document(snapshot_id), {"id": snapshot_id, "poolIds": list(pools), "counts": counts, "count": count, "calculatedAt": now, "algorithmVersion": CONFIG.version})
        batch.commit(); self._audit("rating_leaderboard_snapshot_created", "system", snapshot_id)
        return {"snapshotId": snapshot_id, "count": count, "pools": counts}

    def delete_account_data(self, uid: str) -> dict[str, Any]:
        submissions = list(self.db.collection(SUBMISSIONS).where("ownerUserId", "==", uid).stream())
        for snap in submissions:
            data = snap.to_dict() or {}
            if data.get("status") != "deleted": self.set_submission_state(uid, snap.id, "deleted", f"account-delete-{snap.id}-{uid}")
        anonymized = 0
        anonymous_id = f"deleted:{hashlib.sha256(uid.encode()).hexdigest()}"
        for snap in self.db.collection(VOTES).where("voterUserId", "==", uid).stream():
            snap.reference.update({"voterUserId": anonymous_id, "deviceHash": firestore.DELETE_FIELD, "sessionId": firestore.DELETE_FIELD})
            anonymized += 1
        for snap in self.db.collection(REPORTS).where("reporterUserId", "==", uid).stream():
            snap.reference.update({"reporterUserId": anonymous_id, "details": firestore.DELETE_FIELD})
        for field in ("blockerUserId", "blockedUserId"):
            for snap in self.db.collection(BLOCKS).where(field, "==", uid).stream(): snap.reference.delete()
        self.profile_ref(uid).delete()
        self._metric("accountDeletionsCompleted")
        return {"deletedSubmissions": len(submissions), "anonymizedVotes": anonymized}

    def _transaction_rating_update(self, txn: Any, a_ref: Any, b_ref: Any, a: dict[str, Any], b: dict[str, Any], selected: str, ids: tuple[str, str], update: dict[str, float], voter: str, vote_id: str, now: datetime) -> None:
        for ref, item, after, delta, opponent, won in ((a_ref, a, update["afterA"], update["deltaA"], ids[1], selected == ids[0]), (b_ref, b, update["afterB"], update["deltaB"], ids[0], selected == ids[1])):
            comparisons = int(item.get("completedComparisons", 0)) + 1
            txn.update(ref, {"currentRating": after, "provisionalRating": after, "completedComparisons": comparisons, "wins": Increment(1 if won else 0), "losses": Increment(0 if won else 1), "uniqueVoterCount": Increment(0 if voter in item.get("voterIds", []) else 1), "voterIds": firestore.ArrayUnion([voter]), "confidenceTier": confidence_tier(comparisons).value, "league": league_for_rating(after), "leaderboardEligible": comparisons >= CONFIG.leaderboard_min_comparisons, "lastComparedAt": now, "updatedAt": now})
            history = {"id": f"{vote_id}_{item['id']}", "submissionId": item["id"], "voteId": vote_id, "ratingBefore": item["currentRating"], "ratingAfter": after, "ratingDelta": delta, "opponentSubmissionId": opponent, "result": "win" if won else "loss", "occurredAt": now, "algorithmVersion": CONFIG.version}
            txn.set(ref.collection("ratingHistory").document(history["id"]), history)

    def _vote_record(self, vote_id: str, uid: str, comparison: dict[str, Any], selected: str | None, skipped: bool, reason: str | None, response: int | None, integrity: str, flags: list[str], weight: float, a: dict[str, Any], b: dict[str, Any], update: dict[str, float] | None, now: datetime) -> dict[str, Any]:
        return {"id": vote_id, "voterUserId": uid, "comparisonId": comparison["id"], "submissionAId": a["id"], "submissionBId": b["id"], "selectedSubmissionId": selected, "skipped": skipped, "skipReason": reason, "createdAt": now, "serverReceivedAt": now, "responseTimeMs": response, "voterTrustWeight": 1.0, "voteWeightApplied": weight, "ratingBeforeA": a["currentRating"], "ratingBeforeB": b["currentRating"], "expectedScoreA": None if not update else update["expectedA"], "expectedScoreB": None if not update else update["expectedB"], "ratingDeltaA": 0 if not update else update["deltaA"], "ratingDeltaB": 0 if not update else update["deltaB"], "ratingAfterA": a["currentRating"] if not update else update["afterA"], "ratingAfterB": b["currentRating"] if not update else update["afterB"], "algorithmVersion": CONFIG.version, "integrityStatus": integrity, "integrityFlags": flags}

    def _comparison_projection(self, submission: dict[str, Any]) -> dict[str, Any]:
        return {"id": submission["id"], "displayImageURL": self._signed_url(submission["processedImageStoragePath"]), "thumbnailURL": self._signed_url(submission["thumbnailStoragePath"]), "confidenceTier": submission.get("confidenceTier", "unrated"), "activeSince": submission.get("activatedAt")}

    def _signed_url(self, path: str) -> str:
        return self.bucket.blob(path).generate_signed_url(
            expiration=timedelta(seconds=CONFIG.signed_image_url_ttl_seconds),
            method="GET",
            version="v4",
        )

    def _duplicate_exists(self, submission_id: str, raw_hash: str) -> bool:
        return any(snap.id != submission_id for snap in self.db.collection(SUBMISSIONS).where("rawUploadHash", "==", raw_hash).where("status", "in", ["active", "pending_moderation"]).limit(1).stream())

    def _perceptual_duplicate_exists(self, submission_id: str, perceptual_hash: str) -> bool:
        return any(snap.id != submission_id for snap in self.db.collection(SUBMISSIONS).where("perceptualHash", "==", perceptual_hash).where("status", "in", ["active", "pending_moderation"]).limit(1).stream())

    def _upload_private(self, path: str, data: bytes) -> None:
        blob = self.bucket.blob(path); blob.cache_control = "private, max-age=0, no-store"; blob.upload_from_string(data, content_type="image/jpeg"); blob.patch()

    def _delete_blob(self, path: str | None) -> None:
        if not path: return
        try: self.bucket.blob(path).delete()
        except Exception: pass

    def _delete_leaderboard_entries(self, submission_id: str) -> None:
        for snap in self.db.collection(LEADERBOARD).where("submissionId", "==", submission_id).stream(): snap.reference.delete()

    def _idempotency_id(self, uid: str, scope: str, key: str) -> str:
        return hashlib.sha256(f"{uid}:{scope}:{key}".encode()).hexdigest()

    def _idempotent_get(self, uid: str, scope: str, key: str) -> dict[str, Any] | None:
        snap = self.db.collection(IDEMPOTENCY).document(self._idempotency_id(uid, scope, key)).get()
        return (snap.to_dict() or {}).get("result") if snap.exists else None

    def _idempotent_put(self, uid: str, scope: str, key: str, result: dict[str, Any]) -> None:
        self.db.collection(IDEMPOTENCY).document(self._idempotency_id(uid, scope, key)).set({"uid": uid, "scope": scope, "result": result, "createdAt": SERVER_TIMESTAMP})

    def _audit(self, event: str, uid: str, object_id: str, attributes: dict[str, Any] | None = None) -> None:
        record = {"event": event, "actorHash": hashlib.sha256(uid.encode()).hexdigest(), "objectId": object_id, "createdAt": SERVER_TIMESTAMP, "algorithmVersion": CONFIG.version, "attributes": attributes or {}}
        self.db.collection(AUDIT).document().set(record)
        logger.info(json.dumps({**record, "createdAt": datetime.now(UTC).isoformat()}, default=str, separators=(",", ":")))

    def _metric(self, name: str, value: int | float = 1) -> None:
        day = f"{datetime.now(UTC):%Y-%m-%d}"
        self.db.collection(METRICS).document(day).set({"date": day, name: Increment(value), "updatedAt": SERVER_TIMESTAMP}, merge=True)
