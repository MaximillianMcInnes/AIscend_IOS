"""Versioned ELO, integrity, matchmaking, and leaderboard algorithms."""

from __future__ import annotations

import hashlib
import math
import random
from datetime import UTC, datetime, timedelta
from typing import Any, Iterable

from backend.ratings_config import CONFIG, RatingsAlgorithmConfig
from backend.ratings_models import ConfidenceTier, IntegrityStatus


def expected_score(rating_a: float, rating_b: float, config: RatingsAlgorithmConfig = CONFIG) -> float:
    return 1.0 / (1.0 + math.pow(10.0, (rating_b - rating_a) / config.elo_scale))


def k_factor(comparisons: int, config: RatingsAlgorithmConfig = CONFIG) -> float:
    if comparisons < 10:
        return config.k_0_9
    if comparisons < 30:
        return config.k_10_29
    if comparisons < 100:
        return config.k_30_99
    return config.k_100_plus


def confidence_tier(comparisons: int) -> ConfidenceTier:
    if comparisons <= 0:
        return ConfidenceTier.UNRATED
    if comparisons < 10:
        return ConfidenceTier.PROVISIONAL
    if comparisons < 30:
        return ConfidenceTier.DEVELOPING
    return ConfidenceTier.ESTABLISHED


def league_for_rating(
    rating: float,
    config: RatingsAlgorithmConfig = CONFIG,
) -> dict[str, Any]:
    """Return the league and progress without accepting any client league input."""
    thresholds = config.league_thresholds
    current_index = 0
    for index, threshold in enumerate(thresholds):
        if rating >= threshold.minimum_elo:
            current_index = index
        else:
            break

    current = thresholds[current_index]
    previous = thresholds[current_index - 1] if current_index > 0 else None
    following = thresholds[current_index + 1] if current_index + 1 < len(thresholds) else None
    if following is None:
        progress = 1.0
    else:
        span = max(following.minimum_elo - current.minimum_elo, 1.0)
        progress = min(max((rating - current.minimum_elo) / span, 0.0), 1.0)

    return {
        "tier": current.identifier,
        "title": current.title,
        "rating": rating,
        "minimumElo": current.minimum_elo,
        "promotionThreshold": None if following is None else following.minimum_elo,
        "demotionThreshold": None if previous is None else current.minimum_elo,
        "progressToNextLeague": round(progress, 6),
        "nextTier": None if following is None else following.identifier,
        "previousTier": None if previous is None else previous.identifier,
        "version": config.league_version,
    }


def league_definitions(config: RatingsAlgorithmConfig = CONFIG) -> list[dict[str, Any]]:
    definitions: list[dict[str, Any]] = []
    for index, threshold in enumerate(config.league_thresholds):
        following = config.league_thresholds[index + 1] if index + 1 < len(config.league_thresholds) else None
        definitions.append(
            {
                "tier": threshold.identifier,
                "title": threshold.title,
                "minimumElo": threshold.minimum_elo,
                "maximumElo": None if following is None else following.minimum_elo - 1,
                "promotionThreshold": None if following is None else following.minimum_elo,
                "demotionThreshold": None if index == 0 else threshold.minimum_elo,
                "version": config.league_version,
            }
        )
    return definitions


def elo_update(
    rating_a: float,
    rating_b: float,
    comparisons_a: int,
    comparisons_b: int,
    actual_a: float,
    vote_weight: float = 1.0,
    config: RatingsAlgorithmConfig = CONFIG,
) -> dict[str, float]:
    weight = min(max(vote_weight, 0.0), 1.0)
    expected_a = expected_score(rating_a, rating_b, config)
    expected_b = 1.0 - expected_a
    actual_b = 1.0 - actual_a
    delta_a = k_factor(comparisons_a, config) * weight * (actual_a - expected_a)
    delta_b = k_factor(comparisons_b, config) * weight * (actual_b - expected_b)
    return {
        "expectedA": expected_a,
        "expectedB": expected_b,
        "deltaA": delta_a,
        "deltaB": delta_b,
        "afterA": rating_a + delta_a,
        "afterB": rating_b + delta_b,
    }


