"""RevenueCat webhook: mirrors the `aiscend_pro` entitlement onto Users/{uid}.

Writes the same premium fields as services/applewebhook (subscription, subscriptionSource,
entitlements, billing, premiumProductID) so the iOS PremiumAccessManager needs no change.
Safety rules (the app is live with paying users):
- Stripe/web subscribers and lifetime users are never written to.
- A downgrade only happens when the account's premium came from an App Store/RevenueCat
  subscription and no other subscription on the account is still active.
- Each RevenueCat event id is applied once (`_revenuecat_events/{id}`).
"""

from __future__ import annotations

import hmac
import os
import time
from typing import Any

from fastapi import APIRouter, HTTPException, Request, status
from fastapi.concurrency import run_in_threadpool
from google.cloud import firestore
from pydantic import BaseModel, ConfigDict, Field, ValidationError

router = APIRouter(prefix="/api/revenuecat", tags=["revenuecat"])

AUTH_ENV = "REVENUECAT_WEBHOOK_AUTH"
ENTITLEMENT_ID = "aiscend_pro"
EVENTS_COLLECTION = "_revenuecat_events"
USERS_COLLECTION = "Users"

GRANT_TYPES = {"INITIAL_PURCHASE", "RENEWAL", "PRODUCT_CHANGE", "UNCANCELLATION"}
HANDLED_TYPES = GRANT_TYPES | {"CANCELLATION", "EXPIRATION", "BILLING_ISSUE", "TRANSFER"}
# Web/Stripe subscribers live outside RevenueCat; TEST_STORE purchases are fake.
ALLOWED_STORES = {None, "APP_STORE", "MAC_APP_STORE", "PROMOTIONAL"}
APPLE_STORES = {None, "APP_STORE", "MAC_APP_STORE"}

# Same values as services/applewebhook/main.py.
PLAN_BY_PRODUCT = {
    "AIscend_Weekly_Yearly": "weekly",
    "AIscend_Pro_Monthly": "monthly",
    "AIscend_Pro_Yearly": "yearly",
    # Price-test variant (offering no_trial_199).
    "AIscend_Pro_Monthly_199": "monthly",
    "AIscend_Pro_Yearly_1499": "yearly",
}
GRANT_SCANS_ON_ACTIVATION = 10
GRANT_CHATS_ON_ACTIVATION = 999

ID_PATTERN = r"^[^/]{1,200}$"


class RevenueCatEvent(BaseModel):
    model_config = ConfigDict(extra="ignore")

    id: str = Field(pattern=ID_PATTERN)
    type: str = Field(min_length=1, max_length=64)
    event_timestamp_ms: int = Field(ge=0)
    app_user_id: str | None = None
    original_app_user_id: str | None = None
    aliases: list[str] = Field(default_factory=list, max_length=50)
    product_id: str | None = None
    new_product_id: str | None = None
    entitlement_ids: list[str] | None = None
    period_type: str | None = None
    expiration_at_ms: int | None = None
    grace_period_expiration_at_ms: int | None = None
    environment: str | None = None
    store: str | None = None
    transaction_id: str | None = None
    original_transaction_id: str | None = None
    cancel_reason: str | None = None
    expiration_reason: str | None = None
    transferred_from: list[str] = Field(default_factory=list, max_length=50)
    transferred_to: list[str] = Field(default_factory=list, max_length=50)


class RevenueCatWebhook(BaseModel):
    model_config = ConfigDict(extra="ignore")

    api_version: str | None = None
    event: RevenueCatEvent


def _authorized(header: str | None) -> bool:
    secret = os.environ.get(AUTH_ENV, "").strip()
    if not secret:
        # Fail closed: an unset secret must never accept unauthenticated writes.
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "revenuecat_webhook_not_configured")
    value = (header or "").strip().encode()
    return any(hmac.compare_digest(value, allowed.encode()) for allowed in (secret, f"Bearer {secret}"))


def _db() -> Any:
    from backend.scan_jobs import _firestore_client  # lazy: scan_jobs pulls heavy deps

    return _firestore_client()


@router.post("/webhook")
async def revenuecat_webhook(request: Request) -> dict[str, Any]:
    # Auth before parsing, so unauthenticated callers learn nothing about the payload shape.
    if not _authorized(request.headers.get("authorization")):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "unauthorized")
    try:
        body = RevenueCatWebhook.model_validate(await request.json())
    except (ValidationError, ValueError) as exc:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "invalid_revenuecat_payload") from exc
    return await run_in_threadpool(process_event, body.event, _db())


# ---------------------------------------------------------------------------
# Event processing
# ---------------------------------------------------------------------------


