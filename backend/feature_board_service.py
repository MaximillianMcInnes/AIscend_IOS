"""Firestore-backed implementation of the public feature board."""

from __future__ import annotations

import re
from datetime import UTC, datetime, timedelta
from typing import Any, Callable

from firebase_admin import firestore
from google.cloud.firestore import Increment

from backend.scan_jobs import _firestore_client

COLLECTION = "featureRequests"
RATE_LIMITS_COLLECTION = "featureRequestRateLimits"
VOTES_SUBCOLLECTION = "votes"
REPORTS_SUBCOLLECTION = "reports"
VISIBLE_STATUSES = ("underReview", "planned", "inProgress", "shipped", "declined")
RATE_LIMIT_MAX_PER_WINDOW = 10
RATE_LIMIT_WINDOW_HOURS = 24
MAX_PAGE_SIZE = 50

# Reactive moderation (reports + admin review) is the primary backstop; this only
# catches the most obvious spam/abuse before a request ever becomes visible.
_BLOCKED_PATTERNS = (
    re.compile(r"https?://", re.IGNORECASE),
    re.compile(r"\b(viagra|porn|xxx)\b", re.IGNORECASE),
)


class FeatureBoardError(ValueError):
    pass


class FeatureBoardService:
    def __init__(self, db: Any | None = None, now: Callable[[], datetime] | None = None) -> None:
        self.db = db or _firestore_client()
        self._now = now or (lambda: datetime.now(UTC))

    def create_request(self, uid: str, display_name: str | None, title: str, description: str, category: str) -> dict[str, Any]:
        for pattern in _BLOCKED_PATTERNS:
            if pattern.search(title) or pattern.search(description):
                raise FeatureBoardError("content_not_allowed")
        self._consume_rate_limit(uid)

        now = self._now()
        doc_ref = self._collection().document()
        payload = {
            "title": title,
            "description": description,
            "category": category,
            "status": "underReview",
            "authorUserId": uid,
            "authorDisplayName": (display_name or "").strip() or "AIscend user",
            "voteCount": 0,
            "reportCount": 0,
            "createdAt": now,
            "updatedAt": now,
        }
        doc_ref.set(payload)
        return self._project(doc_ref.id, payload, viewer_uid=uid, has_voted=False)

    def list_requests(self, viewer_uid: str | None, status: str | None, sort: str, limit: int) -> list[dict[str, Any]]:
        bounded_limit = max(1, min(limit, MAX_PAGE_SIZE))
        query = self._collection()
        if status:
            if status not in VISIBLE_STATUSES:
                raise FeatureBoardError("invalid_status")
            query = query.where("status", "==", status)
        else:
            query = query.where("status", "in", list(VISIBLE_STATUSES))
        order_field = "voteCount" if sort == "top" else "createdAt"
        query = query.order_by(order_field, direction=firestore.Query.DESCENDING).limit(bounded_limit)
        return [
            self._project(snap.id, snap.to_dict() or {}, viewer_uid, self._has_voted(snap.id, viewer_uid))
            for snap in query.stream()
        ]

    def get_request(self, viewer_uid: str | None, request_id: str) -> dict[str, Any]:
        snap = self._collection().document(request_id).get()
        data = snap.to_dict() or {}
        if not snap.exists or data.get("status") == "removed":
            raise FeatureBoardError("request_not_found")
        return self._project(request_id, data, viewer_uid, self._has_voted(request_id, viewer_uid))

    def toggle_vote(self, uid: str, request_id: str) -> dict[str, Any]:
        request_ref = self._collection().document(request_id)
        vote_ref = request_ref.collection(VOTES_SUBCOLLECTION).document(uid)
        transaction = self.db.transaction()

        @firestore.transactional
        def apply(txn: Any) -> bool:
            request_snap = request_ref.get(transaction=txn)
            if not request_snap.exists or (request_snap.to_dict() or {}).get("status") == "removed":
                raise FeatureBoardError("request_not_found")
            vote_snap = vote_ref.get(transaction=txn)
            now = self._now()
            if vote_snap.exists:
                txn.delete(vote_ref)
                txn.update(request_ref, {"voteCount": Increment(-1), "updatedAt": now})
                return False
            txn.set(vote_ref, {"voterUserId": uid, "createdAt": now})
            txn.update(request_ref, {"voteCount": Increment(1), "updatedAt": now})
            return True

        has_voted = apply(transaction)
        updated = request_ref.get().to_dict() or {}
        return self._project(request_id, updated, uid, has_voted)

    def create_report(self, uid: str, request_id: str, reason: str, details: str | None) -> None:
        request_ref = self._collection().document(request_id)
        if not request_ref.get().exists:
            raise FeatureBoardError("request_not_found")
        report_ref = request_ref.collection(REPORTS_SUBCOLLECTION).document(uid)
        if report_ref.get().exists:
            raise FeatureBoardError("already_reported")
        now = self._now()
        report_ref.set({"reporterUserId": uid, "reason": reason, "details": details, "createdAt": now})
        request_ref.update({"reportCount": Increment(1), "updatedAt": now})

    def delete_request(self, uid: str, request_id: str, is_admin: bool) -> None:
        request_ref = self._collection().document(request_id)
        snap = request_ref.get()
        if not snap.exists:
            raise FeatureBoardError("request_not_found")
        data = snap.to_dict() or {}
        if not is_admin:
            if data.get("authorUserId") != uid:
                raise FeatureBoardError("not_owned")
            if data.get("status") != "underReview" or int(data.get("voteCount", 0)) > 0:
                raise FeatureBoardError("delete_not_allowed")
        request_ref.update({"status": "removed", "updatedAt": self._now()})

    def moderate(self, moderator_uid: str, request_id: str, status: str, note: str | None) -> dict[str, Any]:
        request_ref = self._collection().document(request_id)
        if not request_ref.get().exists:
            raise FeatureBoardError("request_not_found")
        request_ref.update({
            "status": status,
            "moderationNote": note,
            "moderatedBy": moderator_uid,
            "updatedAt": self._now(),
        })
        updated = request_ref.get().to_dict() or {}
        return self._project(request_id, updated, moderator_uid, self._has_voted(request_id, moderator_uid))

    def moderation_queue(self, limit: int) -> list[dict[str, Any]]:
        bounded_limit = max(1, min(limit, MAX_PAGE_SIZE))
        query = self._collection().order_by("reportCount", direction=firestore.Query.DESCENDING).limit(bounded_limit)
        items = [self._project(snap.id, snap.to_dict() or {}, None, False) for snap in query.stream()]
        return [item for item in items if item["reportCount"] > 0 or item["status"] == "underReview"]

    def _collection(self) -> Any:
        return self.db.collection(COLLECTION)

    def _has_voted(self, request_id: str, uid: str | None) -> bool:
        if not uid:
            return False
        return self._collection().document(request_id).collection(VOTES_SUBCOLLECTION).document(uid).get().exists

    def _consume_rate_limit(self, uid: str) -> None:
        ref = self.db.collection(RATE_LIMITS_COLLECTION).document(uid)
        data = ref.get().to_dict() or {}
        now = self._now()
        window_start = data.get("windowStart")
        count = int(data.get("count", 0))
        if not window_start or (now - window_start) > timedelta(hours=RATE_LIMIT_WINDOW_HOURS):
            window_start = now
            count = 0
        if count >= RATE_LIMIT_MAX_PER_WINDOW:
            raise FeatureBoardError("rate_limited")
        ref.set({"windowStart": window_start, "count": count + 1})

    def _project(self, request_id: str, data: dict[str, Any], viewer_uid: str | None, has_voted: bool) -> dict[str, Any]:
        return {
            "id": request_id,
            "title": data.get("title", ""),
            "description": data.get("description", ""),
            "category": data.get("category", "feature"),
            "status": data.get("status", "underReview"),
            "voteCount": int(data.get("voteCount", 0)),
            "reportCount": int(data.get("reportCount", 0)),
            "authorDisplayName": data.get("authorDisplayName"),
            "isOwnRequest": bool(viewer_uid) and data.get("authorUserId") == viewer_uid,
            "viewerHasVoted": has_voted,
            "moderationNote": data.get("moderationNote"),
            "createdAt": data.get("createdAt"),
            "updatedAt": data.get("updatedAt"),
        }
