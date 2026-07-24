"""
Admin-only AIScend analytics dashboard routes for FastAPI.

Integration:

    from backend.admin_analytics import router as admin_analytics_router

    app.include_router(admin_analytics_router)

Security:

    Set one or both environment variables:
    - AISCEND_ADMIN_UIDS="firebase_uid_1,firebase_uid_2"
    - AISCEND_ADMIN_EMAILS="founder@example.com"
"""

from __future__ import annotations

import os
from collections import defaultdict
from datetime import UTC, datetime, timedelta
from typing import Any

try:
    from fastapi import APIRouter, Depends, Header, HTTPException, status
except Exception:  # pragma: no cover
    APIRouter = None  # type: ignore
    Depends = None  # type: ignore
    Header = None  # type: ignore
    HTTPException = Exception  # type: ignore
    status = None  # type: ignore


ANALYTICS_EVENTS_COLLECTION = "analytics_events"
AI_DAILY_AGGREGATES_COLLECTION = "ai_daily_aggregates"
USERS_COLLECTION = "Users"
FUNNEL_STEPS = (
    "signup_started",
    "signup_completed",
    "scan_completed",
    "report_viewed",
    "paywall_viewed",
    "purchase_completed",
)
ACTIVE_EVENTS = {"app_opened", "session_started", "weekly_active"}

if APIRouter is not None:
    router = APIRouter(prefix="/admin/analytics", tags=["admin-analytics"])
else:  # pragma: no cover
    router = None

AUTHORIZATION_HEADER = Header(default=None) if Header is not None else None


async def require_admin(authorization: str | None = AUTHORIZATION_HEADER) -> dict[str, Any]:
    """Verify Firebase bearer token and enforce admin whitelist."""

    token = _bearer_token(authorization)
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing Firebase bearer token.",
        )

    try:
        _ensure_firebase_admin()
        from firebase_admin import auth

        claims = auth.verify_id_token(token)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid Firebase bearer token.",
        ) from exc

    uid = str(claims.get("uid") or "")
    email = str(claims.get("email") or "").lower()
    allowed_uids = _env_set("AISCEND_ADMIN_UIDS")
    allowed_emails = {value.lower() for value in _env_set("AISCEND_ADMIN_EMAILS")}

    if uid not in allowed_uids and email not in allowed_emails:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Authenticated user is not an AIScend analytics admin.",
        )

    return claims


if router is not None:

    @router.get("/overview")
    async def analytics_overview(_: dict[str, Any] = Depends(require_admin)) -> dict[str, Any]:
        now = datetime.now(UTC)
        events_30d = _events_since(now - timedelta(days=30))
        events_7d = [event for event in events_30d if _event_time(event) >= now - timedelta(days=7)]
        events_24h = [event for event in events_30d if _event_time(event) >= now - timedelta(hours=24)]
        users = _user_documents()

        total_users = len(users)
        new_users_24h = _count_new_users(users, now - timedelta(hours=24))
        new_users_7d = _count_new_users(users, now - timedelta(days=7))
        premium_users = _count_premium_users(users)
        scans_24h = _count_events(events_24h, "scan_completed")
        scans_7d = _count_events(events_7d, "scan_completed")
        scan_failures_7d = _count_events(events_7d, "scan_failed")
        scan_attempts_7d = scans_7d + scan_failures_7d
        signup_users_30d = _unique_users_for_event(events_30d, "signup_started")
        purchase_users_30d = _unique_users_for_event(events_30d, "purchase_completed")
        daily_ai_costs = _daily_ai_costs(events_24h, scans_24h)

        return {
            "total_users": total_users,
            "new_users_24h": new_users_24h,
            "new_users_7d": new_users_7d,
            "DAU": _active_users(events_24h),
            "WAU": _active_users(events_7d),
            "MAU": _active_users(events_30d),
            "scans_24h": scans_24h,
            "scans_7d": scans_7d,
            "scan_failure_rate": _rate(scan_failures_7d, scan_attempts_7d),
            "average_scan_latency": _average_scan_latency(events_7d),
            "premium_users": premium_users,
            "MRR": _estimate_mrr(users, events_30d),
            "conversion_rate": _rate(len(purchase_users_30d), len(signup_users_30d)),
            "total_ai_cost_today": daily_ai_costs["total_ai_cost_today"],
            "cost_per_user": daily_ai_costs["cost_per_user"],
            "cost_per_scan": daily_ai_costs["cost_per_scan"],
            "cost_per_best_version": daily_ai_costs["cost_per_best_version"],
            "highest_cost_users": daily_ai_costs["highest_cost_users"],
            "failed_ai_requests": daily_ai_costs["failed_ai_requests"],
        }

    @router.get("/funnel")
    async def analytics_funnel(_: dict[str, Any] = Depends(require_admin)) -> dict[str, Any]:
        events = _events_since(datetime.now(UTC) - timedelta(days=30))
        step_counts = _ordered_funnel_counts(events, FUNNEL_STEPS)
        start_count = step_counts[FUNNEL_STEPS[0]]
        rows: list[dict[str, Any]] = []
        previous_count: int | None = None

        for step in FUNNEL_STEPS:
            count = step_counts[step]
            rows.append(
                {
                    "event_name": step,
                    "users": count,
                    "conversion_from_previous": None if previous_count is None else _rate(count, previous_count),
                    "conversion_from_start": _rate(count, start_count),
                }
            )
            previous_count = count

        return {
            "window_days": 30,
            "steps": rows,
            "overall_conversion_rate": _rate(step_counts[FUNNEL_STEPS[-1]], start_count),
        }

    @router.get("/retention")
    async def analytics_retention(_: dict[str, Any] = Depends(require_admin)) -> dict[str, Any]:
        events = _events_since(datetime.now(UTC) - timedelta(days=90))
        cohort_table = _cohort_table(events)

        return {
            "D1_retention": _weighted_retention(cohort_table, "d1_retained", "eligible_d1_users"),
            "D7_retention": _weighted_retention(cohort_table, "d7_retained", "eligible_d7_users"),
            "D30_retention": _weighted_retention(cohort_table, "d30_retained", "eligible_d30_users"),
            "cohort_table": cohort_table,
        }