def process_event(event: RevenueCatEvent, db: Any, now_ms: int | None = None) -> dict[str, Any]:
    now = now_ms if now_ms is not None else int(time.time() * 1000)
    if event.type not in HANDLED_TYPES:
        return {"ok": True, "ignored": "unhandled_type", "type": event.type}
    if event.store not in ALLOWED_STORES:
        return {"ok": True, "ignored": "store", "store": event.store}
    if event.type != "TRANSFER" and ENTITLEMENT_ID not in (event.entitlement_ids or []):
        return {"ok": True, "ignored": "other_entitlement"}

    event_ref = db.collection(EVENTS_COLLECTION).document(event.id)

    @firestore.transactional
    def run(tx: Any) -> dict[str, Any]:
        if event_ref.get(transaction=tx).exists:
            return {"ok": True, "duplicate": True}
        if event.type == "TRANSFER":
            outcomes = _transfer(tx, db, event, now)
        else:
            user = _find_user(tx, db, [event.app_user_id, event.original_app_user_id, *event.aliases])
            outcomes = {user[0]: _apply(tx, user[1], event, now)} if user else {"unmatched": "user_not_found"}
        # Recorded inside the same transaction, so a failed write is retried by RevenueCat.
        tx.set(event_ref, {"type": event.type, "outcomes": outcomes, "seenAt": firestore.SERVER_TIMESTAMP})
        return {"ok": True, "type": event.type, "outcomes": outcomes}

    return run(db.transaction())


def _valid_uid(value: str | None) -> bool:
    return bool(value) and not value.startswith("$RCAnonymousID") and "/" not in value and len(value) <= 128


def _find_user(tx: Any, db: Any, ids: list[str | None]) -> tuple[str, Any] | None:
    """The app logs RevenueCat in with the Firebase uid, so a non-anonymous id is a Users doc id."""
    for uid in dict.fromkeys(i for i in ids if _valid_uid(i)):
        snapshot = db.collection(USERS_COLLECTION).document(uid).get(transaction=tx)
        if snapshot.exists:
            return uid, snapshot
    return None


def _apply(tx: Any, snapshot: Any, event: RevenueCatEvent, now: int) -> str:
    data = snapshot.to_dict() or {}
    if _other_source(data):
        return "skipped_web_or_lifetime"
    if int((data.get("revenueCat") or {}).get("lastEventAtMs") or 0) > event.event_timestamp_ms:
        return "stale"

    expires = event.expiration_at_ms
    expired = expires is not None and expires <= now
    if event.type in GRANT_TYPES:
        return _revoke(tx, snapshot, data, event, now, "expired") if expired else _grant(tx, snapshot, data, event, "active", expires)
    if event.type == "CANCELLATION":
        # Auto-renew off: access lasts until expiration_at_ms. Refunds move expiration into the past.
        if expired:
            return _revoke(tx, snapshot, data, event, now, "refunded" if event.cancel_reason == "CUSTOMER_SUPPORT" else "cancelled")
        return _grant(tx, snapshot, data, event, "cancelled", expires)
    if event.type == "BILLING_ISSUE":
        grace = event.grace_period_expiration_at_ms
        if grace and grace > now:
            return _grant(tx, snapshot, data, event, "grace_period", max(grace, expires or 0))
        # Not an expiry by itself; RevenueCat sends EXPIRATION if billing never recovers.
        tx.set(snapshot.reference, {"revenueCat": _revenuecat_fields(event)}, merge=True)
        return "billing_issue_noted"
    if event.type == "EXPIRATION":
        return _revoke(tx, snapshot, data, event, now, "expired")
    return "ignored"


def _other_source(data: dict[str, Any]) -> bool:
    return bool(
        data.get("stripeSubscriptionId")
        or data.get("stripeSubscriptionID")
        or data.get("lifetimePremium")
        or str(data.get("subscription") or "").strip().lower() == "lifetime"
    )


def _source(event: RevenueCatEvent) -> str:
    # "apple" keeps the client's lapsed-Apple-subscription check (billing.currentPeriodEnd) working.
    return "apple" if event.store in APPLE_STORES else "revenuecat"


def _revenuecat_fields(event: RevenueCatEvent) -> dict[str, Any]:
    return {
        "appUserId": event.app_user_id,
        "originalTransactionId": event.original_transaction_id,
        "transactionId": event.transaction_id,
        "productId": event.product_id,
        "newProductId": event.new_product_id,
        "store": event.store,
        "environment": event.environment,
        "periodType": event.period_type,
        "expirationAtMs": event.expiration_at_ms,
        "lastEventId": event.id,
        "lastEventType": event.type,
        "lastEventAtMs": event.event_timestamp_ms,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }


