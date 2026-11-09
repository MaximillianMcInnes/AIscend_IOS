"""Server-authoritative transactions for Ascend Together."""

from __future__ import annotations

import hashlib
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

from firebase_admin import firestore

from backend.scan_jobs import _firestore_client

INVITES = "GrowthInvites"
PARTNERSHIPS = "GrowthPartnerships"
CHALLENGES = "GrowthChallenges"
ENCOURAGEMENTS = "GrowthEncouragements"
BLOCKS = "GrowthSocialBlocks"


class GrowthSocialError(ValueError):
    pass


class GrowthSocialService:
    def __init__(self, db: Any | None = None, now: Any | None = None) -> None:
        self.db = db or _firestore_client()
        self._now = now or (lambda: datetime.now(UTC))

    def create_invite(self, uid: str, expires_in_hours: int) -> dict[str, Any]:
        code = secrets.token_urlsafe(24)
        invite_id = hashlib.sha256(code.encode()).hexdigest()
        now = self._now()
        value = {
            "schemaVersion": 1,
            "id": invite_id,
            "codeHash": invite_id,
            "inviterUserId": uid,
            "memberUserIds": [uid],
            "status": "pending",
            "createdAt": now,
            "expiresAt": now + timedelta(hours=min(max(expires_in_hours, 1), 168)),
            "acceptedAt": None,
            "acceptedByUserId": None,
        }
        self.db.collection(INVITES).document(invite_id).set(value)
        return {"schemaVersion": 1, "inviteId": invite_id, "code": code, "shareLink": f"aiscend://growth/invite/{code}", "expiresAt": value["expiresAt"]}

    def accept_invite(self, uid: str, code: str) -> dict[str, Any]:
        invite_id = hashlib.sha256(code.encode()).hexdigest()
        invite_ref = self.db.collection(INVITES).document(invite_id)
        transaction = self.db.transaction()

        @firestore.transactional
        def apply(txn: Any) -> dict[str, Any]:
            snap = invite_ref.get(transaction=txn)
            if not snap.exists:
                raise GrowthSocialError("invite_not_found")
            invite = snap.to_dict() or {}
            now = self._now()
            if invite.get("status") != "pending":
                raise GrowthSocialError("invite_already_used")
            if invite.get("expiresAt") is None or invite["expiresAt"] <= now:
                raise GrowthSocialError("invite_expired")
            inviter = str(invite.get("inviterUserId") or "")
            if not inviter or inviter == uid:
                raise GrowthSocialError("invite_invalid_recipient")
            if self._is_blocked(inviter, uid, txn):
                raise GrowthSocialError("partnership_blocked")
            members = sorted([inviter, uid])
            partnership_id = hashlib.sha256("|".join(members).encode()).hexdigest()
            partnership_ref = self.db.collection(PARTNERSHIPS).document(partnership_id)
            value = {
                "schemaVersion": 1,
                "id": partnership_id,
                "memberUserIds": members,
                "status": "active",
                "permissionsByUserId": {
                    inviter: self._empty_permissions(), uid: self._empty_permissions()
                },
                "createdAt": now,
                "acceptedAt": now,
                "updatedAt": now,
            }
            txn.set(partnership_ref, value, merge=True)
            txn.update(invite_ref, {"status": "accepted", "acceptedAt": now, "acceptedByUserId": uid, "memberUserIds": members})
            return value

        return apply(transaction)

    def partnerships(self, uid: str) -> list[dict[str, Any]]:
        return [snap.to_dict() or {} for snap in self.db.collection(PARTNERSHIPS).where("memberUserIds", "array_contains", uid).stream()]

    def update_permissions(self, uid: str, partnership_id: str, permissions: dict[str, Any]) -> dict[str, Any]:
        ref = self.db.collection(PARTNERSHIPS).document(partnership_id)
        snap = ref.get()
        value = snap.to_dict() or {}
        if not snap.exists or uid not in value.get("memberUserIds", []) or value.get("status") != "active":
            raise GrowthSocialError("partnership_not_allowed")
        safe = {
            "showedUpToday": bool(permissions.get("showedUpToday")),
            "consistency": bool(permissions.get("consistency")),
            "routineCompletion": bool(permissions.get("routineCompletion")),
            "selectedMilestoneIds": list(dict.fromkeys(permissions.get("selectedMilestoneIds", [])))[:25],
        }
        ref.update({f"permissionsByUserId.{uid}": safe, "updatedAt": self._now()})
        return {"partnershipId": partnership_id, "permissions": safe}

    def leave(self, uid: str, partnership_id: str) -> dict[str, Any]:
        ref = self.db.collection(PARTNERSHIPS).document(partnership_id)
        snap = ref.get()
        value = snap.to_dict() or {}
        if uid not in value.get("memberUserIds", []):
            raise GrowthSocialError("partnership_not_allowed")
        ref.update({"status": "ended", "endedByUserId": uid, "endedAt": self._now(), "updatedAt": self._now()})
        return {"partnershipId": partnership_id, "status": "ended"}

    def send_encouragement(self, uid: str, recipient: str, kind: str) -> dict[str, Any]:
        now = self._now()
        day_key = now.date().isoformat()
        encouragement_id = hashlib.sha256(f"{uid}|{recipient}|{day_key}".encode()).hexdigest()
        ref = self.db.collection(ENCOURAGEMENTS).document(encouragement_id)
        transaction = self.db.transaction()

        @firestore.transactional
        def apply(txn: Any) -> dict[str, Any]:
            if ref.get(transaction=txn).exists:
                raise GrowthSocialError("encouragement_rate_limited")
            if self._is_blocked(uid, recipient, txn) or not self._active_partnership(uid, recipient, txn):
                raise GrowthSocialError("encouragement_not_allowed")
            value = {
                "schemaVersion": 1, "id": encouragement_id,
                "senderUserId": uid, "recipientUserId": recipient,
                "memberUserIds": sorted([uid, recipient]), "kind": kind,
                "dayKey": day_key, "createdAt": now, "readAt": None,
            }
            txn.create(ref, value)
            return value

        return apply(transaction)

    def inbox(self, uid: str, limit: int = 50) -> list[dict[str, Any]]:
        query = self.db.collection(ENCOURAGEMENTS).where("recipientUserId", "==", uid).order_by("createdAt", direction=firestore.Query.DESCENDING).limit(min(max(limit, 1), 100))
        return [snap.to_dict() or {} for snap in query.stream()]

    def create_challenge(self, uid: str, participants: list[str], title: str, target: int, week_start_key: str) -> dict[str, Any]:
        members = sorted(set(participants + [uid]))
        if not 2 <= len(members) <= 4:
            raise GrowthSocialError("challenge_group_size_invalid")
        for member in members:
            if member != uid and not self._active_partnership(uid, member):
                raise GrowthSocialError("challenge_member_not_partner")
        challenge_id = str(uuid.uuid4())
        now = self._now()
        value = {
            "schemaVersion": 1, "id": challenge_id, "memberUserIds": members,
            "title": title[:80], "targetMeaningfulDaysPerParticipant": min(max(target, 1), 7),
            "weekStartKey": week_start_key, "progressByUserId": {member: 0 for member in members},
            "progressDateKeysByUserId": {member: [] for member in members},
            "createdByUserId": uid, "createdAt": now, "updatedAt": now, "completedAt": None,
        }
        self.db.collection(CHALLENGES).document(challenge_id).set(value)
        return value

    def challenges(self, uid: str, limit: int = 25) -> list[dict[str, Any]]:
        query = (
            self.db.collection(CHALLENGES)
            .where("memberUserIds", "array_contains", uid)
            .order_by("createdAt", direction=firestore.Query.DESCENDING)
            .limit(min(max(limit, 1), 50))
        )
        return [snap.to_dict() or {} for snap in query.stream()]

    def record_challenge_progress(self, uid: str, challenge_id: str, date_key: str) -> dict[str, Any]:
        if not self._has_meaningful_completion(uid, date_key):
            raise GrowthSocialError("challenge_progress_not_verified")
        ref = self.db.collection(CHALLENGES).document(challenge_id)
        transaction = self.db.transaction()

        @firestore.transactional
        def apply(txn: Any) -> dict[str, Any]:
            snap = ref.get(transaction=txn)
            value = snap.to_dict() or {}
            members = value.get("memberUserIds", [])
            if not snap.exists or uid not in members:
                raise GrowthSocialError("challenge_not_allowed")
            dates = list((value.get("progressDateKeysByUserId") or {}).get(uid, []))
            if date_key not in dates:
                dates.append(date_key)
            progress = min(len(dates), 7)
            updates = {f"progressDateKeysByUserId.{uid}": dates, f"progressByUserId.{uid}": progress, "updatedAt": self._now()}
            all_progress = dict(value.get("progressByUserId") or {})
            all_progress[uid] = progress
            target = int(value.get("targetMeaningfulDaysPerParticipant") or 1)
            if all(int(all_progress.get(member, 0)) >= target for member in members):
                updates["completedAt"] = self._now()
            txn.update(ref, updates)
            return {"challengeId": challenge_id, "progressByUserId": all_progress, "completed": "completedAt" in updates}

        return apply(transaction)

    def _has_meaningful_completion(self, uid: str, date_key: str) -> bool:
        query = (
            self.db.collection("Users")
            .document(uid)
            .collection("growthActionCompletions")
            .where("dateKey", "==", date_key)
            .limit(10)
        )
        for snap in query.stream():
            value = snap.to_dict() or {}
            metadata = value.get("outcomeMetadata") or {}
            meaningful = metadata.get("isMeaningfulGrowthAction", metadata.get("meaningful", "true"))
            if str(meaningful).lower() != "false":
                return True
        return False

    def block(self, uid: str, blocked_uid: str) -> dict[str, Any]:
        if uid == blocked_uid:
            raise GrowthSocialError("block_invalid")
        pair = sorted([uid, blocked_uid])
        block_id = hashlib.sha256(f"{uid}|{blocked_uid}".encode()).hexdigest()
        self.db.collection(BLOCKS).document(block_id).set({"blockerUserId": uid, "blockedUserId": blocked_uid, "memberUserIds": pair, "createdAt": self._now()})
        partnership_id = hashlib.sha256("|".join(pair).encode()).hexdigest()
        self.db.collection(PARTNERSHIPS).document(partnership_id).set({"status": "ended", "blockedAt": self._now(), "updatedAt": self._now()}, merge=True)
        return {"blockedUserId": blocked_uid}

    def delete_account_data(self, uid: str) -> dict[str, Any]:
        deleted = 0
        for collection in (INVITES, PARTNERSHIPS, CHALLENGES, ENCOURAGEMENTS, BLOCKS):
            for snap in self.db.collection(collection).where("memberUserIds", "array_contains", uid).stream():
                snap.reference.delete(); deleted += 1
        return {"deleted": deleted}

    def _active_partnership(self, first: str, second: str, txn: Any | None = None) -> bool:
        pair = sorted([first, second])
        partnership_id = hashlib.sha256("|".join(pair).encode()).hexdigest()
        snap = self.db.collection(PARTNERSHIPS).document(partnership_id).get(transaction=txn)
        value = snap.to_dict() or {}
        return snap.exists and value.get("status") == "active" and value.get("memberUserIds") == pair

    def _is_blocked(self, first: str, second: str, txn: Any | None = None) -> bool:
        for blocker, blocked in ((first, second), (second, first)):
            block_id = hashlib.sha256(f"{blocker}|{blocked}".encode()).hexdigest()
            if self.db.collection(BLOCKS).document(block_id).get(transaction=txn).exists:
                return True
        return False

    @staticmethod
    def _empty_permissions() -> dict[str, Any]:
        return {"showedUpToday": False, "consistency": False, "routineCompletion": False, "selectedMilestoneIds": []}
