# AIscend Growth System - shared data architecture

Implementation status: 2026-08-30. The coordinator, weekly-report, notification, habit lifecycle, automaticity, New Chapter, and Ascend Together boundaries shown below are implemented and production-routed. Backend endpoints and Firestore rules still require deployment/emulator confirmation; physical notification/accessibility behavior remains a release QA gate.

## Audited end-to-end architecture

```mermaid
flowchart TD
    O[Entry onboarding] --> G[Goal]
    G --> C[Context anchor, time, fallback]
    C --> F[First meaningful action]
    F --> V[Immediate visible progress]
    V --> H[Home]
    H --> N[Your Next Move]
    H --> D[Daily Ascend]
    N --> X[Completion coordinator]
    D --> X
    X --> L[(Local idempotent event + projections)]
    X --> S[GrowthSystemService]
    S --> R[(Firestore Growth collections)]
    X --> P[XP / feedback / continuity]
    P --> N
    H --> A[Scan or intervention]
    A --> I[Linked action + baseline + recheck date]
    I --> N
    I --> Q[Recheck]
    Q --> T[Growth Timeline]
    T --> W[Weekly report]
    W --> N
    X --> E{Missed opportunity?}
    E -->|one| M[Missed once: light/minimum]
    E -->|several| MM[Missed multiple: no backlog]
    E -->|long absence| CH[Reconfirm context + New Chapter]
    M --> N
    MM --> N
    CH --> N
    R --> INS[Evidence-backed insights]
    INS --> H
    R --> NO[Notification opportunity]
    NO --> ND[Decision: cap, quiet, fade, holdout]
    ND --> DL[Specific deep link]
    DL --> H
```

The completion coordinator is the durable authority and legacy stores are projections. `GrowthJourneyCoordinator` owns report due checks, automaticity/recovery/context prompts, opportunity scheduling, notification decisions, outbox replay, and cached projection refresh. See `AIscendGrowthSystemAudit.md` for the verification matrix.

## Authority map

| Concern | Canonical authority | Current implementation |
|---|---|---|
| Local day / timezone | `GrowthCalendar` with profile IANA timezone | Growth plans, opportunities, completions, reports, and notifications store their historical key/timezone |
| Action definition | `GrowthAction` | Legacy routine steps/tasks are adapted at runtime |
| Daily plan | `DailyGrowthPlan` plus explicit `GrowthHabitOpportunity` | Today Routine is a UI projection of actionable items |
| Completion event | `GrowthCompletionCoordinator` / `GrowthActionCompletion` | Account-scoped outbox projects once and replays cloud-only work |
| XP | Firestore Growth XP ledger | Local gamification replaces its confirmed total and adds only unsynced local events |
| Recovery | `GrowthMetricsCalculator` policy | Home, Next Move, reports, notifications, and New Chapter consume the same Growth state |
| Historical evidence | append-only `GrowthProgressEvent` | Scan archives and long-term routine summaries remain separate projections |
| Notifications | `NotificationDecisionEngine` + `NotificationManager` | Journey schedules Growth opportunities; unrelated reminder categories remain intact |
| Analytics | `GrowthAnalyticsEnvelope` schema v2 | Legacy wrappers are normalized and sensitive keys are redacted |

## Scope

The implementation extends the current routine, scan, navigation, notification, gamification, auth, analytics, and profile systems. It does not duplicate those infrastructures. Existing views remain projections, while Growth coordinators own completion, journey, recovery inputs, opportunity evidence, and canonical reconciliation.

The shared loop is: stable cue -> meaningful action -> idempotent completion -> immediate XP/completion state -> append-only progress evidence -> next plan -> recovery-aware repetition.

## Models

- `UserGrowthProfile`: bounded current-state summary for goals, domains, routine times, contextual anchors, growth stage, onboarding, IANA timezone, the existing `AIScendNotificationPreferences`, difficulty, consistency, continuity, recovery, XP/Ascend level, and current plan reference.
- `GrowthDomain`: string-backed domain identifier. Known values are skin, facial aesthetics, fitness/body, style, hair, nutrition, and sleep/recovery; unknown future values round-trip safely.
- `GrowthAction`: reusable meaningful action definition with source/reason, linked scan or analysis, recurrence, anchor/window, completion criteria, minimum/light/full variants, XP, and continuity/meaning flags.
- `DailyGrowthPlan`: one bounded day document containing ordered action IDs and core/recommended/optional ID groups. Full action definitions are separate documents, preventing large repeated plan documents.
- `GrowthActionCompletion`: immutable/idempotent action event with local date key plus timezone, client occurrence time, server receipt time, completion mode, push/unprompted attribution, time from app open, XP, and outcome metadata.
- `GrowthProgressEvent`: immutable historical progress evidence for scans, measurements, routine/consistency milestones, skin or score changes, fitness, photos, levels, and transformations.
- `RecoveryState`: `ACTIVE`, `MISSED_ONCE`, `MISSED_MULTIPLE`, `LONG_ABSENCE`, `BROKEN_CONTINUITY`, `REPEATED_FAILURE`, or `FRESH_START`.

