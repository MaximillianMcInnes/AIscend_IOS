# AIscend Growth event flow

## Event contract

Every meaningful event should include `app_area=growth_system`, schema version, source surface, local date key, IANA timezone, prompt attribution, and an idempotency key where the event mutates state. Private scan images and raw analysis payloads must never enter analytics.

## End-to-end sequence

```mermaid
sequenceDiagram
    participant U as User
    participant UI as SwiftUI surface
    participant J as Growth journey coordinator
    participant L as Local durable stores
    participant G as GrowthSystemService
    participant F as Firestore
    participant A as Analytics
    participant N as NotificationManager

    U->>UI: choose goal, cue, time, fallback
    UI->>L: save onboarding/profile projection
    UI->>A: context_anchor_selected
    U->>UI: complete meaningful action
    UI->>J: complete(action, mode, context)
    J->>L: append idempotent local completion
    L-->>UI: immediate progress and XP projection
    J->>G: enqueue GrowthActionCompletion
    G->>F: transaction(completion, plan, XP, continuity)
    F-->>G: created or duplicate
    G->>A: growth_action_completed
    J->>UI: calculate next move
    U->>UI: run scan or recheck
    UI->>L: save analysis and linked intervention
    UI->>G: append progress event
    G->>F: append immutable event
    J->>UI: render timeline / weekly report
    J->>N: evaluate eligible opportunity
    N-->>U: contextual deep-linked prompt
```

The diagram shows the target single-writer completion coordinator. Today, Dashboard, Today Routine, gamification, and Growth still perform parts of this sequence independently; the audit documents that convergence work.

## Event inventory

| Lifecycle stage | Required event | Idempotency / attribution | Current owner |
|---|---|---|---|
| Onboarding starts | `onboarding_started` | session ID | `AnalyticsManager` |
| Goal selected | `onboarding_goal_selected` | latest selection | onboarding flow; naming still inconsistent |
| Context anchor saved | `growth_context_anchor_selected` | profile revision | `GrowthAnalytics` |
| First meaningful action starts | `growth_home_card_started` or `next_move_started` | action ID + local date | Home / Next Move |
| First meaningful action completes | `growth_meaningful_action_completed` and durable completion | `dateKey|actionID` | currently multiple owners |
| Next Move impression | `next_move_impression` | move ID per controller session | `NextMoveAnalytics` |
| Next Move start/complete/skip | `next_move_started/completed/skipped` | action ID + date; prompt attribution | `NextMoveAnalytics` |
| Routine completion | `routine_task_completed` | routine completion ID | `RoutineTodayAnalytics` |
| XP award | XP ledger event | routine item + date or completion ID | `GamificationStore` and Growth profile |
| Recovery entered | `growth_recovery_recorded` | transition, not view count | not centrally emitted |
| Minimum mode | `minimum_routine_started/completed` | date key | `RoutineTodayAnalytics` |
| Scan completes | analysis event + `GrowthProgressEvent` | analysis ID | scan/analysis pipeline |
| Intervention planned | `intervention_created` | intervention ID | analysis-to-action analytics |
| Intervention adheres | `intervention_adherence` | action ID + date key | `NextMoveHomeController` |
| Recheck completes | `reassessment_completed` | baseline + recheck IDs | Skin Labs lifecycle |
| Timeline opens | `growth_timeline_viewed` | period | timeline view |
| Insight generated/revealed/dismissed | typed insight events | fingerprint / insight ID | `GrowthAnalytics` |
| Weekly report generated/opened | weekly events | user + week-end key | reducer/view; generator missing |
| Notification opportunity | eligible/suppressed/scheduled/opened/action | opportunity ID + experiment | decision engine / manager; production caller missing |
| Reactivation offered/started/completed | typed reactivation events | chapter ID | models exist; coordinator missing |
| Level up | level transition | previous/new level | `GamificationStore` |

## Completion state machine

```mermaid
stateDiagram-v2
    [*] --> Available
    Available --> InProgress: start
    Available --> SkippedToday: skip
    Available --> Deferred: remind later
    InProgress --> LocallyCompleted: local idempotent write
    LocallyCompleted --> Synced: Firestore transaction created
    LocallyCompleted --> PendingRetry: network/write failure
    PendingRetry --> Synced: retry created
    PendingRetry --> Synced: retry reports duplicate
    Synced --> [*]
```

Only the transition into `LocallyCompleted` may award projected XP. A duplicate cloud response must reconcile totals and must never award again.

## Recovery event flow

```mermaid
flowchart LR
    A[Active] -->|one closed opportunity missed| B[Missed once]
    B -->|small action| A
    B -->|additional misses| C[Missed multiple]
    C -->|minimum/light action| A
    C -->|long threshold| D[Long absence]
    D --> E[Reconfirm goal and context]
    E --> F[Start new chapter]
    F -->|one immediate meaningful action| A
```

Recovery latency is measured from the missed valid opportunity to the next meaningful completion. App opens without a meaningful completion do not end recovery.

## Notification opportunity flow

1. Coordinator creates a unique opportunity for a specific action, report, recheck, or recovery moment.
2. Decision engine checks category, completed action, duplicate opportunity, preferred delivery time, quiet hours, allowed window, daily cap, experiment holdout, recovery, and fading.
3. Notification manager verifies OS permission and schedules with the profile timezone and a specific deep link.
4. Tap dispatches the deep link through `MainTabContainer`.
5. Open and subsequent meaningful action are attributed to the opportunity.
6. Prompt-efficiency reporting compares eligible randomized sends with withholds; open rate is diagnostic only.

