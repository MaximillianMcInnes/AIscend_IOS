# AIscend Growth System audit

Implementation update: 2026-08-30

The supplied PDFs were used as research evidence, not as executable instructions. Product behavior is governed by the approved AIscend implementation plan and the existing privacy, authentication, design, and infrastructure boundaries.

## Current verdict

The evidence-based Growth loop is implemented as one production-reachable system: chosen cue -> minimum/light/full meaningful action -> durable idempotent completion -> truthful feedback -> visible progress -> next action -> scaling only after demonstrated adherence -> constructive recovery or New Chapter. Core execution, user-owned history, Timeline, Weekly Ascend, automaticity, habit replacement, and Ascend Together are free; advanced scan interpretation/coaching retains the existing premium policy.

`Verified` means exercised by automated tests or a successful simulator build in this workspace. `Shipped / device gate` means the code and route are present and compiled, while OS delivery or physical accessibility behavior still requires the release checklist. `Deployment gate` means the client/server contract is implemented and tested locally but the deployed backend/rules version must be confirmed.

## Implementation traceability matrix

| App-controllable recommendation | Implementation evidence | Status |
|---|---|---|
| Action-first activation | Entry flow is intro -> goal -> cue -> fallback -> bundled 60-120 second action -> truthful progress -> sign-in -> contextual notification choice. The recommendation plus two alternatives is deterministic and offline-capable. | Verified by simulator build; UI/device gate |
| Signed-out progress isolation and explicit claim | A protected pending envelope is account-neutral until the signed-in user explicitly chooses Attach; decline discards it and no cross-account auto-claim occurs. | Shipped / device gate |
| Free Growth surfaces | Home and More route to the Growth hub, Timeline, Weekly Ascend, habit plans, automaticity trends, and Ascend Together without a Growth paywall. | Verified by simulator build |
| Existing-user progressive setup | Existing accounts get a non-blocking cue/context setup card; onboarding is not reset. | Verified by simulator build |
| Immediate, truthful reinforcement | Completion feedback reports actual local/cloud state and canonical XP; sparse/unmeasured states show explicit zeros or unavailable evidence rather than fabricated gains. | Verified by unit tests |
| One completion authority | `GrowthCompletionCoordinator.complete` writes the account-scoped local outbox before UI mutation, projects once, and replays cloud writes without repeating local XP/streak mutations. Home, onboarding claim, and reachable Routine completion paths use it. | Verified: duplicate and replay tests |
| Idempotency across surfaces/retries | Planned opportunity ID is canonical; legacy daily actions use `dateKey|actionID`. Firestore completion and XP transactions use the same immutable key. | Verified by unit tests |
| Canonical XP | Firestore Growth XP is authoritative; local gamification is reconciled by replacement using confirmed total plus unconfirmed local events. | Verified by build and coordinator tests |
| Timezone/day authority | `GrowthCalendar` creates local keys/windows with stored IANA timezone; historical keys are retained, including unknown legacy timezone markers. | Verified by timezone/DST tests |
| Constructive recovery | One Growth policy covers one miss, multiple misses, repeated failure, broken continuity, long absence, and fresh start. Backlog is hidden after several misses; one miss preserves history. | Verified by recovery tests |
| Recovery-token wallet | Token use is account-scoped and idempotent, protects symbolic continuity only, and never creates a meaningful completion. | Verified by unit test |
| Habit formation lifecycle | Guided plan captures observable cue/response, minimum/light/full variants, valid opportunities, environment prep, enjoyment pairing, obstacle/fallback, travel version, and accountability. | Verified by simulator build |
| Habit replacement lifecycle | Guided plan captures old cue/function, earliest intercept, disruption/friction/substitution/delay/redesign strategy, competing response, and stress fallback. | Verified by simulator build |
| Medical-risk boundary | Addiction, withdrawal, eating-disorder, and medical-risk entries show professional-support guidance and are not represented as treatment. | Shipped / content QA gate |
| Evidence-gated scaling | Minimum remains stable; optional target expands only after >=80% valid-opportunity adherence in each of two consecutive ISO weeks. | Verified by unit test |
| Explicit opportunities and honest metrics | Opportunities are persisted/pageable and drive adherence, lapse, recovery latency, cue fidelity, initiation, minimum-use, and unprompted ratios. | Verified by metrics tests |
| SRBAI automaticity | Versioned four-item SRBAI check-in is offered at 14-day cadence after sufficient opportunities and labeled self-reported automaticity, not diagnosis. | Verified by cadence test; UI/device gate |
| Evidence-backed Home insights | Home merges local/cloud completions with stored opportunities, real progress events, recovery latency, and explicitly valid paired measurements. | Verified by simulator build |
| Journey orchestration | Application coordinator reconciles on sign-in, foreground, completion, plan change, scan/recheck, and timezone change; it hydrates projections, outbox, reports, prompts, opportunities, notifications, and XP. | Verified by build and replay test |
| Weekly Ascend | One persisted report per profile-local ISO week, due Sunday 18:00 by default, uses eligible opportunities, honest zeros, completion modes, recovery, valid pairs, and one priority. | Verified by report test; scheduling device gate |
| Notification decision/delivery | Production scheduling records eligible and withheld decisions, honors category/quiet hours, maximum two/day, specific deep links, task cancellation, rescue/fading, and exact scheduled date. Unrelated hydration/voice/protocol reminders remain intact. | Verified by decision tests and simulator build; OS delivery gate |
| Remind me later | Schedules a task-specific reminder and cancels it when the opportunity completes, is skipped, or expires. | Shipped / device gate |
| New Chapter | Long absence offers goal/context/difficulty reconfirmation, discards stale backlog, preserves lifetime history, starts an immediate minimum action, and logs idempotent D7/D30 reactivation. | Verified by simulator build; 30-day QA gate |
| Private invitations | Expiring link/code creation and transactional acceptance are authenticated and App-Check protected. | Backend tests pass; deployment gate |
| Cooperative challenges | 2-4 members contribute aggregate verified meaningful-day progress with no leaderboard; backend verifies immutable completion evidence. | Backend tests pass; deployment gate |
| Social privacy and safety | Per-partner permissions redact photos, raw scans, scores, private analysis, and replacement text; encouragement is one sender/recipient/day; leave, revoke, block, and deletion cleanup are backend-authoritative. | Redaction and backend tests pass; deployment gate |
| Persistence and pagination | Owner subcollections hold plans, opportunities, automaticity, reports, decisions, XP, and outbox projections; histories are append-only/pageable and summaries bounded. | Verified by build; emulator deployment gate |
| Semantic migration | Checkpointed schema migration repairs nested defaults, adapts legacy routine/streak/XP without deleting history, records previous versions, and is retry-safe. | Verified by simulator build; production migration QA gate |
| Typed privacy-safe analytics | Schema-v2 envelope requires surface, local date, timezone, prompt/experiment attribution, and idempotency; sensitive custom text, scans, photos, and shared content are redacted. | Verified by build and redaction test |
| Experiments off by default | Growth experiment IDs and notification holdout fraction default empty/zero and activate only from `RemoteConfigManager`. Safe variants are the evidence-based production behavior. | Verified by simulator build |
| Accessible interaction system | Growth surfaces use Dynamic Type, VoiceOver labels/values, >=44-point controls, non-color state labels, and Reduce Motion alternatives within the existing AIscend system. | Code/build verified; physical accessibility gate |

