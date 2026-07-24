"""VoiceMaxxing acoustic analysis.

All measurements are approximate training feedback, not medical assessment.
"""

from backend.voice_analysis.models import AnalysisConfig, VoiceAnalysisResponse
from backend.voice_analysis.scoring import analyse_audio

ANALYSIS_VERSION = "voice-v1"

__all__ = ["ANALYSIS_VERSION", "AnalysisConfig", "VoiceAnalysisResponse", "analyse_audio"]
