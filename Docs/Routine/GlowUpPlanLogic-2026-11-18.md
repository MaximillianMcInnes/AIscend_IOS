# Glow Up Plan and Routine logic (2026-11-18)

## Decision

The Glow Up Plan is the decision layer. Routine is the daily execution layer. They share one 60-day clock, one set of focus areas, and one completion path.

The Routine tab must not become a directory of every AIscend feature. A feature earns a place in today's path only when it produces a safe, available action for a focus the user chose. Everything else stays in its own feature area or under My Plan / Tools.

## Evidence used

- `Docs/AIscendProductFeatureGuide.md` describes the shipped feature inventory and its claim/safety limits. It is a product/advertising source of truth, not a requirement to put every feature into Routine.
- `founder/decisions.md` and `founder/board/routine-redesign/` support a plan-first result, a 60-day proof loop, day-30/day-60 re-scans, a short daily path, score-free sharing, and forgiving recovery.
- The 20-buyer quick panel in `founder/panel-glow-plan-2026-11-18/` produced **4 buy / 16 pass (20%)**. All three consistency-focused buyers bought; 10 passes were trust objections. Buyers liked the one Start button, a ten-minute path, existing-product support, editable steps, and no backlog. They did not ask for more features.
- The panel is simulated and its buy rate is an upper bound. It surfaces objections; it does not predict real conversion.

## Product contract

### 1. One authoritative 60-day plan

- Day 1 is the accepted personalised plan start (or the starter-plan start before personalisation).
- The same start date drives the Glow Plan calendar and the Routine day counter.
- The plan has checkpoints on day 30 and day 60.
- Day 60 does not silently roll into a new cycle. The plan remains complete / awaiting its final re-scan until the user explicitly starts or accepts another plan.
- Plan regeneration keeps the original start date and completed history unless the user explicitly starts over.

### 2. One short daily path

- Target: **3–5 action units** and the user's stated daily-minute budget (10 minutes by default).
- A guided skin-care session counts as one action unit even if it contains several safe substeps.
- Scheduled treatments are never removed merely to hit the limit.
- Scan-linked and user-chosen actions outrank general filler.
- Overflow actions become optional and stay out of the one-button path; they do not prevent day completion.
- Fixed-time schedule anchors are context, not actions, and never inflate the time estimate.

### 3. Focus areas, not a feature dump

The plan uses up to three stable focus areas. An action must declare which focus it serves and why.

| Feature/source | Routine admission rule |
| --- | --- |
| Face Scan | Supplies usable observations and day-30/day-60 checkpoints; never creates a task from an unusable reading. |
| Skin Labs / skin care | Skin focus only; product-aware, cosmetic guidance, scheduled treatment preserved, no diagnosis. |
| Glow Plan catalogue | Grooming, hair, brows, facial hair, smile, posture, style, and movement only when eligible and tied to a chosen focus. |
| Lifestyle routine | Short schedule-compatible foundations; generic anchors stay out of the guided action count. |
| Knowledge / Learn | At most a relevant action, not a second competing routine. Safety actions may override the cap. |
| Hydration / nutrition | Only when explicitly selected or when a current plan action genuinely depends on it; not generic appearance filler. |
| Style | A scheduled experiment or project for hair/presentation/overall focus, not a daily browse prompt. |
| Chat | Help for the current action; never an automatic daily task. |
| Voice, Ratings, Mog Battle, Protocol Tracker | Not part of the face/skin Glow Up path without a separate explicit goal and safety/product decision. |

### 4. Transparent personalisation

Every personalised action must show one of these honest bases:

- `Based on your scan`: a usable observation plus a selected goal/preference.
- `Based on your goals`: a user choice, with no scan claim.
- `General habit`: a starter/foundation, with no personalisation claim.

The plan must show the linked reading, its quality caveat, why the action was chosen, how to judge it, expected effort, cost/materials, and a remove/easier option where available. A real scan-linked preview is more valuable than a generic Premium feature list.

### 5. Proof without compulsion

- Baseline, day-30, and day-60 comparisons are the core proof points.
- Same-angle progress photos are suggested at baseline/checkpoints and weekly where useful, but a photo is optional and never blocks daily completion.
- Share cards remain score-free.
- Re-scan prompts do not claim that a changed score proves a physical change; inconsistent/uncertain readings stay labelled.

### 6. Recovery

- Daily recurring work never backlogs.
- A missed or protected day activates the short path once; it does not reset the 60-day clock.
- Optional work never blocks completion.
- Copy is neutral and non-shaming.

## Validation required before treating trust as solved

The panel's main rejection reasons cannot be fixed by adding routine rows. They require separate evidence:

1. Publish/ship a repeatability test for scan measurements.
2. Make photo processing, retention, deletion, and third-party processors explicit and verifiable.
3. Keep cancellation and live Apple pricing truthful; a one-off 60-day pass or trial is a pricing decision, not a routine-code assumption.
4. Validate the flow with real adults using a priced landing page or TestFlight cohort.

## Acceptance checks

- Glow Plan and Routine show the same day number and day-30/day-60 dates.
- Day 61 remains at completed day 60 until a new plan is explicitly started.
- The primary path contains no more than five action units except scheduled treatments/safety overrides.
- The path fits the stored minute budget whenever eligible actions allow it.
- Optional photos and optional overflow tasks cannot prevent `Day done`.
- A free plan remains usable; locked focus areas never hide the basic path.
- No action claims scan personalisation without a usable linked observation.
- No missed daily action is carried forward as a backlog.
