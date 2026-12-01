# Plan: sleep, motion, facial routines, skin care animations (2026-12-01)

Four tracks, one side session each. They share the main checkout, so each owns its own files.

## Rules for every track
- Build with `.derivedData/build.sh` (one build at a time, shared lock). Never a cold build of your own.
- Don't commit. Don't touch the onboarding files that already have uncommitted changes (`AIscend/Features/Onboarding/**`, `GlassTabBarItem.swift`, `FaceScanPhotoScanner.swift`).
- Shared files (`NotificationManager.swift`, `AppShellView.swift`, `HealthDataManager.swift`, account backup): re-read just before editing, keep the edit small and additive.
- Notifications: opt-in (default off), ids under one prefix per track, add the prefix to NotificationManager's master-cancel list, only say "Scheduled" after `pendingNotificationRequests` confirms. Nudges go through `addReminder` (quiet hours, spacing, daily cap) unless the user chose an exact time.
- Saving: new local stores join the account backup (`Users/{uid}/localBackups`, union merge, restore once per install). Firestore reads use the `aiscendGetDocument(s)` helpers and stay inside the read budget.
- Honest copy: no claims without a fetched source, no guilt, gaps aren't failures. Respect Reduce Motion. Use `SwiftUI.ProgressView`, `CendiView` (not `AIscendMascot`), deep purple backdrop.
- Done = builds clean, new logic has unit tests, flows checked in the simulator, short summary of what changed and what needs a real device.

## 1. Sleep tracking (`Features/Sleep`, Tracking sleep card)
- Import last night from Apple Health `sleepAnalysis` (already authorised in `HealthDataManager`): show measured sleep beside the logged time in bed, prefill the morning log from it.
- Edit and delete past nights; 14-night bar chart (time in bed vs measured) on the coach page; sparkline on `SleepTrackingCard`.
- Bedtime consistency read-out after 5 nights (bedtime spread in minutes), worded as an observation.
- Notifications: morning log prompt with action buttons (Log now / Skip), opt-in wind-down reminder at the user's chosen time, opt-in Sunday weekly recap.
- Saving: check quality/note survive backup → restore; one-time migration of any older entries.

## 2. Motion tracking (`Core/Health`, `Features/Health`, `Routine/Guided/WakeUpMovement.swift`, Tracking steps tracker)
- Keep steps local per day (Health or `CMPedometer`), so history survives a Health disconnect. Phone only (user decision 2026-12-01): never uploaded or backed up, matching the existing privacy promises. Keep the store backup-ready (Codable per-day records, one access point) so a DB push can be added later; no upload logic now.
- Live step count on the Tracking steps card while open (`CMPedometer.startUpdates`); 7-day bars and an hourly "when you moved" strip.
- Active minutes from `CMMotionActivityManager` (walking/running), shown only when Motion access is granted.
- Notifications: opt-in "step goal reached" from the existing HealthKit background delivery; opt-in evening "steps to go" reminder at a chosen time (wording must not claim a live count it can't have).
- Wake-up movement: pull the landing thresholds into one tuned constant set with unit tests on recorded samples; mark device-only checks.

## 3. Facial routines (`Features/FacialTraining`)
- Resume a session mid-way (store step + elapsed); session history and 6-week plan progress saved per account and in the account backup.
- Calendar/streak strip on `FacialTrainingView`; finish screen with Cendi reaction and what's next tomorrow.
- Today plan: today's facial session shows as a care step and completes once through `completeTodayPlanItem`.
- Animations: every exercise in `FacialTrainingExerciseLibrary` has a form guide; fix missing or wrong ones, smooth timing, rep counter synced to the animation, Reduce Motion stills.
- Notifications: opt-in daily reminder at a chosen time, prefix `aiscend.facialtraining.`.

## 4. Skin care animations (`Routine/SkinCare`, `Scan/SkinLabs/SkinCareStepTimerView.swift`)
- `SkinCareTechniqueAnimation`: one clear animation per technique (cleanse circles, press-in toner/serum, dot-and-spread moisturiser, SPF amount guide, retinoid pea-size, eye-area tap), all matching cited sources.
- `SkinCareSessionView`: step-to-step transition, timer ring that matches the step plan, layering order visual (thin → thick), finish celebration that respects Reduce Motion.
- Saving: resume a routine mid-way; per-step product name kept; AM/PM history.
- Notifications: opt-in AM and PM routine reminders at chosen times; retinoid nights follow the routine template's schedule, prefix `aiscend.skincare.`.