def _firestore_client() -> Any:
    _ensure_firebase_admin()
    from firebase_admin import firestore

    return firestore.client()


def _ensure_firebase_admin() -> None:
    try:
        import firebase_admin
        from firebase_admin import credentials
    except Exception as exc:  # pragma: no cover
        raise RuntimeError("firebase-admin is required for admin analytics routes") from exc

    try:
        firebase_admin.get_app()
    except ValueError:
        firebase_admin.initialize_app(credentials.ApplicationDefault())


def _events_since(start: datetime) -> list[dict[str, Any]]:
    db = _firestore_client()
    events: list[dict[str, Any]] = []

    try:
        query = (
            db.collection(ANALYTICS_EVENTS_COLLECTION)
            .where("timestamp", ">=", start)
            .stream()
        )
        for snapshot in query:
            data = snapshot.to_dict() or {}
            data["_id"] = snapshot.id
            events.append(data)
    except Exception:
        for snapshot in db.collection(ANALYTICS_EVENTS_COLLECTION).stream():
            data = snapshot.to_dict() or {}
            occurred_at = _event_time(data)
            if occurred_at >= start:
                data["_id"] = snapshot.id
                events.append(data)

    return events


def _user_documents() -> list[dict[str, Any]]:
    db = _firestore_client()
    users: list[dict[str, Any]] = []
    for snapshot in db.collection(USERS_COLLECTION).stream():
        data = snapshot.to_dict() or {}
        data["_id"] = snapshot.id
        users.append(data)
    return users


def _count_new_users(users: list[dict[str, Any]], start: datetime) -> int:
    return sum(1 for user in users if _user_created_at(user) >= start)


def _count_premium_users(users: list[dict[str, Any]]) -> int:
    premium_values = {"premium", "pro", "paid", "active"}
    count = 0
    for user in users:
        values = {
            str(user.get("subscription") or "").lower(),
            str(user.get("tier") or "").lower(),
            str(user.get("entitlement") or "").lower(),
        }
        status = str(user.get("subscriptionStatus") or user.get("subscription_status") or "").lower()
        if values & premium_values and status not in {"expired", "cancelled", "canceled"}:
            count += 1
    return count


