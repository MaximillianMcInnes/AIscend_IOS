from fastapi import FastAPI, Request, HTTPException
from pydantic import BaseModel, HttpUrl, Field
from typing import List, Optional
from collections import defaultdict
from datetime import datetime, timedelta, timezone
import time
import os
import uuid
import secrets
import hashlib
import dotenv
import cv2
import dlib
import requests
import firebase_admin

from firebase_admin import credentials, firestore, storage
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

FIREBASE_CRED = os.path.join(
    BASE_DIR,
    "aiscend-14a48-firebase-adminsdk-86xxz-9fad5e4691.json"
)

# =====================================================
# FIREBASE
# =====================================================

if not firebase_admin._apps:
    cred = credentials.Certificate(FIREBASE_CRED)

    firebase_admin.initialize_app(
        cred,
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
    forwarded_for = request.headers.get("x-forwarded-for")

    if forwarded_for:
        return forwarded_for.split(",")[0].strip()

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
    try:
        response = requests.get(url, timeout=20, stream=True)

        if response.status_code != 200:
            raise HTTPException(
                status_code=400,
                detail="Failed to download image"
            )

        content_type = response.headers.get("content-type", "")

        if not content_type.startswith("image/"):
            raise HTTPException(
                status_code=400,
                detail="URL must point to an image"
            )

        content_length = response.headers.get("content-length")

        if content_length and int(content_length) > MAX_IMAGE_BYTES:
            raise HTTPException(
                status_code=400,
                detail="Image too large"
            )

        downloaded = 0

        with open(output_path, "wb") as file:
            for chunk in response.iter_content(chunk_size=8192):
                if not chunk:
                    continue

                downloaded += len(chunk)

                if downloaded > MAX_IMAGE_BYTES:
                    raise HTTPException(
                        status_code=400,
                        detail="Image too large"
                    )

                file.write(chunk)

    except requests.RequestException:
        raise HTTPException(
            status_code=400,
            detail="Image download failed"
        )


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

    blob.upload_from_filename(
        local_path,
        content_type="image/png"
    )

    blob.make_public()

    return blob.public_url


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
            "authType": "preauth"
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
                "status": "completed"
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
                "error": str(e)
            })

        raise HTTPException(
            status_code=500,
            detail=f"Server error: {str(e)}"
        )

    finally:
        delete_local_files([
            original_image,
            best_image
        ])
