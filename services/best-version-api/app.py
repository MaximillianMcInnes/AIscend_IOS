from fastapi import FastAPI, Request, HTTPException
from pydantic import BaseModel, HttpUrl, Field
from typing import List, Optional
from collections import defaultdict
from datetime import datetime, timedelta, timezone
import re
import time
import os
import uuid
import secrets
import hashlib
import dotenv
import cv2
import dlib
import firebase_admin

from firebase_admin import app_check, credentials, firestore, storage
from urllib.parse import unquote, urlparse
from prompt import create_best_version_image

# =====================================================
# ENV / APP
# =====================================================

dotenv.load_dotenv()

app = FastAPI()

# =====================================================
# PATHS
# =====================================================

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

IMAGE_DIR = os.path.join(BASE_DIR, "images")
os.makedirs(IMAGE_DIR, exist_ok=True)

# =====================================================
# FIREBASE
# =====================================================

# Runs as the Cloud Run service account (Application Default Credentials).
# Never ship a service-account key file inside the image.
if not firebase_admin._apps:
    firebase_admin.initialize_app(
        credentials.ApplicationDefault(),
        {
            "storageBucket": os.getenv("FIREBASE_STORAGE_BUCKET")
        }
    )

db = firestore.client()
bucket = storage.bucket()

# =====================================================
# DLIB
# =====================================================

detector = dlib.get_frontal_face_detector()

predictor = dlib.shape_predictor(
    os.path.join(
        BASE_DIR,
        "shape_predictor_68_face_landmarks.dat"
    )
)

# =====================================================
# RATE LIMITING
# =====================================================

RATE_LIMIT = 3
RATE_WINDOW = 60
PREAUTH_LIMIT = 5
MAX_IMAGE_BYTES = 8 * 1024 * 1024
PREAUTH_EXPIRY_MINUTES = 5

# Global cap on paid image generations per UTC day, shared by all instances.
MAX_DAILY_GENERATIONS = int(os.getenv("MAX_DAILY_GENERATIONS", "500"))

# "off" | "log" | "enforce". Start with "log" until most installs run an app
# version that sends X-Firebase-AppCheck, then switch to "enforce".
APP_CHECK_MODE = os.getenv("APP_CHECK_MODE", "log").lower()

# Only photos the app itself uploaded may be processed (no arbitrary URLs).
ALLOWED_SOURCE_PATHS = (
    re.compile(r"^preauth/[A-Za-z0-9-]{8,100}/best-version/face\.jpg$"),
    re.compile(r"^users/[A-Za-z0-9]{1,128}/best-version/face_[A-Fa-f0-9-]{36}\.jpg$"),
)

rate_limit_store = defaultdict(list)

# =====================================================
# REQUEST MODELS
# =====================================================

class PreauthStartRequest(BaseModel):
    device_id: Optional[str] = None


class ImprovementRequest(BaseModel):
    image_url: HttpUrl
    session_id: str
    preauth_token: str

    user_improvements: List[str] = Field(default_factory=list)
    user_goals: List[str] = Field(default_factory=list)
    user_lookmodels: List[str] = Field(default_factory=list)


# =====================================================
# HELPERS
# =====================================================

def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def get_client_ip(request: Request) -> str:
    # Google's front end appends the real client address as the LAST entry;
    # anything before it is whatever the caller chose to send.
    forwarded_for = request.headers.get("x-forwarded-for")

    if forwarded_for:
        return forwarded_for.split(",")[-1].strip()

    if request.client:
        return request.client.host

    return "unknown"


def check_rate_limit(key: str, limit: int = RATE_LIMIT):
    now = time.time()

    rate_limit_store[key] = [
        timestamp for timestamp in rate_limit_store[key]
        if now - timestamp < RATE_WINDOW
    ]

    if len(rate_limit_store[key]) >= limit:
        raise HTTPException(
            status_code=429,
            detail="Rate limit exceeded"
        )

    rate_limit_store[key].append(now)


def require_app_check(request: Request) -> None:
    if APP_CHECK_MODE == "off":
        return
    token = request.headers.get("x-firebase-appcheck")
    try:
        if not token:
            raise ValueError("missing App Check token")
        app_check.verify_token(token)
    except Exception as error:
        print(f"[best-version] app_check_failed mode={APP_CHECK_MODE} reason={type(error).__name__}")
        if APP_CHECK_MODE == "enforce":
            raise HTTPException(status_code=401, detail="Unverified client")


def reserve_daily_generation() -> None:
    day = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    ref = db.collection("bestVersionBudget").document(day)

    @firestore.transactional
    def reserve(transaction):
        count = (ref.get(transaction=transaction).to_dict() or {}).get("count", 0)
        if count >= MAX_DAILY_GENERATIONS:
            raise HTTPException(status_code=503, detail="Best Version is busy. Please try again later.")
        transaction.set(ref, {"count": count + 1, "updatedAt": firestore.SERVER_TIMESTAMP}, merge=True)

    reserve(db.transaction())


