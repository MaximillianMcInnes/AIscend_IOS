"""Secure facial scan API, queue, validation, and worker.

Run API:
    uvicorn backend.app:app --host 0.0.0.0 --port 8080

Run worker:
    celery -A backend.scan_jobs.celery_app worker --loglevel=info

Configure the real analysis implementation with:
    AISCEND_FACE_ANALYSIS_CALLABLE="package.module:function_name"

The callable receives keyword args: front_image_bytes, side_image_bytes, uid,
scan_id, email. It must return a JSON-serializable dict matching the scan
payload consumed by the iOS app.
"""

from __future__ import annotations

import hashlib
import importlib
import io
import os
import posixpath
import re
import time
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from typing import Any, Callable, Literal

from fastapi import APIRouter, Depends, Header, HTTPException, Request, status
from pydantic import BaseModel, Field, field_validator

try:
    import cv2
    import numpy as np
except Exception:  # pragma: no cover
    cv2 = None
    np = None

from celery import Celery
from firebase_admin import auth, credentials, firestore, initialize_app, get_app, storage
from google.cloud.firestore import SERVER_TIMESTAMP
from PIL import Image, ImageOps, UnidentifiedImageError
from redis import Redis
from redis.asyncio import Redis as AsyncRedis


REDIS_URL = os.getenv("REDIS_URL", "redis://localhost:6379/0")
FIREBASE_STORAGE_BUCKET = os.getenv("FIREBASE_STORAGE_BUCKET")
SCANS_COLLECTION = os.getenv("AISCEND_SCANS_COLLECTION", "Scans")
USERS_COLLECTION = os.getenv("AISCEND_USERS_COLLECTION", "Users")
MAX_IMAGE_SIZE_BYTES = int(os.getenv("AISCEND_MAX_IMAGE_SIZE_BYTES", str(8 * 1024 * 1024)))
MAX_DIMENSION_PIXELS = int(os.getenv("AISCEND_MAX_IMAGE_DIMENSION", "6000"))
MIN_DIMENSION_PIXELS = int(os.getenv("AISCEND_MIN_IMAGE_DIMENSION", "320"))
MIN_FACE_AREA_RATIO = float(os.getenv("AISCEND_MIN_FACE_AREA_RATIO", "0.08"))
SCAN_RESULT_TTL_DAYS = int(os.getenv("AISCEND_SCAN_RESULT_TTL_DAYS", "30"))
ANALYSIS_LOCK_SECONDS = int(os.getenv("AISCEND_ANALYSIS_LOCK_SECONDS", "300"))
POLL_RETRY_SECONDS = int(os.getenv("AISCEND_SCAN_POLL_RETRY_SECONDS", "2"))
MAX_POLL_SECONDS = int(os.getenv("AISCEND_SCAN_MAX_POLL_SECONDS", "180"))
ALLOWED_CONTENT_TYPES = {"image/jpeg", "image/png", "image/webp"}
ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
SCAN_STATUSES = {"uploaded", "queued", "processing", "completed", "failed", "expired"}
PREMIUM_VALUES = {"premium", "paid", "pro", "active", "trialing", "subscriber"}


celery_app = Celery(
    "aiscend_scan_jobs",
    broker=REDIS_URL,
    backend=REDIS_URL,
)

router = APIRouter(prefix="/api", tags=["scan"])


class FaceScanRequest(BaseModel):
    front_image_path: str | None = Field(default=None, alias="frontImagePath")
    side_image_path: str | None = Field(default=None, alias="sideImagePath")
    legacy_front_image_path: str | None = Field(default=None, alias="FrontimagePath")
    legacy_side_image_path: str | None = Field(default=None, alias="SideimagePath")
    email: str | None = None
    device_id: str | None = Field(default=None, alias="deviceId")
    save_images: bool = Field(default=False, alias="saveImages")

    @field_validator("front_image_path", "side_image_path", "legacy_front_image_path", "legacy_side_image_path", "device_id")
    @classmethod
    def strip_optional_string(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        return value or None

    @property
    def front_path(self) -> str:
        value = self.front_image_path or self.legacy_front_image_path
        if not value:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "Missing front image storage path.")
        return value

    @property
    def side_path(self) -> str:
        value = self.side_image_path or self.legacy_side_image_path
        if not value:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "Missing side image storage path.")
        return value