def _grant(tx: Any, snapshot: Any, data: dict[str, Any], event: RevenueCatEvent, billing_status: str, period_end: int | None) -> str:
    source = _source(event)
    update: dict[str, Any] = {
        "subscription": "Paid",
        "subscriptionSource": source,
        "entitlements": {"premium": True, "chatUnlimited": True, "advancedScans": True},
        "premiumProductID": event.product_id,
        "billing": {
            "provider": source,
            "status": billing_status,
            "plan": PLAN_BY_PRODUCT.get(event.product_id or ""),
            "currentPeriodEnd": period_end,
            "grace": billing_status == "grace_period",
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        "revenueCat": _revenuecat_fields(event),
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }
    if str(data.get("subscription") or "").strip().lower() != "paid":
        # Only top up quotas when the account newly gains Premium (same as the Apple webhook).
        update["scansLeft"] = GRANT_SCANS_ON_ACTIVATION
        update["monthlyChatsLeft"] = GRANT_CHATS_ON_ACTIVATION
    tx.set(snapshot.reference, update, merge=True)
    return "granted"


def _revoke(tx: Any, snapshot: Any, data: dict[str, Any], event: RevenueCatEvent, now: int, billing_status: str, extra: dict[str, Any] | None = None) -> str:
    if str(data.get("subscription") or "").strip().lower() != "paid":
        return "not_paid"  # nothing to downgrade (free, referral premium, ...)
    if data.get("subscriptionSource") not in ("apple", "revenuecat"):
        return "skipped_other_source"  # e.g. manually granted "Paid" with no source
    if _other_subscription_active(data, event.original_transaction_id, now):
        return "skipped_other_active_subscription"
    source = _source(event)
    tx.set(
        snapshot.reference,
        {
            "subscription": "Free",
            "entitlements": {"premium": False, "chatUnlimited": False, "advancedScans": False},
            "billing": {
                "provider": source,
                "status": billing_status,
                "plan": PLAN_BY_PRODUCT.get(event.product_id or ""),
                "currentPeriodEnd": event.expiration_at_ms,
                "grace": False,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            "revenueCat": _revenuecat_fields(event),
            "updatedAt": firestore.SERVER_TIMESTAMP,
            **(extra or {}),
        },
        merge=True,
    )
    return "revoked"


def _other_subscription_active(data: dict[str, Any], original_transaction_id: str | None, now: int) -> bool:
    """True when the account also holds a different App Store subscription that hasn't expired."""
    apple = data.get("apple") or {}
    rc = data.get("revenueCat") or {}
    for other_id, expires in (
        (apple.get("originalTransactionId"), apple.get("expiresDate")),
        (rc.get("originalTransactionId"), rc.get("expirationAtMs")),
    ):
        if other_id and str(other_id) != str(original_transaction_id or "") and (expires is None or int(expires) > now):
            return True
    return False


def _transfer(tx: Any, db: Any, event: RevenueCatEvent, now: int) -> dict[str, str]:
    """TRANSFER carries no product/expiry, so the subscription details come from the old account."""
    users = db.collection(USERS_COLLECTION)
    from_snaps = [s for s in (users.document(u).get(transaction=tx) for u in dict.fromkeys(filter(_valid_uid, event.transferred_from))) if s.exists]
    to_snaps = [s for s in (users.document(u).get(transaction=tx) for u in dict.fromkeys(filter(_valid_uid, event.transferred_to))) if s.exists]

    known = next(
        (rc for rc in ((s.to_dict() or {}).get("revenueCat") or {} for s in from_snaps) if rc.get("productId")),
        None,
    )
    if known is None:
        # shortcut: no RevenueCat state on the old account, so nothing to move; the next RENEWAL
        # writes the new account (the app also reads the RevenueCat entitlement directly).
        return {s.id: "no_known_subscription" for s in [*from_snaps, *to_snaps]}

    moved = event.model_copy(
        update={
            "app_user_id": event.transferred_to[0] if event.transferred_to else None,
            "product_id": known.get("productId"),
            "original_transaction_id": known.get("originalTransactionId"),
            "transaction_id": known.get("transactionId"),
            "store": event.store or known.get("store"),
            "environment": event.environment or known.get("environment"),
            "period_type": known.get("periodType"),
            "expiration_at_ms": known.get("expirationAtMs"),
        }
    )
    still_active = moved.expiration_at_ms is None or moved.expiration_at_ms > now
    outcomes: dict[str, str] = {}
    for snap in from_snaps:
        data = snap.to_dict() or {}
        outcomes[snap.id] = (
            "skipped_web_or_lifetime" if _other_source(data)
            else _revoke(tx, snap, data, moved, now, "transferred", {"subscriptionTransferredTo": moved.app_user_id})
        )
    for snap in to_snaps:
        data = snap.to_dict() or {}
        if _other_source(data):
            outcomes[snap.id] = "skipped_web_or_lifetime"
        elif still_active:
            outcomes[snap.id] = _grant(tx, snap, data, moved, "active", moved.expiration_at_ms)
        else:
            outcomes[snap.id] = "expired_subscription"
    return outcomes
