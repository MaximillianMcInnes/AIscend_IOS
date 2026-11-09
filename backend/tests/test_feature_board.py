from __future__ import annotations

from datetime import UTC, datetime, timedelta

import pytest

from backend.feature_board_service import FeatureBoardError, FeatureBoardService, RATE_LIMIT_MAX_PER_WINDOW
from backend.tests.fakes import FakeDB, atomic_transactional


@pytest.fixture(autouse=True)
def transactional(monkeypatch):
    monkeypatch.setattr("backend.feature_board_service.firestore.transactional", atomic_transactional)


def test_created_request_is_under_review_and_visible_in_listing():
    db = FakeDB()
    now = datetime(2026, 8, 30, 12, tzinfo=UTC)
    service = FeatureBoardService(db=db, now=lambda: now)

    created = service.create_request("owner", "Owner", "Add dark mode", "Please add a dark theme option.", "feature")

    assert created["status"] == "underReview"
    assert created["voteCount"] == 0
    listing = service.list_requests(viewer_uid="owner", status=None, sort="new", limit=10)
    assert [item["id"] for item in listing] == [created["id"]]
    assert listing[0]["isOwnRequest"] is True


def test_obviously_spammy_content_is_rejected_before_it_becomes_visible():
    db = FakeDB()
    service = FeatureBoardService(db=db, now=lambda: datetime(2026, 8, 30, tzinfo=UTC))

    with pytest.raises(FeatureBoardError, match="content_not_allowed"):
        service.create_request("owner", "Owner", "Check this out", "visit http://spam.example for free stuff", "feature")


def test_creation_is_rate_limited_per_rolling_window():
    db = FakeDB()
    clock = [datetime(2026, 8, 30, tzinfo=UTC)]
    service = FeatureBoardService(db=db, now=lambda: clock[0])

    for index in range(RATE_LIMIT_MAX_PER_WINDOW):
        service.create_request("owner", "Owner", f"Idea number {index}", "A reasonably long description here.", "feature")

    with pytest.raises(FeatureBoardError, match="rate_limited"):
        service.create_request("owner", "Owner", "One too many", "A reasonably long description here.", "feature")

    clock[0] += timedelta(hours=25)
    allowed_again = service.create_request("owner", "Owner", "After the window resets", "A reasonably long description here.", "feature")
    assert allowed_again["status"] == "underReview"


def test_voting_toggles_and_updates_the_public_vote_count():
    db = FakeDB()
    service = FeatureBoardService(db=db, now=lambda: datetime(2026, 8, 30, tzinfo=UTC))
    created = service.create_request("owner", "Owner", "Add widgets", "A home screen widget would be great.", "feature")

    upvoted = service.toggle_vote("voter", created["id"])
    assert upvoted["voteCount"] == 1
    assert upvoted["viewerHasVoted"] is True

    unvoted = service.toggle_vote("voter", created["id"])
    assert unvoted["voteCount"] == 0
    assert unvoted["viewerHasVoted"] is False


def test_reporting_is_limited_to_once_per_user_and_surfaces_in_the_moderation_queue():
    db = FakeDB()
    service = FeatureBoardService(db=db, now=lambda: datetime(2026, 8, 30, tzinfo=UTC))
    created = service.create_request("owner", "Owner", "Add widgets", "A home screen widget would be great.", "feature")

    service.create_report("reporter", created["id"], "spam", "Looks like spam")
    with pytest.raises(FeatureBoardError, match="already_reported"):
        service.create_report("reporter", created["id"], "spam", None)

    queue = service.moderation_queue(limit=10)
    assert queue[0]["id"] == created["id"]
    assert queue[0]["reportCount"] == 1


def test_moderator_can_change_status_and_leave_a_note():
    db = FakeDB()
    service = FeatureBoardService(db=db, now=lambda: datetime(2026, 8, 30, tzinfo=UTC))
    created = service.create_request("owner", "Owner", "Add widgets", "A home screen widget would be great.", "feature")

    decided = service.moderate("admin-uid", created["id"], "planned", "Great idea, adding to the roadmap.")

    assert decided["status"] == "planned"
    assert decided["moderationNote"] == "Great idea, adding to the roadmap."


def test_author_can_only_delete_their_own_unvoted_pending_request():
    db = FakeDB()
    service = FeatureBoardService(db=db, now=lambda: datetime(2026, 8, 30, tzinfo=UTC))
    created = service.create_request("owner", "Owner", "Add widgets", "A home screen widget would be great.", "feature")

    with pytest.raises(FeatureBoardError, match="not_owned"):
        service.delete_request("someone-else", created["id"], is_admin=False)

    service.toggle_vote("voter", created["id"])
    with pytest.raises(FeatureBoardError, match="delete_not_allowed"):
        service.delete_request("owner", created["id"], is_admin=False)

    service.delete_request("owner", created["id"], is_admin=True)
    with pytest.raises(FeatureBoardError, match="request_not_found"):
        service.get_request("owner", created["id"])