class ScanStatusResponse(BaseModel):
    status: str
    scan_id: str
    uid: str | None = None
    retry_after_seconds: int | None = None
    error: str | None = None
    email: str | None = None
    subscription: str | None = None
    data: dict[str, Any] | None = None
    meta: dict[str, Any] | None = None


@dataclass(frozen=True)
class FirebaseUser:
    uid: str
    email: str | None
    claims: dict[str, Any]


@dataclass(frozen=True)
class ValidatedImage:
    kind: Literal["front", "side"]
    source_path: str
    sanitized_bytes: bytes
    sha256: str
    width: int
    height: int
    content_type: str
    face_count: int
    face_area_ratio: float


async def verify_firebase_token(authorization: str | None = Header(default=None)) -> FirebaseUser:
    token = _bearer_token(authorization)
    if not token:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Missing Firebase bearer token.")

    try:
        _ensure_firebase_admin()
        claims = auth.verify_id_token(token)
    except Exception as exc:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid Firebase bearer token.") from exc

    uid = str(claims.get("uid") or "").strip()
    if not uid:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Firebase token did not include a uid.")

    email = str(claims.get("email") or "").strip() or None
    return FirebaseUser(uid=uid, email=email, claims=dict(claims))


@router.post("/face_scan", response_model=ScanStatusResponse, status_code=status.HTTP_202_ACCEPTED)
async def create_face_scan(
    body: FaceScanRequest,
    request: Request,
    firebase_user: FirebaseUser = Depends(verify_firebase_token),
) -> ScanStatusResponse:
    uid = firebase_user.uid
    ip_address = _client_ip(request)
    device_id = body.device_id or request.headers.get("X-Device-ID")
    redis = _async_redis()

    premium_profile = await _premium_profile(uid)
    if not premium_profile["is_premium"]:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Premium is required to run facial scans.")

    await _enforce_rate_limits(redis, uid=uid, ip_address=ip_address, device_id=device_id)

    scan_id = str(uuid.uuid4())
    front_path = _validated_user_upload_path(body.front_path, uid, "front")
    side_path = _validated_user_upload_path(body.side_path, uid, "side")

    # Validate both photos before failing so the app can tell the user exactly
    # which photo (or both) needs replacing, instead of stopping at the first.
    validated: dict[str, ValidatedImage] = {}
    rejections: list[dict[str, str]] = []
    try:
        for kind, path in (("front", front_path), ("side", side_path)):
            try:
                validated[kind] = _validate_storage_image(path, uid, kind)
            except HTTPException as exc:
                photos = _rejected_photos(exc)
                if photos is None:
                    raise
                rejections.extend(photos)
        if not rejections:
            rejections.extend(await _duplicate_image_rejections(redis, uid, list(validated.values())))
    except Exception:
        await _record_failed_upload(redis, uid)
        raise

    if rejections:
        await _record_failed_upload(redis, uid)
        all_duplicates = all(item["reason"] == "duplicate" for item in rejections)
        raise HTTPException(
            status.HTTP_409_CONFLICT if all_duplicates else status.HTTP_400_BAD_REQUEST,
            {
                "code": "PHOTO_REJECTED",
                "message": " ".join(item["message"] for item in rejections),
                "photos": rejections,
            },
        )

    front_image = validated["front"]
    side_image = validated["side"]
    # Start the cooldown only once a scan is actually queued, so fixing a
    # rejected photo and retrying straight away is not blocked.
    await redis.set(f"cooldown:user:{uid}:facial_scan", "1", ex=30)

    db = _firestore_client()
    scan_ref = db.collection(SCANS_COLLECTION).document(scan_id)
    expires_at = datetime.now(UTC) + timedelta(days=SCAN_RESULT_TTL_DAYS)
    front_scan_path = f"users/{uid}/scans/{scan_id}/front.jpg"
    side_scan_path = f"users/{uid}/scans/{scan_id}/side.jpg"

    scan_ref.set(
        {
            "id": scan_id,
            "scan_id": scan_id,
            "uid": uid,
            "ownerUid": uid,
            "email": firebase_user.email or body.email,
            "status": "uploaded",
            "saveImages": body.save_images,
            "sourceUploadPaths": {"front": front_path, "side": side_path},
            "imageHashes": {"front": front_image.sha256, "side": side_image.sha256},
            "imageMetrics": {
                "front": _image_metrics(front_image),
                "side": _image_metrics(side_image),
            },
            "createdAt": SERVER_TIMESTAMP,
            "updatedAt": SERVER_TIMESTAMP,
            "expiresAt": expires_at,
        }
    )

    _upload_private_scan_image(front_scan_path, front_image.sanitized_bytes)
    _upload_private_scan_image(side_scan_path, side_image.sanitized_bytes)
    _delete_storage_object(front_path)
    _delete_storage_object(side_path)

    scan_ref.update(
        {
            "status": "queued",
            "scanImagePaths": {"front": front_scan_path, "side": side_scan_path},
            "updatedAt": SERVER_TIMESTAMP,
        }
    )
    run_facial_scan.delay(scan_id)

    return ScanStatusResponse(
        status="queued",
        scan_id=scan_id,
        uid=uid,
        retry_after_seconds=POLL_RETRY_SECONDS,
        meta={"scanId": scan_id, "source": "scan-flow"},
    )


