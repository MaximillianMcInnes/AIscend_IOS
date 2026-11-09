"""Request/response models for the public feature board."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, field_validator

FeatureRequestCategory = Literal["feature", "improvement", "bug"]
FeatureRequestStatus = Literal["underReview", "planned", "inProgress", "shipped", "declined", "removed"]
FeatureBoardSort = Literal["top", "new"]
FeatureReportReason = Literal["spam", "abusive", "duplicate", "offTopic", "other"]

MODERATABLE_STATUSES: tuple[FeatureRequestStatus, ...] = (
    "underReview",
    "planned",
    "inProgress",
    "shipped",
    "declined",
    "removed",
)


class CreateFeatureRequestRequest(BaseModel):
    title: str = Field(min_length=4, max_length=80)
    description: str = Field(min_length=10, max_length=1000)
    category: FeatureRequestCategory = "feature"

    @field_validator("title", "description")
    @classmethod
    def _strip(cls, value: str) -> str:
        return value.strip()


class ReportFeatureRequestRequest(BaseModel):
    reason: FeatureReportReason
    details: str | None = Field(default=None, max_length=500)

    @field_validator("details")
    @classmethod
    def _strip_details(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        return trimmed or None


class ModerationDecisionRequest(BaseModel):
    status: FeatureRequestStatus
    note: str | None = Field(default=None, max_length=500)

    @field_validator("status")
    @classmethod
    def _must_be_moderatable(cls, value: FeatureRequestStatus) -> FeatureRequestStatus:
        if value not in MODERATABLE_STATUSES:
            raise ValueError("invalid_status")
        return value
