"""FFT-accelerated YIN pitch tracking with continuity and harmonic validation."""

from __future__ import annotations

import math

import numpy as np
from scipy.ndimage import median_filter

from backend.voice_analysis.models import AnalysisConfig, PitchTrack, SignalQuality
from backend.voice_analysis.preprocessing import frame_signal


def _yin_frame(frame: np.ndarray, sample_rate: int, minimum_hz: float, maximum_hz: float, threshold: float) -> tuple[float | None, float]:
    frame = frame.astype(np.float64, copy=False)
    frame = frame - np.mean(frame)
    minimum_lag = max(2, math.floor(sample_rate / maximum_hz))
    maximum_lag = min(len(frame) - 2, math.ceil(sample_rate / minimum_hz))
    fft_size = 1 << (2 * len(frame) - 1).bit_length()
    spectrum = np.fft.rfft(frame, fft_size)
    correlation = np.fft.irfft(spectrum * np.conjugate(spectrum), fft_size)[: maximum_lag + 1]
    squared = np.concatenate(([0.0], np.cumsum(frame * frame)))
    lags = np.arange(maximum_lag + 1)
    difference = squared[len(frame) - lags] + squared[len(frame)] - squared[lags] - 2 * correlation
    difference = np.maximum(difference, 0)
    cmnd = np.ones_like(difference)
    cumulative = np.cumsum(difference[1:])
    cmnd[1:] = difference[1:] * np.arange(1, len(difference)) / np.maximum(cumulative, 1e-12)

    candidates = np.flatnonzero(cmnd[minimum_lag: maximum_lag + 1] < threshold) + minimum_lag
    if candidates.size:
        lag = int(candidates[0])
        while lag < maximum_lag and cmnd[lag + 1] < cmnd[lag]: lag += 1
    else:
        lag = int(np.argmin(cmnd[minimum_lag: maximum_lag + 1]) + minimum_lag)
        if cmnd[lag] > 0.30: return None, 0.0

    # If twice the period has materially stronger normalized correlation, the
    # shorter lag was probably a harmonic rather than the fundamental.
    doubled = lag * 2
    if doubled <= maximum_lag:
        norm_lag = correlation[lag] / max(math.sqrt(squared[len(frame) - lag] * (squared[len(frame)] - squared[lag])), 1e-12)
        norm_double = correlation[doubled] / max(math.sqrt(squared[len(frame) - doubled] * (squared[len(frame)] - squared[doubled])), 1e-12)
        if norm_double > norm_lag + 0.06: lag = doubled

    refined = float(lag)
    if 1 <= lag < maximum_lag:
        left, center, right = cmnd[lag - 1], cmnd[lag], cmnd[lag + 1]
        denominator = left - 2 * center + right
        if abs(denominator) > 1e-12: refined += float(0.5 * (left - right) / denominator)
    frequency = sample_rate / refined
    confidence = float(np.clip(1 - cmnd[lag], 0, 1))
    return (float(frequency), confidence) if minimum_hz <= frequency <= maximum_hz else (None, 0.0)


def track_pitch(samples: np.ndarray, quality: SignalQuality, config: AnalysisConfig) -> PitchTrack:
    frames = frame_signal(samples, config.frame_length, config.hop_length)
    count = len(frames)
    frequencies = np.full(count, np.nan)
    confidences = np.zeros(count)
    for index, frame in enumerate(frames):
        if index >= len(quality.active_frames) or not quality.active_frames[index]: continue
        frequency, confidence = _yin_frame(frame, config.sample_rate, config.pitch_min_hz, config.pitch_max_hz, config.yin_threshold)
        if frequency is not None and confidence >= config.pitch_confidence_threshold:
            frequencies[index], confidences[index] = frequency, confidence

    _correct_octaves(frequencies, confidences)
    _remove_isolated_spikes(frequencies, confidences)
    voiced = np.isfinite(frequencies)
    timestamps = (np.arange(count) * config.hop_length + config.frame_length / 2) / config.sample_rate
    statistics = summarise_pitch(frequencies, voiced, config)
    return PitchTrack(timestamps, frequencies, confidences, voiced, statistics)