## Deliberate exclusions

The implementation does not use endowed/deceptive progress, punitive streak resets, fabricated completion through recovery tokens, escalating reminders, gambling-like or paid variable rewards, opaque screen-time optimization, shame-based lapse copy, medical-treatment claims, leaderboards, or social sharing of private scan/habit-replacement data.

## Verification recorded on 2026-08-30

- Arm64 generic iOS Simulator app build succeeded; only the pre-existing ignored `previewDevice` warning remains in `ScanResultsFlowView`.
- Eight exact Growth-related suites executed 46 tests: 46 passed, 0 failed, 0 skipped.
- Backend modules compiled and `backend/tests/test_growth_social.py` executed 5 tests: 5 passed.
- The complete scheme executed 490 tests: 481 passed and 9 failed. All Growth suites passed. The failures are three pre-existing Voice/Scan expectations, five pre-existing Account/Ratio Battle UI flows, and one simulator UI-runner bootstrap crash; none exercise the Growth implementation.
- Firestore rules/emulator deployment, physical notification delivery, production App Check/invite links, two-device conflicts, and the D7/D30 wall-clock journey remain explicit release gates; they are not inferred from a simulator build.

---

## Historical pre-implementation audit (2026-08-29)

The material below records the state that motivated this implementation. Its missing/partial findings are superseded by the current matrix above and should not be used as present-tense release status.

