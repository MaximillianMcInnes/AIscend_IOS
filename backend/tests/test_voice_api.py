from __future__ import annotations

import io

import numpy as np
import pytest
import soundfile as sf
from fastapi.testclient import TestClient

from backend.app import app
from backend.scan_jobs import FirebaseUser, verify_firebase_token
from backend.tests.fakes import FakeDB


@pytest.fixture(autouse=True)
def no_remote_voice_history(monkeypatch):
    monkeypatch.setattr("backend.voice_api._load_recent_history", lambda _: [])


def authenticated_user() -> FirebaseUser:
    return FirebaseUser(uid="voice-test-user", email=None, claims={"uid": "voice-test-user"})


def wav_bytes(frequency: float = 150, duration: float = 3) -> bytes:
    sample_rate = 16_000
    time = np.arange(round(sample_rate * duration)) / sample_rate
    samples = (0.35 * np.sin(2 * np.pi * frequency * time)).astype(np.float32)
    output = io.BytesIO()
    sf.write(output, samples, sample_rate, format="WAV", subtype="PCM_16")
    return output.getvalue()


def test_voice_endpoint_requires_authentication():
    client = TestClient(app)
    response = client.post("/voice/analyse", files={"file": ("voice.wav", wav_bytes(), "audio/wav")})
    assert response.status_code == 401


def test_voice_endpoint_analyses_authenticated_upload():
    app.dependency_overrides[verify_firebase_token] = authenticated_user
    try:
        client = TestClient(app)
        response = client.post(
            "/voice/analyse",
            headers={"X-Request-ID": "voice-request-1"},
            files={"file": ("voice.wav", wav_bytes(), "audio/wav")},
            data={"pitch_min_hz": "60", "pitch_max_hz": "450"},
        )
    finally:
        app.dependency_overrides.pop(verify_firebase_token, None)
    assert response.status_code == 200, response.text
    payload = response.json()
    assert response.headers["x-request-id"] == "voice-request-1"
    assert payload["analysis_version"] == "voice-v1"
    assert abs(payload["pitch"]["median_hz"] - 150) < 2


def test_voice_endpoint_rejects_unsupported_and_corrupt_files():
    app.dependency_overrides[verify_firebase_token] = authenticated_user
    try:
        client = TestClient(app)
        unsupported = client.post("/voice/analyse", files={"file": ("voice.mp3", b"abc", "audio/mpeg")})
        corrupt = client.post("/voice/analyse", files={"file": ("voice.wav", b"abc", "audio/wav")})
    finally:
        app.dependency_overrides.pop(verify_firebase_token, None)
    assert unsupported.status_code == 415
    assert corrupt.status_code == 422


def test_voice_endpoint_optionally_persists_without_raw_audio(monkeypatch):
    database = FakeDB()
    monkeypatch.setattr("backend.voice_api._firestore_client", lambda: database)
    app.dependency_overrides[verify_firebase_token] = authenticated_user
    try:
        response = TestClient(app).post(
            "/voice/analyse",
            files={"file": ("voice.wav", wav_bytes(), "audio/wav")},
            data={"save_analysis": "true", "session_id": "session_voice_1"},
        )
    finally:
        app.dependency_overrides.pop(verify_firebase_token, None)
    assert response.status_code == 200, response.text
    saved = database.collection("users").document("voice-test-user").collection("voiceSessions").document("session_voice_1").get().to_dict()
    assert saved["analysisVersion"] == "voice-v1"
    assert saved["metrics"]["medianPitchHz"] == pytest.approx(150, abs=2)
    assert "audio" not in saved and "audioBytes" not in saved
