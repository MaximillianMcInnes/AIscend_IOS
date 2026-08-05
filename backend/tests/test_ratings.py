from __future__ import annotations

import hashlib
import io
import threading
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from fastapi import HTTPException
from google.cloud import firestore
from PIL import Image
from pydantic import ValidationError

from backend.ratings_config import CONFIG
from backend.ratings_engine import confidence_tier, elo_update, expected_score, integrity_assessment, k_factor, league_definitions, league_for_rating, leaderboard_projection, leaderboard_projections, select_pair
from backend.ratings_images import process_rating_image
from backend.ratings_models import InitiateRatingPhotoRequest, RatingPhotoSource
from backend.ratings_service import RatingsError, RatingsService, profile_defaults
from backend.tests.fakes import FakeBucket, FakeDB, atomic_transactional

ROOT = Path(__file__).resolve().parents[2]


def image_bytes(color=(180, 140, 120), exif=True) -> bytes:
    image = Image.new("RGB", (640, 640), color)
    for x in range(0, 640, 16):
        for y in range(0, 640, 16):
            image.putpixel((x, y), ((x * 3) % 255, (y * 5) % 255, ((x + y) * 7) % 255))
    metadata = Image.Exif()
    if exif: metadata[0x010E] = "private metadata"
    out = io.BytesIO(); image.save(out, "JPEG", quality=90, exif=metadata); return out.getvalue()


def detector(**overrides):
    values = {"faceCount": 1, "faceAreaRatio": .2, "blurScore": 100, "moderationDecision": "approved", "ageEligibility": "eligible", "faceBoundingBox": {"x": .2, "y": .1, "width": .5, "height": .6}}
    values.update(overrides)
    return lambda **kwargs: values


def submission(identifier, owner, rating=1500, comparisons=0, status="active", exposure=0, now=None):
    now = now or datetime.now(UTC)
    return {"id": identifier, "ownerUserId": owner, "status": status, "visibility": "public", "moderation": {"decision": "approved"}, "currentRating": rating, "completedComparisons": comparisons, "leaderboardEligible": comparisons >= 30, "lastComparedAt": now, "createdAt": now, "activatedAt": now, "recentExposureCount": exposure, "processedImageStoragePath": f"ratings/{owner}/{identifier}/n/processed.jpg", "thumbnailStoragePath": f"ratings/{owner}/{identifier}/n/thumbnail.jpg", "voterIds": [], "wins": 0, "losses": 0}


@pytest.fixture
def service(monkeypatch):
    monkeypatch.setattr("backend.ratings_service.firestore.transactional", atomic_transactional)
    return RatingsService(FakeDB(), FakeBucket())


def put(service, collection, identifier, data): service.db.collection(collection).document(identifier).set(data)


def comparison(service, identifier="c1", voter="voter", a="a", b="b", nonce="n" * 20, expires=None):
    put(service, "ratingComparisons", identifier, {"id": identifier, "voterUserId": voter, "submissionAId": a, "submissionBId": b, "issuedAt": datetime.now(UTC), "expiresAt": expires or datetime.now(UTC) + timedelta(minutes=2), "poolId": "global", "algorithmVersion": CONFIG.version, "status": "issued", "nonceHash": hashlib.sha256(nonce.encode()).hexdigest()})
    return nonce


def test_01_initial_rating_assignment(service):
    result = service.initiate_submission("u1", "public", "v1")
    stored = service.db.collection("ratingSubmissions").document(result["submissionId"]).get().to_dict()
    assert stored["currentRating"] == stored["provisionalRating"] == 1500 and stored["completedComparisons"] == 0


def test_02_expected_score_calculation():
    assert expected_score(1500, 1500) == .5
    assert expected_score(1600, 1400) == pytest.approx(.7597469)


def test_03_variable_k_factor_selection():
    assert [k_factor(x) for x in (0, 9, 10, 29, 30, 99, 100)] == [48, 48, 36, 36, 24, 24, 16]


def test_04_win_and_loss_updates():
    result = elo_update(1500, 1500, 0, 0, 1)
    assert result["afterA"] == 1524 and result["afterB"] == 1476


