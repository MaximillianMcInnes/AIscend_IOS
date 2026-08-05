"""Versioned, server-authoritative configuration for the Ratings feature."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class LeagueThreshold:
    identifier: str
    title: str
    minimum_elo: float


@dataclass(frozen=True)
class RatingsAlgorithmConfig:
    schema_version: int = 2
    version: str = "ratings-elo-v1"
    league_version: str = "ratings-leagues-v1"
    baseline: float = 1500.0
    elo_scale: float = 400.0
    k_0_9: float = 48.0
    k_10_29: float = 36.0
    k_30_99: float = 24.0
    k_100_plus: float = 16.0
    provisional_comparisons: int = 10
    leaderboard_min_comparisons: int = 30
    leaderboard_activity_days: int = 30
    comparison_ttl_seconds: int = 120
    recent_comparison_limit: int = 80
    close_rating_window: float = 250.0
    exploration_probability: float = 0.12
    photo_replacement_cooldown_seconds: int = 7 * 24 * 60 * 60
    signed_image_url_ttl_seconds: int = 10 * 60
    league_thresholds: tuple[LeagueThreshold, ...] = (
        LeagueThreshold("bronze", "Bronze", 0.0),
        LeagueThreshold("silver", "Silver", 1300.0),
        LeagueThreshold("gold", "Gold", 1450.0),
        LeagueThreshold("platinum", "Platinum", 1600.0),
        LeagueThreshold("diamond", "Diamond", 1750.0),
        LeagueThreshold("elite", "Elite", 1900.0),
    )


CONFIG = RatingsAlgorithmConfig()


@dataclass(frozen=True)
class RatingsCollections:
    submissions: str = "ratingSubmissions"
    comparisons: str = "ratingComparisons"
    votes: str = "ratingVotes"
    reports: str = "ratingReports"
    blocks: str = "ratingBlocks"
    public_submissions: str = "publicRatingSubmissions"
    leaderboard_entries: str = "ratingLeaderboardEntries"
    leaderboard_snapshots: str = "ratingLeaderboardSnapshots"
    moderation_queue: str = "ratingModerationQueue"
    audit_events: str = "ratingAuditEvents"
    idempotency: str = "ratingIdempotency"
    operational_metrics: str = "ratingOperationalMetrics"
    unique_voters: str = "ratingMetricUniqueVoters"
    exposure_metrics: str = "ratingExposureMetrics"
    legacy_photo_profiles: str = "ratingsProfiles"


COLLECTIONS = RatingsCollections()
