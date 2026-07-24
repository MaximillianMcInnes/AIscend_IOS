"""Typed configuration, intermediate values, and API response models."""

from __future__ import annotations

import os
from dataclasses import dataclass, field

import numpy as np
from pydantic import BaseModel, ConfigDict, Field


@dataclass(frozen=True)
class AnalysisConfig:
    sample_rate: int = 16_000
    frame_seconds: float = 0.050
    hop_seconds: float = 0.010
    pitch_min_hz: float = 65.0
    pitch_max_hz: float = 400.0
    yin_threshold: float = 0.18
    pitch_confidence_threshold: float = 0.70
    minimum_duration_seconds: float = 2.0
    maximum_duration_seconds: float = 180.0
    maximum_file_bytes: int = 20 * 1024 * 1024
    sustained_frames: int = 3

    @classmethod
    def from_environment(cls, *, pitch_min_hz: float | None = None, pitch_max_hz: float | None = None) -> "AnalysisConfig":
        minimum = pitch_min_hz if pitch_min_hz is not None else float(os.getenv("AISCEND_VOICE_MIN_PITCH_HZ", "65"))
        maximum = pitch_max_hz if pitch_max_hz is not None else float(os.getenv("AISCEND_VOICE_MAX_PITCH_HZ", "400"))
        if not 40 <= minimum < maximum <= 1_000:
            raise ValueError("Pitch bounds must satisfy 40 <= minimum < maximum <= 1000 Hz.")
        return cls(
            pitch_min_hz=minimum,
            pitch_max_hz=maximum,
            maximum_file_bytes=int(os.getenv("AISCEND_VOICE_MAX_FILE_BYTES", str(20 * 1024 * 1024))),
            maximum_duration_seconds=float(os.getenv("AISCEND_VOICE_MAX_DURATION_SECONDS", "180")),
        )

    @property
    def frame_length(self) -> int:
        return round(self.sample_rate * self.frame_seconds)

    @property
    def hop_length(self) -> int:
        return round(self.sample_rate * self.hop_seconds)


@dataclass(frozen=True)
class AudioSignal:
    samples: np.ndarray
    sample_rate: int
    duration_seconds: float
    input_format: str
    original_sample_rate: int
    original_channels: int


@dataclass(frozen=True)
class SignalQuality:
    peak_amplitude: float
    rms_amplitude: float
    clipping_percentage: float
    silence_percentage: float
    signal_to_noise_db: float
    frame_rms: np.ndarray = field(repr=False)
    active_frames: np.ndarray = field(repr=False)
    warnings: tuple[str, ...] = ()


@dataclass(frozen=True)
class PitchTrack:
    timestamps: np.ndarray
    frequencies: np.ndarray
    confidences: np.ndarray
    voiced: np.ndarray
    statistics: dict[str, float | None]


@dataclass(frozen=True)
class RhythmEstimate:
    speaking_rate_wpm: float | None
    average_pause_seconds: float | None
    pause_count: int


@dataclass(frozen=True)
class ResonanceEstimate:
    spectral_centroid_hz: float | None
    spectral_rolloff_hz: float | None
    low_high_energy_ratio: float | None
    resonance_score: float | None


class RecordingResponse(BaseModel):
    duration_seconds: float
    sample_rate: int
    voiced_percentage: float
    silence_percentage: float
    clipping_percentage: float


class PitchFrameResponse(BaseModel):
    timestamp_seconds: float
    frequency_hz: float | None
    confidence: float
    is_voiced: bool


class PitchResponse(BaseModel):
    arithmetic_mean_hz: float | None
    average_hz: float | None = Field(description="Robust 10% trimmed mean")
    trimmed_mean_hz: float | None
    median_hz: float | None
    minimum_reliable_hz: float | None
    maximum_reliable_hz: float | None
    comfortable_low_hz: float | None
    comfortable_high_hz: float | None
    standard_deviation_hz: float | None
    standard_deviation_semitones: float | None
    interquartile_range_hz: float | None
    range_semitones: float | None
    voiced_percentage: float
    pitch_stability: float | None
    variation_score: float | None
    vocal_fry_likelihood: float | None
    contour: list[PitchFrameResponse]


class RhythmResponse(BaseModel):
    speaking_rate_wpm: float | None
    average_pause_seconds: float | None
    pause_count: int
    method: str = "acoustic_syllable_rate_estimate"


class ResonanceResponse(BaseModel):
    spectral_centroid_hz: float | None
    spectral_rolloff_hz: float | None
    low_high_energy_ratio: float | None
    estimated_resonance_score: float | None
    method: str = "approximate_spectral_characteristics"


class QualityResponse(BaseModel):
    confidence: float
    warnings: list[str]
    signal_to_noise_db: float


class CoachingPointResponse(BaseModel):
    category: str
    score: int
    status: str
    observation: str
    recommendation: str
    exercise_ids: list[str]
    priority: str


class CoachingResponse(BaseModel):
    summary: str
    strengths: list[CoachingPointResponse]
    priorities: list[CoachingPointResponse]
    recommended_exercises: list[str]
    safety_warnings: list[str]
    next_session_goal: str


class VoiceAnalysisResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    status: str = "success"
    analysis_version: str = "voice-v1"
    recording: RecordingResponse
    pitch: PitchResponse
    rhythm: RhythmResponse
    resonance: ResonanceResponse
    quality: QualityResponse
    coaching: CoachingResponse
