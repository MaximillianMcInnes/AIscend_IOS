from __future__ import annotations

import copy
from uuid import uuid4

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from backend.revenuecat_webhook import RevenueCatEvent, process_event, router
from backend.tests.fakes import FakeDB, atomic_transactional


NOW = 1_800_000_000_000
DAY = 86_400_000


@pytest.fixture(autouse=True)
def transactional(monkeypatch):
    monkeypatch.setattr("backend.revenuecat_webhook.firestore.transactional", atomic_transactional)


def make_event(type, **overrides) -> RevenueCatEvent:
    values = {
        "id": f"evt-{uuid4()}",
        "type": type,
        "event_timestamp_ms": NOW,
        "app_user_id": "uid1",
        "original_app_user_id": "uid1",
        "aliases": ["uid1"],
        "product_id": "AIscend_Pro_Monthly",
        "entitlement_ids": ["aiscend_pro"],
        "store": "APP_STORE",
        "environment": "PRODUCTION",
        "original_transaction_id": "otid1",
        "transaction_id": "t1",
        "expiration_at_ms": NOW + 30 * DAY,
        "period_type": "NORMAL",
    }
    values.update(overrides)
    return RevenueCatEvent(**values)


def seed(db, uid, data):
    db.collection("Users").document(uid).set(data)


def user(db, uid):
    return db.docs[("Users", uid)]


def test_initial_purchase_grants_apple_premium_and_activation_quotas_to_free_user():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Free"})
    event = make_event("INITIAL_PURCHASE")

    process_event(event, db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Paid"
    assert saved["subscriptionSource"] == "apple"
    assert saved["entitlements"]["premium"] is True
    assert saved["premiumProductID"] == event.product_id
    assert saved["billing"]["currentPeriodEnd"] == event.expiration_at_ms
    assert saved["billing"]["plan"] == "monthly"
    assert saved["scansLeft"] == 10
    assert saved["monthlyChatsLeft"] == 999
    assert saved["revenueCat"]["lastEventId"] == event.id


def test_renewal_updates_period_without_topping_up_existing_paid_user():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple", "scansLeft": 3})
    event = make_event("RENEWAL", expiration_at_ms=NOW + 60 * DAY)

    process_event(event, db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Paid"
    assert saved["billing"]["currentPeriodEnd"] == NOW + 60 * DAY
    assert saved["scansLeft"] == 3


def test_product_change_records_new_product_id_and_keeps_user_paid():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})
    event = make_event("PRODUCT_CHANGE", new_product_id="AIscend_Pro_Yearly")

    process_event(event, db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Paid"
    assert saved["revenueCat"]["newProductId"] == "AIscend_Pro_Yearly"


def test_cancellation_with_future_expiration_preserves_access_until_period_end():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})

    process_event(make_event("CANCELLATION"), db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Paid"
    assert saved["billing"]["status"] == "cancelled"


def test_customer_support_cancellation_after_expiration_revokes_as_refund():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})
    event = make_event("CANCELLATION", cancel_reason="CUSTOMER_SUPPORT", expiration_at_ms=NOW - 1_000)

    process_event(event, db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Free"
    assert saved["billing"]["status"] == "refunded"


def test_uncancellation_after_cancellation_restores_active_status():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})
    process_event(make_event("CANCELLATION"), db, now_ms=NOW)
    event = make_event("UNCANCELLATION", event_timestamp_ms=NOW + 1)

    process_event(event, db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Paid"
    assert saved["billing"]["status"] == "active"


def test_expiration_revokes_matching_paid_apple_subscription():
    db = FakeDB()
    seed(
        db,
        "uid1",
        {
            "subscription": "Paid",
            "subscriptionSource": "apple",
            "revenueCat": {"originalTransactionId": "otid1"},
        },
    )

    process_event(make_event("EXPIRATION"), db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Free"
    assert saved["entitlements"]["premium"] is False
    assert saved["billing"]["status"] == "expired"


def test_billing_issue_with_grace_period_keeps_access_through_later_end_date():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})
    grace = NOW + 3 * DAY
    event = make_event("BILLING_ISSUE", grace_period_expiration_at_ms=grace, expiration_at_ms=NOW + DAY)

    process_event(event, db, now_ms=NOW)

    saved = user(db, "uid1")
    assert saved["subscription"] == "Paid"
    assert saved["billing"]["status"] == "grace_period"
    assert saved["billing"]["grace"] is True
    assert saved["billing"]["currentPeriodEnd"] == max(grace, event.expiration_at_ms)


