"""Authenticated upload endpoint for VoiceMaxxing acoustic analysis."""

from __future__ import annotations

import hashlib
import json
import logging
import os
import re
import time
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

from fastapi import APIRouter, Depends, File, Form, Header, HTTPException, Request, Response, UploadFile, status
from starlette.concurrency import run_in_threadpool

from backend.scan_jobs import FirebaseUser, _firestore_client, verify_firebase_token
from backend.voice_analysis import ANALYSIS_VERSION
from backend.voice_analysis.models import AnalysisConfig, VoiceAnalysisResponse
from backend.voice_analysis.preprocessing import AudioDecodeError, decode_and_preprocess, validate_upload_metadata
from backend.voice_analysis.scoring import analyse_audio

router = APIRouter(prefix="/voice", tags=["voice"])
logger = logging.getLogger("aiscend.voice_analysis")
SESSION_ID_PATTERN = re.compile(r"^[A-Za-z0-9_-]{1,128}$")


def _uid_hash(uid: str) -> str:
    salt = os.getenv("AISCEND_LOG_HASH_SALT", "aiscend-voice")
    return hashlib.sha256(f"{salt}:{uid}".encode()).hexdigest()[:16]


def _request_id(candidate: str | None) -> str:
    if candidate and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", candidate): return candidate
    return str(uuid.uuid4())


async def _read_limited(upload: UploadFile, maximum_bytes: int) -> bytes:
    chunks: list[bytes] = []
    size = 0
    while chunk := await upload.read(1024 * 1024):
        size += len(chunk)
        if size > maximum_bytes:
            raise HTTPException(status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, "Audio file exceeds the configured size limit.")
        chunks.append(chunk)
    return b"".join(chunks)


def _persist_analysis(uid: str, session_id: str, result: VoiceAnalysisResponse) -> None:
    payload = result.model_dump(mode="json")
    pitch = payload["pitch"]
    rhythm = payload["rhythm"]
    resonance = payload["resonance"]
    metrics = {
        "averagePitchHz": pitch["average_hz"], "medianPitchHz": pitch["median_hz"],
        "minimumPitchHz": pitch["minimum_reliable_hz"], "maximumPitchHz": pitch["maximum_reliable_hz"],
        "pitchRangeHz": (pitch["comfortable_high_hz"] - pitch["comfortable_low_hz"]) if pitch["comfortable_high_hz"] is not None and pitch["comfortable_low_hz"] is not None else None,
        "pitchRangeSemitones": pitch["range_semitones"], "pitchVariation": pitch["standard_deviation_semitones"],
        "voicedPercentage": pitch["voiced_percentage"], "speakingRateWordsPerMinute": rhythm["speaking_rate_wpm"],
        "averagePauseDuration": rhythm["average_pause_seconds"], "vocalStabilityScore": pitch["pitch_stability"],
        "estimatedResonanceScore": resonance["estimated_resonance_score"], "confidenceScore": payload["quality"]["confidence"],
    }
    # The contour remains in backendAnalysis for versioned comparisons; clients
    # can continue reading the established camelCase metrics envelope.
    _firestore_client().collection("users").document(uid).collection("voiceSessions").document(session_id).set({
        "id": session_id, "userId": uid, "createdAt": datetime.now(UTC), "durationSeconds": payload["recording"]["duration_seconds"],
        "metrics": metrics, "backendAnalysis": payload, "analysisVersion": ANALYSIS_VERSION, "updatedAt": datetime.now(UTC),
    }, merge=True)


def _load_recent_history(uid: str) -> list[dict[str, Any]]:
    cutoff = datetime.now(UTC) - timedelta(days=30)
    snapshots = _firestore_client().collection("users").document(uid).collection("voiceSessions").order_by("createdAt", direction="DESCENDING").limit(60).stream()
    rows: list[dict[str, Any]] = []
    for snapshot in snapshots:
        value = snapshot.to_dict() or {}
        created = value.get("createdAt")
        if hasattr(created, "datetime"): created = created.datetime
        if isinstance(created, datetime) and created.tzinfo is None: created = created.replace(tzinfo=UTC)
        if not isinstance(created, datetime) or created >= cutoff: rows.append(value)
    return rows


