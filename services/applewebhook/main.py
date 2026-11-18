"""AIscend App Store subscription service (Cloud Run `applewebhook`).

Routes:
  POST /verify_apple_subscription  client sends a StoreKit 2 signed transaction
  POST /apple_webhook              App Store Server Notifications V2

Entitlement ownership policy
  A subscription belongs to the Apple ID that bought it. Premium is granted to
  the AIscend account that most recently verified that subscription on a
  device. When a different AIscend account verifies the same original
  transaction, Premium moves to it and the previous account is downgraded
  (status "transferred"). One subscription therefore unlocks one account at a
  time, matching RevenueCat's default "transfer" behaviour.

Environments
  Production transactions are verified first. App Review, TestFlight and
  Xcode sandbox purchases are signed for the Sandbox environment; they are
  accepted when ALLOW_SANDBOX is true (the default) and recorded with
  environment "Sandbox".

`main.deployed.py` is the revision that was live before this change.
"""

from __future__ import annotations

import os
import time
from typing import Any, Optional

import firebase_admin
from firebase_admin import auth as firebase_auth
from flask import Request, abort, jsonify
from google.cloud import firestore

from appstoreserverlibrary.models.Environment import Environment
from appstoreserverlibrary.signed_data_verifier import (
    SignedDataVerifier,
    VerificationException,
    VerificationStatus,
)


if not firebase_admin._apps:
    firebase_admin.initialize_app()

_db: Optional[firestore.Client] = None


def db() -> firestore.Client:
    global _db
    if _db is None:
        _db = firestore.Client()
    return _db


APPLE_BUNDLE_ID = os.environ.get("APPLE_BUNDLE_ID", "uk.co.aiscend.AIscend")
APPLE_APPLE_ID = os.environ.get("APPLE_APPLE_ID", "")
ALLOW_SANDBOX = os.environ.get("ALLOW_SANDBOX", "true").lower() == "true"

APPLE_WEEKLY_PRODUCT_ID = os.environ.get("APPLE_WEEKLY_PRODUCT_ID", "AIscend_Weekly_Yearly")
APPLE_MONTHLY_PRODUCT_ID = os.environ.get("APPLE_MONTHLY_PRODUCT_ID", "AIscend_Pro_Monthly")
APPLE_YEARLY_PRODUCT_ID = os.environ.get("APPLE_YEARLY_PRODUCT_ID", "AIscend_Pro_Yearly")
# Price-test variant (RevenueCat offering no_trial_199): £1.99/month, £14.99/year.
APPLE_MONTHLY_199_PRODUCT_ID = "AIscend_Pro_Monthly_199"
APPLE_YEARLY_1499_PRODUCT_ID = "AIscend_Pro_Yearly_1499"

VALID_APPLE_PRODUCTS = {
    APPLE_WEEKLY_PRODUCT_ID,
    APPLE_MONTHLY_PRODUCT_ID,
    APPLE_YEARLY_PRODUCT_ID,
    APPLE_MONTHLY_199_PRODUCT_ID,
    APPLE_YEARLY_1499_PRODUCT_ID,
}

GRANT_SCANS_ON_ACTIVATION = 10
GRANT_CHATS_ON_ACTIVATION = 999

# Notifications that end access immediately. DID_FAIL_TO_RENEW is handled
# separately because its GRACE_PERIOD subtype keeps access.
REVOKING_NOTIFICATIONS = {"EXPIRED", "REFUND", "REVOKE", "GRACE_PERIOD_EXPIRED"}


# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------

def apple_root_certificates() -> list[bytes]:
    from cryptography import x509
    from cryptography.hazmat.primitives import serialization

    cert_path = os.path.join(os.path.dirname(__file__), "AppleRootCA-G3.pem")
    if os.path.exists(cert_path):
        with open(cert_path, "rb") as f:
            cert = x509.load_pem_x509_certificate(f.read())
        return [cert.public_bytes(serialization.Encoding.DER)]

    pem = os.environ.get("APPLE_ROOT_CERT_PEM", "").replace("\\n", "\n").strip()
    if not pem:
        raise RuntimeError("Missing AppleRootCA-G3.pem and missing APPLE_ROOT_CERT_PEM")

    certs = []
    for chunk in pem.split("-----END CERTIFICATE-----"):
        chunk = chunk.strip()
        if chunk:
            cert = x509.load_pem_x509_certificate((chunk + "\n-----END CERTIFICATE-----").encode())
            certs.append(cert.public_bytes(serialization.Encoding.DER))
    return certs