def _estimate_mrr(users: list[dict[str, Any]], events_30d: list[dict[str, Any]]) -> float:
    monthly_price = _env_float("AISCEND_MONTHLY_PRICE", 0.0)
    yearly_price = _env_float("AISCEND_YEARLY_PRICE", 0.0)
    mrr = 0.0

    for user in users:
        if not _is_premium_user(user):
            continue
        plan = str(user.get("plan") or user.get("billing_period") or "").lower()
        if plan in {"monthly", "month"}:
            mrr += monthly_price
        elif plan in {"yearly", "annual", "year"}:
            mrr += yearly_price / 12 if yearly_price else 0.0
        else:
            price = _to_float(user.get("price") or user.get("monthlyPrice") or user.get("monthly_price"))
            mrr += price or 0.0

    if mrr > 0:
        return round(mrr, 2)

    purchase_events = [
        event for event in events_30d
        if event.get("event_name") in {"purchase_completed", "subscription_renewed", "subscription_started"}
    ]
    for event in purchase_events:
        properties = event.get("properties") or {}
        price = _to_float(event.get("price") or properties.get("price"))
        billing_period = str(event.get("billing_period") or properties.get("billing_period") or "").lower()
        if price is None:
            continue
        mrr += price / 12 if billing_period in {"yearly", "annual", "year"} else price
    return round(mrr, 2)


def _daily_ai_costs(events_24h: list[dict[str, Any]], scans_24h: int) -> dict[str, Any]:
    today = datetime.now(UTC).date().isoformat()
    aggregate = _ai_daily_aggregate_document(today)
    ai_events = [event for event in events_24h if _is_ai_cost_event(event)]

    total_cost = _to_float(aggregate.get("total_ai_cost_today"))
    if total_cost is None:
        total_cost = sum(_ai_event_cost(event) for event in ai_events)

    failed_ai_requests = _to_float(aggregate.get("failed_ai_requests"))
    if failed_ai_requests is None:
        failed_ai_requests = sum(1 for event in ai_events if _ai_event_failed(event))

    scan_ai_cost = _to_float(aggregate.get("scan_ai_cost"))
    if scan_ai_cost is None:
        scan_ai_cost = sum(_ai_event_cost(event) for event in ai_events if _is_scan_ai_event(event))

    scan_ai_requests = _to_float(aggregate.get("scan_ai_requests"))
    if scan_ai_requests is None:
        scan_ai_requests = sum(1 for event in ai_events if _is_scan_ai_event(event))

    best_version_ai_cost = _to_float(aggregate.get("best_version_ai_cost"))
    if best_version_ai_cost is None:
        best_version_ai_cost = sum(_ai_event_cost(event) for event in ai_events if _is_best_version_ai_event(event))

    best_version_ai_requests = _to_float(aggregate.get("best_version_ai_requests"))
    if best_version_ai_requests is None:
        best_version_ai_requests = sum(1 for event in ai_events if _is_best_version_ai_event(event))

    highest_cost_users = _highest_cost_users(today, ai_events)
    ai_user_count = len(highest_cost_users) or len(_unique_ai_users(ai_events))
    scan_denominator = scans_24h or scan_ai_requests

    return {
        "total_ai_cost_today": round(total_cost or 0.0, 4),
        "cost_per_user": _currency_rate(total_cost or 0.0, ai_user_count),
        "cost_per_scan": _currency_rate(scan_ai_cost or 0.0, scan_denominator or 0),
        "cost_per_best_version": _currency_rate(best_version_ai_cost or 0.0, best_version_ai_requests or 0),
        "highest_cost_users": highest_cost_users[:10],
        "failed_ai_requests": int(failed_ai_requests or 0),
    }


def _ai_daily_aggregate_document(day: str) -> dict[str, Any]:
    try:
        snapshot = _firestore_client().collection(AI_DAILY_AGGREGATES_COLLECTION).document(day).get()
        return snapshot.to_dict() or {}
    except Exception:
        return {}