def test_05_atomic_contestant_updates(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob"))
    nonce = comparison(service)
    service.record_vote("voter", "c1", "a", False, nonce, "key-atomic")
    assert service.db.collection("ratingSubmissions").document("a").get().to_dict()["currentRating"] == 1524
    assert service.db.collection("ratingSubmissions").document("b").get().to_dict()["currentRating"] == 1476


def test_06_idempotent_vote_handling(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); nonce = comparison(service)
    first = service.record_vote("voter", "c1", "a", False, nonce, "same-key")
    second = service.record_vote("voter", "c1", "a", False, nonce, "same-key")
    assert first == second and len(list(service.db.collection("ratingVotes").stream())) == 1


def test_07_rejected_duplicate_votes(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); nonce = comparison(service)
    service.record_vote("voter", "c1", "a", False, nonce, "first-key")
    with pytest.raises(RatingsError, match="already"): service.record_vote("voter", "c1", "a", False, nonce, "second-key")


def test_08_expired_comparisons(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); nonce = comparison(service, expires=datetime.now(UTC)-timedelta(seconds=1))
    with pytest.raises(RatingsError, match="expired"): service.record_vote("voter", "c1", "a", False, nonce, "expired-key")


def test_09_comparison_ownership(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); nonce = comparison(service, voter="someone-else")
    with pytest.raises(RatingsError, match="not_owned"): service.record_vote("voter", "c1", "a", False, nonce, "owner-key")


def test_10_own_submission_exclusion():
    pair = select_pair("me", [submission("mine", "me"), submission("a", "a"), submission("b", "b")], set(), set(), set(), seed="x")
    assert "mine" not in {pair[0]["id"], pair[1]["id"]}


def test_11_blocked_user_exclusion():
    pair = select_pair("me", [submission("blocked", "bad"), submission("a", "a"), submission("b", "b")], {"bad"}, set(), set(), seed="x")
    assert "blocked" not in {pair[0]["id"], pair[1]["id"]}


def test_12_inactive_submission_exclusion():
    pair = select_pair("me", [submission("paused", "p", status="paused"), submission("a", "a"), submission("b", "b")], set(), set(), set(), seed="x")
    assert "paused" not in {pair[0]["id"], pair[1]["id"]}


def test_13_minimum_comparison_threshold():
    rows = leaderboard_projection([submission("low", "a", comparisons=29), submission("ready", "b", comparisons=30)])
    assert [row["submissionId"] for row in rows] == ["ready"]


def test_14_provisional_confidence_tiers():
    assert [confidence_tier(x).value for x in (0, 1, 9, 10, 29, 30)] == ["unrated", "provisional", "provisional", "developing", "developing", "established"]


def test_15_leaderboard_percentile_calculation():
    rows = leaderboard_projection([submission("a", "a", 1700, 30), submission("b", "b", 1600, 30), submission("c", "c", 1500, 30)])
    assert [row["percentile"] for row in rows] == [100, 50, 0]


def test_16_leaderboard_tie_handling():
    rows = leaderboard_projection([submission("b", "b", 1500, 30), submission("a", "a", 1500, 30)])
    assert [row["submissionId"] for row in rows] == ["a", "b"]


def test_17_exposure_balancing():
    a, b, _ = select_pair("me", [submission("over", "o", exposure=100), submission("a", "a", exposure=0), submission("b", "b", exposure=0)], set(), set(), set(), seed="stable")
    assert "over" not in {a["id"], b["id"]}


def test_18_vote_downweighting():
    status, weight, flags = integrity_assessment({"responseTimeMs": 100})
    assert status.value == "downweighted" and weight == .5 and flags


def test_19_quarantined_votes():
    status, weight, _ = integrity_assessment({"compromisedAppCheck": True, "coordinatedCluster": True})
    assert status.value == "quarantined" and weight == 0


def test_20_submission_deletion(service):
    item = submission("a", "owner"); item["originalImageStoragePath"] = "ratings/owner/a/n/original.jpg"
    put(service, "ratingSubmissions", "a", item); service.profile_ref("owner").set({**profile_defaults("owner"), "activeSubmissionId": "a"}); put(service, "publicRatingSubmissions", "a", {"id": "a"}); put(service, "ratingLeaderboardEntries", "global_a", {"submissionId": "a"})
    service.bucket.data[item["originalImageStoragePath"]] = b"x"
    service.set_submission_state("owner", "a", "deleted", "delete-key")
    assert not service.db.collection("publicRatingSubmissions").document("a").get().exists and not service.bucket.data


def test_21_report_creation(service):
    put(service, "ratingSubmissions", "a", submission("a", "owner"))
    result = service.create_report("reporter", "a", "stolen_photograph", "mine")
    assert result["status"] == "open" and "a" in service.get_profile("reporter")["hiddenSubmissionIds"]


def test_22_image_metadata_stripping():
    result = process_rating_image(image_bytes(), "image/jpeg", detector=detector())
    assert len(Image.open(io.BytesIO(result.display_bytes)).getexif()) == 0


def test_23_invalid_mime_rejection():
    with pytest.raises(HTTPException, match="unsupported_file"): process_rating_image(image_bytes(), "application/pdf", detector=detector())


def test_24_oversized_image_rejection(monkeypatch):
    monkeypatch.setattr("backend.ratings_images.MAX_BYTES", 10)
    with pytest.raises(HTTPException) as error: process_rating_image(b"x" * 11, "image/jpeg", detector=detector())
    assert error.value.status_code == 413


def test_25_no_person_rejection():
    result = process_rating_image(image_bytes(), "image/jpeg", detector=detector(faceCount=0, faceAreaRatio=0))
    assert result.validation.rejection_reason == "no_person_detected"


def test_26_multiple_person_rejection():
    result = process_rating_image(image_bytes(), "image/jpeg", detector=detector(faceCount=2))
    assert result.validation.rejection_reason == "multiple_people_detected"


def test_27_underage_review_path():
    result = process_rating_image(image_bytes(), "image/jpeg", detector=detector(ageEligibility="manual_review"))
    assert result.validation.passed and result.age_eligibility["status"] == "manual_review"


def test_28_duplicate_image_detection():
    result = process_rating_image(image_bytes(), "image/jpeg", duplicate=True, detector=detector())
    assert result.validation.rejection_reason == "suspected_duplicate" and result.validation.likely_duplicate


def test_29_firestore_security_rules():
    rules = (ROOT / "database_rules.md").read_text()
    assert "match /ratingVotes/{voteId} { allow read, write: if false; }" in rules and "ratingsProfile" in rules


def test_30_storage_security_rules():
    rules = (ROOT / "Imagestore_rules.md").read_text()
    assert "match /ratings/{uid}/{submissionId}/{nonce}/original.jpg" in rules and "allow read, update, delete: if false" in rules


def test_31_user_account_deletion_integration(service):
    put(service, "ratingSubmissions", "a", submission("a", "owner")); service.profile_ref("owner").set({**profile_defaults("owner"), "activeSubmissionId": "a"})
    put(service, "ratingVotes", "v", {"voterUserId": "owner", "deviceHash": "secret", "sessionId": "s"})
    result = service.delete_account_data("owner")
    vote = service.db.collection("ratingVotes").document("v").get().to_dict()
    assert result == {"deletedSubmissions": 1, "anonymizedVotes": 1} and vote["voterUserId"].startswith("deleted:") and "deviceHash" not in vote


def test_32_concurrent_votes_against_same_submission(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); put(service, "ratingSubmissions", "c", submission("c", "oc"))
    n1 = comparison(service, "c1", "v1", "a", "b", "1" * 20); n2 = comparison(service, "c2", "v2", "a", "c", "2" * 20)
    errors = []
    def cast(voter, cid, selected, nonce, key):
        try: service.record_vote(voter, cid, selected, False, nonce, key)
        except Exception as exc: errors.append(exc)
    threads = [threading.Thread(target=cast, args=("v1", "c1", "a", n1, "concurrent-1")), threading.Thread(target=cast, args=("v2", "c2", "a", n2, "concurrent-2"))]
    [thread.start() for thread in threads]; [thread.join() for thread in threads]
    assert not errors and service.db.collection("ratingSubmissions").document("a").get().to_dict()["completedComparisons"] == 2


def test_33_rating_history_generation(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); nonce = comparison(service)
    service.record_vote("voter", "c1", "a", False, nonce, "history-key")
    history = list(service.db.collection("ratingSubmissions").document("a").collection("ratingHistory").stream())
    assert len(history) == 1 and history[0].to_dict()["result"] == "win"


def test_34_algorithm_version_persistence(service):
    put(service, "ratingSubmissions", "a", submission("a", "oa")); put(service, "ratingSubmissions", "b", submission("b", "ob")); nonce = comparison(service)
    result = service.record_vote("voter", "c1", "a", False, nonce, "version-key")
    vote = service.db.collection("ratingVotes").document(result["voteId"]).get().to_dict()
    assert result["algorithmVersion"] == vote["algorithmVersion"] == CONFIG.version


def test_supported_leaderboard_views_are_materialized():
    pools = leaderboard_projections([submission("a", "a", 1600, 30)])
    assert set(pools) == {"global", "new_this_week", "rising", "most_compared"}


def test_35_server_derived_league_boundaries():
    assert league_for_rating(1299.99)["tier"] == "bronze"
    assert league_for_rating(1300)["tier"] == "silver"
    assert league_for_rating(1500)["tier"] == "gold"
    assert league_for_rating(1600)["tier"] == "platinum"
    assert league_for_rating(1750)["tier"] == "diamond"
    assert league_for_rating(1900)["tier"] == "elite"


def test_36_league_progress_and_thresholds():
    platinum = league_for_rating(1675)
    assert platinum["progressToNextLeague"] == .5
    assert platinum["promotionThreshold"] == 1750
    assert platinum["demotionThreshold"] == 1600
    assert league_for_rating(2000)["promotionThreshold"] is None
    assert len(league_definitions()) == 6


def test_37_photo_cooldown_is_seven_days():
    assert CONFIG.photo_replacement_cooldown_seconds == 7 * 24 * 60 * 60


def test_38_saved_photo_requires_opaque_source_reference():
    with pytest.raises(ValidationError):
        InitiateRatingPhotoRequest.model_validate(
            {
                "source": "scan_photo",
                "consentVersion": "ratings-consent-v1",
                "consentConfirmed": True,
                "idempotencyKey": "idempotency-key",
            }
        )
    request = InitiateRatingPhotoRequest.model_validate(
        {
            "source": "daily_photo",
            "sourceRecordId": "opaque-daily-record",
            "sourceImageKind": "daily",
            "consentVersion": "ratings-consent-v1",
            "consentConfirmed": True,
            "idempotencyKey": "idempotency-key",
        }
    )
    assert request.source is RatingPhotoSource.DAILY_PHOTO
    assert request.source_record_id == "opaque-daily-record"


def test_39_photo_request_rejects_client_authority_fields():
    with pytest.raises(ValidationError):
        InitiateRatingPhotoRequest.model_validate(
            {
                "source": "camera",
                "consentVersion": "ratings-consent-v1",
                "consentConfirmed": True,
                "idempotencyKey": "idempotency-key",
                "uid": "attacker-selected-uid",
                "elo": 9999,
                "nextPhotoChangeAt": "2000-01-01T00:00:00Z",
            }
        )


def test_40_leaderboard_weekly_movement_is_server_calculated():
    first = submission("a", "a", 1700, 30)
    first["positionAtWeekStart"] = 3
    second = submission("b", "b", 1600, 30)
    second["positionAtWeekStart"] = 1
    rows = leaderboard_projection([first, second])
    assert rows[0]["weeklyMovement"] == 2
    assert rows[1]["weeklyMovement"] == -1
    assert rows[0]["league"]["tier"] == "platinum"


def test_41_profile_defaults_are_schema_versioned():
    profile = profile_defaults("owner")
    assert profile["schemaVersion"] == CONFIG.schema_version
    assert profile["currentRating"] == CONFIG.baseline
    assert profile["league"]["tier"] == "gold"
