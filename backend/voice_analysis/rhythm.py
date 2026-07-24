"""Acoustic speaking-rate and pause estimates (no transcript required)."""

from __future__ import annotations

import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.signal import find_peaks

from backend.voice_analysis.models import AnalysisConfig, RhythmEstimate, SignalQuality


def analyse_rhythm(quality: SignalQuality, duration_seconds: float, config: AnalysisConfig) -> RhythmEstimate:
    active = quality.active_frames.astype(bool)
    pauses: list[float] = []
    minimum_pause_frames = max(1, round(0.15 / config.hop_seconds))
    start: int | None = None
    for index, is_active in enumerate(np.append(active, True)):
        if not is_active and start is None: start = index
        elif is_active and start is not None:
            length = index - start
            if length >= minimum_pause_frames and start > 0 and index < len(active): pauses.append(length * config.hop_seconds)
            start = None

    if len(quality.frame_rms) < 3 or duration_seconds <= 0:
        return RhythmEstimate(None, float(np.mean(pauses)) if pauses else None, len(pauses))
    envelope = gaussian_filter1d(quality.frame_rms.astype(float), sigma=2)
    prominence = max(float(np.percentile(envelope, 75) - np.percentile(envelope, 25)) * 0.35, 1e-5)
    peaks, _ = find_peaks(envelope, distance=max(1, round(0.12 / config.hop_seconds)), prominence=prominence)
    active_peaks = sum(bool(active[min(index, len(active) - 1)]) for index in peaks)
    # Approximate 1.5 acoustic syllable nuclei per English word.
    rate = float(np.clip((active_peaks / 1.5) * 60 / duration_seconds, 40, 240)) if active_peaks >= 2 else None
    return RhythmEstimate(rate, float(np.mean(pauses)) if pauses else None, len(pauses))
