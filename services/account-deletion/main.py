"""Server-side account deletion worker.

The iOS app writes `accountDeletionRequests/{uid}` (status "pending") and then
deletes the Firebase Auth user. Security rules stop clients from deleting
`Users/{uid}`, `Routines/{uid}`, Storage photos and server-owned records, so
this worker finishes the job with Admin credentials.

It is idempotent: every step deletes "whatever is still there", so a request
can be retried safely until it succeeds. Failures leave the request at status
"failed" and are retried by the next sweep.

Run (Cloud Run job on a schedule, or by hand):
    python main.py sweep               # process pending/failed requests
    python main.py delete <uid> --dry-run
    python main.py delete <uid>        # one account, e.g. an emailed request
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from dataclasses import dataclass, field
from typing import Iterable, Optional

import firebase_admin
from firebase_admin import auth, firestore, storage
from google.cloud.firestore_v1.base_query import FieldFilter

BUCKET = os.environ.get("FIREBASE_STORAGE_BUCKET", "aiscend-14a48.firebasestorage.app")
MAX_ATTEMPTS = int(os.environ.get("ACCOUNT_DELETION_MAX_ATTEMPTS", "10"))

# Documents keyed by uid whose whole subtree belongs to the account.
UID_DOCUMENT_TREES = ["Users", "users", "Routines", "ratingsProfiles", "Referrals", "ratingsRateLimits"]

# Top-level collections whose documents point at the owner through a field.
OWNED_BY_FIELD = [
    ("Scans", "ownerUid"),
    ("MogBattles", "ownerUid"),
    ("Ratings", "ownerUid"),
    ("CHATBOT_CHATS", "ownerUid"),
    ("ReferralDirectory", "ownerUid"),
    ("ratingsPhotos", "userId"),
    ("ratingsComparisons", "raterUserId"),
    ("ratingsPhotoReports", "reporterUserId"),
    ("challengeEvents", "uid"),
    ("ratingSubmissions", "ownerUserId"),
    ("_apple_transactions", "uid"),
]

# Older app versions keyed some records by the account email. These are only
# deleted when they carry no owner uid, or this account's uid.
OWNED_BY_EMAIL = [("Scans", "email"), ("CHATBOT_CHATS", "email")]

STORAGE_PREFIXES = ["users/{uid}/", "ratings/{uid}/", "voice_recordings/{uid}/"]


@dataclass
class DeletionReport:
    uid: str
    dry_run: bool
    documents: int = 0
    storage_objects: int = 0
    auth_user_deleted: bool = False
    revenuecat_deleted: Optional[bool] = None
    errors: list[str] = field(default_factory=list)

    def as_dict(self) -> dict:
        return {
            "uid": self.uid,
            "dryRun": self.dry_run,
            "documents": self.documents,
            "storageObjects": self.storage_objects,
            "authUserDeleted": self.auth_user_deleted,
            "revenueCatDeleted": self.revenuecat_deleted,
            "errors": self.errors,
        }


def app():
    if not firebase_admin._apps:
        firebase_admin.initialize_app(options={"storageBucket": BUCKET})
    return firebase_admin.get_app()


def db():
    app()
    return firestore.client()


def _delete_tree(reference, report: DeletionReport) -> None:
    """Deletes a document and every subcollection below it."""
    for subcollection in reference.collections():
        for child in subcollection.list_documents():
            _delete_tree(child, report)
    if reference.get().exists:
        report.documents += 1
        if not report.dry_run:
            reference.delete()


def _matching(collection: str, field_name: str, value: str) -> Iterable:
    return db().collection(collection).where(filter=FieldFilter(field_name, "==", value)).stream()


def delete_firestore(uid: str, email: Optional[str], report: DeletionReport) -> None:
    client = db()
    for collection in UID_DOCUMENT_TREES:
        _delete_tree(client.collection(collection).document(uid), report)

    for challenge in client.collection("challenges").list_documents():
        _delete_tree(challenge.collection("participants").document(uid), report)

    for collection, field_name in OWNED_BY_FIELD:
        for snapshot in _matching(collection, field_name, uid):
            _delete_tree(snapshot.reference, report)

    if email:
        for collection, field_name in OWNED_BY_EMAIL:
            for snapshot in _matching(collection, field_name, email):
                owner = (snapshot.to_dict() or {}).get("ownerUid")
                if owner in (None, "", uid):
                    _delete_tree(snapshot.reference, report)
        for collection in ("Users", "Routines"):
            _delete_tree(client.collection(collection).document(email), report)

    # Best Version results are stored under a per-request id (preauth_{session}):
    # found by ownerUid, or by the device of a claimed pre-login upload.
    sessions = {s.id: s for s in _matching("preauthSessions", "ownerUid", uid)}

    # Pre-login Best Version uploads claimed by this account.
    for snapshot in _matching("PreauthImageUploads", "claimedByUid", uid):
        path = (snapshot.to_dict() or {}).get("storagePath")
        if path:
            _delete_storage_prefix(path, report)
        for session in _matching("preauthSessions", "deviceId", snapshot.id):
            if (session.to_dict() or {}).get("ownerUid") in (None, "", uid):
                sessions[session.id] = session
        _delete_tree(snapshot.reference, report)

    for session_id, session in sessions.items():
        _delete_storage_prefix(f"users/preauth_{session_id}/", report)
        _delete_tree(client.collection("preauthUsers").document(f"preauth_{session_id}"), report)
        _delete_tree(session.reference, report)


def _delete_storage_prefix(prefix: str, report: DeletionReport) -> None:
    bucket = storage.bucket(app=app())
    for blob in bucket.list_blobs(prefix=prefix):
        report.storage_objects += 1
        if not report.dry_run:
            blob.delete()


def delete_storage(uid: str, report: DeletionReport) -> None:
    for template in STORAGE_PREFIXES:
        _delete_storage_prefix(template.format(uid=uid), report)


def delete_auth_user(uid: str, report: DeletionReport) -> None:
    try:
        auth.get_user(uid, app=app())
    except auth.UserNotFoundError:
        return
    report.auth_user_deleted = True
    if not report.dry_run:
        auth.delete_user(uid, app=app())


def delete_revenuecat_customer(uid: str, report: DeletionReport) -> None:
    """Deletes the RevenueCat customer (purchase history stays with Apple)."""
    secret = os.environ.get("REVENUECAT_SECRET_KEY")
    if not secret:
        return
    import requests

    if report.dry_run:
        report.revenuecat_deleted = False
        return
    response = requests.delete(
        f"https://api.revenuecat.com/v1/subscribers/{uid}",
        headers={"Authorization": f"Bearer {secret}"},
        timeout=20,
    )
    report.revenuecat_deleted = response.status_code in (200, 404)
    if not report.revenuecat_deleted:
        raise RuntimeError(f"RevenueCat deletion failed with HTTP {response.status_code}")


def delete_account(uid: str, email: Optional[str] = None, dry_run: bool = False) -> DeletionReport:
    if not uid or "/" in uid:
        raise ValueError("invalid uid")
    report = DeletionReport(uid=uid, dry_run=dry_run)
    for step in (
        lambda: delete_firestore(uid, email, report),
        lambda: delete_storage(uid, report),
        lambda: delete_revenuecat_customer(uid, report),
        lambda: delete_auth_user(uid, report),
    ):
        try:
            step()
        except Exception as error:  # keep going; the request is retried
            report.errors.append(f"{type(error).__name__}: {error}")
    return report


def process_request(snapshot) -> DeletionReport:
    data = snapshot.to_dict() or {}
    uid = snapshot.id
    email = (data.get("email") or "").strip().lower() or None
    request_ref = snapshot.reference
    audit_ref = db().collection("accountDeletionAudit").document(uid)

    request_ref.set({"status": "processing"}, merge=True)
    report = delete_account(uid, email)
    attempts = int((audit_ref.get().to_dict() or {}).get("attempts", 0)) + 1
    audit_ref.set(
        {
            **{k: v for k, v in report.as_dict().items() if k != "uid"},
            "attempts": attempts,
            "requestedAt": data.get("requestedAt"),
            "lastRunAt": firestore.SERVER_TIMESTAMP,
            "status": "failed" if report.errors else "completed",
        },
        merge=True,
    )
    if report.errors:
        request_ref.set({"status": "failed"}, merge=True)
    else:
        request_ref.delete()
    return report


def sweep() -> list[dict]:
    results = []
    for status in ("pending", "failed", "processing"):
        for snapshot in db().collection("accountDeletionRequests").where(
            filter=FieldFilter("status", "==", status)
        ).stream():
            attempts = int((db().collection("accountDeletionAudit").document(snapshot.id).get().to_dict() or {}).get("attempts", 0))
            if attempts >= MAX_ATTEMPTS:
                continue
            results.append(process_request(snapshot).as_dict())
    return results


def _cli(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("sweep")
    one = commands.add_parser("delete")
    one.add_argument("uid")
    one.add_argument("--email")
    one.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    if args.command == "sweep":
        results = sweep()
        print(json.dumps(results, default=str, indent=2))
        return 1 if any(r["errors"] for r in results) else 0

    report = delete_account(args.uid, args.email, args.dry_run)
    print(json.dumps(report.as_dict(), indent=2))
    return 1 if report.errors else 0


if __name__ == "__main__":
    sys.exit(_cli(sys.argv[1:]))
