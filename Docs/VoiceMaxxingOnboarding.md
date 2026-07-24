# VoiceMaxxing onboarding and personal goals

VoiceMaxxing uses a six-step, resumable onboarding flow:

1. Select one or more comfort-first goals, including a tracking-only option.
2. Choose experience, realistic daily time, and whether the user has worked with a coach.
3. Report current throat pain or persistent hoarseness.
4. Choose recording privacy and an optional weekday/time reminder schedule.
5. Check microphone access and complete a standard phrase plus 20–30 seconds of free speech. A sustained vowel is optional.
6. Review and save the generated seven-day plan.

The flow does not ask for sex assigned at birth or demographic pitch targets. “Slightly deeper perceived voice” is treated as one optional perception goal and never converted to a required frequency.

## Baseline behavior

Onboarding routes into the existing production recorder. This preserves permission handling, countdown, quality checks, local pitch analysis, listening/retake controls, and the comfort/strain/hoarseness check-in. Low-confidence results remain visible and can be retaken. The baseline stores summary metrics; full pitch contours remain device-only.

If current pain or persistent hoarseness is reported, baseline recording is skipped and `baselineCompleted` remains false. Onboarding may still complete so the user can see a safety hold and return later.

## Weekly plan generation

Week-one plans use only IDs from `VoiceExercise.library`, cap the requested daily target to 5–20 minutes, and include two or three explicit rest days depending on experience and time. Goal mappings are personal preferences, not acoustic targets.

Current pain or persistent hoarseness overrides every goal:

- `safetyHold` is true.
- Daily target becomes zero.
- All seven days become rest days.
- Pitch-lowering exercises are excluded.
- The UI recommends rest and professional assessment if symptoms persist, without diagnosing a condition.

Tracking-only plans contain consistent standard reading for measurement and do not add pitch-lowering exercises.

## Persistence and reminders

`VoiceGoalProfile` and `VoiceWeeklyPlan` are cached in user-scoped `UserDefaults`. When the selected privacy mode permits metric sync, they are merged into `users/{uid}/voice_profile/current`, and each selected goal is mirrored to `users/{uid}/voice_goals/{goalId}`. Deselecting a goal removes its goal document.

Voice reminders reuse the app's `NotificationManager`. Each chosen weekday receives a private recurring local notification. Permission is requested only when the user finishes onboarding with reminders enabled. Safety-hold plans cancel voice-training reminders.

## UX decisions

- Progressive disclosure and an explicit step indicator reduce form overload.
- Back navigation and the optional vowel skip preserve user control.
- Selection state uses both icon and border changes, not color alone.
- Controls meet the app's 44-point minimum interaction target.
- Privacy defaults to metrics-only.
