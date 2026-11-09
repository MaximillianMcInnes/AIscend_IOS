"""Authenticated FastAPI routes for the public feature board."""

from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status

from backend.admin_analytics import _env_set, require_admin
from backend.feature_board_models import CreateFeatureRequestRequest, ModerationDecisionRequest, ReportFeatureRequestRequest
from backend.feature_board_service import FeatureBoardError, FeatureBoardService
from backend.scan_jobs import FirebaseUser, _async_redis, verify_firebase_token

router = APIRouter(prefix="/api/feature-board", tags=["feature-board"])


async def require_feature_board_request(request: Request, user: FirebaseUser = Depends(verify_firebase_token)) -> bool:
    """Apply user-scoped abuse limits using the backend's existing Redis tier."""
    path, method = request.url.path, request.method.upper()
    if path.endswith("/vote"):
        bucket, limit, window = "vote", 60, 60
    elif path.endswith("/report"):
        bucket, limit, window = "report", 20, 86_400
    elif method == "POST" and path.endswith("/requests"):
        bucket, limit, window = "create", 10, 86_400
    elif method in {"POST", "PATCH", "DELETE"}:
        bucket, limit, window = "mutation", 60, 600
    else:
        bucket, limit, window = "read", 300, 60
    redis = _async_redis()
    key = f"rate:user:{user.uid}:feature-board:{bucket}"
    try:
        count = await redis.incr(key)
        if count == 1:
            await redis.expire(key, window)
    finally:
        await redis.aclose()
    if count > limit:
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "Too many feature board requests. Please wait and try again.")
    return True


def service() -> FeatureBoardService:
    return FeatureBoardService()


def guarded(call: Any) -> Any:
    try:
        return call()
    except FeatureBoardError as exc:
        message = str(exc)
        code = status.HTTP_400_BAD_REQUEST
        if "not_found" in message:
            code = status.HTTP_404_NOT_FOUND
        elif "not_owned" in message or "delete_not_allowed" in message:
            code = status.HTTP_403_FORBIDDEN
        elif "rate_limited" in message or "already_reported" in message:
            code = status.HTTP_429_TOO_MANY_REQUESTS if "rate_limited" in message else status.HTTP_409_CONFLICT
        raise HTTPException(code, message) from exc


def _is_admin(user: FirebaseUser) -> bool:
    allowed_uids = _env_set("AISCEND_ADMIN_UIDS")
    allowed_emails = {value.lower() for value in _env_set("AISCEND_ADMIN_EMAILS")}
    return user.uid in allowed_uids or (user.email or "").lower() in allowed_emails


@router.get("/me")
async def me(user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return {"isAdmin": _is_admin(user)}


@router.post("/requests", status_code=201)
async def create_request(
    body: CreateFeatureRequestRequest,
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_feature_board_request),
) -> dict[str, Any]:
    display_name = user.claims.get("name") if isinstance(user.claims.get("name"), str) else None
    return guarded(lambda: service().create_request(user.uid, display_name, body.title, body.description, body.category))


@router.get("/requests")
async def list_requests(
    status_filter: str | None = Query(default=None, alias="status"),
    sort: str = Query(default="top", pattern="^(top|new)$"),
    limit: int = Query(default=30, ge=1, le=50),
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_feature_board_request),
) -> list[dict[str, Any]]:
    return guarded(lambda: service().list_requests(user.uid, status_filter, sort, limit))


@router.get("/requests/{request_id}")
async def get_request(
    request_id: str,
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_feature_board_request),
) -> dict[str, Any]:
    return guarded(lambda: service().get_request(user.uid, request_id))


@router.post("/requests/{request_id}/vote")
async def vote(
    request_id: str,
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_feature_board_request),
) -> dict[str, Any]:
    return guarded(lambda: service().toggle_vote(user.uid, request_id))


@router.post("/requests/{request_id}/report", status_code=201)
async def report(
    request_id: str,
    body: ReportFeatureRequestRequest,
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_feature_board_request),
) -> dict[str, Any]:
    guarded(lambda: service().create_report(user.uid, request_id, body.reason, body.details))
    return {"status": "reported"}


@router.delete("/requests/{request_id}")
async def delete_request(
    request_id: str,
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_feature_board_request),
) -> dict[str, Any]:
    guarded(lambda: service().delete_request(user.uid, request_id, _is_admin(user)))
    return {"status": "removed"}


@router.get("/moderation/queue")
async def moderation_queue(
    limit: int = Query(default=50, ge=1, le=50),
    _: dict[str, Any] = Depends(require_admin),
) -> list[dict[str, Any]]:
    return guarded(lambda: service().moderation_queue(limit))


@router.patch("/moderation/requests/{request_id}")
async def moderate(
    request_id: str,
    body: ModerationDecisionRequest,
    admin_claims: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    moderator_uid = str(admin_claims.get("uid") or "")
    return guarded(lambda: service().moderate(moderator_uid, request_id, body.status, body.note))
