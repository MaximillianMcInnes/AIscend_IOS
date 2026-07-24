# VoiceMaxxing Firebase schema

VoiceMaxxing data is scoped beneath the authenticated Firebase user. New writes use snake-case collection names. The client dual-reads the legacy `voiceSessions` collection during migration but never writes new legacy documents.

## Collections

```text
users/{uid}/voice_profile/current
users/{uid}/voice_sessions/{sessionId}
users/{uid}/voice_training_sessions/{trainingSessionId}
users/{uid}/voice_goals/{goalId}
users/{uid}/voice_checkins/{checkinId}
users/{uid}/voice_achievements/{achievementId}
```

All create/update rules require `request.auth.uid == uid` and a matching `userId`. Creation and update timestamps use `FieldValue.serverTimestamp()` where they represent persistence events.

## Session — schema version 4

```text
id, userId: string
createdAt: server timestamp
analysisVersion: "voice-v1"
schemaVersion: 4
recordingType: baseline | standardPhrase | freeSpeech | sustainedVowel | pitchGlide | exercise
promptId: string?
durationSeconds: number              // 2...1800
audioStoragePath: string?            // voice_recordings/{uid}/{sessionId}/analysis.{caf|wav|m4a|aac}
audioDeletedAt: server timestamp?
qualityWarnings: [string]
metrics: {
  averagePitchHz, medianPitchHz: number?
  minimumPitchHz, maximumPitchHz: number?
  comfortableLowHz, comfortableHighHz: number?
  pitchRangeHz, pitchRangeSemitones, pitchVariation: number?
  voicedPercentage, speakingRateWordsPerMinute, averagePauseDuration: number?
  vocalStabilityScore, estimatedResonanceScore: number?
  confidenceScore: number             // required, 0...1
}
coachingSummary: { summary: string, priorityExerciseIds: [string] }?
checkin: { comfortScore: number?, strainScore: number, hoarseness: bool, pain: bool }?
context: {
  trainingMinutes: number
  completedExerciseId: string?
  comfortScore: number?               // 1...5
  reportedStrain, reportedHoarseness, reportedPain: bool
  microphoneRoute: string?
  recordingEnvironment: quiet | some_background_noise | noisy
  signalQualityScore: number?         // 0...1
}?
```

Full pitch contours remain on device and are not included in Firestore or metrics exports. If a visible cloud contour feature is added later, it should store a bounded, downsampled series with an explicit retention period rather than raw frame-by-frame results.

## Voice profile

`voice_profile/current` is a small dashboard summary containing bounded first-baseline and latest-session snapshots plus their IDs; seven-day, thirty-day, and all-time aggregates; current and longest streak; preferred goal IDs; stop-on-pain and stop-on-hoarseness settings; and last training date. Snapshots contain navigation ID, timestamp, protocol, headline pitch/range/stability values, and confidence—not coaching or contours. Aggregate maps contain only counts and bounded numeric averages. The document is refreshed after session mutations.

Onboarding also adds:

```text
goals: [string]                         // selected VoiceGoal raw values
experienceLevel: new | some_experience | experienced
preferredDailyMinutes: number           // 5...20
recordingPrivacyMode: do_not_upload | temporary_analysis | save_recordings | metrics_only
remindersEnabled: bool
baselineCompleted: bool
hasCurrentThroatPain: bool
hasPersistentHoarseness: bool
previouslyWorkedWithVoiceCoach: bool
reminderSchedule: { weekdays: [1...7], hour: 0...23, minute: 0...59 }?
onboardingCompletedAt: timestamp?
weeklyPlan: {
  week: number
  dailyTargetMinutes: number
  sessions: [{ day: 1...7, exerciseIds: [string], isRestDay: bool }] // exactly seven
  safetyHold: bool
  generatedAt: timestamp
}?
```

## Supporting documents

- `voice_training_sessions`: structured daily sessions with `plannedExerciseIds`,
  `completedExerciseIds`, `totalDurationSeconds`, `preSessionCheckin`, optional
  `postSessionCheckin`, and optional `practiceRecordingSessionId`. A recovery-only
  day has an empty exercise plan and a completed safety check-in. Older standalone
  exercise records retain their compact `exerciseId`/`completed` shape for backward
  compatibility.
- `voice_goals`: user-authored goal title, trained metric, neutral direction (`increase`, `decrease`, `maintain`, or `consistency`), and active state.
- `voice_checkins`: optional session ID, comfort/strain scores, pain, and hoarseness.
- `voice_achievements`: optional earned achievement ID and server earned timestamp. Achievements never reward reaching a lower pitch.

## Storage

Private audio uses:

```text
voice_recordings/{uid}/{sessionId}/analysis.{caf|wav|m4a|aac}
```

Storage rules require authentication and path ownership, immutable uploads, ownership metadata, an allowed audio MIME type, and a 25 MiB maximum. Owners may fetch/delete individual objects and enumerate only their own prefix for “delete all recordings.”

## Privacy modes

The default is `metrics_only`, the most privacy-preserving option that still supports cloud progress across devices.

- `do_not_upload`: device-only audio and measurements.
- `temporary_analysis`: upload audio, delete it after processing, retain metrics.
- `save_recordings`: retain private cloud audio with history until deletion.
- `metrics_only`: sync summary metrics without raw audio.

Local audio retention is a separate setting.

## Deletion and export

- Delete recording: removes local/cloud audio, clears `audioStoragePath`, sets `audioDeletedAt`, and retains metrics.
- Delete session: removes audio, session, associated check-in, and associated training record.
- Delete all recordings: removes all known local audio and enumerates/deletes the authenticated user's Storage prefix while retaining metrics.
- Delete all VoiceMaxxing data: removes audio, every VoiceMaxxing subcollection, the profile, and the local cache.
- Export: creates metrics-only JSON. It excludes audio, Firebase credentials, coaching text, and raw pitch contours.

The dashboard query is user-scoped and ordered by `createdAt DESC`; automatic single-field indexes are sufficient. Cross-user collection-group reads are denied.