def integrity_assessment(signals: dict[str, Any]) -> tuple[IntegrityStatus, float, list[str]]:
    flags: list[str] = []
    risk = 0
    response_ms = signals.get("responseTimeMs")
    if isinstance(response_ms, int) and response_ms < 350:
        flags.append("implausibly_rapid_vote")
        risk += 2
    if signals.get("mechanicalPattern"):
        flags.append("mechanical_pattern")
        risk += 2
    if signals.get("repeatPair"):
        flags.append("repeated_pair")
        risk += 3
    if signals.get("compromisedAppCheck"):
        flags.append("compromised_app_check")
        risk += 5
    if signals.get("coordinatedCluster"):
        flags.append("coordinated_cluster")
        risk += 5
    if risk >= 8:
        return IntegrityStatus.QUARANTINED, 0.0, flags
    if risk >= 5:
        return IntegrityStatus.DOWNWEIGHTED, 0.1, flags
    if risk >= 2:
        return IntegrityStatus.DOWNWEIGHTED, 0.5, flags
    return IntegrityStatus.ACCEPTED, 1.0, flags


def select_pair(
    voter_uid: str,
    candidates: list[dict[str, Any]],
    blocked_owner_ids: set[str],
    recently_seen_ids: set[str],
    previous_pair_keys: set[str],
    now: datetime | None = None,
    seed: str | None = None,
    config: RatingsAlgorithmConfig = CONFIG,
) -> tuple[dict[str, Any], dict[str, Any], float]:
    now = now or datetime.now(UTC)
    eligible = [
        item for item in candidates
        if item.get("status") == "active"
        and item.get("moderation", {}).get("decision") == "approved"
        and item.get("visibility") == "public"
        and item.get("ownerUserId") != voter_uid
        and item.get("ownerUserId") not in blocked_owner_ids
        and item.get("id") not in recently_seen_ids
    ]
    if len(eligible) < 2:
        raise ValueError("not_enough_eligible_submissions")

    rng = random.Random(seed or hashlib.sha256(f"{voter_uid}:{now.isoformat()}".encode()).hexdigest())

    def exposure_score(item: dict[str, Any]) -> float:
        comparisons = int(item.get("completedComparisons", 0))
        exposure = int(item.get("recentExposureCount", 0))
        last = item.get("lastShownAt")
        age_hours = 168.0 if not isinstance(last, datetime) else min(max((now - last).total_seconds() / 3600.0, 0), 168)
        deficit = max(config.leaderboard_min_comparisons - comparisons, 0)
        return deficit * 3.0 + age_hours * 0.2 - exposure * 4.0 + rng.random() * 6.0

    anchors = sorted(eligible, key=exposure_score, reverse=True)
    for anchor in anchors:
        others = []
        for candidate in eligible:
            if candidate["id"] == anchor["id"]:
                continue
            pair_key = "|".join(sorted((anchor["id"], candidate["id"])))
            if pair_key in previous_pair_keys:
                continue
            distance = abs(float(anchor.get("currentRating", config.baseline)) - float(candidate.get("currentRating", config.baseline)))
            proximity = max(1.0 - distance / max(config.close_rating_window, 1), 0.0)
            quality = exposure_score(candidate) + proximity * 30.0
            if rng.random() < config.exploration_probability:
                quality += rng.random() * 25.0
            others.append((quality, distance, candidate))
        if others:
            quality, distance, opponent = max(others, key=lambda row: row[0])
            return anchor, opponent, round(max(min(quality / 100.0, 1.0), 0.0), 4)
    raise ValueError("no_nonrepeating_pair_available")


