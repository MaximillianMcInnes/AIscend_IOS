"""Account deletion worker tests (Firestore, Storage and Auth emulators only).

    firebase emulators:exec --only firestore,storage,auth --project demo-aiscend \
      "python -m pytest services/account-deletion -q"
"""

from __future__ import annotations

import os

import pytest

REQUIRED = ("FIRESTORE_EMULATOR_HOST", "STORAGE_EMULATOR_HOST", "FIREBASE_AUTH_EMULATOR_HOST")
if not all(os.environ.get(name) for name in REQUIRED):
    pytest.skip("requires the Firestore, Storage and Auth emulators", allow_module_level=True)

PROJECT = "demo-aiscend"
os.environ["GOOGLE_CLOUD_PROJECT"] = PROJECT
os.environ["FIREBASE_STORAGE_BUCKET"] = f"{PROJECT}.appspot.com"
os.environ.pop("REVENUECAT_SECRET_KEY", None)

import firebase_admin  # noqa: E402
from firebase_admin import auth, credentials, firestore, storage  # noqa: E402
from google.auth.credentials import AnonymousCredentials  # noqa: E402


class _Anonymous(credentials.Base):
    def get_credential(self):
        return AnonymousCredentials()


if not firebase_admin._apps:
    firebase_admin.initialize_app(
        _Anonymous(), options={"projectId": PROJECT, "storageBucket": f"{PROJECT}.appspot.com"}
    )

import main  # noqa: E402

ALICE, BOB = "alice-uid", "bob-uid"


def db():
    return firestore.client()


def bucket():
    return storage.bucket()


def put(path: str):
    bucket().blob(path).upload_from_string(b"\xff\xd8jpeg", content_type="image/jpeg")


def exists(path: str) -> bool:
    return db().document(path).get().exists


def blobs(prefix: str) -> list[str]:
    return [b.name for b in bucket().list_blobs(prefix=prefix)]


@pytest.fixture(autouse=True)
def seed():
    for uid, email in ((ALICE, "alice@example.com"), (BOB, "bob@example.com")):
        try:
            auth.delete_user(uid)
        except auth.UserNotFoundError:
            pass
        auth.create_user(uid=uid, email=email)
        db().document(f"Users/{uid}").set({"uid": uid, "email": email, "subscription": "Free"})
        db().document(f"Users/{uid}/dailyPhotos/2026-10-06").set({"x": 1})
        db().document(f"Users/{uid}/skinScans/s1").set({"x": 1})
        db().document(f"users/{uid}/voice_sessions/v1").set({"x": 1})
        db().document(f"Routines/{uid}").set({"uid": uid})
        db().document(f"Routines/{uid}/routineDays/2026-10-06").set({"x": 1})
        db().document(f"ratingsProfiles/{uid}").set({"userId": uid, "eligibleForRatings": True})
        db().document(f"ratingsProfiles/{uid}/choices/c1").set({"x": 1})
        db().document(f"Scans/scan-{uid}").set({"ownerUid": uid})
        db().document(f"MogBattles/mb-{uid}").set({"ownerUid": uid})
        db().document(f"ratingsPhotos/p-{uid}").set({"userId": uid})
        db().document(f"_apple_transactions/otid-{uid}").set({"uid": uid})
        db().document(f"challenges/current_month/participants/{uid}").set({"uid": uid})
        put(f"users/{uid}/uploads/front_1.jpg")
        put(f"users/{uid}/dailyPhotos/2026-10-06.jpg")
        put(f"ratings/{uid}/photo.jpg")
    db().document("Scans/legacy-email").set({"email": "alice@example.com"})
    db().document("Scans/other-owner-same-email").set({"email": "alice@example.com", "ownerUid": BOB})
    db().document("PreauthImageUploads/device-1").set(
        {"claimedByUid": ALICE, "storagePath": "preauth/device-1/best-version/face.jpg"}
    )
    put("preauth/device-1/best-version/face.jpg")
    # Best Version outputs: signed-in (ownerUid), pre-login (claimed device), and Bob's.
    for session, data in (
        ("s-alice", {"ownerUid": ALICE, "deviceId": "device-9"}),
        ("s-device", {"deviceId": "device-1"}),
        ("s-bob", {"ownerUid": BOB, "deviceId": "device-1"}),
    ):
        db().document(f"preauthSessions/{session}").set(data)
        db().document(f"preauthUsers/preauth_{session}/bestVersionScans/x").set({"x": 1})
        put(f"users/preauth_{session}/scans/x/best_version.png")
    yield


