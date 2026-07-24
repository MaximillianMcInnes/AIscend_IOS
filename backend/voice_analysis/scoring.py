"""Analysis orchestration and confidence scoring."""

from __future__ import annotations

import time

import numpy as np

from backend.voice_analysis.coaching_features import coaching_features, vocal_fry_likelihood
from backend.voice_analysis.models import AnalysisConfig, AudioSignal, CoachingResponse, PitchFrameResponse, PitchResponse, QualityResponse, RecordingResponse, ResonanceResponse, RhythmResponse, VoiceAnalysisResponse
from backend.voice_analysis.pitch import track_pitch
from backend.voice_analysis.quality import analyse_quality
from backend.voice_analysis.resonance import analyse_resonance
from backend.voice_analysis.rhythm import analyse_rhythm


def confidence_score(duration: float, voiced_percentage: float, quality, pitch_confidences: np.ndarray) -> float:
    duration_score = float(np.clip((duration - 1) / 9, 0, 1))
    voiced_score = float(np.clip(voiced_percentage / 55, 0, 1))
    snr_score = float(np.clip((quality.signal_to_noise_db - 5) / 20, 0, 1))
    tracking_score = float(np.mean(pitch_confidences[pitch_confidences > 0])) if np.any(pitch_confidences > 0) else 0.0
    clipping_score = float(np.clip(1 - quality.clipping_percentage / 2, 0, 1))
    silence_score = float(np.clip(1 - max(0, quality.silence_percentage - 55) / 45, 0, 1))
    return float(np.clip(0.15 * duration_score + 0.20 * voiced_score + 0.20 * snr_score + 0.25 * tracking_score + 0.10 * clipping_score + 0.10 * silence_score, 0, 1))


def analyse_audio(audio: AudioSignal, config: AnalysisConfig, stage_timings: dict[str, float] | None = None, coaching_context: dict | None = None) -> VoiceAnalysisResponse:
    stage_timings = stage_timings if stage_timings is not None else {}
    stage = time.perf_counter()
    quality = analyse_quality(audio.samples, config)
    stage_timings["quality_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
    stage = time.perf_counter()
    pitch = track_pitch(audio.samples, quality, config)
    stage_timings["pitch_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
    stage = time.perf_counter()
    rhythm = analyse_rhythm(quality, audio.duration_seconds, config)
    stage_timings["rhythm_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
    stage = time.perf_counter()
    resonance = analyse_resonance(audio.samples, audio.sample_rate, quality, config.frame_length, config.hop_length)
    stage_timings["resonance_ms"] = round((time.perf_counter() - stage) * 1_000, 2)
    confidence = confidence_score(audio.duration_seconds, float(pitch.statistics["voiced_percentage"] or 0), quality, pitch.confidences)
    warnings = list(quality.warnings)
    if pitch.statistics["voiced_percentage"] < 15: warnings.append("insufficient_voiced_audio")
    stats = pitch.statistics
    authoritative = confidence >= 0.45
    value = lambda key: stats[key] if authoritative else None
    contour = [PitchFrameResponse(timestamp_seconds=round(float(t), 4), frequency_hz=round(float(f), 3) if np.isfinite(f) else None, confidence=round(float(c), 4), is_voiced=bool(v)) for t, f, c, v in zip(pitch.timestamps, pitch.frequencies, pitch.confidences, pitch.voiced)]
    coaching = coaching_features(pitch, rhythm, resonance, quality, confidence, audio.duration_seconds, **(coaching_context or {}))
    return VoiceAnalysisResponse(
        recording=RecordingResponse(duration_seconds=round(audio.duration_seconds, 3), sample_rate=audio.sample_rate, voiced_percentage=round(float(stats["voiced_percentage"] or 0), 2), silence_percentage=round(quality.silence_percentage, 2), clipping_percentage=round(quality.clipping_percentage, 3)),
        pitch=PitchResponse(arithmetic_mean_hz=value("arithmetic_mean_hz"), average_hz=value("trimmed_mean_hz"), trimmed_mean_hz=value("trimmed_mean_hz"), median_hz=value("median_hz"), minimum_reliable_hz=value("minimum_reliable_hz"), maximum_reliable_hz=value("maximum_reliable_hz"), comfortable_low_hz=value("comfortable_low_hz"), comfortable_high_hz=value("comfortable_high_hz"), standard_deviation_hz=value("standard_deviation_hz"), standard_deviation_semitones=value("standard_deviation_semitones"), interquartile_range_hz=value("interquartile_range_hz"), range_semitones=value("range_semitones"), voiced_percentage=round(float(stats["voiced_percentage"] or 0), 2), pitch_stability=value("pitch_stability"), variation_score=value("variation_score"), vocal_fry_likelihood=vocal_fry_likelihood(pitch) if authoritative else None, contour=contour),
        rhythm=RhythmResponse(speaking_rate_wpm=rhythm.speaking_rate_wpm, average_pause_seconds=rhythm.average_pause_seconds, pause_count=rhythm.pause_count),
        resonance=ResonanceResponse(spectral_centroid_hz=resonance.spectral_centroid_hz, spectral_rolloff_hz=resonance.spectral_rolloff_hz, low_high_energy_ratio=resonance.low_high_energy_ratio, estimated_resonance_score=resonance.resonance_score),
        quality=QualityResponse(confidence=round(confidence, 4), warnings=warnings, signal_to_noise_db=round(quality.signal_to_noise_db, 2)),
        coaching=CoachingResponse(**coaching),
    )