def leaderboard_projection(submissions: Iterable[dict[str, Any]], now: datetime | None = None, config: RatingsAlgorithmConfig = CONFIG) -> list[dict[str, Any]]:
    now = now or datetime.now(UTC)
    cutoff = now - timedelta(days=config.leaderboard_activity_days)
    eligible = [item for item in submissions if item.get("status") == "active" and item.get("visibility") == "public" and item.get("moderation", {}).get("decision") == "approved" and item.get("leaderboardEligible") is True and int(item.get("completedComparisons", 0)) >= config.leaderboard_min_comparisons and isinstance(item.get("lastComparedAt"), datetime) and item["lastComparedAt"] >= cutoff and not item.get("riskFlags")]
    ordered = sorted(eligible, key=lambda item: (-float(item.get("currentRating", config.baseline)), -int(item.get("completedComparisons", 0)), str(item["id"])))
    total = len(ordered)
    rows = []
    for index, item in enumerate(ordered):
        percentile = 100.0 if total <= 1 else 100.0 * (total - index - 1) / (total - 1)
        previous_position = item.get("positionAtWeekStart")
        weekly_movement = (
            int(previous_position) - (index + 1)
            if isinstance(previous_position, int) and previous_position > 0
            else None
        )
        rows.append(
            {
                "submissionId": item["id"],
                "rating": item["currentRating"],
                "percentile": round(percentile, 2),
                "position": index + 1,
                "weeklyMovement": weekly_movement,
                "completedComparisons": item["completedComparisons"],
                "confidenceTier": confidence_tier(item["completedComparisons"]).value,
                "league": league_for_rating(float(item["currentRating"]), config),
            }
        )
    return rows


def leaderboard_projections(
    submissions: Iterable[dict[str, Any]],
    now: datetime | None = None,
    config: RatingsAlgorithmConfig = CONFIG,
) -> dict[str, list[dict[str, Any]]]:
    """Build the supported cached views without sensitive demographic pools."""
    now = now or datetime.now(UTC)
    source = list(submissions)
    global_rows = leaderboard_projection(source, now, config)
    by_id = {str(item["id"]): item for item in source}

    def rerank(pool_id: str, rows: list[dict[str, Any]], key: Any) -> list[dict[str, Any]]:
        ordered = sorted(rows, key=key)
        return [{**row, "poolId": pool_id, "position": index + 1} for index, row in enumerate(ordered)]

    week_cutoff = now - timedelta(days=7)
    new_rows = [
        row for row in global_rows
        if isinstance(by_id[row["submissionId"]].get("activatedAt") or by_id[row["submissionId"]].get("createdAt"), datetime)
        and (by_id[row["submissionId"]].get("activatedAt") or by_id[row["submissionId"]].get("createdAt")) >= week_cutoff
    ]
    rising_rows = [
        {**row, "riseScore": round(float(row["rating"]) - float(by_id[row["submissionId"]].get("ratingAtPeriodStart", config.baseline)), 4)}
        for row in global_rows
    ]
    projections = {
        "global": [{**row, "poolId": "global"} for row in global_rows],
        "new_this_week": rerank("new_this_week", new_rows, lambda row: (-float(row["rating"]), str(row["submissionId"]))),
        "rising": rerank("rising", rising_rows, lambda row: (-float(row["riseScore"]), -float(row["rating"]), str(row["submissionId"]))),
        "most_compared": rerank("most_compared", global_rows, lambda row: (-int(row["completedComparisons"]), -float(row["rating"]), str(row["submissionId"]))),
    }
    regional_pool_ids = sorted({pool_id for item in source for pool_id in item.get("rankingPoolIds", []) if str(pool_id).startswith("region:")})
    for pool_id in regional_pool_ids:
        regional_rows = leaderboard_projection([item for item in source if pool_id in item.get("rankingPoolIds", [])], now, config)
        projections[pool_id] = [{**row, "poolId": pool_id} for row in regional_rows]
    return projections