@router.get("/scan/{scan_id}", response_model=ScanStatusResponse)
async def get_scan_status(
    scan_id: str,
    firebase_user: FirebaseUser = Depends(verify_firebase_token),
) -> ScanStatusResponse:
    data = _scan_document(scan_id)
    if not data:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Scan not found.")

    if data.get("uid") != firebase_user.uid and data.get("ownerUid") != firebase_user.uid:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "This scan does not belong to the authenticated user.")

    status_value = str(data.get("status") or "failed")
    if status_value not in SCAN_STATUSES:
        status_value = "failed"

    if _is_expired(data):
        status_value = "expired"

    response = ScanStatusResponse(
        status=status_value,
        scan_id=scan_id,
        uid=firebase_user.uid,
        retry_after_seconds=None if status_value in {"completed", "failed", "expired"} else POLL_RETRY_SECONDS,
        error=str(data.get("error") or "") or None,
        email=str(data.get("email") or firebase_user.email or "") or None,
        subscription="premium",
        meta={
            "scanId": scan_id,
            "source": data.get("source") or "scan-flow",
            "type": data.get("Scantype") or "premium",
        },
    )

    if status_value == "completed":
        result = data.get("result") or data.get("jsonData")
        if not isinstance(result, dict):
            raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, "Completed scan is missing a result payload.")
        response.data = result

    return response


@celery_app.task(name="backend.scan_jobs.run_facial_scan")
def run_facial_scan(scan_id: str) -> None:
    _ensure_firebase_admin()
    redis = _redis()
    lock_key = f"lock:scan:{scan_id}"
    if not redis.set(lock_key, "1", nx=True, ex=ANALYSIS_LOCK_SECONDS):
        return

    scan_ref = _firestore_client().collection(SCANS_COLLECTION).document(scan_id)
    snapshot = scan_ref.get()
    if not snapshot.exists:
        redis.delete(lock_key)
        return

    data = snapshot.to_dict() or {}
    uid = str(data.get("uid") or data.get("ownerUid") or "")
    image_paths = data.get("scanImagePaths") or {}
    front_path = str(image_paths.get("front") or "")
    side_path = str(image_paths.get("side") or "")

    try:
        if not uid or not front_path or not side_path:
            raise RuntimeError("Scan document is missing uid or staged image paths.")

        scan_ref.update({"status": "processing", "processingStartedAt": SERVER_TIMESTAMP, "updatedAt": SERVER_TIMESTAMP})
        front_bytes = _download_storage_bytes(front_path)
        side_bytes = _download_storage_bytes(side_path)
        result = _analysis_callable()(
            front_image_bytes=front_bytes,
            side_image_bytes=side_bytes,
            uid=uid,
            scan_id=scan_id,
            email=data.get("email"),
        )
        if not isinstance(result, dict):
            raise RuntimeError("Facial analysis callable must return a dict.")

        scan_ref.update(
            {
                "status": "completed",
                "Scantype": "premium",
                "accessLevel": "premium",
                "jsonData": result,
                "result": result,
                "completedAt": SERVER_TIMESTAMP,
                "updatedAt": SERVER_TIMESTAMP,
            }
        )
        image_hashes = [value for value in (data.get("imageHashes") or {}).values() if value]
        if image_hashes:
            hashes_key = _scan_image_hashes_key(uid)
            redis.sadd(hashes_key, *image_hashes)
            redis.expire(hashes_key, 30 * 24 * 60 * 60)
    except Exception as exc:
        scan_ref.update(
            {
                "status": "failed",
                "error": str(exc)[:500],
                "failedAt": SERVER_TIMESTAMP,
                "updatedAt": SERVER_TIMESTAMP,
            }
        )
        redis.incr(f"abuse:user:{uid}:failed_uploads:daily")
        redis.expire(f"abuse:user:{uid}:failed_uploads:daily", 24 * 60 * 60)
    finally:
        save_images = bool(data.get("saveImages"))
        if not save_images:
            _delete_storage_object(front_path)
            _delete_storage_object(side_path)
        redis.delete(lock_key)


