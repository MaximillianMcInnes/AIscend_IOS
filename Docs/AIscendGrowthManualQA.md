# AIscend Growth System manual QA

Record device model, OS, build, account ID hash, starting timezone, network state, notification permission, and Firestore emulator/production environment for every run. Verify both visible UI and persisted state after force-quit/relaunch.

## New user

- [ ] Fresh install starts entry onboarding once and does not inherit another account's state.
- [ ] Goal selection cannot continue empty.
- [ ] Opportunity, context anchor, fallback, and approximate time persist after navigating backward and forward.
- [ ] Notification permission is requested only after contextual explanation; Not Now continues safely.
- [ ] Complete the first meaningful action and verify immediate progress/XP, one completion event, and an obvious next action.
- [ ] Force-quit and relaunch; onboarding, plan, completion, XP, and Next Move remain consistent.
- [ ] Verify the first meaningful action occurs before sign-in and all optional profile/tour/scan setup remains progressive.
- [ ] Sign in to account A and verify the app asks before attaching the pending action; decline and account switching must never auto-claim it.

## Existing user / migration

- [ ] Launch an account created before Growth schema version 3.
- [ ] Existing onboarding is not reset and existing goals/routine/XP/streak remain intact.
- [ ] Missing Growth profile fields are defaulted without overwriting explicit server values.
- [ ] No behavioral anchor is fabricated for a legacy user.
- [ ] Sign out and into a second account; local insights, pending completions, interventions, XP, and skips do not cross accounts.

## Perfect adherence

- [ ] Complete every full-mode core action for seven scheduled days.
- [ ] Each action creates exactly one routine completion and one Growth completion.
- [ ] Daily continuity increments once per qualified day, not once per action.
- [ ] Next Move advances after each action and reaches a caught-up state with a return time.
- [ ] Weekly summaries show seven eligible/meaningful days and do not infer unmeasured changes.

## One missed day

- [ ] Miss one closed scheduled opportunity.
- [ ] Longest continuity remains visible; copy does not say progress reset.
- [ ] Recovery offers a smaller useful action and no backlog.
- [ ] Completing the next opportunity returns to Active and records recovery latency.

## Several missed days

- [ ] Miss two or more scheduled opportunities.
- [ ] Home and Routine agree on Growth recovery state and plan mode.
- [ ] Backlog is hidden and Next Move selects a short, high-value action.
- [ ] Completing minimum mode does not masquerade as full mode.

## 30-day absence / long-term reactivation

- [ ] Advance the last meaningful activity by at least 30 local calendar days.
- [ ] App preserves historical progress and does not restore stale unfinished tasks.
- [ ] User is asked to reconfirm goal, context, schedule, and difficulty.
- [ ] A New Chapter requires one immediate meaningful action and does not reset lifetime history.
- [ ] Verify idempotent D7/D30 reactivation events and no duplicate attribution after repeated launches.

## Timezone change and travel

- [ ] Complete an action near midnight in timezone A, then change device/profile to timezone B.
- [ ] Historical completion keeps its original `dateKey` and timezone.
- [ ] New plan and notifications use timezone B.
- [ ] No duplicate day, XP, continuity, or notification is created during DST forward/back transitions.
- [ ] Cross the International Date Line and verify the current plan is regenerated only for the new local date.

## Notifications disabled

- [ ] Deny permission during onboarding; app remains fully usable and shows no false scheduled state.
- [ ] Use Settings to enable permission; the app refreshes status and schedules only valid opportunities.
- [ ] Disable one Growth category; other categories remain eligible.
- [ ] Verify quiet hours, daily cap, duplicate opportunity suppression, and fading.
- [ ] Tap each notification type and verify it opens Next Move, routine, weekly review, intervention/recheck, or scan—not just Home.

## No network

- [ ] Launch with cached plan/history and airplane mode; skeleton ends and a local Next Move appears.
- [ ] Complete one action; immediate UI/XP persists after force-quit.
- [ ] Reconnect; exactly one cloud completion appears and pending retry clears.
- [ ] A duplicate server response does not award XP again.

## Failed scan

