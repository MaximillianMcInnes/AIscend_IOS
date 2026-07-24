"""Approximate spectral characteristics used for non-medical training feedback."""

from __future__ import annotations

import numpy as np

from backend.voice_analysis.models import ResonanceEstimate, SignalQuality
from backend.voice_analysis.preprocessing import frame_signal


def analyse_resonance(samples: np.ndarray, sample_rate: int, quality: SignalQuality, frame_length: int, hop_length: int) -> ResonanceEstimate:
    frames = frame_signal(samples, frame_length, hop_length)
    if not len(frames): return ResonanceEstimate(None, None, None, None)
    active = frames[quality.active_frames[:len(frames)]]
    if not len(active): return ResonanceEstimate(None, None, None, None)
    spectra = np.abs(np.fft.rfft(active * np.hanning(frame_length), axis=1)) ** 2
    mean_spectrum = np.mean(spectra, axis=0)
    frequencies = np.fft.rfftfreq(frame_length, 1 / sample_rate)
    total = float(np.sum(mean_spectrum))
    if total <= 1e-12: return ResonanceEstimate(None, None, None, None)
    centroid = float(np.sum(frequencies * mean_spectrum) / total)
    cumulative = np.cumsum(mean_spectrum)
    rolloff = float(frequencies[min(np.searchsorted(cumulative, total * 0.85), len(frequencies) - 1)])
    low = float(np.sum(mean_spectrum[(frequencies >= 150) & (frequencies < 1_000)]))
    high = float(np.sum(mean_spectrum[(frequencies >= 1_000) & (frequencies < 4_000)]))
    ratio = low / max(high, 1e-12)
    score = float(np.clip(50 + 18 * np.log10(max(ratio, 1e-6)), 0, 100))
    return ResonanceEstimate(centroid, rolloff, ratio, score)