def _bearer_token(authorization: str | None) -> str | None:
    if not authorization:
        return None
    prefix = "Bearer "
    if not authorization.startswith(prefix):
        return None
    return authorization[len(prefix) :].strip() or None


def _ensure_firebase_admin() -> None:
    try:
        get_app()
    except ValueError:
        bucket = FIREBASE_STORAGE_BUCKET or None
        options = {"storageBucket": bucket} if bucket else None
        initialize_app(credentials.ApplicationDefault(), options=options)


def _firestore_client() -> Any:
    _ensure_firebase_admin()
    return firestore.client()


def _bucket() -> Any:
    _ensure_firebase_admin()
    if FIREBASE_STORAGE_BUCKET:
        return storage.bucket(FIREBASE_STORAGE_BUCKET)
    return storage.bucket()


def _redis() -> Redis:
    return Redis.from_url(REDIS_URL, decode_responses=True)


def _async_redis() -> AsyncRedis:
    return AsyncRedis.from_url(REDIS_URL, decode_responses=True)


async def _premium_profile(uid: str) -> dict[str, Any]:
    document = _firestore_client().collection(USERS_COLLECTION).document(uid).get()
    data = document.to_dict() if document.exists else {}
    data = data or {}
    values = {
        str(data.get("subscription") or "").lower(),
        str(data.get("plan") or "").lower(),
        str(data.get("tier") or "").lower(),
        str(data.get("entitlement") or "").lower(),
        str(data.get("subscriptionStatus") or "").lower(),
    }
    bool_flags = [
        data.get("isPremium"),
        data.get("premium"),
        data.get("paid"),
        data.get("hasPremium"),
    ]
    is_premium = bool(values & PREMIUM_VALUES) or any(value is True for value in bool_flags)

    expires_at = data.get("premiumExpiresAt") or data.get("subscriptionExpiresAt")
    if expires_at is not None and hasattr(expires_at, "timestamp"):
        is_premium = is_premium and expires_at.timestamp() > time.time()

    return {"is_premium": is_premium, "raw": data}


async def _enforce_rate_limits(redis: AsyncRedis, uid: str, ip_address: str, device_id: str | None) -> None:
    checks = [
        (f"rate:user:{uid}:facial_scan:daily", 50, 24 * 60 * 60, "Daily scan limit reached."),
        (f"rate:ip:{ip_address}:facial_scan:hourly", 20, 60 * 60, "Too many scan requests from this network."),
        (f"rate:user:{uid}:upload:10min", 5, 10 * 60, "Too many upload attempts. Wait a few minutes and try again."),
    ]
    if device_id:
        checks.append((f"rate:device:{device_id}:facial_scan:hourly", 10, 60 * 60, "Too many scan requests from this device."))

    failed_uploads = await redis.get(f"abuse:user:{uid}:failed_uploads:daily")
    if failed_uploads is not None and int(failed_uploads) >= 10:
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "Too many failed upload attempts today.")

    cooldown_key = f"cooldown:user:{uid}:facial_scan"
    if await redis.get(cooldown_key):
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "Wait before starting another scan.")

    for key, limit, window_seconds, message in checks:
        count = await redis.incr(key)
        if count == 1:
            await redis.expire(key, window_seconds)
        if count > limit:
            raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, message)


