"""History-aware, comfort-first coaching derived from acoustic measurements."""

from __future__ import annotations

import math
from typing import Any, Iterable

import numpy as np

from backend.voice_analysis.models import PitchTrack, ResonanceEstimate, RhythmEstimate, SignalQuality

SAFETY_NOTE = "Use a comfortable voice and never force your pitch lower. Stop if you feel pain or develop persistent hoarseness or voice loss; persistent problems should be assessed by a qualified speech-language pathologist or clinician."

EXERCISES = {
    "pitch_comfort": "comfortable_downward_glides_01", "pitch_stability": "steady_reading_01",
    "resonance": "resonant_humming_01", "intonation": "steady_reading_01",
    "breath_support": "breath_supported_phrases_01", "speaking_pace": "breath_supported_phrases_01",
    "sentence_endings": "downward_sentence_endings_01", "vocal_fry": "yawn_sigh_01",
    "projection": "relaxed_projection_01", "vocal_strain_prevention": "vocal_warm_up_01",
}


def _clamp(value: float) -> int:
    return int(round(max(0, min(100, value))))


def _average(values: Iterable[float | None]) -> float | None:
    clean = [float(value) for value in values if value is not None]
    return sum(clean) / len(clean) if clean else None


def _history_value(row: dict[str, Any], key: str) -> float | None:
    metrics = row.get("metrics", row)
    value = metrics.get(key) if isinstance(metrics, dict) else None
    return float(value) if isinstance(value, (int, float)) else None


def _priority(score: int) -> str:
    return "high" if score < 50 else "medium" if score < 72 else "low"


def _status(score: int, baseline: float | None = None, *, limited: bool = False) -> str:
    if limited: return "limited_data"
    if baseline is None: return "stable" if score >= 72 else "focus"
    if score >= baseline + 5: return "improving"
    return "focus" if score < baseline - 5 else "stable"


def _point(category: str, score: int, observation: str, recommendation: str, *, baseline: float | None = None, limited: bool = False, exercises: list[str] | None = None) -> dict[str, Any]:
    score = _clamp(score)
    return {"category": category, "score": score, "status": _status(score, baseline, limited=limited), "observation": observation, "recommendation": recommendation, "exercise_ids": exercises or [EXERCISES[category]], "priority": _priority(score)}


def vocal_fry_likelihood(pitch: PitchTrack) -> int:
    values = pitch.frequencies[pitch.voiced]
    confidences = pitch.confidences[pitch.voiced]
    if not len(values): return 0
    median = float(np.median(values))
    low_irregular = (values < median * 2 ** (-4 / 12)) & (confidences < 0.86)
    return _clamp(100 * float(np.mean(low_irregular)))


def progressively_unstable(pitch: PitchTrack) -> bool:
    values = pitch.frequencies[pitch.voiced]
    if len(values) < 18: return False
    third = len(values) // 3
    semitones = 12 * np.log2(values / 440.0)
    return float(np.std(semitones[-third:])) > float(np.std(semitones[:third])) * 1.5 + 0.4


