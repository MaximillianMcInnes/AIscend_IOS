"""Behaviour tests for the App Store subscription service.

Runs against the Firestore emulator with Apple's signature verification
stubbed (real JWS can only be produced by Apple):

    firebase emulators:exec --only firestore --project demo-aiscend \
      "python -m pytest services/applewebhook -q"
"""

from __future__ import annotations

import os
import time
from types import SimpleNamespace

import pytest

if not os.environ.get("FIRESTORE_EMULATOR_HOST"):
    pytest.skip("requires the Firestore emulator", allow_module_level=True)
os.environ.setdefault("GOOGLE_CLOUD_PROJECT", "demo-aiscend")

from flask import Flask  # noqa: E402
from appstoreserverlibrary.signed_data_verifier import VerificationException, VerificationStatus  # noqa: E402

import main  # noqa: E402

app = Flask(__name__)
DAY = 86_400_000
WEEKLY = "AIscend_Weekly_Yearly"


def ms(offset: int = 0) -> int:
    return int(time.time() * 1000) + offset


def transaction(otid="otid-1", expires=None, revoked=None, signed=None, product=WEEKLY):
    return SimpleNamespace(
        productId=product, transactionId=f"t-{otid}-{signed}", originalTransactionId=otid,
        expiresDate=expires if expires is not None else ms(7 * DAY), purchaseDate=ms(-DAY),
        revocationDate=revoked, signedDate=signed or ms(), environment="Production",
        inAppOwnershipType="PURCHASED",
    )


def renewal(grace=None):
    return SimpleNamespace(autoRenewStatus=1, autoRenewProductId=WEEKLY, isInBillingRetryPeriod=bool(grace),
                           gracePeriodExpiresDate=grace, expirationIntent=None)


def notification(event, tx, rn=None, subtype=None, uuid=None, signed=None):
    return SimpleNamespace(
        notificationType=event, rawNotificationType=event, subtype=subtype, rawSubtype=subtype,
        notificationUUID=uuid or f"n-{time.time_ns()}", signedDate=signed or ms(),
        data=SimpleNamespace(signedTransactionInfo=jws(tx), signedRenewalInfo=jws(rn) if rn else None),
    )


SIGNED: dict[str, SimpleNamespace] = {}


def jws(payload: SimpleNamespace) -> str:
    """Stands in for an Apple-signed JWS string."""
    token = f"jws-{len(SIGNED)}-{time.time_ns()}"
    SIGNED[token] = payload
    return token


@pytest.fixture(autouse=True)
def stubs(monkeypatch):
    def fake_verify(kind, signed):
        if signed in SIGNED:
            return SIGNED[signed], "Production"
        if signed == "sandbox-only":
            return transaction(otid="sandbox-otid"), "Sandbox"
        raise VerificationException(VerificationStatus.VERIFICATION_FAILURE)

    monkeypatch.setattr(main, "verify_signed", fake_verify)
    monkeypatch.setattr(main.firebase_auth, "verify_id_token", lambda token: {"uid": token})
    for collection in ("Users", "_apple_transactions", "_apple_events"):
        for doc in main.db().collection(collection).stream():
            doc.reference.delete()


def user(uid):
    return main.db().collection("Users").document(uid).get().to_dict() or {}


def verify(uid, signed):
    payload = {"signedTransactionInfo": signed}
    with app.test_request_context("/verify_apple_subscription", method="POST", json=payload,
                                  headers={"Authorization": f"Bearer {uid}"}):
        from flask import request
        response = main.router(request)
    response = response[0] if isinstance(response, tuple) else response
    return response.get_json()


def webhook(note):
    with app.test_request_context("/apple_webhook", method="POST", json={"signedPayload": "x"}):
        from flask import request
        original = main.verify_signed

        def with_note(kind, signed):
            return (note, "Production") if kind == "notification" else original(kind, signed)

        main.verify_signed = with_note
        try:
            response = main.router(request)
        finally:
            main.verify_signed = original
    response = response[0] if isinstance(response, tuple) else response
    return response.get_json()