def _scan_image_hashes_key(uid: str) -> str:
    return f"abuse:user:{uid}:scan_image_hashes"


async def _duplicate_image_rejections(redis: AsyncRedis, uid: str, images: list[ValidatedImage]) -> list[dict[str, str]]:
    """Reject photos already used in a *completed* scan.

    Hashes are only recorded when a scan completes (see run_facial_scan), so
    retrying the same photos after a failed or cancelled scan still works.
    """
    key = _scan_image_hashes_key(uid)
    rejections = []
    for image in images:
        if await redis.sismember(key, image.sha256):
            rejections.append(_photo_rejection_item(image.kind, "duplicate"))
    return rejections


PHOTO_REJECTION_MESSAGES: dict[str, str] = {
    "no_face_front": "We couldn't find a face in your front photo. Look straight at the camera with your whole face in frame.",
    "no_face_side": "We couldn't find a side profile in your side photo. Turn fully sideways so your nose, lips, and chin show in outline.",
    "multiple_faces": "More than one face is in your {photo}. Make sure only you are in the shot.",
    "face_too_small": "Your face is too small in the {photo}. Move closer so your face fills the guide.",
    "unreadable": "Your {photo} couldn't be read. Pick a different photo or retake it in AIScend.",
    "bad_dimensions": "Your {photo} is too small or an unusual size. Use a normal camera photo.",
    "too_large": "Your {photo} file is too large. Retake it in AIScend.",
    "unsafe": "Your {photo} was blocked by our safety checks. Use a different photo.",
    "duplicate": "Your {photo} was already used in a recent scan. Take a new {photo}.",
    "missing": "Your {photo} didn't finish uploading. Try again.",
}


def _photo_rejection_item(kind: str, reason: str) -> dict[str, str]:
    template = PHOTO_REJECTION_MESSAGES.get(f"{reason}_{kind}") or PHOTO_REJECTION_MESSAGES[reason]
    return {"photo": kind, "reason": reason, "message": template.format(photo=f"{kind} photo")}


def _photo_rejection(kind: str, reason: str, status_code: int = status.HTTP_400_BAD_REQUEST) -> HTTPException:
    """An HTTP error that names the rejected photo so the app can point at it."""
    item = _photo_rejection_item(kind, reason)
    return HTTPException(status_code, {"code": "PHOTO_REJECTED", "message": item["message"], "photos": [item]})


def _rejected_photos(exc: HTTPException) -> list[dict[str, str]] | None:
    detail = exc.detail
    if isinstance(detail, dict) and detail.get("code") == "PHOTO_REJECTED":
        return list(detail.get("photos") or [])
    return None


async def _record_failed_upload(redis: AsyncRedis, uid: str) -> None:
    key = f"abuse:user:{uid}:failed_uploads:daily"
    await redis.incr(key)
    await redis.expire(key, 24 * 60 * 60)


def _validated_user_upload_path(path: str, uid: str, expected_kind: str) -> str:
    if "://" in path or path.startswith("/"):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Send a private Firebase Storage object path, not a URL.")

    normalized = posixpath.normpath(path.strip())
    expected_prefix = f"users/{uid}/uploads/"
    if not normalized.startswith(expected_prefix):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Upload path does not belong to the authenticated user.")

    filename = posixpath.basename(normalized)
    if not re.fullmatch(rf"{expected_kind}_[A-Za-z0-9._-]+\.(jpg|jpeg|png|webp)", filename, re.IGNORECASE):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, f"Invalid {expected_kind} upload filename.")

    extension = posixpath.splitext(filename)[1].lower()
    if extension not in ALLOWED_EXTENSIONS:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Unsupported image extension.")

    return normalized


