# Body composition, bloat and sleep: how they change how the face reads

Notes for `KnowledgeCatalogue+BodyComposition.swift` (topics 06, 07) and `KnowledgeCatalogue+SleepMindset.swift` (topics 03, 04). Forum material, not medically verified.

## How they change the face

- **Body fat** sits over the jaw, under the chin and in the cheeks. Less of it makes the jawline and cheekbones clearer. That is mostly **angularity** (scan `jaw_visibility`), and to a smaller degree how **dimorphism** reads (a defined lower third). `fwhr` is measured between bone landmarks, so leaning out can nudge it a little, but it doesn't change the bone.
- **Bloat** (water, salt, alcohol, late heavy meals, poor sleep) softens the same areas for hours to days. It shows most in the morning and around the eyes. Mostly **angularity**, plus **miscellaneous** (puffy under-eyes).
- **Sleep** shows in skin and eyes: dark circles, redder eyes, a duller, puffier face after short nights. That is **miscellaneous**. Better sleep also makes fat loss and training easier, which helps angularity indirectly.
- **Training** adds shoulder and neck size that frames the face (**dimorphism**). It doesn't reshape the face itself.
- **Mindset tasks** have no pillar. They show in expression and posture, and they help people keep up the other habits.

## Realistic timescales

- Bloat: one to three days after cutting back on salt or alcohol, or after a few good nights.
- Sleep: a better-rested face after a few nights in a row. A steady rhythm takes one to two weeks.
- Fat loss: weeks to months. The notes say the face changes little until body fat is already moderate, and then the last few kilos show the most. A safe pace is no more than about 0.5–1% of body weight a week.
- Muscle: visible changes in two to three months of regular training.

## What can't change

- Bone (jaw width, cheekbone position, chin, the bone behind `fwhr`). Leaning out shows it, never changes it.
- Some people stay soft-faced even when lean. The notes say not to decide this until you're actually lean.
- Very low body fat looks gaunt and can hollow the under-eyes. More isn't better.
- Under-18s are still growing. No body-fat or weight targets for them, only habits.

## Held back (see review-needed)

- PSMF, water fasts, deficits of 800+ kcal (R-32). GLP-1s, nicotine and the other drugs (R-31). Diuretics and hormone drugs (R-04, R-05).
- 4 L+ water, ~500 mg sodium, a 4:1 potassium ratio and potassium pills (R-22). The tasks use the app's water goal and the mainstream ~2,300 mg sodium limit instead.
- Protein grams per lb (R-28). The tasks say "a palm-sized portion per meal" instead.
- Caffeine cut-off at 10 AM vs 4–6 h before bed, salt tablets before bed, train early vs 5 PM (R-20). The tasks use the NHS "6 hours before bed", the same line the sleep coach uses. No training time is given.
- Sleep supplement stacks, phenibut (R-02), melatonin dosing. These appear only as "check with a doctor" (`sleep.sleep-aid-caution`).
- Left side vs back sleeping (R-13), blue-light glasses (R-36), EMF claims, the claim that posture changes hormones (R-27).
- Head-elevated sleep, gua sha and facial exercises from topic 06. These belong in the eyes and lower-face groups.

## Best fits for a Fitness Cendi moment after sign-up

| Task id | Apple Health signal to check against |
|---|---|
| `body.daily-steps` | `stepCount` (daily total vs 7,500) |
| `mind.outdoor-walk` | `stepCount` / walking workout ≥ 20 min |
| `body.walk-after-meal` | `stepCount` in the hour after a usual meal time (soft check) |
| `body.incline-walk` | `workoutType` (walking/hiking ≥ 30 min), `activeEnergyBurned` |
| `body.strength-session` | `workoutType` (traditional/functional strength) count per week |
| `body.interval-session` | `workoutType` (HIIT/running) + `activeEnergyBurned` |
| `body.steady-lean-out` | `bodyMass` weekly trend; adults only, never shown as a target to under-18s |
| `body.water-through-day` | `dietaryWater` (only if the user logs water to Health) |
| `sleep.fixed-wake-time` | `sleepAnalysis` wake-time spread across 7 nights |
| `sleep.bedtime-alarm` | `sleepAnalysis` time in bed vs 7–9 h (8–10 h for teens) |
