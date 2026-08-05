"""Typed domain models for the server-authoritative community ratings system."""

from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, field_validator, model_validator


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


class LeagueTier(StrEnum):
    BRONZE = "bronze"
    SILVER = "silver"
    GOLD = "gold"
    PLATINUM = "platinum"
    DIAMOND = "diamond"
    ELITE = "elite"


class RatingPhotoSource(StrEnum):
    CAMERA = "camera"
    LIBRARY = "library"
    DAILY_PHOTO = "daily_photo"
    SCAN_PHOTO = "scan_photo"


class RatingPhotoStatus(StrEnum):
    PENDING_UPLOAD = "pending_upload"
    PROCESSING = "processing"
    PENDING_MODERATION = "pending_moderation"
    ACTIVE = "active"
    REJECTED = "rejected"
    RETIRED = "retired"
    DELETED = "deleted"


class PhotoImprovementDimension(StrEnum):
    LIGHTING = "lighting"
    HEAD_ANGLE = "head_angle"
    EXPRESSION = "expression"
    FRAMING = "framing"
    BACKGROUND = "background"
    CAMERA_DISTANCE = "camera_distance"
    BLUR = "blur"
    OBSTRUCTION = "obstruction"


class RatingsRequestModel(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")


class RatingsResponseModel(BaseModel):
    # Responses are additive: older app builds must tolerate future fields.
    model_config = ConfigDict(populate_by_name=True, extra="ignore")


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


class InitiateRatingPhotoRequest(RatingsRequestModel):
    source: RatingPhotoSource
    source_record_id: str | None = Field(
        default=None,
        alias="sourceRecordId",
        min_length=1,
        max_length=160,
    )
    source_image_kind: str | None = Field(
        default=None,
        alias="sourceImageKind",
        pattern="^(front|side|daily)$",
    )
    consent_version: str = Field(alias="consentVersion", min_length=1, max_length=40)
    consent_confirmed: bool = Field(alias="consentConfirmed")
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)

    @model_validator(mode="after")
    def validate_source_reference(self) -> "InitiateRatingPhotoRequest":
        is_existing = self.source in {
            RatingPhotoSource.DAILY_PHOTO,
            RatingPhotoSource.SCAN_PHOTO,
        }
        if is_existing and not self.source_record_id:
            raise ValueError("An opaque sourceRecordId is required for saved photos.")
        if not is_existing and (self.source_record_id or self.source_image_kind):
            raise ValueError("Camera and library uploads cannot reference saved-photo records.")
        if not self.consent_confirmed:
            raise ValueError("Photo ownership and Ratings display consent are required.")
        return self


class CompleteRatingPhotoRequest(RatingsRequestModel):
    upload_session_id: str | None = Field(
        default=None,
        alias="uploadSessionId",
        min_length=8,
        max_length=200,
    )
    idempotency_key: str = Field(alias="idempotencyKey", min_length=8, max_length=160)


class RatingLeagueDefinition(RatingsResponseModel):
    tier: LeagueTier
    title: str
    minimum_elo: float = Field(alias="minimumElo")
    maximum_elo: float | None = Field(default=None, alias="maximumElo")
    promotion_threshold: float | None = Field(default=None, alias="promotionThreshold")
    demotion_threshold: float | None = Field(default=None, alias="demotionThreshold")
    version: str


class RatingLeagueProgress(RatingsResponseModel):
    tier: LeagueTier
    title: str
    rating: float
    minimum_elo: float = Field(alias="minimumElo")
    promotion_threshold: float | None = Field(default=None, alias="promotionThreshold")
    demotion_threshold: float | None = Field(default=None, alias="demotionThreshold")
    progress_to_next_league: float = Field(
        alias="progressToNextLeague",
        ge=0,
        le=1,
    )
    next_tier: LeagueTier | None = Field(default=None, alias="nextTier")
    previous_tier: LeagueTier | None = Field(default=None, alias="previousTier")
    version: str


class RatingCompetitionPhoto(RatingsResponseModel):
    id: str
    version: int = Field(ge=1)
    status: RatingPhotoStatus
    source: RatingPhotoSource
    image_url: HttpUrl = Field(alias="imageURL")
    thumbnail_url: HttpUrl | None = Field(default=None, alias="thumbnailURL")
    activated_at: datetime | None = Field(default=None, alias="activatedAt")
    validation: "ImageValidationResult | None" = None


class RatingsOverviewResponse(RatingsResponseModel):
    schema_version: int = Field(alias="schemaVersion", ge=1)
    server_time: datetime = Field(alias="serverTime")
    user_id: str = Field(alias="userId")
    active_submission_id: str | None = Field(default=None, alias="activeSubmissionId")
    active_photo: RatingCompetitionPhoto | None = Field(default=None, alias="activePhoto")
    current_rating: float = Field(alias="currentRating")
    confidence_tier: ConfidenceTier = Field(alias="confidenceTier")
    league: RatingLeagueProgress
    global_rank: int | None = Field(default=None, alias="globalRank", ge=1)
    league_rank: int | None = Field(default=None, alias="leagueRank", ge=1)
    weekly_movement: int | None = Field(default=None, alias="weeklyMovement")
    valid_comparisons: int = Field(alias="validComparisons", ge=0)
    can_replace_photo: bool = Field(alias="canReplacePhoto")
    next_photo_change_at: datetime | None = Field(default=None, alias="nextPhotoChangeAt")
    account_standing: AccountStanding = Field(alias="accountStanding")


class RatingPhotoSourceItem(RatingsResponseModel):
    id: str
    source: RatingPhotoSource
    title: str
    captured_at: datetime | None = Field(default=None, alias="capturedAt")
    preview_url: HttpUrl = Field(alias="previewURL")
    expires_at: datetime = Field(alias="expiresAt")
    source_image_kind: str | None = Field(default=None, alias="sourceImageKind")


class RatingPhotoUploadSession(RatingsResponseModel):
    photo_id: str = Field(alias="photoId")
    upload_required: bool = Field(alias="uploadRequired")
    upload_session_id: str | None = Field(default=None, alias="uploadSessionId")
    upload_url: HttpUrl | None = Field(default=None, alias="uploadURL")
    upload_method: str | None = Field(default=None, alias="uploadMethod")
    required_headers: dict[str, str] = Field(default_factory=dict, alias="requiredHeaders")
    expires_at: datetime = Field(alias="expiresAt")


class RatingPhotoImprovementItem(RatingsResponseModel):
    dimension: PhotoImprovementDimension
    passed: bool
    score: float | None = Field(default=None, ge=0, le=1)
    guidance: str


class RatingPhotoImprovementAnalysis(RatingsResponseModel):
    photo_id: str = Field(alias="photoId")
    analysed_at: datetime = Field(alias="analysedAt")
    analyzer_version: str = Field(alias="analyzerVersion")
    presentation_quality_score: float = Field(
        alias="presentationQualityScore",
        ge=0,
        le=1,
    )
    items: list[RatingPhotoImprovementItem]
    affects_elo: bool = Field(default=False, alias="affectsElo")
    modifies_active_photo: bool = Field(default=False, alias="modifiesActivePhoto")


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
        "league": submission.get("league"),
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
