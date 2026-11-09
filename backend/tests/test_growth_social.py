from __future__ import annotations

from datetime import UTC, datetime, timedelta

import pytest

from backend.growth_social_service import CHALLENGES, PARTNERSHIPS, GrowthSocialError, GrowthSocialService
from backend.tests.fakes import FakeDB, atomic_transactional


@pytest.fixture(autouse=True)
def transactional(monkeypatch):
    monkeypatch.setattr("backend.growth_social_service.firestore.transactional", atomic_transactional)


def test_invite_acceptance_is_private_expiring_and_single_use():
    db = FakeDB()
    now = datetime(2026, 8, 30, 12, tzinfo=UTC)
    service = GrowthSocialService(db=db, now=lambda: now)
    invite = service.create_invite("owner", 24)

    partnership = service.accept_invite("partner", invite["code"])

    assert partnership["memberUserIds"] == ["owner", "partner"]
    assert partnership["permissionsByUserId"]["owner"]["consistency"] is False
    with pytest.raises(GrowthSocialError, match="already_used"):
        service.accept_invite("second", invite["code"])


def test_expired_invite_cannot_be_accepted():
    db = FakeDB()
    clock = [datetime(2026, 8, 30, 12, tzinfo=UTC)]
    service = GrowthSocialService(db=db, now=lambda: clock[0])
    invite = service.create_invite("owner", 1)
    clock[0] += timedelta(hours=2)

    with pytest.raises(GrowthSocialError, match="expired"):
        service.accept_invite("partner", invite["code"])


def test_encouragement_is_limited_to_one_sender_recipient_pair_each_day():
    db = FakeDB()
    now = datetime(2026, 8, 30, 12, tzinfo=UTC)
    service = GrowthSocialService(db=db, now=lambda: now)
    invite = service.create_invite("owner", 24)
    service.accept_invite("partner", invite["code"])

    first = service.send_encouragement("owner", "partner", "nice_work")

    assert first["recipientUserId"] == "partner"
    with pytest.raises(GrowthSocialError, match="rate_limited"):
        service.send_encouragement("owner", "partner", "keep_going")


def test_challenge_progress_is_idempotent_and_cooperative():
    db = FakeDB()
    now = datetime(2026, 8, 30, 12, tzinfo=UTC)
    service = GrowthSocialService(db=db, now=lambda: now)
    invite = service.create_invite("owner", 24)
    service.accept_invite("partner", invite["code"])
    challenge = service.create_challenge("owner", ["partner"], "Show up together", 1, "2026-08-24")
    for uid in ("owner", "partner"):
        db.collection("Users").document(uid).collection("growthActionCompletions").document("completion").set({
            "dateKey": "2026-08-30",
            "outcomeMetadata": {"isMeaningfulGrowthAction": "true"},
        })

    service.record_challenge_progress("owner", challenge["id"], "2026-08-30")
    repeated = service.record_challenge_progress("owner", challenge["id"], "2026-08-30")
    completed = service.record_challenge_progress("partner", challenge["id"], "2026-08-30")

    assert repeated["progressByUserId"]["owner"] == 1
    assert completed["completed"] is True
    stored = db.collection(CHALLENGES).document(challenge["id"]).get().to_dict()
    assert stored is not None


def test_block_ends_partnership_and_prevents_encouragement():
    db = FakeDB()
    service = GrowthSocialService(db=db, now=lambda: datetime(2026, 8, 30, 12, tzinfo=UTC))
    invite = service.create_invite("owner", 24)
    partnership = service.accept_invite("partner", invite["code"])

    service.block("owner", "partner")

    assert db.collection(PARTNERSHIPS).document(partnership["id"]).get().to_dict()["status"] == "ended"
    with pytest.raises(GrowthSocialError, match="not_allowed"):
        service.send_encouragement("partner", "owner", "keep_going")