def _highest_cost_users(day: str, ai_events: list[dict[str, Any]]) -> list[dict[str, Any]]:
    try:
        rows = []
        snapshots = (
            _firestore_client()
            .collection(AI_DAILY_AGGREGATES_COLLECTION)
            .document(day)
            .collection("users")
            .stream()
        )
        for snapshot in snapshots:
            data = snapshot.to_dict() or {}
            rows.append(
                {
                    "user_id": _safe_string(data.get("user_id")) or snapshot.id,
                    "total_ai_cost": round(_to_float(data.get("total_ai_cost")) or 0.0, 4),
                    "request_count": int(_to_float(data.get("request_count")) or 0),
                    "failed_ai_requests": int(_to_float(data.get("failed_ai_requests")) or 0),
                }
            )
        if rows:
            return sorted(rows, key=lambda row: row["total_ai_cost"], reverse=True)
    except Exception:
        pass

    costs_by_user: dict[str, dict[str, Any]] = {}
    for event in ai_events:
        user_id = _event_user_id(event)
        if not user_id:
            continue
        row = costs_by_user.setdefault(
            user_id,
            {"user_id": user_id, "total_ai_cost": 0.0, "request_count": 0, "failed_ai_requests": 0},
        )
        row["total_ai_cost"] += _ai_event_cost(event)
        row["request_count"] += 1
        row["failed_ai_requests"] += 1 if _ai_event_failed(event) else 0

    rows = list(costs_by_user.values())
    for row in rows:
        row["total_ai_cost"] = round(row["total_ai_cost"], 4)
    return sorted(rows, key=lambda row: row["total_ai_cost"], reverse=True)


def _is_premium_user(user: dict[str, Any]) -> bool:
    return _count_premium_users([user]) == 1


def _active_users(events: list[dict[str, Any]]) -> int:
    users: set[str] = set()
    for event in events:
        if not event_name_for_user_activity(event):
            continue
        user_id = _event_user_id(event)
        if user_id:
            users.add(user_id)
    return len(users)


def event_name_for_user_activity(event: dict[str, Any]) -> bool:
    return str(event.get("event_name") or "") in ACTIVE_EVENTS


def _count_events(events: list[dict[str, Any]], event_name: str) -> int:
    return sum(1 for event in events if event.get("event_name") == event_name)


def _unique_users_for_event(events: list[dict[str, Any]], event_name: str) -> set[str]:
    return {
        user_id for user_id in (_event_user_id(event) for event in events if event.get("event_name") == event_name)
        if user_id
    }


def _ordered_funnel_counts(events: list[dict[str, Any]], steps: tuple[str, ...]) -> dict[str, int]:
    events_by_user: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for event in events:
        user_id = _event_user_id(event)
        if user_id:
            events_by_user[user_id].append(event)

    counts = {step: 0 for step in steps}
    for user_events in events_by_user.values():
        step_index = 0
        for event in sorted(user_events, key=_event_time):
            if step_index >= len(steps):
                break
            if event.get("event_name") == steps[step_index]:
                counts[steps[step_index]] += 1
                step_index += 1

    return counts


def _average_scan_latency(events: list[dict[str, Any]]) -> float:
    latencies: list[float] = []
    for event in events:
        if event.get("event_name") not in {"scan_completed", "scan_failed"}:
            continue
        properties = event.get("properties") or {}
        latency = _to_float(event.get("latency_ms") or properties.get("latency_ms") or properties.get("duration_ms"))
        if latency is not None:
            latencies.append(latency)
    return round(sum(latencies) / len(latencies), 2) if latencies else 0.0


def _is_ai_cost_event(event: dict[str, Any]) -> bool:
    properties = event.get("properties") or {}
    return (
        event.get("event_name") in {"ai_request_completed", "ai_request_failed"}
        or properties.get("estimated_cost") is not None
        or properties.get("provider") is not None
    )


def _ai_event_cost(event: dict[str, Any]) -> float:
    properties = event.get("properties") or {}
    return _to_float(event.get("estimated_cost") or properties.get("estimated_cost")) or 0.0


def _ai_event_failed(event: dict[str, Any]) -> bool:
    properties = event.get("properties") or {}
    event_name = str(event.get("event_name") or "")
    success = event.get("success") if event.get("success") is not None else properties.get("success")
    return event_name.endswith("_failed") or success is False


def _is_scan_ai_event(event: dict[str, Any]) -> bool:
    properties = event.get("properties") or {}
    endpoint = str(event.get("endpoint") or properties.get("endpoint") or "").lower().replace("_", "-")
    return bool(properties.get("scan_id")) or "scan" in endpoint


def _is_best_version_ai_event(event: dict[str, Any]) -> bool:
    properties = event.get("properties") or {}
    endpoint = str(event.get("endpoint") or properties.get("endpoint") or "").lower().replace("_", "-")
    return "best-version" in endpoint or "bestversion" in endpoint


def _unique_ai_users(events: list[dict[str, Any]]) -> set[str]:
    return {
        user_id for user_id in (_event_user_id(event) for event in events)
        if user_id
    }