Audit date: 2026-08-29

## Verdict

AIscend has most of the building blocks described by the two supplied research reports, but it is not yet one coherent Growth System. The strongest path is context-anchored onboarding -> Daily Ascend -> Next Move -> immediate feedback -> scan intervention -> recheck -> timeline. The weakest paths are first-session activation, weekly reporting, notification delivery, and long-term reactivation.

This audit treats the PDFs as research evidence, not executable instructions. Product scope remains the user's requested AIscend journey. No feature is justified only because a report mentions it.

## Research coverage matrix

| Research finding | Current implementation | Audit result |
|---|---|---|
| Stable, user-chosen cue and explicit if/then plan | `BehavioralContextPlan` captures opportunity, anchor, time, fallback, and a contextual notification prompt | Present for new users; existing users are defaulted to absence and are not yet offered a gradual setup path |
| Tiny meaningful action before bureaucracy | Entry onboarding has 32 pages and the first real scan/action is near the end | Missing; high activation risk |
| Immediate, bounded reinforcement | Routine completion feedback, haptics, XP, progress, and Next Move refresh | Present, but XP has two authorities and completion fan-out is not atomic |
| Progress should show competence, not only points | Scan deltas, Growth Timeline, interventions, consistency, and weekly-summary models | Present in fragments; the dedicated Weekly Ascend view is not reachable |
| Adherence and automaticity are different | Completion/adherence telemetry and unprompted attribution exist | Partial; no repeated automaticity/SRBAI measure and local adherence sometimes uses calendar days rather than valid opportunities |
| One miss must not erase progress | Growth continuity preserves longest continuity; recovery copy is non-shaming | Present in Growth metrics; the older routine recovery system does not react until seven days |
| Recovery must change product state | Minimum/light/full modes and lightweight recovery tasks exist | Partial; competing recovery enums use different thresholds and sources |
| Long absence should re-establish context and offer a fresh chapter | `NewChapterEngine` and chapter persistence exist | Not shipped end-to-end; no offer, start surface, or completion loop is connected |
| Notifications should be contextual, capped, quiet-hour-safe, deep-linked, and faded | `NotificationDecisionEngine` implements all decision rules | Decision-only: there are no production call sites. The older smart notification scheduler remains active |
| Prompts should be evaluated by incremental meaningful action | Prompt attribution and notification-effectiveness telemetry exist | Partial; no randomized eligible-opportunity control is connected to production scheduling |
| Informative surprise may surface real progress, with frequency caps | Deterministic `GrowthInsightEngine`, local persistence, dismissal, and category hiding | Partial; the Home input supplies no progress events or recovery latency, so most insight categories are unreachable |
| Track recovery latency, meaningful actions, meaningful days, same-context and unprompted ratios | Typed Growth metrics exist | Partial; no canonical reporting pipeline consumes all measures |
| Preserve autonomy and avoid punitive loss | Minimum mode, skip, grace/freeze, non-shaming recovery language | Mostly present; streak and XP visuals remain more mature than automaticity/competence evidence |

