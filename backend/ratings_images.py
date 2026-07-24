"""Ratings upload validation, EXIF stripping, normalization and thumbnails."""

from __future__ import annotations

import hashlib
import importlib
import io
import os
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any, Callable

from fastapi import HTTPException, status
from PIL import Image, ImageFilter, ImageOps, ImageStat, UnidentifiedImageError

try:
    import cv2
    import numpy as np
except Exception:  # pragma: no cover
    cv2 = None
    np = None

from backend.ratings_models import AgeEligibilityStatus, ImageValidationResult, ModerationDecision

ALLOWED_MIME_TYPES = {"image/jpeg", "image/png", "image/webp"}
MAX_BYTES = int(os.getenv("AISCEND_RATINGS_MAX_IMAGE_BYTES", str(8 * 1024 * 1024)))
MAX_PIXELS = int(os.getenv("AISCEND_RATINGS_MAX_PIXELS", "24000000"))
MIN_DIMENSION = int(os.getenv("AISCEND_RATINGS_MIN_DIMENSION", "480"))
MIN_FACE_RATIO = float(os.getenv("AISCEND_RATINGS_MIN_FACE_RATIO", "0.06"))
VALIDATOR_VERSION = "ratings-image-v1"
MODERATION_VERSION = "ratings-moderation-v1"


@dataclass(frozen=True)
class ProcessedRatingImage:
    display_bytes: bytes
    thumbnail_bytes: bytes
    moderation_bytes: bytes
    width: int
    height: int
    sha256: str
    perceptual_hash: str
    face_box: dict[str, float] | None
    validation: ImageValidationResult
    moderation: dict[str, Any]
    age_eligibility: dict[str, Any]


def process_rating_image(raw: bytes, content_type: str, duplicate: bool = False, detector: Callable[..., dict[str, Any]] | None = None) -> ProcessedRatingImage:
    if content_type.lower() not in ALLOWED_MIME_TYPES:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "unsupported_file")
    if not raw or len(raw) > MAX_BYTES:
        raise HTTPException(413, "oversized_image")
    try:
        source = Image.open(io.BytesIO(raw))
        source.verify()
        source = Image.open(io.BytesIO(raw))
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "unsupported_file") from exc

    source = ImageOps.exif_transpose(source).convert("RGB")
    width, height = source.size
    if width * height > MAX_PIXELS or min(width, height) < MIN_DIMENSION:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "unsupported_file")
    source.thumbnail((1600, 1600), Image.Resampling.LANCZOS)
    display_bytes = _jpeg(source, 90)
    thumb = ImageOps.fit(source, (360, 480), method=Image.Resampling.LANCZOS)
    thumbnail_bytes = _jpeg(thumb, 84)
    moderation = ImageOps.fit(source, (768, 768), method=Image.Resampling.LANCZOS)
    moderation_bytes = _jpeg(moderation, 88)

    signals = (detector or _configured_detector() or _local_detector)(display_bytes=display_bytes, image=source)
    face_count = int(signals.get("faceCount", 0))
    face_ratio = float(signals.get("faceAreaRatio", 0.0))
    lighting_passed = float(ImageStat.Stat(source.convert("L")).mean[0]) >= 35.0
    blur_passed = float(signals.get("blurScore", _blur_score(source))) >= 35.0
    face_size_passed = face_ratio >= MIN_FACE_RATIO
    obstruction_passed = not bool(signals.get("faceObstructed", False))
    likely_screenshot = bool(signals.get("likelyScreenshot", False))
    likely_synthetic = bool(signals.get("likelySyntheticImage", False))
    likely_screen = bool(signals.get("likelyImageOfScreen", False))
    rejection = _rejection_reason(face_count, face_size_passed, lighting_passed, blur_passed, obstruction_passed, duplicate, likely_screenshot, likely_synthetic, likely_screen)
    validation = ImageValidationResult(
        passed=rejection is None,
        rejectionReason=rejection,
        faceDetected=face_count > 0,
        faceCount=face_count,
        faceSizePassed=face_size_passed,
        faceVisibilityPassed=obstruction_passed,
        lightingPassed=lighting_passed,
        blurPassed=blur_passed,
        obstructionPassed=obstruction_passed,
        likelyScreenshot=likely_screenshot,
        likelyDuplicate=duplicate,
        likelySyntheticImage=likely_synthetic,
        likelyImageOfScreen=likely_screen,
        checkedAt=datetime.now(UTC),
        validatorVersion=VALIDATOR_VERSION,
    )
    moderation_decision = str(signals.get("moderationDecision", ModerationDecision.MANUAL_REVIEW.value))
    if moderation_decision not in {item.value for item in ModerationDecision}:
        moderation_decision = ModerationDecision.MANUAL_REVIEW.value
    age_status = str(signals.get("ageEligibility", AgeEligibilityStatus.MANUAL_REVIEW.value))
    if age_status not in {item.value for item in AgeEligibilityStatus}:
        age_status = AgeEligibilityStatus.MANUAL_REVIEW.value
    return ProcessedRatingImage(
        display_bytes, thumbnail_bytes, moderation_bytes, source.width, source.height,
        hashlib.sha256(display_bytes).hexdigest(), _average_hash(source), signals.get("faceBoundingBox"), validation,
        {"decision": moderation_decision, "reasonCodes": list(signals.get("moderationReasonCodes", [])), "automatedCheckedAt": datetime.now(UTC), "moderationVersion": MODERATION_VERSION},
        {"status": age_status, "checkedAt": datetime.now(UTC), "version": VALIDATOR_VERSION},
    )