def _currency_rate(numerator: int | float, denominator: int | float) -> float:
    if not denominator:
        return 0.0
    return round(float(numerator) / float(denominator), 4)


def _cohort_table(events: list[dict[str, Any]]) -> list[dict[str, Any]]:
    signup_events = [event for event in events if event.get("event_name") in {"signup_completed", "app_opened"}]
    first_seen_by_user: dict[str, datetime] = {}
    active_days_by_user: dict[str, set[datetime.date]] = defaultdict(set)
    now = datetime.now(UTC)

    for event in sorted(signup_events, key=_event_time):
        user_id = _event_user_id(event)
        if user_id and user_id not in first_seen_by_user:
            first_seen_by_user[user_id] = _event_time(event)

    for event in events:
        user_id = _event_user_id(event)
        if user_id and event_name_for_user_activity(event):
            active_days_by_user[user_id].add(_event_time(event).date())

    cohorts: dict[str, dict[str, Any]] = {}
    for user_id, first_seen_at in first_seen_by_user.items():
        cohort_date = first_seen_at.date()
        key = cohort_date.isoformat()
        row = cohorts.setdefault(
            key,
            {
                "cohort_date": key,
                "users": 0,
                "eligible_d1_users": 0,
                "eligible_d7_users": 0,
                "eligible_d30_users": 0,
                "d1_retained": 0,
                "d7_retained": 0,
                "d30_retained": 0,
            },
        )
        row["users"] += 1
        active_days = active_days_by_user.get(user_id, set())

        for day_number, eligible_key, retained_key in (
            (1, "eligible_d1_users", "d1_retained"),
            (7, "eligible_d7_users", "d7_retained"),
            (30, "eligible_d30_users", "d30_retained"),
        ):
            target_day = cohort_date + timedelta(days=day_number)
            if now.date() >= target_day:
                row[eligible_key] += 1
                if target_day in active_days:
                    row[retained_key] += 1

    rows = sorted(cohorts.values(), key=lambda row: row["cohort_date"], reverse=True)
    for row in rows:
        row["d1_retention"] = _rate(row["d1_retained"], row["eligible_d1_users"])
        row["d7_retention"] = _rate(row["d7_retained"], row["eligible_d7_users"])
        row["d30_retention"] = _rate(row["d30_retained"], row["eligible_d30_users"])
    return rows


def _weighted_retention(cohort_table: list[dict[str, Any]], retained_key: str, eligible_key: str) -> float:
    retained = sum(int(row.get(retained_key) or 0) for row in cohort_table)
    eligible = sum(int(row.get(eligible_key) or 0) for row in cohort_table)
    return _rate(retained, eligible)


def _rate(numerator: int | float, denominator: int | float) -> float:
    if not denominator:
        return 0.0
    return round(float(numerator) / float(denominator), 4)


def _event_user_id(event: dict[str, Any]) -> str | None:
    properties = event.get("properties") or {}
    return _safe_string(event.get("user_id") or properties.get("user_id") or properties.get("anonymous_id"))


def _event_time(event: dict[str, Any]) -> datetime:
    return _to_datetime(event.get("timestamp") or event.get("created_at") or event.get("client_timestamp"))


def _user_created_at(user: dict[str, Any]) -> datetime:
    return _to_datetime(user.get("createdAt") or user.get("created_at") or user.get("created"))


def _to_datetime(value: Any) -> datetime:
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=UTC)
    if hasattr(value, "timestamp"):
        try:
            return datetime.fromtimestamp(value.timestamp(), tz=UTC)
        except Exception:
            pass
    if isinstance(value, str):
        try:
            return datetime.fromisoformat(value.replace("Z", "+00:00"))
        except ValueError:
            return datetime.min.replace(tzinfo=UTC)
    return datetime.min.replace(tzinfo=UTC)


def _to_float(value: Any) -> float | None:
    if value is None:
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def _safe_string(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def _bearer_token(authorization: str | None) -> str | None:
    if not authorization:
        return None
    parts = authorization.split(" ", 1)
    if len(parts) == 2 and parts[0].lower() == "bearer":
        return parts[1].strip()
    return None


def _env_set(name: str) -> set[str]:
    return {value.strip() for value in os.getenv(name, "").split(",") if value.strip()}


def _env_float(name: str, fallback: float) -> float:
    try:
        return float(os.getenv(name, ""))
    except ValueError:
        return fallback