All taxonomies that are likely to expand are string-backed rather than closed decoding enums. Documents include `schemaVersion`; models and Firestore decoding supply safe defaults for missing fields.

## Firestore collections and relationships

All new data stays under the established authenticated owner root:

```text
Users/{uid}
  profile/growth                         current bounded UserGrowthProfile
  growthActions/{actionDocumentId}       GrowthAction definitions
  growthPlans/{yyyy-MM-dd}               DailyGrowthPlan with action IDs
  growthActionCompletions/{completionId} append-only completion events
  growthProgressEvents/{eventId}         append-only progress events
  growthHabitPlans/{planId}              formation/replacement plans
  growthHabitOpportunities/{id}          explicit valid opportunities
  growthAutomaticity/{id}                versioned SRBAI check-ins
  growthWeeklyReports/{isoWeekKey}       one bounded weekly report
  growthNotificationDecisions/{id}       eligible and withheld decisions
  growthXPEvents/{id}                    idempotent XP ledger events

Routines/{uid}
  routineTasks/*                         existing executable routine system
  routineDays/*                          existing routine-day state
```

Server-controlled social collections are `GrowthInvites`, `GrowthPartnerships`, `GrowthChallenges`, `GrowthEncouragements`, and `GrowthSocialBlocks`. Clients read only member-visible documents; invitation acceptance, membership, progress reconciliation, rate limits, blocking, and deletion cleanup are backend transactions protected by Firebase Auth and App Check.

`GrowthRoutineAdapter` maps existing `RoutineTask`, `Routine`, and `RoutineCompletion` values into the shared schema. It does not fork or replace execution. A plan references action IDs; a completion references its action and optional daily plan; linked analysis stores a source ID/type/path rather than embedding scan payloads or images.

Profile, action, and plan updates use server `updatedAt`; profile creation and plan generation use server timestamps. Completion and progress records retain the device occurrence timestamp for offline/event ordering and add server `recordedAt` when accepted. Firestore rules enforce the authenticated owner and make completion/progress updates append-only (owner deletion remains allowed for account deletion).

No history arrays live in the profile. Daily plans are bounded to one day. Completion/progress history is queryable and pageable, avoiding a single document that grows for years.

## Timezone-safe daily behavior

`GrowthCalendar` owns Gregorian local-day boundaries using the profile's IANA timezone. Every daily plan and completion stores both `dateKey` and `timeZoneIdentifier`. Historical keys are not recalculated when the device travels or its timezone changes. Calendar arithmetic, including DST gaps, uses calendar days rather than 24-hour intervals. Today is never counted as missed before its local day closes.

## Retention event flow

1. An existing routine or future generator creates `GrowthAction` values and one `DailyGrowthPlan`.
2. `GrowthSystemService.persistGeneratedPlan` logs generation start/success/failure and writes the bounded plan plus action definitions.
3. The current low-friction UI executes the existing routine action.
4. `GrowthSystemService.recordCompletion` performs an idempotent transaction: create the completion once, add XP/update Ascend level, and advance the daily plan completion state.
5. Recent immutable completions are reduced into bounded 7/30/90-day consistency, current/longest continuity, and recovery state on the profile.
6. Scan/measurement/transformation producers append `GrowthProgressEvent` documents. Future next-action selection reads the profile, current plan, and relevant recent events without downloading lifetime history.

The analytics layer records meaningful plan/completion outcomes and prompt attribution. Raw app opens remain diagnostic context, not the success metric.

## Your Next Move

`NextMoveEngine` is a pure, deterministic ranking layer over today's bounded plan. It does not create a random feed and it does not add another Firestore collection. Its input combines the current local time and timezone, incomplete actions, plan groups/mode, goals and domain priorities, recent scans and recommendations, recent completions, prior-day misses, recovery state, contextual anchors, duration, prerequisites, and bounded preference history.