def test_dry_run_reports_without_deleting():
    report = main.delete_account(ALICE, "alice@example.com", dry_run=True)
    assert report.errors == []
    assert report.documents >= 12 and report.storage_objects == 6
    assert exists(f"Users/{ALICE}") and blobs(f"users/{ALICE}/")
    assert auth.get_user(ALICE)


def test_deletes_everything_owned_by_the_account_and_nothing_else():
    report = main.delete_account(ALICE, "alice@example.com")
    assert report.errors == []

    for path in (
        f"Users/{ALICE}", f"Users/{ALICE}/dailyPhotos/2026-10-06", f"Users/{ALICE}/skinScans/s1",
        f"users/{ALICE}/voice_sessions/v1", f"Routines/{ALICE}", f"Routines/{ALICE}/routineDays/2026-10-06",
        f"ratingsProfiles/{ALICE}", f"ratingsProfiles/{ALICE}/choices/c1", f"Scans/scan-{ALICE}",
        f"MogBattles/mb-{ALICE}", f"ratingsPhotos/p-{ALICE}", f"_apple_transactions/otid-{ALICE}",
        f"challenges/current_month/participants/{ALICE}", "Scans/legacy-email", "PreauthImageUploads/device-1",
    ):
        assert not exists(path), path
    assert blobs(f"users/{ALICE}/") == [] and blobs(f"ratings/{ALICE}/") == []
    assert blobs("preauth/device-1/") == []
    for session in ("s-alice", "s-device"):
        assert not exists(f"preauthSessions/{session}")
        assert not exists(f"preauthUsers/preauth_{session}/bestVersionScans/x")
        assert blobs(f"users/preauth_{session}/") == []
    with pytest.raises(auth.UserNotFoundError):
        auth.get_user(ALICE)

    # Bob's data, including a legacy record that shares Alice's email, survives.
    assert exists(f"Users/{BOB}") and exists(f"Routines/{BOB}/routineDays/2026-10-06")
    assert exists("Scans/other-owner-same-email") and exists(f"ratingsProfiles/{BOB}")
    assert blobs(f"users/{BOB}/") and auth.get_user(BOB)
    assert exists("preauthSessions/s-bob") and blobs("users/preauth_s-bob/")


def test_is_idempotent_after_the_auth_user_is_already_gone():
    auth.delete_user(ALICE)
    first = main.delete_account(ALICE, "alice@example.com")
    second = main.delete_account(ALICE, "alice@example.com")
    assert first.errors == [] and second.errors == []
    assert second.documents == 0 and second.storage_objects == 0


def test_sweep_processes_pending_requests_and_records_an_audit():
    db().document(f"accountDeletionRequests/{ALICE}").set({"userId": ALICE, "status": "pending", "email": "alice@example.com"})
    results = main.sweep()
    assert [r["uid"] for r in results] == [ALICE]
    assert not exists(f"accountDeletionRequests/{ALICE}")
    audit = db().document(f"accountDeletionAudit/{ALICE}").get().to_dict()
    assert audit["status"] == "completed" and audit["attempts"] == 1
    assert not exists(f"Users/{ALICE}")


def test_rejects_path_like_uids():
    with pytest.raises(ValueError):
        main.delete_account("../Users")