def _rejection_reason(face_count: int, face_size: bool, lighting: bool, blur: bool, visible: bool, duplicate: bool, screenshot: bool, synthetic: bool, screen: bool) -> str | None:
    if face_count == 0: return "no_person_detected"
    if face_count != 1: return "multiple_people_detected"
    if not face_size: return "face_too_small"
    if not visible: return "face_obstructed"
    if not lighting: return "image_too_dark"
    if not blur: return "image_too_blurry"
    if duplicate: return "suspected_duplicate"
    if screenshot: return "suspected_image_of_screen"
    if synthetic: return "suspected_synthetic_image"
    if screen: return "suspected_image_of_screen"
    return None


def _jpeg(image: Image.Image, quality: int) -> bytes:
    output = io.BytesIO()
    image.save(output, "JPEG", quality=quality, optimize=True)  # no EXIF/ICC/GPS metadata copied
    return output.getvalue()


def _average_hash(image: Image.Image) -> str:
    small = image.convert("L").resize((8, 8), Image.Resampling.LANCZOS)
    values = list(small.get_flattened_data() if hasattr(small, "get_flattened_data") else small.getdata())
    mean = sum(values) / len(values)
    return f"{sum((1 << index) for index, value in enumerate(values) if value >= mean):016x}"


def _blur_score(image: Image.Image) -> float:
    edges = image.convert("L").filter(ImageFilter.FIND_EDGES)
    return float(ImageStat.Stat(edges).var[0])


def _local_detector(**kwargs: Any) -> dict[str, Any]:
    if cv2 is None or np is None:
        return {"faceCount": 0, "faceAreaRatio": 0.0, "moderationDecision": "manual_review", "ageEligibility": "manual_review"}
    data = kwargs["display_bytes"]
    frame = cv2.imdecode(np.frombuffer(data, np.uint8), cv2.IMREAD_GRAYSCALE)
    detector = cv2.CascadeClassifier(os.path.join(cv2.data.haarcascades, "haarcascade_frontalface_default.xml"))
    faces = list(detector.detectMultiScale(frame, 1.08, 5, minSize=(80, 80)))
    box = None
    ratio = 0.0
    if len(faces) == 1:
        x, y, w, h = [float(value) for value in faces[0]]
        ratio = w * h / float(frame.shape[0] * frame.shape[1])
        box = {"x": x / frame.shape[1], "y": y / frame.shape[0], "width": w / frame.shape[1], "height": h / frame.shape[0]}
    return {"faceCount": len(faces), "faceAreaRatio": ratio, "faceBoundingBox": box, "moderationDecision": "manual_review", "ageEligibility": "manual_review"}


def _configured_detector() -> Callable[..., dict[str, Any]] | None:
    path = os.getenv("AISCEND_RATINGS_VALIDATOR_CALLABLE")
    if not path: return None
    module, _, name = path.partition(":")
    return getattr(importlib.import_module(module), name)
