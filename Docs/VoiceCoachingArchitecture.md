# VoiceMaxxing coaching architecture

Voice coaching converts approximate acoustic measurements into comfort-first practice guidance. It does not score gender presentation, prescribe a target fundamental frequency, or make medical claims.

## Categories

Every confident analysis returns pitch comfort, pitch stability, resonance, intonation, breath support, speaking pace, sentence endings, possible vocal-fry characteristics, projection, and vocal-strain prevention. Each point contains a 0–100 training score, status, observation, recommendation, exercise IDs, and priority.

`strengths` and `priorities` partition the ten categories. Low-confidence recordings receive capture guidance instead of authoritative category feedback.

## Personal history

- iOS compares the new analysis with locally available sessions from the previous 30 days before saving it.
- The backend reads recent sessions under the authenticated user's own Firestore path.
- Comparisons describe differences without treating lower pitch as better.
- History lookup is optional and failure-safe.
- Standard-phrase recordings remain the best source for meaningful comparisons.

Examples include median-pitch difference from the personal average, stability change, lower-boundary consistency, possible fry-like activity change, and the interaction between pace and pause control.

## Safety escalation

Warnings override ordinary exercise recommendations when the system receives or detects:

- clipping or possible shouting;
- progressive instability;
- reported pain;
- reported hoarseness;
- more than 30 minutes of training;
- repeated attempts below the user's recent comfortable boundary.

Fry, resonance, projection, and strain fields are approximate acoustic indicators. They do not diagnose vocal-fold behavior or anatomy.

## Exercise catalogue

The app includes resonant humming, comfortable downward glides, steady reading, downward sentence endings, breath-supported phrases, relaxed projection, yawn-sigh, and a vocal warm-up. Every exercise defines a goal, instructions, duration, repetitions, audio prompt, contraindications, stop conditions, difficulty, and trained metric.

Legacy IDs (`easy-hum`, `breath-phrasing`, and `gentle-glide`) resolve to their replacement exercises, and schema-version 2 coaching documents retain the original Firestore fields for installed-client compatibility.
