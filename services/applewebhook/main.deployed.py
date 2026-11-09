# requirements.txt:
# app-store-server-library
# firebase-admin
# google-cloud-firestore

import os
import time
from typing import Optional, Dict, Any

import firebase_admin
from firebase_admin import auth as firebase_auth
from flask import Request, abort, jsonify
from google.cloud import firestore

from appstoreserverlibrary.signed_data_verifier import (
    SignedDataVerifier,
    VerificationException,
)
from appstoreserverlibrary.models.Environment import Environment


db = firestore.Client()

if not firebase_admin._apps:
    firebase_admin.initialize_app()


APPLE_BUNDLE_ID = os.environ.get("APPLE_BUNDLE_ID", "uk.co.aiscend.AIscend")
APPLE_APPLE_ID = os.environ.get("APPLE_APPLE_ID", "")
APPLE_ENVIRONMENT = os.environ.get("APPLE_ENVIRONMENT", "SANDBOX").upper()

APPLE_WEEKLY_PRODUCT_ID = os.environ.get("APPLE_WEEKLY_PRODUCT_ID", "AIscend_Weekly_Yearly")
APPLE_MONTHLY_PRODUCT_ID = os.environ.get("APPLE_MONTHLY_PRODUCT_ID", "AIscend_Pro_Monthly")
APPLE_YEARLY_PRODUCT_ID = os.environ.get("APPLE_YEARLY_PRODUCT_ID", "AIscend_Pro_Yearly")

VALID_APPLE_PRODUCTS = {
    APPLE_WEEKLY_PRODUCT_ID,
    APPLE_MONTHLY_PRODUCT_ID,
    APPLE_YEARLY_PRODUCT_ID,
}

GRANT_SCANS_ON_ACTIVATION = 10
GRANT_CHATS_ON_ACTIVATION = 999


def apple_environment():
    return Environment.PRODUCTION if APPLE_ENVIRONMENT == "PRODUCTION" else Environment.SANDBOX

def apple_root_certificates():
    """
    Load Apple Root CA - G3.

    The Apple Python App Store Server Library expects DER/ASN.1 bytes,
    not raw PEM text.
    """

    cert_path = os.path.join(os.path.dirname(__file__), "AppleRootCA-G3.pem")

    if os.path.exists(cert_path):
        with open(cert_path, "rb") as f:
            pem_bytes = f.read()

        from cryptography import x509
        from cryptography.hazmat.primitives import serialization

        cert = x509.load_pem_x509_certificate(pem_bytes)
        return [cert.public_bytes(serialization.Encoding.DER)]

    pem = os.environ.get("APPLE_ROOT_CERT_PEM", "").replace("\\n", "\n").strip()

    if not pem:
        raise RuntimeError("Missing AppleRootCA-G3.pem and missing APPLE_ROOT_CERT_PEM")

    from cryptography import x509
    from cryptography.hazmat.primitives import serialization

    certs = []
    chunks = pem.split("-----END CERTIFICATE-----")

    for chunk in chunks:
        chunk = chunk.strip()
        if chunk:
            cert_pem = (chunk + "\n-----END CERTIFICATE-----").encode("utf-8")
            cert = x509.load_pem_x509_certificate(cert_pem)
            certs.append(cert.public_bytes(serialization.Encoding.DER))

    return certs

def apple_verifier():
    # Apple appAppleId should only be passed for PRODUCTION.
    # For SANDBOX, it should be None.
    app_apple_id = int(APPLE_APPLE_ID) if APPLE_ENVIRONMENT == "PRODUCTION" and APPLE_APPLE_ID else None

    return SignedDataVerifier(
        apple_root_certificates(),
        True,
        apple_environment(),
        APPLE_BUNDLE_ID,
        app_apple_id,
    )


def obj_to_dict(obj) -> Dict[str, Any]:
    if obj is None:
        return {}

    if isinstance(obj, dict):
        return obj

    if hasattr(obj, "raw_data") and isinstance(obj.raw_data, dict):
        return obj.raw_data

    result = {}

    field_map = {
        "productId": ["productId", "product_id"],
        "transactionId": ["transactionId", "transaction_id"],
        "originalTransactionId": ["originalTransactionId", "original_transaction_id"],
        "bundleId": ["bundleId", "bundle_id"],
        "environment": ["environment"],
        "expiresDate": ["expiresDate", "expires_date"],
        "purchaseDate": ["purchaseDate", "purchase_date"],
        "revocationDate": ["revocationDate", "revocation_date"],
        "webOrderLineItemId": ["webOrderLineItemId", "web_order_line_item_id"],
        "subscriptionGroupIdentifier": ["subscriptionGroupIdentifier", "subscription_group_identifier"],
        "type": ["type"],
        "inAppOwnershipType": ["inAppOwnershipType", "in_app_ownership_type"],
        "signedDate": ["signedDate", "signed_date"],
    }

    for output_key, possible_attrs in field_map.items():
        for attr in possible_attrs:
            if hasattr(obj, attr):
                value = getattr(obj, attr)
                if value is not None:
                    result[output_key] = value
                    break

    # Handle enum-like objects
    for key, value in list(result.items()):
        if hasattr(value, "value"):
            result[key] = value.value

    return result