def test_client_verify_grants_premium_and_maps_subscription():
    body = verify("alice", jws(transaction()))
    assert body["premium"] is True
    data = user("alice")
    assert data["subscription"] == "Paid" and data["billing"]["status"] == "active"
    mapping = main.mapping_ref("otid-1").get().to_dict()
    assert mapping["uid"] == "alice"


def test_sandbox_transactions_are_accepted_for_app_review():
    body = verify("reviewer", "sandbox-only")
    assert body["premium"] is True and body["environment"] == "Sandbox"


def test_invalid_signature_is_rejected_without_details():
    body = verify("mallory", "forged")
    assert body == {"ok": False, "error": "apple_verification_failed"}
    assert user("mallory") == {}


def test_revoked_transaction_never_grants_premium():
    body = verify("alice", jws(transaction(revoked=ms(-1000))))
    assert body["premium"] is False and body["reason"] == "revoked"
    assert user("alice").get("subscription") == "Free"


def test_second_account_takes_over_and_first_account_is_downgraded():
    verify("alice", jws(transaction(signed=ms(-5000))))
    verify("bob", jws(transaction(signed=ms())))
    assert user("bob")["subscription"] == "Paid"
    alice = user("alice")
    assert alice["subscription"] == "Free"
    assert alice["billing"]["status"] == "transferred"
    assert alice["subscriptionTransferredTo"] == "bob"
    assert main.mapping_ref("otid-1").get().to_dict()["uid"] == "bob"


def test_renewal_notification_extends_access():
    verify("alice", jws(transaction(signed=ms(-5000))))
    new_expiry = ms(14 * DAY)
    body = webhook(notification("DID_RENEW", transaction(expires=new_expiry, signed=ms())))
    assert body["premium"] is True
    assert user("alice")["apple"]["expiresDate"] == new_expiry


def test_refund_and_expiry_notifications_remove_access():
    verify("alice", jws(transaction(signed=ms(-5000))))
    body = webhook(notification("REFUND", transaction(revoked=ms(), signed=ms())))
    assert body["premium"] is False
    assert user("alice")["subscription"] == "Free"
    assert user("alice")["billing"]["status"] == "refund"


def test_grace_period_keeps_access_and_billing_retry_removes_it():
    verify("alice", jws(transaction(signed=ms(-9000))))
    lapsed = transaction(expires=ms(-DAY), signed=ms(-5000))
    body = webhook(notification("DID_FAIL_TO_RENEW", lapsed, renewal(grace=ms(3 * DAY)), subtype="GRACE_PERIOD"))
    assert body["premium"] is True
    assert user("alice")["billing"]["status"] == "grace_period"

    body = webhook(notification("DID_FAIL_TO_RENEW", transaction(expires=ms(-DAY), signed=ms()), renewal()))
    assert body["premium"] is False
    assert user("alice")["billing"]["status"] == "billing_retry"


def test_out_of_order_older_event_is_ignored():
    verify("alice", jws(transaction(signed=ms(-9000))))
    webhook(notification("EXPIRED", transaction(expires=ms(-DAY), signed=ms()), signed=ms()))
    body = webhook(notification("DID_RENEW", transaction(signed=ms(-5000)), signed=ms(-5000)))
    assert body["stale"] is True
    assert user("alice")["subscription"] == "Free"


def test_duplicate_notification_is_processed_once():
    verify("alice", jws(transaction(signed=ms(-9000))))
    note = notification("EXPIRED", transaction(expires=ms(-DAY), signed=ms()), uuid="same-uuid")
    assert webhook(note)["premium"] is False
    assert webhook(note) == {"ok": True, "duplicate": True}


def test_expiry_for_old_subscription_does_not_downgrade_web_subscriber():
    verify("alice", jws(transaction(signed=ms(-9000))))
    main.db().collection("Users").document("alice").set({"stripeSubscriptionId": "sub_1"}, merge=True)
    body = webhook(notification("EXPIRED", transaction(expires=ms(-DAY), signed=ms())))
    assert body["premium"] is False
    assert user("alice")["subscription"] == "Paid"


def test_notifications_for_unknown_subscriptions_are_acknowledged():
    body = webhook(notification("DID_RENEW", transaction(otid="never-verified")))
    assert body["note"] == "user_not_found_for_original_transaction"
