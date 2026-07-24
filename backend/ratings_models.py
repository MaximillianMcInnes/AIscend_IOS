"""Typed domain models for the server-authoritative community ratings system."""

from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Any

from pydantic import BaseModel, Field, field_validator


class SubmissionStatus(StrEnum):
    PENDING_UPLOAD = "pending_upload"
    PROCESSING = "processing"
    PENDING_MODERATION = "pending_moderation"
    ACTIVE = "active"
    PAUSED = "paused"
    REJECTED = "rejected"
    REMOVED = "removed"
    DELETED = "deleted"


class VisibilityMode(StrEnum):
    PUBLIC = "public"
    LIMITED = "limited"
    PRIVATE_RESULTS_ONLY = "private_results_only"


class ModerationDecision(StrEnum):
    PENDING = "pending"
    APPROVED = "approved"
    REJECTED = "rejected"
    MANUAL_REVIEW = "manual_review"


class AgeEligibilityStatus(StrEnum):
    UNVERIFIED = "unverified"
    ELIGIBLE = "eligible"
    INELIGIBLE = "ineligible"
    MANUAL_REVIEW = "manual_review"


class ConfidenceTier(StrEnum):
    UNRATED = "unrated"
    PROVISIONAL = "provisional"
    DEVELOPING = "developing"
    ESTABLISHED = "established"


class IntegrityStatus(StrEnum):
    ACCEPTED = "accepted"
    DOWNWEIGHTED = "downweighted"
    QUARANTINED = "quarantined"
    REJECTED = "rejected"


class AccountStanding(StrEnum):
    GOOD = "good"
    LIMITED = "limited"
    VOTING_SUSPENDED = "voting_suspended"
    SUBMISSION_SUSPENDED = "submission_suspended"
    BANNED = "banned"


class ComparisonStatus(StrEnum):
    ISSUED = "issued"
    COMPLETED = "completed"
    SKIPPED = "skipped"
    EXPIRED = "expired"
    INVALIDATED = "invalidated"


class SkipReason(StrEnum):
    CANNOT_DECIDE = "cannot_decide"
    IMAGE_PROBLEM = "image_problem"
    KNOWN_PERSON = "known_person"
    INAPPROPRIATE = "inappropriate"
    OTHER = "other"


class ReportCategory(StrEnum):
    NOT_UPLOADER = "not_the_uploader"
    STOLEN = "stolen_photograph"
    UNDERAGE = "underage_person"
    HARASSMENT = "harassment"
    EXPLICIT = "explicit_content"
    MANIPULATED = "manipulated_image"
    IMPERSONATION = "impersonation"
    OTHER = "other"


class InitiateSubmissionRequest(BaseModel):
    visibility: VisibilityMode = VisibilityMode.PUBLIC
    consent_version: str = Field(alias="consentVersion", min_length=1, max_length=40)
    consent_confirmed: bool = Field(alias="consentConfirmed")
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)

    @field_validator("consent_confirmed")
    @classmethod
    def consent_required(cls, value: bool) -> bool:
        if not value:
            raise ValueError("Ownership, adult eligibility, and display consent are required.")
        return value


class CompleteUploadRequest(BaseModel):
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)


class StateMutationRequest(BaseModel):
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)


class VisibilityUpdateRequest(StateMutationRequest):
    visibility: VisibilityMode


class PrivacySettingsRequest(BaseModel):
    show_exact_rating: bool = Field(alias="showExactRating")
    show_leaderboard_position: bool = Field(alias="showLeaderboardPosition")
    show_vote_count: bool = Field(alias="showVoteCount")
    show_rating_history: bool = Field(alias="showRatingHistory")
    allow_profile_discovery: bool = Field(alias="allowProfileDiscovery")


class VoteRequest(BaseModel):
    selected_submission_id: str = Field(alias="selectedSubmissionId", min_length=8, max_length=100)
    nonce: str = Field(min_length=16, max_length=200)
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)
    response_time_ms: int | None = Field(default=None, alias="responseTimeMs", ge=0, le=300_000)
    session_id: str | None = Field(default=None, alias="sessionId", max_length=100)
    device_hash: str | None = Field(default=None, alias="deviceHash", max_length=128)


class SkipRequest(BaseModel):
    reason: SkipReason
    nonce: str = Field(min_length=16, max_length=200)
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)
    response_time_ms: int | None = Field(default=None, alias="responseTimeMs", ge=0, le=300_000)


class ReportRequest(BaseModel):
    submission_id: str = Field(alias="submissionId")
    category: ReportCategory
    details: str | None = Field(default=None, max_length=1000)


class ImageValidationResult(BaseModel):
    passed: bool
    rejection_reason: str | None = Field(default=None, alias="rejectionReason")
    face_detected: bool = Field(alias="faceDetected")
    face_count: int = Field(alias="faceCount")
    face_size_passed: bool = Field(alias="faceSizePassed")
    face_visibility_passed: bool = Field(alias="faceVisibilityPassed")
    lighting_passed: bool = Field(alias="lightingPassed")
    blur_passed: bool = Field(alias="blurPassed")
    obstruction_passed: bool = Field(alias="obstructionPassed")
    likely_screenshot: bool = Field(alias="likelyScreenshot")
    likely_duplicate: bool = Field(alias="likelyDuplicate")
    likely_synthetic_image: bool = Field(alias="likelySyntheticImage")
    likely_image_of_screen: bool = Field(alias="likelyImageOfScreen")
    checked_at: datetime = Field(alias="checkedAt")
    validator_version: str = Field(alias="validatorVersion")


def public_submission_projection(submission: dict[str, Any], signed_urls: dict[str, str]) -> dict[str, Any]:
    """Explicit allow-list projection; never return the source document."""
    privacy = submission.get("privacyProjection") or {}
    result: dict[str, Any] = {
        "id": submission["id"],
        "displayImageURL": signed_urls["display"],
        "thumbnailURL": signed_urls["thumbnail"],
        "confidenceTier": submission.get("confidenceTier", ConfidenceTier.UNRATED.value),
        "activeSince": submission.get("activatedAt"),
    }
    for source, target, setting in (
        ("currentRating", "currentRating", "showExactRating"),
        ("percentile", "percentile", "showLeaderboardPosition"),
        ("leaderboardPosition", "leaderboardPosition", "showLeaderboardPosition"),
        ("completedComparisons", "completedComparisons", "showVoteCount"),
    ):
        if privacy.get(setting, False):
            result[target] = submission.get(source)
    public_profile = submission.get("ownerPublicProfile")
    if isinstance(public_profile, dict):
        result["ownerPublicProfile"] = {key: public_profile[key] for key in ("publicUserId", "displayName", "avatarURL") if key in public_profile}
    return result