def get_uid_from_auth_header(request: Request) -> str:
    header = request.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        abort(401)

    token = header.replace("Bearer ", "", 1).strip()
    decoded = firebase_auth.verify_id_token(token)
    return decoded["uid"]


def apple_plan(product_id: Optional[str]) -> Optional[str]:
    if product_id == APPLE_WEEKLY_PRODUCT_ID:
        return "weekly"
    if product_id == APPLE_MONTHLY_PRODUCT_ID:
        return "monthly"
    if product_id == APPLE_YEARLY_PRODUCT_ID:
        return "yearly"
    return None


def ms_is_active(expires_ms: Optional[int]) -> bool:
    if not expires_ms:
        return False

    return int(expires_ms) > int(time.time() * 1000)


def set_apple_paid(
    user_ref,
    *,
    uid: str,
    transaction: Dict[str, Any],
    renewal: Optional[Dict[str, Any]] = None,
    notification_type: Optional[str] = None,
    subtype: Optional[str] = None,
):
    product_id = transaction.get("productId")
    expires_ms = transaction.get("expiresDate")
    original_transaction_id = transaction.get("originalTransactionId")
    transaction_id = transaction.get("transactionId")

    user_ref.set(
        {
            "subscription": "Paid",
            "subscriptionSource": "apple",
            "entitlements": {
                "premium": True,
                "chatUnlimited": True,
                "advancedScans": True,
            },
            "apple": {
                "productId": product_id,
                "plan": apple_plan(product_id),
                "transactionId": transaction_id,
                "originalTransactionId": original_transaction_id,
                "expiresDate": expires_ms,
                "notificationType": notification_type,
                "subtype": subtype,
                "renewal": renewal or {},
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            "billing": {
                "provider": "apple",
                "status": "active",
                "plan": apple_plan(product_id),
                "currentPeriodEnd": expires_ms or 0,
                "grace": False,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            "scansLeft": GRANT_SCANS_ON_ACTIVATION,
            "monthlyChatsLeft": GRANT_CHATS_ON_ACTIVATION,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )

    if original_transaction_id:
        db.collection("_apple_transactions").document(str(original_transaction_id)).set(
            {
                "uid": uid,
                "productId": product_id,
                "transactionId": transaction_id,
                "originalTransactionId": original_transaction_id,
                "expiresDate": expires_ms,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            merge=True,
        )


def set_apple_free(
    user_ref,
    *,
    transaction: Dict[str, Any],
    status: str,
    notification_type: Optional[str] = None,
    subtype: Optional[str] = None,
):
    product_id = transaction.get("productId")
    expires_ms = transaction.get("expiresDate")

    user_ref.set(
        {
            "subscription": "Free",
            "entitlements": {
                "premium": False,
                "chatUnlimited": False,
                "advancedScans": False,
            },
            "apple": {
                "productId": product_id,
                "plan": apple_plan(product_id),
                "transactionId": transaction.get("transactionId"),
                "originalTransactionId": transaction.get("originalTransactionId"),
                "expiresDate": expires_ms,
                "notificationType": notification_type,
                "subtype": subtype,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            "billing": {
                "provider": "apple",
                "status": status,
                "plan": apple_plan(product_id),
                "currentPeriodEnd": expires_ms or 0,
                "grace": False,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )


def find_user_ref_for_apple_transaction(transaction: Dict[str, Any]):
    original_transaction_id = transaction.get("originalTransactionId")
    if not original_transaction_id:
        return None, None

    mapping = db.collection("_apple_transactions").document(str(original_transaction_id)).get()
    if not mapping.exists:
        return None, None

    uid = (mapping.to_dict() or {}).get("uid")
    if not uid:
        return None, None

    return uid, db.collection("Users").document(uid)


def already_handled_apple_event(notification_uuid: Optional[str]) -> bool:
    if not notification_uuid:
        return False

    ref = db.collection("_apple_events").document(notification_uuid)
    snap = ref.get()

    if snap.exists:
        return True

    ref.set({"seenAt": firestore.SERVER_TIMESTAMP})
    return False




def verify_apple_subscription(request: Request):
    if request.method != "POST":
        abort(405)

    print("[apple verify] request started")
    print("[apple verify] environment:", APPLE_ENVIRONMENT)
    print("[apple verify] bundle:", APPLE_BUNDLE_ID)
    print("[apple verify] valid products:", list(VALID_APPLE_PRODUCTS))
    print("[apple verify] content type:", request.headers.get("Content-Type"))
    print("[apple verify] user agent:", request.headers.get("User-Agent"))

    try:
        uid = get_uid_from_auth_header(request)
        print("[apple verify] firebase uid:", uid)
    except Exception as e:
        print("[apple verify] auth failed:", str(e))
        return jsonify({
            "ok": False,
            "error": "firebase_auth_failed",
            "details": str(e),
        }), 401

    body = request.get_json(silent=True) or {}
    print("[apple verify] body keys:", list(body.keys()))

    signed_transaction = body.get("signedTransactionInfo")

    if not signed_transaction:
        print("[apple verify] missing signedTransactionInfo")
        return jsonify({
            "ok": False,
            "error": "missing_signedTransactionInfo",
        }), 400

    print("[apple verify] signedTransactionInfo length:", len(signed_transaction))
    print("[apple verify] signedTransactionInfo dots:", signed_transaction.count("."))
    print("[apple verify] signedTransactionInfo prefix:", signed_transaction[:40])

    try:
        verifier = apple_verifier()
        decoded_transaction = verifier.verify_and_decode_signed_transaction(signed_transaction)
        transaction = obj_to_dict(decoded_transaction)

        print("[apple verify] decoded transaction:", {
            "productId": transaction.get("productId"),
            "transactionId": transaction.get("transactionId"),
            "originalTransactionId": transaction.get("originalTransactionId"),
            "bundleId": transaction.get("bundleId"),
            "environment": transaction.get("environment"),
            "expiresDate": transaction.get("expiresDate"),
            "purchaseDate": transaction.get("purchaseDate"),
            "revocationDate": transaction.get("revocationDate"),
        })

    except VerificationException as e:
        print("[apple verify] verification failed:", str(e))
        return jsonify({
            "ok": False,
            "error": "apple_verification_failed",
            "details": str(e),
            "environment": APPLE_ENVIRONMENT,
        }), 400

    except Exception as e:
        print("[apple verify] error:", str(e))
        return jsonify({
            "ok": False,
            "error": "server_error",
            "details": str(e),
            "environment": APPLE_ENVIRONMENT,
        }), 500

    product_id = transaction.get("productId")
    print("[apple verify] product_id:", product_id)

    if product_id not in VALID_APPLE_PRODUCTS:
        print("[apple verify] invalid product:", product_id)
        return jsonify({
            "ok": False,
            "error": "invalid_product",
            "productId": product_id,
            "validProducts": list(VALID_APPLE_PRODUCTS),
        }), 400

    expires_ms = transaction.get("expiresDate")
    active = ms_is_active(expires_ms)
    print("[apple verify] expires_ms:", expires_ms)
    print("[apple verify] active:", active)

    user_ref = db.collection("Users").document(uid)

    if active:
        print("[apple verify] setting user paid:", uid)

        set_apple_paid(
            user_ref,
            uid=uid,
            transaction=transaction,
            notification_type="CLIENT_VERIFY",
        )

        print("[apple verify] success premium true:", uid)

        return jsonify({
            "ok": True,
            "premium": True,
            "productId": product_id,
            "environment": APPLE_ENVIRONMENT,
        })

    print("[apple verify] transaction expired, setting free:", uid)

    set_apple_free(
        user_ref,
        transaction=transaction,
        status="expired",
        notification_type="CLIENT_VERIFY",
    )

    return jsonify({
        "ok": True,
        "premium": False,
        "reason": "expired",
        "productId": product_id,
        "expiresDate": expires_ms,
        "environment": APPLE_ENVIRONMENT,
    })

def apple_webhook(request: Request):
    if request.method != "POST":
        abort(405)

    body = request.get_json(silent=True) or {}
    signed_payload = body.get("signedPayload")

    if not signed_payload:
        return jsonify({
            "ok": False,
            "error": "missing_signedPayload",
        }), 400

    try:
        verifier = apple_verifier()
        notification = verifier.verify_and_decode_notification(signed_payload)
        notification_dict = obj_to_dict(notification)

    except VerificationException as e:
        print("[apple webhook] verification failed:", str(e))
        return jsonify({
            "ok": False,
            "error": "apple_notification_verification_failed",
            "details": str(e),
            "environment": APPLE_ENVIRONMENT,
        }), 400

    except Exception as e:
        print("[apple webhook] error:", str(e))
        return jsonify({
            "ok": False,
            "error": "server_error",
            "details": str(e),
            "environment": APPLE_ENVIRONMENT,
        }), 500

    notification_uuid = notification_dict.get("notificationUUID")
    notification_type = notification_dict.get("notificationType")
    subtype = notification_dict.get("subtype")

    if already_handled_apple_event(notification_uuid):
        return jsonify({
            "ok": True,
            "duplicate": True,
        })

    data = notification_dict.get("data") or {}
    signed_transaction_info = data.get("signedTransactionInfo")
    signed_renewal_info = data.get("signedRenewalInfo")

    if not signed_transaction_info:
        return jsonify({
            "ok": True,
            "ignored": "no_transaction",
        })

    try:
        transaction = obj_to_dict(
            verifier.verify_and_decode_signed_transaction(signed_transaction_info)
        )

        renewal = (
            obj_to_dict(verifier.verify_and_decode_renewal_info(signed_renewal_info))
            if signed_renewal_info
            else {}
        )

    except VerificationException as e:
        print("[apple webhook] nested signed data failed:", str(e))
        return jsonify({
            "ok": False,
            "error": "nested_signed_data_failed",
            "details": str(e),
            "environment": APPLE_ENVIRONMENT,
        }), 400

    product_id = transaction.get("productId")

    if product_id not in VALID_APPLE_PRODUCTS:
        return jsonify({
            "ok": True,
            "ignored": "different_product",
            "productId": product_id,
            "validProducts": list(VALID_APPLE_PRODUCTS),
        })

    uid, user_ref = find_user_ref_for_apple_transaction(transaction)

    if user_ref is None:
        print("[apple webhook] no user mapping for originalTransactionId:", transaction.get("originalTransactionId"))
        return jsonify({
            "ok": True,
            "note": "user_not_found_for_original_transaction",
        })

    paid_notifications = {
        "SUBSCRIBED",
        "DID_RENEW",
        "DID_CHANGE_RENEWAL_PREF",
        "DID_CHANGE_RENEWAL_STATUS",
        "OFFER_REDEEMED",
    }

    free_notifications = {
        "EXPIRED",
        "REFUND",
        "REVOKE",
        "DID_FAIL_TO_RENEW",
    }

    if notification_type in paid_notifications and ms_is_active(transaction.get("expiresDate")):
        set_apple_paid(
            user_ref,
            uid=uid,
            transaction=transaction,
            renewal=renewal,
            notification_type=notification_type,
            subtype=subtype,
        )
        return jsonify({
            "ok": True,
            "premium": True,
            "type": notification_type,
        })

    if notification_type in free_notifications:
        set_apple_free(
            user_ref,
            transaction=transaction,
            status=notification_type.lower(),
            notification_type=notification_type,
            subtype=subtype,
        )
        return jsonify({
            "ok": True,
            "premium": False,
            "type": notification_type,
        })

    if ms_is_active(transaction.get("expiresDate")):
        set_apple_paid(
            user_ref,
            uid=uid,
            transaction=transaction,
            renewal=renewal,
            notification_type=notification_type,
            subtype=subtype,
        )
        return jsonify({
            "ok": True,
            "premium": True,
            "type": notification_type,
        })

    set_apple_free(
        user_ref,
        transaction=transaction,
        status="expired",
        notification_type=notification_type,
        subtype=subtype,
    )

    return jsonify({
        "ok": True,
        "premium": False,
        "type": notification_type,
    })


def router(request: Request):
    path = (request.path or "").rstrip("/")

    if path in ("", "/"):
        return jsonify({
            "ok": True,
            "service": "aiscend-apple-subscriptions",
            "environment": APPLE_ENVIRONMENT,
            "bundleId": APPLE_BUNDLE_ID,
            "validProducts": list(VALID_APPLE_PRODUCTS),
            "routes": {
                "apple_webhook": "/apple_webhook",
                "verify_apple_subscription": "/verify_apple_subscription",
            },
        }), 200

    if path == "/apple_webhook":
        return apple_webhook(request)

    if path == "/verify_apple_subscription":
        return verify_apple_subscription(request)

    return jsonify({
        "ok": False,
        "error": "route_not_found",
        "path": request.path,
    }), 404


# Use either entrypoint name.
# If Cloud Run target is "hello_http", this works.
def hello_http(request: Request):
    return router(request)


# If Cloud Run target is "main", this also works.
def main(request: Request):
    return router(request)