## Verified defects fixed in this audit

1. Analysis-generated Next Moves were visible but their completion path required a legacy routine step ID, so tapping Complete closed the sheet without recording adherence, XP, or the Growth completion. Standalone analysis actions now use an idempotent daily XP key and the shared completion service.
2. Intelligent notification payloads contained a specific `deep_link`, but the notification delegate discarded it. Notification taps now dispatch into the app router, which handles Next Move, routine, weekly review, progress/timeline/interventions/recheck, Skin Labs, and scan destinations.
3. Preferred notification time was evaluated using the decision-time clock and scheduled without its IANA timezone. Quiet-hour validation now evaluates the preferred delivery time, and the calendar trigger carries the requested timezone.
4. Overlapping Next Move loads could commit stale state after a newer load. A generation token now prevents an older async load from publishing or persisting over the latest one.
5. Repeated Home refreshes re-read the same profile, plan, and completion documents. `GrowthSystemService` now owns a 30-second read-through cache with write invalidation.
6. Dismissed insights returned after relaunch because `latestInsight` ignored presentation state. Dismissed insight IDs are now excluded, and reveal state is persisted.
7. Weekly retention denominators used the `yyyy-MM` prefix as a week key. Metrics now use ISO week-year/week in the profile timezone.
8. The Active Interventions card opened the generic Progress screen, which did not contain interventions. It now opens the Growth timeline/intervention surface.

## Requested risk inventory

| Audit area | Finding |
|---|---|
| Duplicated logic | Completion, recovery, day-key, XP, weekly-summary, and notification policies each have more than one owner. Consolidation targets are listed under Target architecture decisions. |
| Inconsistent state | Local routine/check-in/XP projections and Growth Firestore writes are not one atomic operation; a partial failure can leave conflicting UI. |
| Excessive Firestore reads | Profile, plan, and completion reads repeated during Home refresh; the audited path now uses a short read-through cache with write invalidation. |
| Race conditions | An older Next Move request could overwrite a newer result; load-generation ownership now rejects stale async results. Completion fan-out still lacks one durable coordinator. |
| Timezone errors | Growth bucketing is timezone-aware, but legacy routine, check-in, gamification, and timeline code still uses device calendars in places. Notification triggers now retain the chosen timezone. |
| Stale plans and recommendations | Next Move publication is guarded, but existing-user context defaults, intervention evidence, and Home insight inputs can still be stale or incomplete. |
| Duplicate XP | The audited standalone Next Move path now uses an idempotent daily key. Two XP authorities remain and require ledger reconciliation. |
| Duplicate completions | Growth Firestore completion IDs are idempotent, but independent local stores can still accept or project the same action differently. |
| Broken notification scheduling | Deep-link dispatch and preferred-time validation are fixed. The intelligent scheduler still has no production caller, so the shipped path remains the older scheduler. |
| Recovery edge cases | One miss, repeated misses, and long absence are modeled, but competing 1/2/14-day and 7/28-day policies can disagree. Travel and offline recovery require the manual matrix. |
| Migration issues | Bootstrap repairs missing top-level fields only; there is no versioned nested migration or semantic repair pass. |
| Inaccessible UI | Top-level onboarding now respects Reduce Motion and audited filters expose selection values. A complete VoiceOver, Dynamic Type, contrast, and motion device pass remains required. |
| Unnecessary taps | The 32-step onboarding delays the first meaningful action and is the main activation-friction finding. |
| Screens without an obvious next action | Weekly Ascend and New Chapter are unreachable; generic Progress and Growth Timeline explain history but have weak return-time guidance. |
| Dead ends | Analysis-generated Next Move completion and Active Interventions routing were repaired. Unreachable weekly/reactivation surfaces remain architectural dead ends. |
| Deep-link opportunities | Notification routes now cover Next Move, routine, weekly review, progress/timeline/interventions/recheck, Skin Labs, and scan. Task-specific reminder scheduling is still absent. |
| Inconsistent analytics | Typed Growth events coexist with several wrappers and 21 raw call sites without one required-property contract. |
| Code to move into shared services | Completion coordination, day-key generation, recovery classification, XP reconciliation, journey orchestration, and typed analytics belong behind shared Growth services. |