Each eligible candidate receives an explainable score composed of urgency, expected value, goal relevance, time/window fit, duration fit, routine-context fit, overdue status, recovery fit, recent-repetition penalty, scan/recommendation support, and preference fit. Inactive, already-completed, non-meaningful, or prerequisite-blocked actions are excluded. Equal scores use stable priority, duration, and action-ID ordering, so the same input always produces the same move. The result contains the selected action, mode, duration, reason, contextual explanation, score and score breakdown, plus at most two ranked alternatives.

The current routine sections are adapted into `GrowthAction` candidates without replacing routine execution. Until a server-generated plan supplies explicit groups, the first routine section is treated as core, the second as recommended, and later sections as optional. Selecting Start opens the action itself in one tap. Completing it immediately updates the existing local routine/intelligence/gamification stores, then records the idempotent Growth completion, plan state, XP, consistency, and recovery through `GrowthSystemService`, and finally recalculates the next move. Failed authenticated completion writes are kept in an account-scoped, bounded local retry queue and replayed on the next load.

The card has explicit loading, retry, completion-feedback, and caught-up states. A daily skip is local, user-scoped, and only removes that action from the current day's ranking. Analytics emits `next_move_impression`, `next_move_started`, `next_move_completed`, `next_move_skipped`, `next_move_alternative_selected`, `next_move_time_to_start`, `next_move_completion_time`, and `next_move_unprompted`. The timing events measure friction and meaningful completion, not screen time.

## Existing-user handling

On authenticated app startup, `GrowthLegacyProfileMigrator` reads only existing local models: analysis goals, routine profile/times/anchors, onboarding state, notification preferences, daily check-ins/streak snapshot, XP/level, install age, and current timezone. `FirestoreGrowthSystemRepository.bootstrapProfileIfNeeded` creates `Users/{uid}/profile/growth` only when absent. If a partial growth profile already exists, it adds missing top-level defaults only and never overwrites present values.

Legacy onboarding did not rank selected goals, so migration preserves all explicit selections as primary goals and leaves secondary goals empty. Existing routine, streak, XP, scan, and notification documents are not moved or deleted. Account deletion now explicitly includes the Growth System profile and subcollections because deleting a Firestore parent document does not cascade to children.

## Analysis lifecycle increment

`AnalysisToActionPipeline` turns a completed analysis into a bounded lifecycle instead of ending at a report. The Skin Labs adapter keeps the original scan as the baseline, chooses only a reliable measured concern, generates a deterministic intervention from the bundled skincare catalog, links the resulting `GrowthAction` back to the analysis, and sets a 14-day reassessment date. It describes later changes as observational; it does not claim the intervention caused them.

`AnalysisActionLocalStore` persists account-scoped interventions and actions atomically in Application Support with complete file protection. This makes an added intervention available to `NextMoveEngine` after relaunch while keeping one account from inheriting another account's plan. Adherence entries are idempotent by action and local date. Intervention state advances through planned, active, awaiting recheck, completed, or stopped.

The current Skin Labs Results screen shows score and comparable delta, biggest reliable opportunity, recommended intervention, next measurement, Add to My Plan, and Schedule Recheck. This remains current-result-only; viewing a historical result does not create or mutate a plan. The existing routine-builder CTA remains at the end of the current Results flow.

`GrowthTimelineService` and `GrowthTimelineFirestoreRepository` provide bounded period filtering and stable cursor pagination over append-only progress events. Comparisons require the same metric and unit at two dates. Percentage change is shown only when both events explicitly permit it. Media remains referenced by private storage paths rather than embedded in the timeline document.

`WeeklyAscendReportService` deterministically reduces seven local date keys into meaningful days, eligible days, completed actions, strongest domain, behavior-rate changes, valid paired measurements, recovery context, and one next priority. Sparse weeks produce a light report with explicit zeros and no inferred measurements.

`NotificationDecisionEngine` evaluates acquisition, contextual, rescue, and fading cues against category opt-outs, allowed windows, overnight quiet hours, daily caps, completed actions, duplicate opportunities, specific deep links, deterministic experiment holdouts, and reduced prompting for strong unprompted behavior. It is a decision layer for the existing `NotificationManager`; notification delivery remains in that manager so OS permission and scheduling have one owner.

Entry onboarding now captures an opportunity window, a preceding real-world anchor, an implementation intention, and a fallback before presenting the contextual notification permission request. Existing decoded profiles default this new context to absent, enabling gradual migration without resetting onboarding or silently fabricating choices.
