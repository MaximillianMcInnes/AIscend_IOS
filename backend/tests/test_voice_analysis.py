from __future__ import annotations

import io

import numpy as np
import pytest
import soundfile as sf

from backend.voice_analysis.coaching_features import SAFETY_NOTE, coaching_features
from backend.voice_analysis.models import AnalysisConfig, AudioSignal, RhythmEstimate
from backend.voice_analysis.pitch import track_pitch
from backend.voice_analysis.preprocessing import AudioDecodeError, decode_and_preprocess
from backend.voice_analysis.quality import analyse_quality
from backend.voice_analysis.resonance import analyse_resonance
from backend.voice_analysis.rhythm import analyse_rhythm
from backend.voice_analysis.scoring import analyse_audio, confidence_score


CONFIG = AnalysisConfig()


def tone(frequency: float, duration: float = 3.0, sample_rate: int = 16_000, harmonics: tuple[tuple[int, float], ...] = ()) -> np.ndarray:
    time = np.arange(round(duration * sample_rate)) / sample_rate
    signal = 0.35 * np.sin(2 * np.pi * frequency * time)
    for multiple, amplitude in harmonics:
        signal += amplitude * np.sin(2 * np.pi * frequency * multiple * time)
    return signal.astype(np.float32)


def audio_signal(samples: np.ndarray) -> AudioSignal:
    return AudioSignal(samples, CONFIG.sample_rate, len(samples) / CONFIG.sample_rate, "WAV", CONFIG.sample_rate, 1)


def wav_bytes(samples: np.ndarray, sample_rate: int, *, stereo: bool = False) -> bytes:
    values = np.column_stack([samples, samples * 0.8]) if stereo else samples
    output = io.BytesIO()
    sf.write(output, values, sample_rate, format="WAV", subtype="PCM_16")
    return output.getvalue()


def test_models_validate_configurable_pitch_bounds(monkeypatch):
    monkeypatch.setenv("AISCEND_VOICE_MIN_PITCH_HZ", "55")
    monkeypatch.setenv("AISCEND_VOICE_MAX_PITCH_HZ", "500")
    config = AnalysisConfig.from_environment()
    assert (config.pitch_min_hz, config.pitch_max_hz) == (55, 500)
    with pytest.raises(ValueError): AnalysisConfig.from_environment(pitch_min_hz=300, pitch_max_hz=100)


def test_preprocessing_downmixes_resamples_and_removes_dc():
    source_rate = 44_100
    samples = tone(150, 3, source_rate) + 0.12
    decoded = decode_and_preprocess(wav_bytes(samples, source_rate, stereo=True), "voice.wav", "audio/wav", CONFIG)
    assert decoded.sample_rate == 16_000 and decoded.original_channels == 2
    assert decoded.duration_seconds == pytest.approx(3, abs=0.01)
    assert abs(float(np.mean(decoded.samples))) < 1e-4


def test_preprocessing_rejects_corrupt_audio():
    with pytest.raises(AudioDecodeError, match="corrupt"):
        decode_and_preprocess(b"not audio", "voice.wav", "audio/wav", CONFIG)


def test_quality_detects_quiet_silence_and_clipping():
    quiet = np.concatenate([np.zeros(16_000), tone(120, 1) * 0.005, np.zeros(16_000)])
    result = analyse_quality(quiet, CONFIG)
    assert "too_quiet" in result.warnings and result.silence_percentage > 50
    clipped = analyse_quality(np.ones(48_000, dtype=np.float32), CONFIG)
    assert "clipping_detected" in clipped.warnings


@pytest.mark.parametrize("frequency", [80, 100, 120, 150, 200, 250, 300])
def test_pitch_tracks_broad_frequency_range(frequency):
    samples = tone(frequency)
    track = track_pitch(samples, analyse_quality(samples, CONFIG), CONFIG)
    assert track.statistics["median_hz"] == pytest.approx(frequency, abs=1.5)
    assert track.statistics["minimum_reliable_hz"] is not None


def test_pitch_finds_fundamental_when_second_harmonic_is_stronger():
    samples = tone(120, harmonics=((2, 0.75), (3, 0.2)))
    track = track_pitch(samples, analyse_quality(samples, CONFIG), CONFIG)
    assert track.statistics["median_hz"] == pytest.approx(120, abs=2)