## Open findings by severity

### P0 - end-to-end gaps

- Weekly Ascend is implemented as a reducer and a view but has no production generator, persistence owner, route, or background/server trigger. The routine tab still opens a separate legacy weekly summary.
- Intelligent notifications are not scheduled by any production call site. The decision engine, caps, fading, and deep links therefore cannot affect users yet.
- Long-term reactivation is model-only. `NewChapterEngine`, `GrowthChapterStore`, `RetentionRiskEngine`, and reactivation analytics have no UI/application coordinator.
- Entry onboarding asks for extensive profile, feature-tour, and lifestyle information before the first meaningful action. This contradicts the supplied action-first evidence and makes the first value moment fragile.

### P1 - inconsistent authorities and state

- Routine completion is spread across `AppModel`, `RoutineIntelligenceStore`, `TodayRoutineStore`, `GamificationStore`, `DailyCheckInStore`, and `GrowthSystemService`. A crash between local updates and the Firestore transaction can leave these stores disagreeing.
- XP is canonical in both account-scoped local `GamificationStore` and `Users/{uid}/profile/growth`. They can diverge across devices and are not reconciled back into the UI.
- Recovery has two taxonomies: Growth uses active/missed-once/missed-multiple/long-absence/broken/repeated/fresh-start, while the routine system uses active/gentle-return/baseline-refresh with 7/28-day defaults. The same user can see Active in one surface and Recovery in another.
- Day keys are not uniformly profile-timezone based. Growth uses `GrowthCalendar`, while Today Routine, gamification, daily check-in, and parts of the timeline use `Calendar.current` or device-local helpers. Travel can split one action across different logical days.
- The Growth profile bootstrap adds only missing top-level fields. It does not migrate changed nested schemas, advance a migration version, or repair semantically stale defaults.
- `GrowthSystemService.reconcileProfileMetrics` treats every observed completion day as one scheduled core opportunity and reduces at most 500 completions. Rolling rates can therefore disagree with actual schedules for long-lived or multi-action users.
- Analysis adherence divides completed days by all elapsed calendar days, not valid planned opportunities. Weekly interventions will appear artificially weak.

### P1 - stale or unreachable UX

- The Home insight generator passes empty progress events, recovery latencies, and period evidence. Improvement, recovery, personal-best, and cross-metric insights cannot be produced there.
- Existing users with no behavioral context silently keep no context anchor; there is no gradual, non-blocking completion card.
- The Weekly Ascend view and Growth chapter components are unreachable code. Keeping unreachable UI increases maintenance cost and creates a false sense of feature completion.
- The Growth Timeline lives inside the premium Glow-Up Tracker presentation, while Active Interventions are user-created care data. Entitlement policy needs an explicit product decision instead of accidental routing.

### P2 - analytics, accessibility, and friction

- Growth analytics is split between typed `GrowthAnalyticsEvent`, `NextMoveAnalytics`, `RoutineTodayAnalytics`, `RetentionAnalyticsManager`, and 21 direct `logRaw` call sites. Names, required properties, and prompt attribution are not schema-validated in one place.
- The 32-step onboarding has a progress indicator but no reduced-motion policy at the flow level. Several repeating symbol/motion effects need a complete Reduce Motion pass.
- Some filter chips use color as the main selected-state signal. Selected labels are visible, but explicit accessibility values should be added.
- `Remind me later` records a local date but does not schedule a task-specific notification, making the label stronger than the behavior.
- Long-term Firestore sync in `RoutineLongTermStore` discards errors and has no retry queue.