def _sentence_endings(pitch: PitchTrack) -> tuple[int, str, bool]:
    segments: list[list[float]] = []
    current: list[float] = []
    for frequency, voiced in zip(pitch.frequencies, pitch.voiced):
        if voiced and np.isfinite(frequency): current.append(float(frequency))
        elif len(current) >= 8: segments.append(current); current = []
        else: current = []
    if len(current) >= 8: segments.append(current)
    if not segments: return 50, "Sentence-ending movement needs a longer phrase recording.", True
    changes = []
    for segment in segments:
        width = min(4, len(segment) // 2)
        changes.append(12 * math.log2(np.mean(segment[-width:]) / np.mean(segment[:width])))
    gentle = sum(-4 <= change <= -0.4 for change in changes)
    score = _clamp(60 + min(gentle / len(changes), 0.7) * 35)
    observation = "Some voiced phrases ended with a gentle downward movement." if gentle else "Most detected phrase endings stayed level or moved upward."
    return score, observation, False


def _comparison(current: float | None, baseline: float | None, label: str, fallback: str) -> str:
    if current is None or baseline is None: return fallback
    delta = current - baseline
    if abs(delta) < 1: return f"{label} was consistent with your 30-day average."
    return f"{label} {'improved' if delta > 0 else 'decreased'} by {abs(delta):.0f}% compared with your 30-day average."


def _pace_score(rate: float | None) -> int:
    if rate is None: return 50
    if rate < 75: return _clamp(55 - (75 - rate) * 0.5)
    if rate > 190: return _clamp(60 - (rate - 190) * 0.6)
    return _clamp(92 - abs(rate - 132) * 0.35)


def _breath_score(voiced: float | None, pause: float | None) -> int:
    voiced_score = min(90, max(35, voiced)) if voiced is not None else 55
    pause_score = 85 if pause is not None and 0.2 <= pause <= 1.2 else 60 if pause is None else 55
    return _clamp(voiced_score * 0.6 + pause_score * 0.4)


def coaching_features(
    pitch: PitchTrack, rhythm: RhythmEstimate, resonance: ResonanceEstimate, quality: SignalQuality,
    confidence: float, duration_seconds: float, *, history: list[dict[str, Any]] | None = None,
    reported_pain: bool = False, reported_hoarseness: bool = False,
    training_duration_minutes: float = 0, repeated_low_pitch_attempts: bool = False,
) -> dict[str, object]:
    history = history or []
    warnings: list[str] = []
    if "clipping_detected" in quality.warnings: warnings.append("Clipping or possible shouting was detected. Reduce level or microphone proximity; do not add throat pressure.")
    if progressively_unstable(pitch): warnings.append("The voice became progressively less stable. End the session and rest rather than pushing through fatigue.")
    if reported_pain: warnings.append("You reported pain. Stop voice training now. Seek advice from a qualified clinician if it persists.")
    if reported_hoarseness: warnings.append("You reported hoarseness. Stop training; persistent hoarseness should be assessed by a qualified speech-language pathologist or clinician.")
    if training_duration_minutes > 30: warnings.append("This training session exceeds 30 minutes. Stop and allow recovery time.")
    if repeated_low_pitch_attempts: warnings.append("Repeated low-pitch attempts were reported. Stop chasing lower notes and return to an easy speaking range.")

    if confidence < 0.45:
        capture = _point("projection", 20, "The recording was not clear enough for reliable personalised coaching.", "Retake the same phrase in a quieter room at a natural volume.", limited=True, exercises=["vocal_warm_up_01"])
        return {"summary": "We could not confidently measure this recording. Try again in a quieter room and speak at a comfortable volume.", "strengths": [], "priorities": [capture], "recommended_exercises": ["vocal_warm_up_01"], "safety_warnings": warnings or [SAFETY_NOTE], "next_session_goal": "Capture one comfortable standard-phrase recording at a natural volume."}

    stats = pitch.statistics
    current_median = stats.get("median_hz")
    historical_median = _average(_history_value(row, "medianPitchHz") for row in history)
    historical_stability = _average(_history_value(row, "vocalStabilityScore") for row in history)
    historical_resonance = _average(_history_value(row, "estimatedResonanceScore") for row in history)
    historical_variation = _average(_history_value(row, "pitchVariation") for row in history)
    historical_voiced = _average(_history_value(row, "voicedPercentage") for row in history)
    historical_pace = _average(_history_value(row, "speakingRateWordsPerMinute") for row in history)
    historical_pause = _average(_history_value(row, "averagePauseDuration") for row in history)

    comfort = _clamp(confidence * 75 + float(stats.get("pitch_stability") or 60) * 0.25)
    comfort_observation = "This sample stayed inside your own observed comfortable range; no population target is used."
    if current_median is not None and historical_median is not None:
        delta = float(current_median) - historical_median
        comfort_observation = f"Your median pitch was {abs(delta):.0f} Hz {'lower' if delta < 0 else 'higher'} than your 30-day average. This is a comparison, not a target."
    stability = _clamp(float(stats.get("pitch_stability") or 50))
    resonance_score = _clamp(resonance.resonance_score if resonance.resonance_score is not None else 55)
    variation = stats.get("standard_deviation_semitones")
    intonation = _clamp(100 - abs(float(variation) - 2.6) * 18) if variation is not None else 50
    breath = _breath_score(float(stats.get("voiced_percentage") or 0), rhythm.average_pause_seconds)
    pace = _pace_score(rhythm.speaking_rate_wpm)
    ending_score, ending_observation, ending_limited = _sentence_endings(pitch)
    fry = vocal_fry_likelihood(pitch)
    projection = 25 if "clipping_detected" in quality.warnings else 40 if "too_quiet" in quality.warnings else _clamp(confidence * 80)
    strain = 35 if progressively_unstable(pitch) or warnings else 82

    points = [
        _point("pitch_comfort", comfort, comfort_observation, "Keep comparison recordings relaxed; never chase a particular low number."),
        _point("pitch_stability", stability, _comparison(float(stats.get("pitch_stability") or 0), historical_stability, "Pitch stability", "Pitch remained consistent through much of the recording."), "Practise a two-minute reading with easy airflow and natural expression.", baseline=historical_stability),
        _point("resonance", resonance_score, _comparison(resonance.resonance_score, historical_resonance, "The resonance estimate", "The spectral resonance estimate was reasonably consistent."), "Use gentle mmm-to-vowel transitions without pressing the throat.", baseline=historical_resonance),
        _point("intonation", intonation, "Pitch movement was limited in this sample." if variation is not None and variation < 1.3 else "Pitch movement was broad and occasionally uneven." if variation is not None and variation > 4.8 else "Pitch movement was controlled but natural.", "Emphasise key words with small, comfortable pitch movements.", baseline=None if historical_variation is None else _clamp(100 - abs(historical_variation - 2.6) * 18)),
        _point("breath_support", breath, f"Average detected pauses lasted about {rhythm.average_pause_seconds:.2f} seconds." if rhythm.average_pause_seconds is not None else "There was not enough pause information to assess breath phrasing.", "Use complete, comfortable phrases and stop before squeezing out the ending.", baseline=None if historical_voiced is None else _breath_score(historical_voiced, historical_pause)),
        _point("speaking_pace", pace, f"Estimated speaking pace was {rhythm.speaking_rate_wpm:.0f} words per minute." if rhythm.speaking_rate_wpm is not None and historical_pace is None else f"Your speaking pace changed by {abs(rhythm.speaking_rate_wpm - historical_pace):.0f} words per minute compared with recent sessions." if rhythm.speaking_rate_wpm is not None and historical_pace is not None else "Speaking pace could not be estimated reliably.", "Leave room for complete words and intentional pauses.", baseline=None if historical_pace is None else _pace_score(historical_pace)),
        _point("sentence_endings", ending_score, ending_observation, "Practise a slight downward ending on some statements, not mechanically on every sentence.", limited=ending_limited),
        _point("vocal_fry", 100 - fry, "Few fry-like low, irregular frames were detected." if fry < 25 else "Possible fry-like irregularity was detected; this is an acoustic estimate, not a diagnosis.", "Use easy breath-supported phrases rather than pressing sentence endings."),
        _point("projection", projection, "The signal clipped; this can reflect level or microphone proximity and does not prove shouting." if "clipping_detected" in quality.warnings else "Recording level supported a usable projection estimate.", "Increase audibility with breath energy and clear articulation, not throat pressure."),
        _point("vocal_strain_prevention", strain, "Pitch became progressively less stable." if progressively_unstable(pitch) else "No progressive instability was detected.", "Warm up gently, keep sessions short, and stop immediately if discomfort appears.", exercises=["vocal_warm_up_01", "yawn_sigh_01"]),
    ]
    strengths = [point for point in points if point["priority"] == "low" and point["status"] != "limited_data"]
    priorities = sorted((point for point in points if point["priority"] != "low" or point["status"] == "limited_data"), key=lambda item: {"high": 3, "medium": 2, "low": 1}[item["priority"]], reverse=True)
    exercises: list[str] = []
    for item in priorities[:3]:
        for identifier in item["exercise_ids"]:
            if identifier not in exercises: exercises.append(identifier)
    if not exercises: exercises.append("vocal_warm_up_01")
    first = priorities[0] if priorities else None
    return {"summary": f"Your best next step is {first['category'].replace('_', ' ')}, using comfortable technique rather than chasing a pitch number." if first else "This sample was consistent overall. Keep building sustainable control with the same phrase.", "strengths": strengths, "priorities": priorities, "recommended_exercises": exercises, "safety_warnings": warnings, "next_session_goal": first["recommendation"] if first else "Repeat the standard phrase with the same relaxed setup."}