def make_verifier(environment: Environment) -> SignedDataVerifier:
    # appAppleId is required for Production and must be None for Sandbox.
    app_apple_id = int(APPLE_APPLE_ID) if environment == Environment.PRODUCTION and APPLE_APPLE_ID else None
    return SignedDataVerifier(apple_root_certificates(), True, environment, APPLE_BUNDLE_ID, app_apple_id)


def verifiers() -> list[tuple[str, SignedDataVerifier]]:
    result = [("Production", make_verifier(Environment.PRODUCTION))]
    if ALLOW_SANDBOX:
        result.append(("Sandbox", make_verifier(Environment.SANDBOX)))
    return result


def verify_signed(kind: str, signed: str) -> tuple[Any, str]:
    """Decodes signed data with the Production verifier, falling back to
    Sandbox only when Apple says the environment is wrong. Returns the decoded
    payload and the environment name."""
    last_error: Optional[VerificationException] = None
    for name, verifier in verifiers():
        try:
            if kind == "transaction":
                return verifier.verify_and_decode_signed_transaction(signed), name
            if kind == "renewal":
                return verifier.verify_and_decode_renewal_info(signed), name
            return verifier.verify_and_decode_notification(signed), name
        except VerificationException as error:
            last_error = error
            if error.status != VerificationStatus.INVALID_ENVIRONMENT:
                raise
    assert last_error is not None
    raise last_error


def enum_value(value: Any) -> Any:
    return getattr(value, "value", value)


def transaction_fields(transaction: Any) -> dict[str, Any]:
    return {
        "productId": transaction.productId,
        "transactionId": transaction.transactionId,
        "originalTransactionId": transaction.originalTransactionId,
        "expiresDate": transaction.expiresDate,
        "purchaseDate": transaction.purchaseDate,
        "revocationDate": transaction.revocationDate,
        "signedDate": transaction.signedDate,
        "environment": enum_value(transaction.environment),
        "inAppOwnershipType": enum_value(transaction.inAppOwnershipType),
    }


def renewal_fields(renewal: Any) -> dict[str, Any]:
    if renewal is None:
        return {}
    return {
        "autoRenewStatus": enum_value(renewal.autoRenewStatus),
        "autoRenewProductId": renewal.autoRenewProductId,
        "isInBillingRetryPeriod": renewal.isInBillingRetryPeriod,
        "gracePeriodExpiresDate": renewal.gracePeriodExpiresDate,
        "expirationIntent": enum_value(renewal.expirationIntent),
    }


def now_ms() -> int:
    return int(time.time() * 1000)


def is_active(transaction: dict[str, Any], renewal: Optional[dict[str, Any]] = None) -> bool:
    if transaction.get("revocationDate"):
        return False
    expires = int(transaction.get("expiresDate") or 0)
    if expires > now_ms():
        return True
    grace = int((renewal or {}).get("gracePeriodExpiresDate") or 0)
    return grace > now_ms()


def access_ends_ms(transaction: dict[str, Any], renewal: Optional[dict[str, Any]] = None) -> int:
    return max(int(transaction.get("expiresDate") or 0), int((renewal or {}).get("gracePeriodExpiresDate") or 0))


def apple_plan(product_id: Optional[str]) -> Optional[str]:
    return {
        APPLE_WEEKLY_PRODUCT_ID: "weekly",
        APPLE_MONTHLY_PRODUCT_ID: "monthly",
        APPLE_YEARLY_PRODUCT_ID: "yearly",
        APPLE_MONTHLY_199_PRODUCT_ID: "monthly",
        APPLE_YEARLY_1499_PRODUCT_ID: "yearly",
    }.get(product_id or "")


