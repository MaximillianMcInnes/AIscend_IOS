"""Signal-quality measurements and conservative activity detection."""

from __future__ import annotations

import numpy as np

from backend.voice_analysis.models import AnalysisConfig, SignalQuality
from backend.voice_analysis.preprocessing import frame_signal


def analyse_quality(samples: np.ndarray, config: AnalysisConfig) -> SignalQuality:
    frames = frame_signal(samples, config.frame_length, config.hop_length)
    rms = np.sqrt(np.mean(np.square(frames, dtype=np.float64), axis=1)) if len(frames) else np.array([], dtype=float)
    peak = float(np.max(np.abs(samples), initial=0.0))
    overall_rms = float(np.sqrt(np.mean(np.square(samples, dtype=np.float64))))
    clipping = float(100 * np.mean(np.abs(samples) >= 0.985))

    if len(rms):
        low_level = float(np.percentile(rms, 15))
        high_level = float(np.percentile(rms, 85))
        # A sustained vowel or calibration tone can have almost no envelope
        # contrast. In that case the low percentile is voiced energy, not a
        # noise-floor estimate.
        continuous_energy = overall_rms >= 0.008 and low_level >= high_level * 0.70
        noise_floor = max(overall_rms * 0.02 if continuous_energy else low_level, 1e-7)
        gate = max(noise_floor * 3.0, overall_rms * 0.08, 0.002)
        active = rms >= gate
        silence = float(100 * np.mean(~active))
        active_level = float(np.percentile(rms[active], 70)) if np.any(active) else noise_floor
        snr = float(np.clip(20 * np.log10(max(active_level, 1e-7) / noise_floor), 0, 60))
    else:
        active, silence, snr = np.array([], dtype=bool), 100.0, 0.0

    warnings: list[str] = []
    if overall_rms < 0.008: warnings.append("too_quiet")
    if clipping > 0.5: warnings.append("clipping_detected")
    if silence > 75: warnings.append("mostly_silence")
    if snr < 10: warnings.append("low_signal_to_noise")
    return SignalQuality(peak, overall_rms, clipping, silence, snr, rms, active, tuple(warnings))
