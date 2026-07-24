"""Safe decoding and dynamics-preserving PCM preprocessing."""

from __future__ import annotations

import io
import math
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

from backend.voice_analysis.models import AnalysisConfig, AudioSignal


class AudioDecodeError(ValueError):
    pass


ALLOWED_CONTENT_TYPES = {
    "audio/wav", "audio/x-wav", "audio/wave", "audio/vnd.wave",
    "audio/flac", "audio/x-flac", "audio/aiff", "audio/x-aiff",
    "audio/ogg", "audio/x-caf", "application/octet-stream",
}
ALLOWED_EXTENSIONS = {".wav", ".wave", ".flac", ".aif", ".aiff", ".ogg", ".caf"}
ALLOWED_FORMATS = {"WAV", "WAVEX", "FLAC", "AIFF", "OGG", "CAF"}


def validate_upload_metadata(filename: str | None, content_type: str | None) -> None:
    extension = Path(filename or "").suffix.lower()
    mime = (content_type or "application/octet-stream").split(";", 1)[0].strip().lower()
    if extension not in ALLOWED_EXTENSIONS or mime not in ALLOWED_CONTENT_TYPES:
        raise AudioDecodeError("Unsupported audio type. Upload WAV, FLAC, AIFF, OGG, or CAF audio.")


def decode_and_preprocess(data: bytes, filename: str | None, content_type: str | None, config: AnalysisConfig) -> AudioSignal:
    validate_upload_metadata(filename, content_type)
    if not data:
        raise AudioDecodeError("The uploaded audio file is empty.")
    if len(data) > config.maximum_file_bytes:
        raise AudioDecodeError("The uploaded audio file is too large.")

    try:
        with sf.SoundFile(io.BytesIO(data)) as audio_file:
            if audio_file.format.upper() not in ALLOWED_FORMATS:
                raise AudioDecodeError(f"Unsupported decoded audio format: {audio_file.format}.")
            original_rate = int(audio_file.samplerate)
            channels = int(audio_file.channels)
            if original_rate < 4_000 or original_rate > 384_000 or channels < 1 or channels > 8:
                raise AudioDecodeError("The audio stream has unsupported channel or sample-rate metadata.")
            samples = audio_file.read(dtype="float32", always_2d=True)
            input_format = audio_file.format.upper()
    except AudioDecodeError:
        raise
    except (RuntimeError, ValueError, TypeError) as exc:
        raise AudioDecodeError("The uploaded audio could not be decoded or is corrupt.") from exc

    if samples.size == 0 or not np.isfinite(samples).all():
        raise AudioDecodeError("The decoded audio contains no usable finite samples.")
    duration = samples.shape[0] / original_rate
    if duration < config.minimum_duration_seconds:
        raise AudioDecodeError(f"Record at least {config.minimum_duration_seconds:g} seconds.")
    if duration > config.maximum_duration_seconds:
        raise AudioDecodeError(f"Recording exceeds the {config.maximum_duration_seconds:g}-second limit.")

    mono = np.mean(samples, axis=1, dtype=np.float64).astype(np.float32)
    mono -= np.float32(np.mean(mono, dtype=np.float64))
    if original_rate != config.sample_rate:
        divisor = math.gcd(original_rate, config.sample_rate)
        mono = resample_poly(mono, config.sample_rate // divisor, original_rate // divisor).astype(np.float32)

    # Only attenuate illegal/full-scale decoded values; never amplify quiet audio.
    peak = float(np.max(np.abs(mono)))
    if peak > 0.99:
        mono *= np.float32(0.99 / peak)
    return AudioSignal(
        samples=np.ascontiguousarray(mono), sample_rate=config.sample_rate,
        duration_seconds=len(mono) / config.sample_rate, input_format=input_format,
        original_sample_rate=original_rate, original_channels=channels,
    )


def frame_signal(samples: np.ndarray, frame_length: int, hop_length: int) -> np.ndarray:
    if len(samples) < frame_length:
        return np.empty((0, frame_length), dtype=np.float32)
    count = 1 + (len(samples) - frame_length) // hop_length
    shape = (count, frame_length)
    strides = (samples.strides[0] * hop_length, samples.strides[0])
    return np.lib.stride_tricks.as_strided(samples, shape=shape, strides=strides, writeable=False)