@router.post("/analyse", response_model=VoiceAnalysisResponse)
async def analyse_voice(
    request: Request,
    response: Response,
    file: UploadFile = File(...),
    save_analysis: bool = Form(False),
    session_id: str | None = Form(None),
    pitch_min_hz: float | None = Form(None),
    pitch_max_hz: float | None = Form(None),
    reported_pain: bool = Form(False),
    reported_hoarseness: bool = Form(False),
    training_duration_minutes: float = Form(0, ge=0, le=240),
    repeated_low_pitch_attempts: bool = Form(False),
    firebase_user: FirebaseUser = Depends(verify_firebase_token),
    x_request_id: str | None = Header(default=None, alias="X-Request-ID"),
) -> VoiceAnalysisResponse:
    del request
    request_id = _request_id(x_request_id)
    response.headers["X-Request-ID"] = request_id
    started = time.perf_counter()
    timings: dict[str, float] = {}
    log: dict[str, Any] = {"event": "voice_analysis", "request_id": request_id, "user_id_hash": _uid_hash(firebase_user.uid), "analysis_version": ANALYSIS_VERSION, "input_format": file.content_type or "unknown"}
    try:
        try:
            config = AnalysisConfig.from_environment(pitch_min_hz=pitch_min_hz, pitch_max_hz=pitch_max_hz)
        except ValueError as exc:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(exc)) from exc
        try:
            validate_upload_metadata(file.filename, file.content_type)
        except AudioDecodeError as exc:
            raise HTTPException(status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, str(exc)) from exc

        stage = time.perf_counter()
        data = await _read_limited(file, config.maximum_file_bytes)
        timings["upload_read_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
        stage = time.perf_counter()
        try:
            audio = await run_in_threadpool(decode_and_preprocess, data, file.filename, file.content_type, config)
        except AudioDecodeError as exc:
            code = status.HTTP_413_REQUEST_ENTITY_TOO_LARGE if "too large" in str(exc).lower() or "limit" in str(exc).lower() else status.HTTP_422_UNPROCESSABLE_CONTENT
            raise HTTPException(code, str(exc)) from exc
        timings["decode_preprocess_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
        log["audio_duration_seconds"] = round(audio.duration_seconds, 3)
        log["input_format"] = audio.input_format

        stage = time.perf_counter()
        try:
            history = await run_in_threadpool(_load_recent_history, firebase_user.uid)
            log["history_session_count"] = len(history)
        except Exception as history_error:
            history = []
            log["history_lookup_exception_type"] = type(history_error).__name__
        timings["history_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
        coaching_context = {
            "history": history, "reported_pain": reported_pain, "reported_hoarseness": reported_hoarseness,
            "training_duration_minutes": training_duration_minutes,
            "repeated_low_pitch_attempts": repeated_low_pitch_attempts,
        }
        stage = time.perf_counter()
        analysis_timings: dict[str, float] = {}
        result = await run_in_threadpool(analyse_audio, audio, config, analysis_timings, coaching_context)
        timings["analysis_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
        timings.update(analysis_timings)
        if result.quality.confidence < 0.45:
            log["quality_failure"] = result.quality.warnings or ["low_confidence"]

        if save_analysis:
            identifier = session_id or str(uuid.uuid4())
            if not SESSION_ID_PATTERN.fullmatch(identifier):
                raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "session_id contains unsupported characters.")
            stage = time.perf_counter()
            await run_in_threadpool(_persist_analysis, firebase_user.uid, identifier, result)
            timings["firestore_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
        log["status"] = "success"
        return result
    except HTTPException as exc:
        log.update({"status": "rejected", "quality_failure": exc.detail, "exception_type": type(exc).__name__})
        raise
    except Exception as exc:
        log.update({"status": "failed", "exception_type": type(exc).__name__})
        raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, "Voice analysis failed safely.") from exc
    finally:
        await file.close()
        timings["total_ms"] = round((time.perf_counter() - started) * 1_000, 2)
        log["stage_timings_ms"] = timings
        logger.info(json.dumps(log, separators=(",", ":"), default=str))