def test_pitch_rejects_white_noise_and_tracks_a_noisy_tone():
    generator = np.random.default_rng(42)
    noise = generator.normal(0, 0.2, 48_000).astype(np.float32)
    noise_track = track_pitch(noise, analyse_quality(noise, CONFIG), CONFIG)
    assert noise_track.statistics["voiced_percentage"] < 15
    noisy_tone = tone(150) + generator.normal(0, 0.035, 48_000).astype(np.float32)
    tone_track = track_pitch(noisy_tone, analyse_quality(noisy_tone, CONFIG), CONFIG)
    assert tone_track.statistics["median_hz"] == pytest.approx(150, abs=2)


def test_pitch_glide_and_sustained_extremes_are_robust():
    duration = 3.0
    time = np.arange(round(CONFIG.sample_rate * duration)) / CONFIG.sample_rate
    phase = 2 * np.pi * (100 * time + 0.5 * ((220 - 100) / duration) * time * time)
    samples = (0.35 * np.sin(phase)).astype(np.float32)
    track = track_pitch(samples, analyse_quality(samples, CONFIG), CONFIG)
    assert track.statistics["comfortable_low_hz"] < 130
    assert track.statistics["comfortable_high_hz"] > 185
    assert track.statistics["maximum_reliable_hz"] <= 225


def test_rhythm_detects_internal_pauses_and_estimates_rate():
    speech = tone(140, 1)
    samples = np.concatenate([speech, np.zeros(round(0.4 * CONFIG.sample_rate)), speech, np.zeros(round(0.3 * CONFIG.sample_rate)), speech])
    quality = analyse_quality(samples, CONFIG)
    rhythm = analyse_rhythm(quality, len(samples) / CONFIG.sample_rate, CONFIG)
    assert rhythm.pause_count == 2
    assert rhythm.average_pause_seconds == pytest.approx(0.35, abs=0.08)


def test_resonance_returns_bounded_approximate_spectral_features():
    samples = tone(140, harmonics=((2, 0.2), (3, 0.1)))
    quality = analyse_quality(samples, CONFIG)
    result = analyse_resonance(samples, CONFIG.sample_rate, quality, CONFIG.frame_length, CONFIG.hop_length)
    assert result.spectral_centroid_hz is not None
    assert result.resonance_score is not None and 0 <= result.resonance_score <= 100


def test_scoring_returns_structured_result_and_withholds_low_confidence():
    result = analyse_audio(audio_signal(tone(150, 4)), CONFIG)
    assert result.status == "success" and result.analysis_version == "voice-v1"
    assert result.pitch.median_hz == pytest.approx(150, abs=2)
    silence = np.zeros(48_000, dtype=np.float32)
    low = analyse_audio(audio_signal(silence), CONFIG)
    assert low.quality.confidence < 0.45 and low.pitch.average_hz is None
    assert confidence_score(3, 0, analyse_quality(silence, CONFIG), np.zeros(1)) < 0.45


def test_coaching_is_safe_and_non_medical():
    samples = tone(150)
    quality = analyse_quality(samples, CONFIG)
    pitch = track_pitch(samples, quality, CONFIG)
    from backend.voice_analysis.models import ResonanceEstimate
    result = coaching_features(pitch, RhythmEstimate(None, None, 0), ResonanceEstimate(None, None, None, 60), quality, 0.9, 3)
    categories = {point["category"] for point in result["strengths"] + result["priorities"]}
    assert categories == {"pitch_comfort", "pitch_stability", "resonance", "intonation", "breath_support", "speaking_pace", "sentence_endings", "vocal_fry", "projection", "vocal_strain_prevention"}
    assert "force" in SAFETY_NOTE.lower()


def test_coaching_compares_personal_history_and_escalates_safety():
    from backend.voice_analysis.models import ResonanceEstimate
    samples = tone(150)
    quality = analyse_quality(samples, CONFIG)
    pitch = track_pitch(samples, quality, CONFIG)
    history = [{"metrics": {"medianPitchHz": 154, "vocalStabilityScore": 60, "speakingRateWordsPerMinute": 110}}]
    result = coaching_features(pitch, RhythmEstimate(130, 0.35, 3), ResonanceEstimate(None, None, None, 65), quality, 0.9, 3, history=history, reported_pain=True, training_duration_minutes=35)
    comfort = next(point for point in result["strengths"] + result["priorities"] if point["category"] == "pitch_comfort")
    assert "30-day average" in comfort["observation"] and "target" in comfort["observation"]
    assert any("Stop voice training" in warning for warning in result["safety_warnings"])
    assert any("30 minutes" in warning for warning in result["safety_warnings"])
