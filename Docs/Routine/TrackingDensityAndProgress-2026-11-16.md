# Routine › Tracking: density, progress and shared visual rules (2026-11-16)

Three issues done in one pass, because they touch the same files:
(1) Tracking overview density, (2) progress-area simplification, (3) Routine shared visual treatment.

## Before / after structure

**Before.** One scroll, in this order:
1. Restart gently card (only after a break)
2. Today card: Cendi bubble, 3 metric tiles, open steps, goal paragraph, button
3. Large Sleep card: Cendi, 3 tiles, 7-day chart, next step, sources, 2 buttons, caveat
4. "Your trackers" + Edit, followed by one full card per tracker: Water bottle, Supplements, Electrolytes, Calories, Steps chart, Gym "coming soon"
5. Weekly consistency
6. Your progress (check-ins, photos, scans)
7. Milestones (+ celebration toggle)
8. Weekly routine intelligence (gradient, "Unlocking")
9. "Progress starts with real actions… unlock" card, or the consistency graph
10. Skin care
11. Long-term momentum
12. XP level card
13. Streaks & badges button
14. Restart gently link

**After.**
1. Restart gently card (only after a break; heading is now "Welcome back")
2. Today: one card with "N of M done", a progress bar, Cendi's line plus the goal, and Continue
3. **Trackers** (Edit) as one grouped card of rows:
   - Sleep: "Reported in bed: 7h 10m" / "Measured asleep: 6h 40m (Apple Health)" on separate lines; [Log] when last night is missing; the row opens the **Sleep detail** (the full former card)
   - Only trackers the user has turned on: Water (+ Glass), Supplements (Add when empty), Electrolytes (Add), Calories (Connect when Health is off), Steps (Connect when Health is off). Each row opens its full view.
   - "Add tracker: Electrolytes, Calories, Steps" when some are hidden. It opens the same sheet as Edit, now titled "Add or edit trackers".
4. **Progress**, one card (Details):
   - Routine: "Active X of the last 7 days", "N plan steps done"
   - Logged activity: "Sleep 2/7 · Water 4/7 · Supplements 1/7"
   - Rewards: "Level N · K milestones"
   - One contextual zero-data line, only when all three are empty
   - New-milestone banner with Nice (the full animation is in Rewards)
5. Restart gently link (when the card isn't showing)

Detail destinations (sheets, `RoutineDrillDownShell`):
- **Sleep**: the former Sleep card, unchanged content
- **Calories**: the Health calories row + the "food logging coming soon" note
- **Steps**: `HealthStepInsightsCard` (chart, goal)
- **Progress**: Weekly consistency (with "How this is counted"), Your progress (check-ins, photos, scans), consistency graph (with data only), Routine analytics row, Skin care, Long-term momentum
- **Rewards**: XP level card, Milestones (+ Celebration animations toggle), Streaks & badges

Gym is no longer shown or offered. `TrackerKind.gym` still decodes from old stored layouts. The Add/Edit sheet footer says it isn't built yet.

## Content mapping (from the Haiku inventory)

| Before | Category | After |
|---|---|---|
| Today metric tiles Done/Left/Skipped, open-step list | routine-completion | "N of M done" + bar; steps are on the Today tab |
| "Working toward…" + 2-sentence outcome paragraph | explanation | appended to Cendi's one line; the outcome caveat stays in milestone details and the weekly card |
| Sleep tiles, chart, next step, sources, caveat | sleep | Sleep detail (unchanged). Overview keeps reported vs measured as two named lines |
| Gym "COMING SOON" card | unavailable | removed from the flow; one footer line in Add/Edit trackers |
| "Logging food… coming soon" | unavailable | Calories detail only |
| Weekly consistency + "How this is counted" | routine-completion / explanation | Progress detail |
| Your progress (photos, scans, check-ins) | outcomes | Progress detail |
| "Weekly routine intelligence", Analytics/Unlocking badges | locked | plain "Routine analytics" row in Progress detail; the engine's "unlock" text is hidden without data |
| "Progress starts with real actions… unlock" card | locked | removed; replaced by the single overview zero-data line |
| Milestones empty "…single log away" | empty | shortened; the overview line covers zero-data |
| Skin care, Long-term momentum | routine-completion | Progress detail ("Actions (all time)" label) |
| XP level card, Streaks & badges, Celebration animations | rewards | Rewards detail |
| Restart gently ×3 labels | restart | card heading "Welcome back"; button and link keep "Restart gently" |

Redundant zero-data/locked messages: Haiku counted 17 duplicate rows reducing to about 7 messages. The overview now shows one.

## Shared Routine visual rules

These live in `AIscend/Features/Routine/RoutineStyle.swift` (header comment), with `routineText(_:)` roles and `RoutineCompactActionStyle`.
1. One card level: `routineHomeCard`, solid, 1pt hairline. Rows are split by hairlines, not nested tiles. No gradients or glows on cards.
2. Accent (primary button, accentGlow fill) only for the main action or a selected state. In-row actions use the tinted compact capsule.
3. Type roles use Dynamic Type text styles: section (title3 bold), task (body semibold), value (subheadline, textSecondary), metadata (footnote, #A9A3C4). No `minimumScaleFactor` on new text.
4. Spacing: 16 inside cards, 24 between groups.
5. Mascot art appears in details and moments, not in every overview card.

Measured contrast (WCAG 2.x, computed from hex values):

| Text | on card #1A1132 | on canvas #0B0618 |
|---|---|---|
| textPrimary F7F4FF | 16.53 | 18.36 |
| textSecondary C3BBD8 | 9.76 | 10.84 |
| textMuted 8E88A7 (old small text) | 5.32 | 5.91 |
| Routine metadata A9A3C4 (new) | 7.45 | 8.28 |
| accentGlow B596FF (links) | 7.50 | 8.33 |
| textPrimary on compact action capsule | 12.0 | n/a |

Pending coordination: the Routine Today session owns `RoutineHomeComponents.swift`. The proposed `routineHomeCard` radius 26 → 20 and the plain `RoutineHomeSectionTitle` detail haven't been applied yet, so they aren't in this patch.

## Model / subchat runs

| Role | Tool | Status |
|---|---|---|
| Structure, semantics, implementation of views | Claude (this session) | run |
| Copy categorisation, redundant copy, style inventory | Haiku subagent (read-only) | run, results above |
| `TrackerKind.isAvailable`, default layout, tests | Codex CLI `codex exec -s workspace-write` | run, diff reviewed |
| Optional state-review subchat | — | **unrun**, handoff below |

### Unrun handoff: state-review subchat
Start a session in this repo (no worktree; read-only plus simulator) with:

> Review Routine › Tracking in the iOS simulator after `.derivedData/build.sh`. Launch `uk.co.aiscend.AIscend` with `--uitest-force-signed-in --uitest-complete-onboarding --uitest-disable-daily-photo-prompts --uitest-disable-daily-streak-prompts --uitest-disable-system-review`, open Routine › Tracking. Screenshot and report, without editing code: (1) a fresh account (no logs, Health not connected): one zero-data line only, Sleep row "Last night not logged" + Log; (2) Apple Health connected with sleep and steps; (3) a populated state after logging water, a supplement and last night's sleep: values on rows match the detail views; (4) Edit/Add tracker: toggle Electrolytes on and off, reorder, Reset; the layout survives relaunch; (5) every row and Details/Rewards opens its destination, and Streaks & badges, analytics, photos and scan routes open after the sheet closes; (6) Accessibility Text Size XXL plus Reduce Motion: no clipped numbers, celebration static. NEVER use Profile → Delete account (real data in this simulator).