def _validate_storage_image(path: str, uid: str, kind: Literal["front", "side"]) -> ValidatedImage:
    blob = _bucket().blob(path)
    if not blob.exists():
        raise _photo_rejection(kind, "missing", status.HTTP_404_NOT_FOUND)

    blob.reload()
    content_type = (blob.content_type or "").lower()
    if content_type not in ALLOWED_CONTENT_TYPES:
        raise _photo_rejection(kind, "unreadable")

    size = int(blob.size or 0)
    if size <= 0 or size > MAX_IMAGE_SIZE_BYTES:
        raise _photo_rejection(kind, "too_large", status.HTTP_413_REQUEST_ENTITY_TOO_LARGE)

    if blob.metadata and blob.metadata.get("uid") != uid:
        raise HTTPException(status.HTTP_403_FORBIDDEN, f"{kind.title()} image metadata owner does not match.")
    if blob.metadata and blob.metadata.get("kind") != kind:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, f"{kind.title()} image metadata kind is invalid.")

    raw_bytes = blob.download_as_bytes()
    sanitized, width, height = _decode_and_strip_metadata(raw_bytes, kind)
    face_count, face_area_ratio = _validate_face_geometry(sanitized, kind)
    image_hash = hashlib.sha256(sanitized).hexdigest()

    _run_nsfw_check_if_configured(sanitized, kind)

    return ValidatedImage(
        kind=kind,
        source_path=path,
        sanitized_bytes=sanitized,
        sha256=image_hash,
        width=width,
        height=height,
        content_type="image/jpeg",
        face_count=face_count,
        face_area_ratio=face_area_ratio,
    )


def _decode_and_strip_metadata(raw_bytes: bytes, kind: str) -> tuple[bytes, int, int]:
    try:
        image = Image.open(io.BytesIO(raw_bytes))
        image.verify()
        image = Image.open(io.BytesIO(raw_bytes))
    except (UnidentifiedImageError, OSError) as exc:
        raise _photo_rejection(kind, "unreadable") from exc

    image = ImageOps.exif_transpose(image).convert("RGB")
    width, height = image.size
    if min(width, height) < MIN_DIMENSION_PIXELS or max(width, height) > MAX_DIMENSION_PIXELS:
        raise _photo_rejection(kind, "bad_dimensions")

    output = io.BytesIO()
    image.save(output, format="JPEG", quality=92, optimize=True)
    return output.getvalue(), width, height


def _validate_face_geometry(image_bytes: bytes, kind: Literal["front", "side"]) -> tuple[int, float]:
    if cv2 is None or np is None:
        raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, "OpenCV face validation is not installed on the scan server.")

    image_array = np.frombuffer(image_bytes, dtype=np.uint8)
    image = cv2.imdecode(image_array, cv2.IMREAD_COLOR)
    if image is None:
        raise _photo_rejection(kind, "unreadable")

    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    cascade_name = "haarcascade_frontalface_default.xml" if kind == "front" else "haarcascade_profileface.xml"
    cascade_path = os.path.join(cv2.data.haarcascades, cascade_name)
    detector = cv2.CascadeClassifier(cascade_path)
    if detector.empty():
        raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, "Face detector is unavailable on the scan server.")

    image_height, image_width = gray.shape[:2]
    faces = [tuple(float(v) for v in face) for face in detector.detectMultiScale(gray, scaleFactor=1.08, minNeighbors=5, minSize=(80, 80))]
    if kind == "side":
        # The profile cascade only finds faces looking one way, so also search the
        # mirrored image. Map those boxes back to original coordinates so the same
        # face found both ways is not counted as two faces.
        flipped = cv2.flip(gray, 1)
        for x, y, w, h in detector.detectMultiScale(flipped, scaleFactor=1.08, minNeighbors=5, minSize=(80, 80)):
            faces.append((float(image_width - x - w), float(y), float(w), float(h)))

    faces = _distinct_faces(faces)
    if not faces:
        raise _photo_rejection(kind, "no_face")
    if len(faces) > 1:
        raise _photo_rejection(kind, "multiple_faces")

    x, y, width, height = faces[0]
    area_ratio = (width * height) / float(image_width * image_height)
    if area_ratio < MIN_FACE_AREA_RATIO:
        raise _photo_rejection(kind, "face_too_small")

    return 1, area_ratio


