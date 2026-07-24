# VoiceMaxxing progress tracking

Voice Progress is a local-first, Firestore-compatible longitudinal analytics layer. Its purpose is to reveal sustained patterns without treating a single recording or a lower pitch value as progress by itself.

## Measurements

The metric selector supports average and median pitch, comfortable lower and upper boundaries, semitone range, stability, pitch variation, voiced percentage, speaking pace, pause length, resonance estimate, and reported comfort. Summary cards additionally track exercise minutes and completions, current and longest streaks, and strain and hoarseness reports.

Time filters cover 7 days, 30 days, 3 months, 6 months, 1 year, and all time. Rolling averages can use 3, 7, or 14 sessions, or a trailing 30-day window. Low-confidence sessions remain visible as yellow diamonds but are excluded from rolling averages.

## Recording consistency

The latest session is compared with the previous session using available evidence:

- same prompt: 30%;
- similar duration: 20%;
- same microphone route: 15%;
- similar confidence/signal quality: 20%;
- similar reported environment: 15%.

The score is normalized across available fields. If less than 40% of the evidence is available, comparability is reported as limited. Strong comparison language requires a score of at least 65%.

Older sessions without context metadata continue to load. The UI does not infer microphone or environment values for them.

## Calendar and achievements

The monthly calendar distinguishes recordings, submitted exercise recordings, inferred rest days between the first and latest tracked activity, discomfort reports, and low-confidence recordings. Exercise time and completion are recorded when the user submits the associated exercise recording.

Achievements are optional in Voice Settings and reward baselines, consistency, clear recordings, session counts, and stability—not lower pitch. No achievement requires reaching a frequency target.

## Interpretation

Day-to-day pitch can change with time of day, illness, fatigue, hydration, fry-like phonation, microphone differences, posture, and background noise. Charts show explicit units, individual observations, confidence state, and a rolling line. Axes are padded around observed values and the UI instructs users to read numeric differences rather than interpreting slope alone.