# ---------------------------------------------------------------------------
# Firestore writes (Admin credentials; Users/{uid} premium fields are
# server-owned in the security rules)
# ---------------------------------------------------------------------------

def paid_update(transaction: dict[str, Any], renewal: dict[str, Any], event: str, subtype: Optional[str], signed_date: int) -> dict[str, Any]:
    plan = apple_plan(transaction.get("productId"))
    ends = access_ends_ms(transaction, renewal)
    in_grace = int(transaction.get("expiresDate") or 0) <= now_ms() < ends
    return {
        "subscription": "Paid",
        "subscriptionSource": "apple",
        "entitlements": {"premium": True, "chatUnlimited": True, "advancedScans": True},
        "apple": {
            **transaction,
            "plan": plan,
            # Clients judge staleness by expiresDate; keep it at the end of access.
            "expiresDate": ends,
            "notificationType": event,
            "subtype": subtype,
            "renewal": renewal,
            "lastSignedDate": signed_date,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        "billing": {
            "provider": "apple",
            "status": "grace_period" if in_grace else "active",
            "plan": plan,
            "currentPeriodEnd": ends,
            "grace": in_grace,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }


def free_update(transaction: dict[str, Any], renewal: dict[str, Any], status: str, event: str, subtype: Optional[str], signed_date: int) -> dict[str, Any]:
    plan = apple_plan(transaction.get("productId"))
    return {
        "subscription": "Free",
        "entitlements": {"premium": False, "chatUnlimited": False, "advancedScans": False},
        "apple": {
            **transaction,
            "plan": plan,
            "notificationType": event,
            "subtype": subtype,
            "renewal": renewal,
            "lastSignedDate": signed_date,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        "billing": {
            "provider": "apple",
            "status": status,
            "plan": plan,
            "currentPeriodEnd": int(transaction.get("expiresDate") or 0),
            "grace": False,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }


def mapping_ref(original_transaction_id: str):
    return db().collection("_apple_transactions").document(str(original_transaction_id))


def is_stale(user_data: dict[str, Any], original_transaction_id: str, signed_date: int) -> bool:
    """True when a newer signed event for the same subscription was already applied."""
    apple = user_data.get("apple") or {}
    if str(apple.get("originalTransactionId") or "") != str(original_transaction_id):
        return False
    return int(apple.get("lastSignedDate") or 0) > int(signed_date or 0)


def grant_to_account(uid: str, transaction: dict[str, Any], renewal: dict[str, Any], event: str, subtype: Optional[str], signed_date: int) -> dict[str, Any]:
    """Grants Premium to `uid` and transfers the subscription away from any
    other account it was mapped to, atomically."""
    otid = str(transaction["originalTransactionId"])
    client = db()
    user_ref = client.collection("Users").document(uid)
    mapping = mapping_ref(otid)

    @firestore.transactional
    def run(tx: firestore.Transaction) -> dict[str, Any]:
        mapping_snapshot = mapping.get(transaction=tx)
        user_snapshot = user_ref.get(transaction=tx)
        previous_uid = (mapping_snapshot.to_dict() or {}).get("uid") if mapping_snapshot.exists else None
        previous_ref = client.collection("Users").document(previous_uid) if previous_uid and previous_uid != uid else None
        previous_snapshot = previous_ref.get(transaction=tx) if previous_ref else None

        if user_snapshot.exists and is_stale(user_snapshot.to_dict() or {}, otid, signed_date):
            return {"stale": True}

        update = paid_update(transaction, renewal, event, subtype, signed_date)
        user_data = user_snapshot.to_dict() or {}
        already_paid_by_this_subscription = (
            user_data.get("subscription") == "Paid"
            and str((user_data.get("apple") or {}).get("originalTransactionId") or "") == otid
        )
        if not already_paid_by_this_subscription:
            # Only top up quotas when this account newly gains Premium.
            update["scansLeft"] = GRANT_SCANS_ON_ACTIVATION
            update["monthlyChatsLeft"] = GRANT_CHATS_ON_ACTIVATION
        tx.set(user_ref, update, merge=True)

        if previous_ref is not None and previous_snapshot is not None and previous_snapshot.exists:
            previous_apple = (previous_snapshot.to_dict() or {}).get("apple") or {}
            if str(previous_apple.get("originalTransactionId") or "") == otid:
                tx.set(
                    previous_ref,
                    {
                        **free_update(transaction, renewal, "transferred", "TRANSFERRED", None, signed_date),
                        "subscriptionTransferredTo": uid,
                    },
                    merge=True,
                )

        tx.set(
            mapping,
            {
                "uid": uid,
                "previousUid": previous_uid if previous_uid != uid else None,
                "productId": transaction.get("productId"),
                "transactionId": transaction.get("transactionId"),
                "originalTransactionId": otid,
                "expiresDate": access_ends_ms(transaction, renewal),
                "environment": transaction.get("environment"),
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            merge=True,
        )
        return {"stale": False, "transferredFrom": previous_uid if previous_ref else None}

    return run(client.transaction())


def revoke_for_account(uid: str, transaction: dict[str, Any], renewal: dict[str, Any], status: str, event: str, subtype: Optional[str], signed_date: int) -> dict[str, Any]:
    client = db()
    user_ref = client.collection("Users").document(uid)

    @firestore.transactional
    def run(tx: firestore.Transaction) -> dict[str, Any]:
        snapshot = user_ref.get(transaction=tx)
        data = snapshot.to_dict() or {}
        if snapshot.exists and is_stale(data, str(transaction["originalTransactionId"]), signed_date):
            return {"stale": True}
        # Never downgrade an account that is now paid through another source
        # (Stripe/web, lifetime, or a different Apple subscription).
        apple = data.get("apple") or {}
        if data.get("stripeSubscriptionId") or data.get("lifetimePremium") or \
                (apple.get("originalTransactionId") and str(apple["originalTransactionId"]) != str(transaction["originalTransactionId"])):
            return {"stale": False, "skipped": "other_entitlement_source"}
        tx.set(user_ref, free_update(transaction, renewal, status, event, subtype, signed_date), merge=True)
        return {"stale": False}

    return run(client.transaction())


# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------

def uid_from_request(request: Request) -> str:
    header = request.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        abort(401)
    decoded = firebase_auth.verify_id_token(header.replace("Bearer ", "", 1).strip())
    return decoded["uid"]


def verify_apple_subscription(request: Request):
    if request.method != "POST":
        abort(405)

    try:
        uid = uid_from_request(request)
    except Exception:
        return jsonify({"ok": False, "error": "firebase_auth_failed"}), 401

    signed_transaction = (request.get_json(silent=True) or {}).get("signedTransactionInfo")
    if not signed_transaction:
        return jsonify({"ok": False, "error": "missing_signedTransactionInfo"}), 400

    try:
        decoded, environment = verify_signed("transaction", signed_transaction)
    except VerificationException as error:
        print("[apple verify] verification failed:", enum_value(error.status))
        return jsonify({"ok": False, "error": "apple_verification_failed"}), 400
    except Exception as error:  # pragma: no cover - configuration failures
        print("[apple verify] server error:", type(error).__name__, str(error))
        return jsonify({"ok": False, "error": "server_error"}), 500

    transaction = transaction_fields(decoded)
    transaction["environment"] = environment
    product_id = transaction.get("productId")
    if product_id not in VALID_APPLE_PRODUCTS:
        return jsonify({"ok": False, "error": "invalid_product"}), 400

    signed_date = int(transaction.get("signedDate") or now_ms())
    if is_active(transaction):
        result = grant_to_account(uid, transaction, {}, "CLIENT_VERIFY", None, signed_date)
        print("[apple verify] premium granted", {"uid": uid, "environment": environment, **result})
        return jsonify({"ok": True, "premium": True, "productId": product_id, "environment": environment})

    revoke_for_account(
        uid, transaction, {}, "revoked" if transaction.get("revocationDate") else "expired",
        "CLIENT_VERIFY", None, signed_date,
    )
    return jsonify({
        "ok": True,
        "premium": False,
        "reason": "revoked" if transaction.get("revocationDate") else "expired",
        "productId": product_id,
        "environment": environment,
    })


def apple_webhook(request: Request):
    if request.method != "POST":
        abort(405)

    signed_payload = (request.get_json(silent=True) or {}).get("signedPayload")
    if not signed_payload:
        return jsonify({"ok": False, "error": "missing_signedPayload"}), 400

    try:
        notification, environment = verify_signed("notification", signed_payload)
    except VerificationException as error:
        print("[apple webhook] verification failed:", enum_value(error.status))
        return jsonify({"ok": False, "error": "apple_notification_verification_failed"}), 400

    event = enum_value(notification.notificationType) or notification.rawNotificationType
    subtype = enum_value(notification.subtype) or notification.rawSubtype
    notification_uuid = notification.notificationUUID
    signed_date = int(notification.signedDate or now_ms())

    event_ref = db().collection("_apple_events").document(notification_uuid) if notification_uuid else None
    if event_ref is not None and event_ref.get().exists:
        return jsonify({"ok": True, "duplicate": True})

    data = notification.data
    if data is None or not data.signedTransactionInfo:
        mark_handled(event_ref, event, subtype, "no_transaction")
        return jsonify({"ok": True, "ignored": "no_transaction", "type": event})

    try:
        decoded_transaction, _ = verify_signed("transaction", data.signedTransactionInfo)
        decoded_renewal = verify_signed("renewal", data.signedRenewalInfo)[0] if data.signedRenewalInfo else None
    except VerificationException as error:
        print("[apple webhook] nested signed data failed:", enum_value(error.status))
        return jsonify({"ok": False, "error": "nested_signed_data_failed"}), 400

    transaction = transaction_fields(decoded_transaction)
    transaction["environment"] = environment
    renewal = renewal_fields(decoded_renewal)

    if transaction.get("productId") not in VALID_APPLE_PRODUCTS:
        mark_handled(event_ref, event, subtype, "different_product")
        return jsonify({"ok": True, "ignored": "different_product"})

    mapping = mapping_ref(transaction["originalTransactionId"]).get()
    uid = (mapping.to_dict() or {}).get("uid") if mapping.exists else None
    if not uid:
        # The purchase hasn't been verified by the app yet; the client verify
        # call will create the mapping. Nothing to update.
        mark_handled(event_ref, event, subtype, "user_not_found")
        return jsonify({"ok": True, "note": "user_not_found_for_original_transaction"})

    if event in REVOKING_NOTIFICATIONS:
        result = revoke_for_account(uid, transaction, renewal, event.lower(), event, subtype, signed_date)
        premium = False
    elif event == "DID_FAIL_TO_RENEW" and subtype != "GRACE_PERIOD":
        result = revoke_for_account(uid, transaction, renewal, "billing_retry", event, subtype, signed_date)
        premium = False
    elif is_active(transaction, renewal):
        result = grant_to_account(uid, transaction, renewal, event, subtype, signed_date)
        premium = True
    else:
        result = revoke_for_account(uid, transaction, renewal, "expired", event, subtype, signed_date)
        premium = False

    # Record the event only after it was applied, so Apple's retry of a failed
    # delivery is processed instead of being treated as a duplicate.
    mark_handled(event_ref, event, subtype, "applied")
    return jsonify({"ok": True, "premium": premium, "type": event, "stale": result.get("stale", False)})


def mark_handled(event_ref, event: Optional[str], subtype: Optional[str], outcome: str) -> None:
    if event_ref is None:
        return
    event_ref.set({"seenAt": firestore.SERVER_TIMESTAMP, "type": event, "subtype": subtype, "outcome": outcome})


def router(request: Request):
    path = (request.path or "").rstrip("/")
    if path in ("", "/"):
        return jsonify({"ok": True, "service": "aiscend-apple-subscriptions"}), 200
    if path == "/apple_webhook":
        return apple_webhook(request)
    if path == "/verify_apple_subscription":
        return verify_apple_subscription(request)
    return jsonify({"ok": False, "error": "route_not_found"}), 404


def hello_http(request: Request):
    return router(request)


def main(request: Request):
    return router(request)
