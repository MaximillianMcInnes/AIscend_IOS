"""Versioned request models for private Growth accountability."""

from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field, field_validator


class GrowthSocialRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", populate_by_name=True)
    schema_version: int = Field(default=1, alias="schemaVersion", ge=1)


class CreateInviteRequest(GrowthSocialRequest):
    expires_in_hours: int = Field(default=168, alias="expiresInHours", ge=1, le=168)


class AcceptInviteRequest(GrowthSocialRequest):
    code: str = Field(min_length=12, max_length=128)


class SharePermissionsRequest(GrowthSocialRequest):
    showed_up_today: bool = Field(default=False, alias="showedUpToday")
    consistency: bool = False
    routine_completion: bool = Field(default=False, alias="routineCompletion")
    selected_milestone_ids: list[str] = Field(default_factory=list, alias="selectedMilestoneIds", max_length=25)

    @field_validator("selected_milestone_ids")
    @classmethod
    def safe_milestone_ids(cls, values: list[str]) -> list[str]:
        return [value[:128] for value in dict.fromkeys(values)]


class EncouragementRequest(GrowthSocialRequest):
    recipient_user_id: str = Field(alias="recipientUserId", min_length=1, max_length=128)
    kind: str = Field(default="keep_going", pattern="^(keep_going|nice_work|here_with_you)$")


class CreateChallengeRequest(GrowthSocialRequest):
    participant_user_ids: list[str] = Field(alias="participantUserIds", min_length=2, max_length=4)
    title: str = Field(min_length=1, max_length=80)
    target_meaningful_days: int = Field(default=3, alias="targetMeaningfulDays", ge=1, le=7)
    week_start_key: str = Field(alias="weekStartKey", pattern=r"^\d{4}-\d{2}-\d{2}$")


class ChallengeProgressRequest(GrowthSocialRequest):
    date_key: str = Field(alias="dateKey", pattern=r"^\d{4}-\d{2}-\d{2}$")