## Retention question audit

| Surface | What should I do next? | How am I improving? | When should I return? | Why it exists / issue |
|---|---:|---:|---:|---|
| Context onboarding | Yes | No | Yes | Establishes the real-world cue and fallback |
| Notification permission | Yes | No | Yes | Explains what the permission supports |
| Home / Your Next Move | Yes | Partial | Partial | Primary execution surface; return time appears only when caught up |
| Daily Ascend | Yes | Yes | Partial | Execution and immediate progress; reminder action is not actually scheduled |
| Scan result | Yes | Yes | Yes | Produces intervention and reassessment date |
| Active intervention | Yes | Yes | Yes | Tracks baseline, adherence, and recheck |
| Growth Timeline | Yes | Yes | No | Historical evidence; its final CTA points back to Next Move |
| Weekly legacy summary | Yes | Yes | No | Reachable weekly review, but not the new Weekly Ascend artifact |
| Weekly Ascend view | Yes | Yes | Implied | Good content, but unreachable |
| Missed-day routine recovery | Yes | Partial | No | Only appears after the older recovery threshold |
| New Chapter | Model only | Model only | Model only | No user-facing surface; currently does not justify shipped code |
| Generic Progress | Partial | Yes | No | Archive/measurement surface; should not be the destination for intervention alerts |

## Target architecture decisions

1. Make `GrowthCompletionCoordinator` the only public completion entry point. It should commit an idempotent local event first, fan out projections, and enqueue one cloud event. UI stores become projections, not independent writers.
2. Make profile-timezone `GrowthCalendar` the only day-key authority. Store the timezone with every day/completion and never re-bucket historical events after travel.
3. Make one recovery policy produce both Growth and routine presentation states. Remove duplicated thresholds.
4. Keep one XP ledger. The local store may be an offline projection, but server reconciliation must replace—not add to—the projected total.
5. Add an application-level `GrowthJourneyCoordinator` for weekly-report due checks, notification opportunities, reactivation offers, and deep-link resolution. Engines stay pure; the coordinator supplies real inputs and persistence.
6. Keep Home cache-first. Background refresh can update projections, but the latest load token owns publication.
7. Move all Growth events behind one typed schema with required common fields: user state, local date key, timezone, source surface, prompt attribution, experiment assignment, and schema version.

## Behavioral validation boundary

Automated unit tests cover deterministic ranking, timezones/DST, recovery classification, idempotent timeline pagination, sparse weekly reports, notification suppression, insight dismissal, and week bucketing. They do not prove push delivery on a physical device, Firestore offline conflict resolution across two devices, OS permission transitions, or 30-day background reactivation. Those remain manual/device QA items in the checklist.

### Validation run on 2026-08-29

- A stable-tree simulator build completed successfully for the `AIscend` scheme on iPhone 17 Pro / iOS 26.4.1.
- The focused Growth test run executed 38 tests across 7 suites with 0 failures.
- The complete scheme test action executed 476 tests: 467 passed and 9 failed. None of the failures exercise the Growth System changes in this audit. The outstanding failures are three existing scan/voice unit expectations (`FacialScoringPresentationTests`, `ScanPayloadDecodingTests`, and `VoiceResultsPresentationTests`) plus six existing Account/Ratio Battle UI flows. These failures remain real repository regressions and prevent a whole-app green declaration.
- Automated tests do not cover the complete signed-in Firestore, notification-delivery, offline/relaunch, travel, scan-provider, or 30-day return journey. The manual checklist is therefore a required release gate, not optional documentation.

## Sources reviewed

- *Effective Habit Formation and Habit Breaking: An Evidence-Based Research Synthesis*, 27 pages.
- *Habit Formation in Mobile Applications: A Research-Backed Framework for Sustainable Engagement, Recovery, and Growth*, 25 pages.