def storage_object_path(image_url: str) -> str:
    """Maps a Firebase Storage URL for this bucket to an allowed object path."""
    parsed = urlparse(image_url)
    bucket_name = bucket.name
    path = None
    if parsed.scheme == "https" and parsed.hostname == "firebasestorage.googleapis.com":
        prefix = f"/v0/b/{bucket_name}/o/"
        if parsed.path.startswith(prefix):
            path = unquote(parsed.path[len(prefix):])
    elif parsed.scheme == "https" and parsed.hostname == "storage.googleapis.com":
        prefix = f"/{bucket_name}/"
        if parsed.path.startswith(prefix):
            path = unquote(parsed.path[len(prefix):])
    if not path or not any(pattern.match(path) for pattern in ALLOWED_SOURCE_PATHS):
        raise HTTPException(status_code=400, detail="Unsupported image location")
    return path


def clean_string_list(items: List[str], max_items: int = 12, max_len: int = 60) -> List[str]:
    cleaned = []

    for item in items[:max_items]:
        if not isinstance(item, str):
            continue

        value = item.strip()

        if not value:
            continue

        cleaned.append(value[:max_len])

    return cleaned


def create_preauth_token(request: Request, device_id: Optional[str] = None):
    raw_token = secrets.token_urlsafe(32)
    token_hash = hash_token(raw_token)
    session_id = str(uuid.uuid4())

    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(minutes=PREAUTH_EXPIRY_MINUTES)
    ip = get_client_ip(request)

    db.collection("preauthSessions").document(session_id).set({
        "sessionId": session_id,
        "tokenHash": token_hash,
        "used": False,
        "createdAt": firestore.SERVER_TIMESTAMP,
        "expiresAt": expires_at,
        "ip": ip,
        "deviceId": device_id,
        "status": "created"
    })

    return session_id, raw_token


def verify_and_consume_preauth_token(session_id: str, preauth_token: str, request: Request) -> str:
    session_ref = db.collection("preauthSessions").document(session_id)
    transaction = db.transaction()

    @firestore.transactional
    def consume_token(transaction):
        snapshot = session_ref.get(transaction=transaction)

        if not snapshot.exists:
            raise HTTPException(
                status_code=401,
                detail="Invalid preauth session"
            )

        data = snapshot.to_dict()

        if data.get("used"):
            raise HTTPException(
                status_code=401,
                detail="Preauth token already used"
            )

        stored_hash = data.get("tokenHash")
        supplied_hash = hash_token(preauth_token)

        if not secrets.compare_digest(str(stored_hash), supplied_hash):
            raise HTTPException(
                status_code=401,
                detail="Invalid preauth token"
            )

        expires_at = data.get("expiresAt")

        if expires_at is None:
            raise HTTPException(
                status_code=401,
                detail="Invalid preauth expiry"
            )

        if expires_at < datetime.now(timezone.utc):
            raise HTTPException(
                status_code=401,
                detail="Preauth token expired"
            )

        transaction.update(session_ref, {
            "used": True,
            "usedAt": firestore.SERVER_TIMESTAMP,
            "usedIp": get_client_ip(request),
            "status": "used"
        })

        return data["sessionId"]

    return consume_token(transaction)


def download_image(url: str, output_path: str):
    # Read the app's own upload with Admin credentials instead of fetching a
    # caller-supplied URL (no SSRF, no redirects, no third-party hosts).
    blob = bucket.blob(storage_object_path(url))
    try:
        blob.reload()
    except Exception:
        raise HTTPException(status_code=400, detail="Image download failed")

    if not (blob.content_type or "").startswith("image/"):
        raise HTTPException(status_code=400, detail="URL must point to an image")
    if (blob.size or 0) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=400, detail="Image too large")

    try:
        blob.download_to_filename(output_path)
    except Exception:
        raise HTTPException(status_code=400, detail="Image download failed")


def validate_single_face(image_path: str):
    img = cv2.imread(image_path)

    if img is None:
        raise HTTPException(
            status_code=400,
            detail="Invalid image"
        )

    gray = cv2.cvtColor(
        img,
        cv2.COLOR_BGR2GRAY
    )

    faces = detector(gray)

    if len(faces) != 1:
        raise HTTPException(
            status_code=400,
            detail="Image must contain exactly one face"
        )


def upload_to_storage(
    local_path: str,
    uid: str,
    scan_id: str,
    image_type: str
):
    storage_path = f"users/{uid}/scans/{scan_id}/{image_type}.png"

    blob = bucket.blob(storage_path)

    # Private object with a Firebase download token (same access model as the
    # app's own uploads) instead of a world-readable public ACL.
    download_token = str(uuid.uuid4())
    blob.metadata = {"firebaseStorageDownloadTokens": download_token}
    blob.cache_control = "private, max-age=3600"
    blob.upload_from_filename(
        local_path,
        content_type="image/png"
    )

    encoded_path = storage_path.replace("/", "%2F")
    return (
        f"https://firebasestorage.googleapis.com/v0/b/{bucket.name}/o/{encoded_path}"
        f"?alt=media&token={download_token}"
    )