def test_billing_issue_without_grace_is_noted_without_revoking_access():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})
    event = make_event("BILLING_ISSUE", grace_period_expiration_at_ms=None)

    result = process_event(event, db, now_ms=NOW)

    assert user(db, "uid1")["subscription"] == "Paid"
    assert result["outcomes"]["uid1"] == "billing_issue_noted"
    assert user(db, "uid1")["revenueCat"]["lastEventType"] == "BILLING_ISSUE"


def test_transfer_revokes_old_account_and_grants_known_subscription_to_new_account():
    db = FakeDB()
    seed(
        db,
        "old",
        {
            "subscription": "Paid",
            "subscriptionSource": "apple",
            "revenueCat": {
                "productId": "AIscend_Pro_Yearly",
                "originalTransactionId": "otid1",
                "expirationAtMs": NOW + 10 * DAY,
                "lastEventAtMs": NOW - DAY,
            },
        },
    )
    seed(db, "new", {"subscription": "Free"})
    event = make_event(
        "TRANSFER",
        transferred_from=["old"],
        transferred_to=["new"],
        entitlement_ids=None,
        product_id=None,
        expiration_at_ms=None,
        app_user_id=None,
    )

    process_event(event, db, now_ms=NOW)

    old = user(db, "old")
    new = user(db, "new")
    assert old["subscription"] == "Free"
    assert old["billing"]["status"] == "transferred"
    assert old["subscriptionTransferredTo"] == "new"
    assert new["subscription"] == "Paid"
    assert new["premiumProductID"] == "AIscend_Pro_Yearly"
    assert new["billing"]["currentPeriodEnd"] == NOW + 10 * DAY


def test_transfer_without_known_revenuecat_state_leaves_both_users_unchanged():
    db = FakeDB()
    seed(db, "old", {"subscription": "Paid", "subscriptionSource": "apple"})
    seed(db, "new", {"subscription": "Free"})
    before = copy.deepcopy({"old": user(db, "old"), "new": user(db, "new")})
    event = make_event("TRANSFER", transferred_from=["old"], transferred_to=["new"])

    process_event(event, db, now_ms=NOW)

    assert user(db, "old") == before["old"]
    assert user(db, "new") == before["new"]


@pytest.mark.parametrize(
    "event_type",
    [
        "INITIAL_PURCHASE",
        "RENEWAL",
        "PRODUCT_CHANGE",
        "CANCELLATION",
        "UNCANCELLATION",
        "EXPIRATION",
        "BILLING_ISSUE",
        "TRANSFER",
    ],
)
def test_stripe_subscription_is_never_changed_by_revenuecat_event(event_type):
    db = FakeDB()
    original = {"subscription": "Paid", "stripeSubscriptionId": "sub_123"}
    seed(db, "uid1", original)
    event = make_event(event_type)
    if event_type == "TRANSFER":
        event = make_event("TRANSFER", transferred_from=["uid1"], transferred_to=["uid1"])
    before = copy.deepcopy(user(db, "uid1"))

    process_event(event, db, now_ms=NOW)

    assert user(db, "uid1") == before


def test_lifetime_premium_user_is_unchanged_by_expiration():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple", "lifetimePremium": True})
    before = copy.deepcopy(user(db, "uid1"))

    process_event(make_event("EXPIRATION"), db, now_ms=NOW)

    assert user(db, "uid1") == before