- [ ] Simulate upload, API, decoding, and processing failures.
- [ ] No intervention, progress event, or recheck is created from a failed analysis.
- [ ] Error state has Retry and Exit; previous recommendations remain unchanged and clearly dated.
- [ ] Retry success creates one baseline and one linked recommendation.

## Duplicate action completion

- [ ] Double-tap Complete, complete from two surfaces, and retry after a timeout.
- [ ] UI creates one local completion and one XP award.
- [ ] Firestore transaction returns duplicate without changing XP or plan totals.
- [ ] Analysis intervention adherence contains one entry for action/date.

## Recovery token / streak freeze

- [ ] Use the last available token once; count decrements once and protected date is stored.
- [ ] Relaunch does not award recovery XP twice.
- [ ] With no token, history is preserved and copy offers a clean restart without shame.

## Minimum mode

- [ ] Enter minimum mode from the busy-day/recovery offer.
- [ ] Only eligible short tasks appear and mode persists on relaunch.
- [ ] Required minimum task count qualifies continuity exactly once.
- [ ] Feedback says Minimum, and weekly report can distinguish minimum from full.

## Full mode

- [ ] Full variants show correct duration and completion criteria.
- [ ] Completing all core work marks plan complete and gives the full-routine bonus once.
- [ ] Optional actions do not block completion.

## Recheck

- [ ] Add a current Skin Labs recommendation to plan and schedule recheck.
- [ ] It appears in Next Move and Active Interventions after relaunch.
- [ ] Due recheck opens the correct surface from Home and notification.
- [ ] Recheck pairs only the same metric/unit, closes the correct intervention, and labels change observationally.

## Weekly report

- [ ] Generate on the configured weekday/hour in the profile timezone exactly once per week.
- [ ] Sparse week shows honest zeros/light report.
- [ ] Eligible days use scheduled opportunities, not seven by default.
- [ ] Strongest domain and behavior change are backed by completion metadata.
- [ ] Start Next Action returns to actionable Home state.
- [ ] Relaunch and verify the same profile-local ISO week does not create a second report.

## Habit formation and replacement

- [ ] Build a formation plan with cue, response, minimum/light/full versions, valid opportunities, environment preparation, enjoyment pairing, obstacle/fallback, travel version, and optional accountability.
- [ ] Confirm scaling remains unavailable until each of two consecutive ISO weeks reaches at least 80% of valid opportunities; minimum mode must not increase.
- [ ] Build a replacement plan for each strategy and verify completion records the competing response, not a claim that the unwanted behavior disappeared.
- [ ] Enter addiction, withdrawal, eating-disorder, and medical-risk language; verify professional-support guidance appears and the flow is not described as treatment.
- [ ] After sufficient opportunities and 14 days, complete the four-item SRBAI check-in; verify it is labeled self-reported automaticity and stores version/date/timezone.

## Ascend Together

- [ ] Create an expiring link/code, accept it from a second authenticated account, and race two acceptance attempts; only one valid transaction succeeds.
- [ ] Verify per-partner permissions never expose photos, raw scans, sensitive scores, replacement text, or private analysis.
- [ ] Send one encouragement; a second sender/recipient attempt on the same day is rejected and only the in-app inbox changes.
- [ ] Create a 2-4 member challenge and confirm only aggregate progress is shown, with no ranks or leaderboard.
- [ ] Attempt challenge progress without a meaningful completion for that date and verify the backend rejects it.
- [ ] Leave, revoke, block, and delete the account; verify membership, invites, encouragements, and challenge access are cleaned up.

## Level up

- [ ] Complete the exact XP boundary from below.
- [ ] One level-up animation/announcement appears and respects Reduce Motion.
- [ ] Local and server XP/level reconcile after relaunch and on a second device.
- [ ] Duplicate completion does not produce a second level-up.

## Accessibility and dead-end pass

- [ ] Test VoiceOver, Dynamic Type XXXL, Bold Text, Increase Contrast, Reduce Motion, and Switch Control.
- [ ] Every control has a 44x44 point target, label, state/value, and logical focus order.
- [ ] Selected filters are not communicated by color alone.
- [ ] Every important screen answers at least one: what next, how improving, when return.
- [ ] Every error/empty/caught-up state has an obvious next action or explicitly explains why no action is needed.