def delete_local_files(paths: List[str]):
    for path in paths:
        try:
            os.remove(path)
        except FileNotFoundError:
            pass


# =====================================================
# ENDPOINTS
# =====================================================

@app.get("/")
async def root():
    return {
        "status": "online",
        "service": "AIScend Best Version API"
    }


@app.post("/preauth/start")
async def preauth_start(
    payload: PreauthStartRequest,
    request: Request
):
    require_app_check(request)
    ip = get_client_ip(request)
    device_key = payload.device_id or "unknown_device"

    check_rate_limit(f"preauth_ip:{ip}", limit=PREAUTH_LIMIT)
    check_rate_limit(f"preauth_device:{device_key}", limit=PREAUTH_LIMIT)

    session_id, token = create_preauth_token(
        request=request,
        device_id=payload.device_id
    )

    return {
        "success": True,
        "sessionId": session_id,
        "preauthToken": token,
        "expiresInSeconds": PREAUTH_EXPIRY_MINUTES * 60
    }


@app.post("/improvement")
async def improvement(
    payload: ImprovementRequest,
    request: Request
):
    require_app_check(request)
    source_path = storage_object_path(str(payload.image_url))
    # Signed-in uploads live under users/{uid}/; the account deletion worker
    # finds this request's outputs by this owner id.
    owner_uid = source_path.split("/")[1] if source_path.startswith("users/") else None
    session_id = verify_and_consume_preauth_token(
        session_id=payload.session_id,
        preauth_token=payload.preauth_token,
        request=request
    )

    uid = f"preauth_{session_id}"
    scan_id = str(uuid.uuid4())

    check_rate_limit(f"improvement_session:{session_id}", limit=1)
    check_rate_limit(f"improvement_ip:{get_client_ip(request)}", limit=RATE_LIMIT)

    user_improvements = clean_string_list(payload.user_improvements)
    user_goals = clean_string_list(payload.user_goals)
    user_lookmodels = clean_string_list(payload.user_lookmodels)

    original_image = os.path.join(
        IMAGE_DIR,
        f"{scan_id}_original.png"
    )

    best_image = os.path.join(
        IMAGE_DIR,
        f"{scan_id}_best.png"
    )

    try:
        download_image(
            str(payload.image_url),
            original_image
        )

        validate_single_face(original_image)
        reserve_daily_generation()

        create_best_version_image(
            input_path=original_image,
            output_path=best_image,
            user_improvements=user_improvements,
            user_goals=user_goals,
            user_lookmodels=user_lookmodels
        )

        original_image_url = upload_to_storage(
            local_path=original_image,
            uid=uid,
            scan_id=scan_id,
            image_type="original"
        )

        best_version_url = upload_to_storage(
            local_path=best_image,
            uid=uid,
            scan_id=scan_id,
            image_type="best_version"
        )

        scan_payload = {
            "scanId": scan_id,
            "sessionId": session_id,
            "uid": uid,
            "sourceImageUrl": str(payload.image_url),
            "originalImageUrl": original_image_url,
            "generatedImageUrl": best_version_url,
            "userImprovements": user_improvements,
            "userGoals": user_goals,
            "userLookmodels": user_lookmodels,
            "createdAt": firestore.SERVER_TIMESTAMP,
            "status": "completed",
            "type": "best_version",
            "authType": "preauth",
            "ownerUid": owner_uid
        }

        db.collection("preauthUsers") \
            .document(uid) \
            .collection("bestVersionScans") \
            .document(scan_id) \
            .set(scan_payload)

        db.collection("preauthSessions") \
            .document(session_id) \
            .update({
                "scanId": scan_id,
                "completedAt": firestore.SERVER_TIMESTAMP,
                "resultUrl": best_version_url,
                "status": "completed",
                "ownerUid": owner_uid
            })

        return {
            "success": True,
            "scanId": scan_id,
            "sessionId": session_id,
            "originalImageUrl": original_image_url,
            "generatedImageUrl": best_version_url
        }

    except HTTPException as e:
        db.collection("preauthSessions") \
            .document(session_id) \
            .update({
                "status": "failed",
                "failedAt": firestore.SERVER_TIMESTAMP,
                "error": e.detail
            })

        raise

    except Exception as e:
        db.collection("preauthSessions") \
            .document(session_id) \
            .update({
                "status": "failed",
                "failedAt": firestore.SERVER_TIMESTAMP,
                "error": type(e).__name__
            })

        print(f"[best-version] generation_failed type={type(e).__name__}")
        raise HTTPException(
            status_code=500,
            detail="Server error"
        )

    finally:
        delete_local_files([
            original_image,
            best_image
        ])
