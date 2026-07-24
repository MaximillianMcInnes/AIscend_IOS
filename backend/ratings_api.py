"""Authenticated/App-Check protected FastAPI routes for community ratings."""

from __future__ import annotations

import os
from typing import Any

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, status

from backend.ratings_models import CompleteUploadRequest, InitiateSubmissionRequest, PrivacySettingsRequest, ReportRequest, SkipRequest, StateMutationRequest, VisibilityUpdateRequest, VoteRequest
from backend.ratings_service import RatingsError, RatingsService
from backend.scan_jobs import FirebaseUser, _async_redis, verify_firebase_token

router = APIRouter(prefix="/api/ratings", tags=["ratings"])


async def require_app_check(x_firebase_appcheck: str | None = Header(default=None, alias="X-Firebase-AppCheck")) -> bool:
    if os.getenv("AISCEND_REQUIRE_APP_CHECK", "true").lower() not in {"1", "true", "yes"}:
        return True
    if not x_firebase_appcheck:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Missing Firebase App Check token.")
    try:
        from firebase_admin import app_check
        app_check.verify_token(x_firebase_appcheck)
        return True
    except Exception as exc:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid Firebase App Check token.") from exc


async def require_ratings_request(
    request: Request,
    user: FirebaseUser = Depends(verify_firebase_token),
    _: bool = Depends(require_app_check),
) -> bool:
    """Apply user-scoped abuse limits using the backend's existing Redis tier."""
    path, method = request.url.path, request.method.upper()
    if "/vote" in path or "/skip" in path:
        bucket, limit, window = "vote", 180, 60
    elif path.endswith("/comparisons/next"):
        bucket, limit, window = "matchmaking", 240, 60
    elif path.endswith("/reports"):
        bucket, limit, window = "reports", 20, 86_400
    elif method in {"POST", "PATCH", "DELETE"}:
        bucket, limit, window = "mutation", 30, 600
    else:
        bucket, limit, window = "read", 300, 60
    redis = _async_redis()
    key = f"rate:user:{user.uid}:ratings:{bucket}"
    try:
        count = await redis.incr(key)
        if count == 1:
            await redis.expire(key, window)
    finally:
        await redis.aclose()
    if count > limit:
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "Too many ratings requests. Please wait and try again.")
    return True


def service() -> RatingsService:
    return RatingsService()


def guarded(call: Any) -> Any:
    try:
        return call()
    except RatingsError as exc:
        message = str(exc)
        code = status.HTTP_409_CONFLICT if any(value in message for value in ("already", "expired", "invalid_submission_state")) else status.HTTP_400_BAD_REQUEST
        if "not_found" in message: code = status.HTTP_404_NOT_FOUND
        if "not_owned" in message or "not_allowed" in message: code = status.HTTP_403_FORBIDDEN
        raise HTTPException(code, message) from exc


@router.post("/submissions/initiate", status_code=201)
async def initiate(body: InitiateSubmissionRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().initiate_submission(user.uid, body.visibility.value, body.consent_version, body.idempotency_key))


@router.post("/submissions/{submission_id}/complete-upload")
async def complete_upload(submission_id: str, body: CompleteUploadRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().complete_upload(user.uid, submission_id, body.idempotency_key))


@router.get("/submissions/{submission_id}")
async def get_submission(submission_id: str, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().get_owned_submission(user.uid, submission_id))


@router.post("/submissions/{submission_id}/pause")
async def pause(submission_id: str, body: StateMutationRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().set_submission_state(user.uid, submission_id, "paused", body.idempotency_key))


@router.post("/submissions/{submission_id}/resume")
async def resume(submission_id: str, body: StateMutationRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().set_submission_state(user.uid, submission_id, "active", body.idempotency_key))


@router.delete("/submissions/{submission_id}")
async def delete_submission(submission_id: str, body: StateMutationRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().set_submission_state(user.uid, submission_id, "deleted", body.idempotency_key))


@router.patch("/submissions/{submission_id}/visibility")
async def update_visibility(submission_id: str, body: VisibilityUpdateRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().set_visibility(user.uid, submission_id, body.visibility.value, body.idempotency_key))


@router.get("/comparisons/next")
async def next_comparison(user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().issue_comparison(user.uid))


@router.post("/comparisons/{comparison_id}/vote")
async def vote(comparison_id: str, body: VoteRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().record_vote(user.uid, comparison_id, body.selected_submission_id, False, body.nonce, body.idempotency_key, body.response_time_ms, app_check_valid=True))


@router.post("/comparisons/{comparison_id}/skip")
async def skip(comparison_id: str, body: SkipRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().record_vote(user.uid, comparison_id, None, True, body.nonce, body.idempotency_key, body.response_time_ms, body.reason.value, True))


@router.get("/me")
async def me(user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return service().get_profile(user.uid)


@router.get("/me/history")
async def history(limit: int = Query(default=100, ge=1, le=200), user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> list[dict[str, Any]]:
    return service().history(user.uid, limit)


@router.patch("/me/privacy")
async def update_privacy(body: PrivacySettingsRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return service().set_privacy(user.uid, body.model_dump(by_alias=True))


@router.delete("/me")
async def delete_account_ratings(user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().delete_account_data(user.uid))


@router.get("/leaderboard")
async def leaderboard(pool: str = Query(default="global", pattern="^(global|new_this_week|rising|most_compared|region:[A-Z0-9_-]{2,12})$"), limit: int = Query(default=50, ge=1, le=100), cursor: int = Query(default=0, ge=0), user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> list[dict[str, Any]]:
    del user
    return service().leaderboard(pool, limit, cursor)


@router.post("/reports", status_code=201)
async def report(body: ReportRequest, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().create_report(user.uid, body.submission_id, body.category.value, body.details))


@router.post("/users/{blocked_uid}/block")
async def block(blocked_uid: str, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().block_user(user.uid, blocked_uid))


@router.post("/submissions/{submission_id}/block-owner")
async def block_submission_owner(submission_id: str, user: FirebaseUser = Depends(verify_firebase_token), _: bool = Depends(require_ratings_request)) -> dict[str, Any]:
    return guarded(lambda: service().block_submission_owner(user.uid, submission_id))