def _correct_octaves(frequencies: np.ndarray, confidences: np.ndarray) -> None:
    previous: float | None = None
    for index, current in enumerate(frequencies):
        if not np.isfinite(current): continue
        if previous is not None:
            ratio = current / previous
            if 1.85 <= ratio <= 2.15 and confidences[index] < 0.96: frequencies[index] = current / 2
            elif 0.46 <= ratio <= 0.54 and confidences[index] < 0.96: frequencies[index] = current * 2
        previous = float(frequencies[index])


def _remove_isolated_spikes(frequencies: np.ndarray, confidences: np.ndarray) -> None:
    if len(frequencies) < 5: return
    filled = frequencies.copy()
    valid = np.isfinite(filled)
    if not np.any(valid): return
    filled[~valid] = np.interp(np.flatnonzero(~valid), np.flatnonzero(valid), filled[valid])
    local = median_filter(filled, size=5, mode="nearest")
    distance = np.abs(12 * np.log2(np.maximum(filled, 1e-9) / np.maximum(local, 1e-9)))
    spikes = valid & (distance > 7.0)
    frequencies[spikes] = np.nan
    confidences[spikes] = 0


def summarise_pitch(frequencies: np.ndarray, voiced: np.ndarray, config: AnalysisConfig) -> dict[str, float | None]:
    values = frequencies[voiced]
    voiced_percentage = float(100 * np.mean(voiced)) if len(voiced) else 0.0
    empty = {key: None for key in ("arithmetic_mean_hz", "trimmed_mean_hz", "median_hz", "minimum_reliable_hz", "maximum_reliable_hz", "comfortable_low_hz", "comfortable_high_hz", "standard_deviation_hz", "standard_deviation_semitones", "interquartile_range_hz", "range_semitones", "pitch_stability", "variation_score")}
    if len(values) < max(config.sustained_frames, 5): return {**empty, "voiced_percentage": voiced_percentage}
    ordered = np.sort(values)
    trim = int(len(ordered) * 0.10)
    trimmed = ordered[trim: len(ordered) - trim] if trim and len(ordered) > 2 * trim else ordered
    p10, q25, median, q75, p90 = np.percentile(values, [10, 25, 50, 75, 90])

    sustained = np.zeros(len(frequencies), dtype=bool)
    half = config.sustained_frames // 2
    for index in range(half, len(frequencies) - half):
        run = frequencies[index - half:index + half + 1]
        if np.all(np.isfinite(run)) and np.ptp(12 * np.log2(run / np.median(run))) <= 2.0: sustained[index] = True
    sustained_values = frequencies[sustained]
    minimum = float(np.min(sustained_values)) if len(sustained_values) else float(p10)
    maximum = float(np.max(sustained_values)) if len(sustained_values) else float(p90)
    semitones = 12 * np.log2(values / 440.0)
    semitone_std = float(np.std(semitones))
    stability = float(np.clip(100 * (1 - semitone_std / 4.0), 0, 100))
    variation = float(np.clip(100 * semitone_std / 4.0, 0, 100))
    return {
        "arithmetic_mean_hz": float(np.mean(values)), "trimmed_mean_hz": float(np.mean(trimmed)),
        "median_hz": float(median), "minimum_reliable_hz": minimum, "maximum_reliable_hz": maximum,
        "comfortable_low_hz": float(p10), "comfortable_high_hz": float(p90),
        "standard_deviation_hz": float(np.std(values)), "standard_deviation_semitones": semitone_std,
        "interquartile_range_hz": float(q75 - q25),
        "range_semitones": float(12 * np.log2(p90 / p10)), "voiced_percentage": voiced_percentage,
        "pitch_stability": stability, "variation_score": variation,
    }