def _distinct_faces(boxes: list[tuple[float, float, float, float]]) -> list[tuple[float, float, float, float]]:
    """Merge duplicate detections of one face and drop tiny background hits.

    Haar cascades often return the same face twice (or a small false positive
    in the background), which used to reject valid photos as "multiple faces".
    """
    if not boxes:
        return []

    def area(box: tuple[float, float, float, float]) -> float:
        return box[2] * box[3]

    def overlap(a: tuple[float, float, float, float], b: tuple[float, float, float, float]) -> float:
        left, top = max(a[0], b[0]), max(a[1], b[1])
        right, bottom = min(a[0] + a[2], b[0] + b[2]), min(a[1] + a[3], b[1] + b[3])
        if right <= left or bottom <= top:
            return 0.0
        # Relative to the smaller box so a box nested inside another counts as a duplicate.
        return (right - left) * (bottom - top) / min(area(a), area(b))

    ordered = sorted(boxes, key=area, reverse=True)
    largest_area = area(ordered[0])
    distinct: list[tuple[float, float, float, float]] = []
    for box in ordered:
        if area(box) < largest_area * 0.2:
            continue
        if any(overlap(box, kept) > 0.3 for kept in distinct):
            continue
        distinct.append(box)
    return distinct


def _run_nsfw_check_if_configured(image_bytes: bytes, kind: str) -> None:
    callable_path = os.getenv("AISCEND_NSFW_CHECK_CALLABLE")
    if not callable_path:
        return
    verdict = _load_callable(callable_path)(image_bytes=image_bytes, kind=kind)
    if verdict is False or (isinstance(verdict, dict) and verdict.get("is_nsfw") is True):
        raise _photo_rejection(kind, "unsafe")


def _upload_private_scan_image(path: str, image_bytes: bytes) -> None:
    blob = _bucket().blob(path)
    blob.cache_control = "private, max-age=0, no-store"
    blob.upload_from_string(image_bytes, content_type="image/jpeg")
    blob.patch()


def _download_storage_bytes(path: str) -> bytes:
    blob = _bucket().blob(path)
    if not blob.exists():
        raise RuntimeError(f"Missing staged scan image: {path}")
    return blob.download_as_bytes()


def _delete_storage_object(path: str | None) -> None:
    if not path:
        return
    try:
        blob = _bucket().blob(path)
        if blob.exists():
            blob.delete()
    except Exception:
        pass


def _scan_document(scan_id: str) -> dict[str, Any] | None:
    if not re.fullmatch(r"[A-Za-z0-9_-]{8,80}", scan_id):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Invalid scan id.")
    snapshot = _firestore_client().collection(SCANS_COLLECTION).document(scan_id).get()
    if not snapshot.exists:
        return None
    data = snapshot.to_dict() or {}
    data["_id"] = snapshot.id
    return data


def _is_expired(data: dict[str, Any]) -> bool:
    expires_at = data.get("expiresAt")
    if expires_at is None or not hasattr(expires_at, "timestamp"):
        return False
    return expires_at.timestamp() <= time.time()


def _analysis_callable() -> Callable[..., dict[str, Any]]:
    callable_path = os.getenv("AISCEND_FACE_ANALYSIS_CALLABLE")
    if not callable_path:
        raise RuntimeError("AISCEND_FACE_ANALYSIS_CALLABLE is not configured.")
    return _load_callable(callable_path)


def _load_callable(callable_path: str) -> Callable[..., Any]:
    module_name, separator, function_name = callable_path.partition(":")
    if not separator:
        raise RuntimeError(f"Invalid callable path: {callable_path}")
    module = importlib.import_module(module_name)
    function = getattr(module, function_name)
    if not callable(function):
        raise RuntimeError(f"Configured object is not callable: {callable_path}")
    return function


def _image_metrics(image: ValidatedImage) -> dict[str, Any]:
    return {
        "width": image.width,
        "height": image.height,
        "contentType": image.content_type,
        "sha256": image.sha256,
        "faceCount": image.face_count,
        "faceAreaRatio": round(image.face_area_ratio, 4),
    }


def _client_ip(request: Request) -> str:
    forwarded_for = request.headers.get("X-Forwarded-For")
    if forwarded_for:
        return forwarded_for.split(",", 1)[0].strip()
    if request.client:
        return request.client.host
    return "unknown"
