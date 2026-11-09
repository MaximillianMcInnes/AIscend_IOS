"""Firebase Auth and App Check protected Ascend Together endpoints."""

from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query, status

from backend.growth_social_models import AcceptInviteRequest, ChallengeProgressRequest, CreateChallengeRequest, CreateInviteRequest, EncouragementRequest, SharePermissionsRequest
from backend.growth_social_service import GrowthSocialError, GrowthSocialService
from backend.ratings_api import require_app_check
from backend.scan_jobs import FirebaseUser, verify_firebase_token

router = APIRouter(prefix="/api/growth/social", tags=["growth-social"], dependencies=[Depends(require_app_check)])


def service() -> GrowthSocialService:
    return GrowthSocialService()


def guarded(call: Any) -> Any:
    try:
        return call()
    except GrowthSocialError as exc:
        message = str(exc)
        code = status.HTTP_400_BAD_REQUEST
        if "not_found" in message: code = status.HTTP_404_NOT_FOUND
        if "not_allowed" in message or "blocked" in message or "not_partner" in message: code = status.HTTP_403_FORBIDDEN
        if "expired" in message: code = status.HTTP_410_GONE
        if "already" in message or "rate_limited" in message: code = status.HTTP_409_CONFLICT
        raise HTTPException(code, message) from exc


@router.post("/invites", status_code=201)
async def create_invite(body: CreateInviteRequest, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().create_invite(user.uid, body.expires_in_hours))


@router.post("/invites/accept")
async def accept_invite(body: AcceptInviteRequest, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().accept_invite(user.uid, body.code))


@router.get("/partnerships")
async def partnerships(user: FirebaseUser = Depends(verify_firebase_token)) -> list[dict[str, Any]]:
    return service().partnerships(user.uid)


@router.patch("/partnerships/{partnership_id}/permissions")
async def update_permissions(partnership_id: str, body: SharePermissionsRequest, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().update_permissions(user.uid, partnership_id, body.model_dump(by_alias=True)))


@router.delete("/partnerships/{partnership_id}")
async def leave(partnership_id: str, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().leave(user.uid, partnership_id))


@router.post("/encouragements", status_code=201)
async def encourage(body: EncouragementRequest, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().send_encouragement(user.uid, body.recipient_user_id, body.kind))


@router.get("/encouragements/inbox")
async def inbox(limit: int = Query(default=50, ge=1, le=100), user: FirebaseUser = Depends(verify_firebase_token)) -> list[dict[str, Any]]:
    return service().inbox(user.uid, limit)


@router.post("/challenges", status_code=201)
async def create_challenge(body: CreateChallengeRequest, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().create_challenge(user.uid, body.participant_user_ids, body.title, body.target_meaningful_days, body.week_start_key))


@router.get("/challenges")
async def challenges(limit: int = Query(default=25, ge=1, le=50), user: FirebaseUser = Depends(verify_firebase_token)) -> list[dict[str, Any]]:
    return service().challenges(user.uid, limit)


@router.post("/challenges/{challenge_id}/progress")
async def challenge_progress(challenge_id: str, body: ChallengeProgressRequest, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().record_challenge_progress(user.uid, challenge_id, body.date_key))


@router.post("/blocks/{blocked_uid}")
async def block(blocked_uid: str, user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return guarded(lambda: service().block(user.uid, blocked_uid))


@router.delete("/me")
async def delete_me(user: FirebaseUser = Depends(verify_firebase_token)) -> dict[str, Any]:
    return service().delete_account_data(user.uid)
