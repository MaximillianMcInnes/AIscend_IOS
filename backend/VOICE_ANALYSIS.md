# VoiceMaxxing backend analysis

`POST /voice/analyse` accepts an authenticated multipart audio upload and returns versioned, approximate acoustic training measurements. It does not provide a medical diagnosis.

## Runtime configuration

| Variable | Default | Purpose |
| --- | ---: | --- |
| `AISCEND_VOICE_MIN_PITCH_HZ` | `65` | Lower YIN search bound |
| `AISCEND_VOICE_MAX_PITCH_HZ` | `400` | Upper YIN search bound |
| `AISCEND_VOICE_MAX_FILE_BYTES` | `20971520` | Upload limit |
| `AISCEND_VOICE_MAX_DURATION_SECONDS` | `180` | Decoded duration limit |
| `AISCEND_LOG_HASH_SALT` | deployment fallback | Salt used before logging a shortened user hash |

Clients may supply `pitch_min_hz` and `pitch_max_hz` multipart fields within the safe 40–1000 Hz envelope. Bounds configure the detector and do not encode demographic assumptions.

## Processing

- SoundFile decodes WAV/WAVEX, FLAC, AIFF, OGG, and CAF into floating-point PCM.
- Multi-channel input is averaged to mono, DC offset is removed, and SciPy polyphase resampling converts input to 16 kHz.
- The tracker uses 50 ms frames, 10 ms hops, YIN cumulative mean normalized difference, a `0.18` YIN threshold, and `0.70` reliable-frame confidence threshold.
- Adjacent-frame continuity correction, doubled-period harmonic comparison, and a five-frame local median reject likely octave errors and isolated spikes.
- Comfortable range is P10–P90. Minimum and maximum reliable values require persistence across three adjacent frames. Semitone range is `12 × log2(P90 / P10)`.
- Speaking rate is an approximate acoustic syllable-nucleus estimate because this endpoint does not transcribe recording content.
- Resonance fields are approximate spectral characteristics, not anatomical or clinical measurements.

Low-confidence responses retain quality warnings and contour evidence but withhold authoritative summary pitch values.

The coaching response contains ten scored categories split between `strengths` and `priorities`: pitch comfort, pitch stability, resonance, intonation, breath support, speaking pace, sentence endings, possible vocal-fry characteristics, projection, and strain prevention. Together the two arrays always contain every category for a confident sample. Scores are training indicators rather than clinical ratings.

When Firebase history is available, coaching uses up to 60 sessions from the authenticated user's last 30 days. History lookup failure is non-fatal and never causes the acoustic analysis to fail. Optional multipart safety context includes `reported_pain`, `reported_hoarseness`, `training_duration_minutes`, and `repeated_low_pitch_attempts`.

## Requests

Analyse without persistence:

```bash
curl --fail-with-body \
  -H "Authorization: Bearer $FIREBASE_ID_TOKEN" \
  -H "X-Request-ID: local-voice-check-1" \
  -F "file=@./baseline.wav;type=audio/wav" \
  -F "pitch_min_hz=60" \
  -F "pitch_max_hz=450" \
  -F "reported_pain=false" \
  -F "reported_hoarseness=false" \
  https://api.example.com/voice/analyse
```

Analyse and merge into an existing VoiceMaxxing session:

```bash
curl --fail-with-body \
  -H "Authorization: Bearer $FIREBASE_ID_TOKEN" \
  -F "file=@./baseline.wav;type=audio/wav" \
  -F "save_analysis=true" \
  -F "session_id=$VOICE_SESSION_ID" \
  https://api.example.com/voice/analyse
```

Saved documents use `users/{uid}/voiceSessions/{sessionId}`, matching the iOS schema. Raw audio is never stored by this endpoint. Upload handles are closed in `finally`, including rejected and failed requests.

## Tests

```bash
python -m venv .venv
.venv/bin/pip install -r backend/requirements-dev.txt
.venv/bin/pytest -q backend/tests/test_voice_analysis.py backend/tests/test_voice_api.py
```

Tests cover every analysis module, generated 80–300 Hz signals, stronger harmonics, pitch glides, stereo downmixing, resampling, corrupt files, quality checks, pauses, spectral estimates, confidence gating, coaching safety, authentication, and endpoint validation.