def test_expiration_skips_downgrade_when_another_apple_subscription_is_active():
    db = FakeDB()
    seed(
        db,
        "uid1",
        {
            "subscription": "Paid",
            "subscriptionSource": "apple",
            "apple": {"originalTransactionId": "otherOtid", "expiresDate": NOW + 5 * DAY},
        },
    )
    before = copy.deepcopy(user(db, "uid1"))

    result = process_event(make_event("EXPIRATION"), db, now_ms=NOW)

    assert user(db, "uid1") == before
    assert result["outcomes"]["uid1"] == "skipped_other_active_subscription"


def test_expiration_does_not_downgrade_other_premium_sources():
    no_source_db = FakeDB()
    seed(no_source_db, "uid1", {"subscription": "Paid"})
    no_source_before = copy.deepcopy(user(no_source_db, "uid1"))

    process_event(make_event("EXPIRATION"), no_source_db, now_ms=NOW)

    assert user(no_source_db, "uid1") == no_source_before

    referral_db = FakeDB()
    seed(referral_db, "uid1", {"subscription": "referralPremium", "premiumUntil": NOW + 5 * DAY})
    referral_before = copy.deepcopy(user(referral_db, "uid1"))

    process_event(make_event("EXPIRATION"), referral_db, now_ms=NOW)

    assert user(referral_db, "uid1") == referral_before


def test_duplicate_initial_purchase_is_idempotent_and_does_not_restore_quota():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Free"})
    event = make_event("INITIAL_PURCHASE")
    process_event(event, db, now_ms=NOW)
    user(db, "uid1")["scansLeft"] = 1

    result = process_event(event, db, now_ms=NOW)

    assert result == {"ok": True, "duplicate": True}
    assert user(db, "uid1")["scansLeft"] == 1
    assert ("_revenuecat_events", event.id) in db.docs


def test_older_expiration_after_renewal_is_stale_and_keeps_user_paid():
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Paid", "subscriptionSource": "apple"})
    process_event(make_event("RENEWAL", event_timestamp_ms=NOW), db, now_ms=NOW)

    result = process_event(make_event("EXPIRATION", event_timestamp_ms=NOW - 5_000), db, now_ms=NOW)

    assert user(db, "uid1")["subscription"] == "Paid"
    assert result["outcomes"]["uid1"] == "stale"


def test_anonymous_ids_are_unmatched_unless_a_seeded_non_anonymous_alias_exists():
    unmatched_db = FakeDB()
    anonymous = "$RCAnonymousID:abc"
    unmatched_event = make_event(
        "INITIAL_PURCHASE",
        app_user_id=anonymous,
        original_app_user_id=anonymous,
        aliases=[anonymous],
    )

    result = process_event(unmatched_event, unmatched_db, now_ms=NOW)

    assert result["outcomes"] == {"unmatched": "user_not_found"}
    assert not any(path[0] == "Users" for path in unmatched_db.docs)

    aliased_db = FakeDB()
    seed(aliased_db, "uid1", {"subscription": "Free"})
    aliased_event = make_event(
        "INITIAL_PURCHASE",
        app_user_id=anonymous,
        original_app_user_id=anonymous,
        aliases=[anonymous, "uid1"],
    )

    process_event(aliased_event, aliased_db, now_ms=NOW)

    assert user(aliased_db, "uid1")["subscription"] == "Paid"


@pytest.mark.parametrize(
    "overrides",
    [
        {"type": "TEST"},
        {"type": "INITIAL_PURCHASE", "store": "STRIPE"},
        {"type": "INITIAL_PURCHASE", "store": "TEST_STORE"},
        {"type": "INITIAL_PURCHASE", "entitlement_ids": ["other"]},
    ],
)
def test_ignored_event_returns_reason_without_any_database_writes(overrides):
    db = FakeDB()
    event_type = overrides.pop("type")
    event = make_event(event_type, **overrides)

    result = process_event(event, db, now_ms=NOW)

    assert "ignored" in result
    assert db.docs == {}


def webhook_client(monkeypatch, db, secret="s3cret"):
    app = FastAPI()
    app.include_router(router)
    monkeypatch.setattr("backend.revenuecat_webhook._db", lambda: db)
    if secret is None:
        monkeypatch.delenv("REVENUECAT_WEBHOOK_AUTH", raising=False)
    else:
        monkeypatch.setenv("REVENUECAT_WEBHOOK_AUTH", secret)
    return TestClient(app)


def webhook_body(event=None):
    return {"api_version": "1.0", "event": (event or make_event("INITIAL_PURCHASE")).model_dump()}


@pytest.mark.parametrize("authorization", [None, "wrong"])
def test_missing_or_wrong_http_authorization_returns_401_without_writes(monkeypatch, authorization):
    db = FakeDB()
    client = webhook_client(monkeypatch, db)
    headers = {} if authorization is None else {"Authorization": authorization}

    response = client.post("/api/revenuecat/webhook", json=webhook_body(), headers=headers)

    assert response.status_code == 401
    assert db.docs == {}


def test_unset_http_auth_secret_returns_503_even_when_header_is_present(monkeypatch):
    db = FakeDB()
    client = webhook_client(monkeypatch, db, secret=None)

    response = client.post("/api/revenuecat/webhook", json=webhook_body(), headers={"Authorization": "anything"})

    assert response.status_code == 503
    assert db.docs == {}


@pytest.mark.parametrize("authorization", ["s3cret", "Bearer s3cret"])
def test_valid_plain_or_bearer_http_authorization_grants_premium(monkeypatch, authorization):
    db = FakeDB()
    seed(db, "uid1", {"subscription": "Free"})
    client = webhook_client(monkeypatch, db)

    response = client.post(
        "/api/revenuecat/webhook",
        json=webhook_body(),
        headers={"Authorization": authorization},
    )

    assert response.status_code == 200
    assert user(db, "uid1")["subscription"] == "Paid"


def test_http_validation_returns_422_after_auth_and_authentication_runs_first(monkeypatch):
    db = FakeDB()
    client = webhook_client(monkeypatch, db)

    bad_shape = client.post(
        "/api/revenuecat/webhook",
        json={"event": {"type": "RENEWAL"}},
        headers={"Authorization": "s3cret"},
    )
    non_json = client.post(
        "/api/revenuecat/webhook",
        content="not-json",
        headers={"Authorization": "s3cret", "Content-Type": "text/plain"},
    )
    bad_auth_bad_shape = client.post(
        "/api/revenuecat/webhook",
        json={"event": {"type": "RENEWAL"}},
        headers={"Authorization": "wrong"},
    )
    slash_body = webhook_body()
    slash_body["event"]["id"] = "invalid/id"
    slash_id = client.post(
        "/api/revenuecat/webhook",
        json=slash_body,
        headers={"Authorization": "s3cret"},
    )

    assert bad_shape.status_code == 422
    assert non_json.status_code == 422
    assert bad_auth_bad_shape.status_code == 401
    assert slash_id.status_code == 422


def test_transfer_of_a_real_subscription_never_touches_a_stripe_destination():
    db = FakeDB()
    seed(db, "old", {"subscription": "Paid", "subscriptionSource": "apple", "revenueCat": {
        "productId": "AIscend_Pro_Yearly", "originalTransactionId": "otid1", "expirationAtMs": NOW + 10 * DAY}})
    seed(db, "web", {"subscription": "Paid", "stripeSubscriptionId": "sub_123"})
    before = copy.deepcopy(user(db, "web"))

    result = process_event(make_event("TRANSFER", transferred_from=["old"], transferred_to=["web"], app_user_id=None,
                                      entitlement_ids=None, product_id=None, expiration_at_ms=None), db, now_ms=NOW)

    assert result["outcomes"]["web"] == "skipped_web_or_lifetime"
    assert user(db, "web") == before
