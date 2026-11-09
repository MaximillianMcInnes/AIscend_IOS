# PostHog Dashboards: Build Spec

Project: PostHog EU (`https://eu.posthog.com`). The iOS app sends every event through
`AnalyticsManager` (see `Docs/AnalyticsArchitecture.md`). This doc lists the insights to build
by hand. Each one takes about a minute in the PostHog UI.

**Global filter:** every insight below uses `app_environment = prod`. Debug builds send
`app_environment = dev`. Use that value to test an insight before switching it to prod.

## 0. One-time project settings

1. **Settings → Project → Session replay:** turn on "Record user sessions". (Already on.)
   - Minimum duration: leave empty or 2s. Sampling: leave empty (100%).
   - Leave "Capture network requests" off. The app already disables it.
   - Replays are screenshots, so filter them by `$screen_name` (e.g. `onboarding`, `welcome`,
     `sign_in`) rather than by URL.
2. **Settings → Project → Revenue analytics:** add the event `purchase_completed`.
   - Revenue property: `revenue`.
   - Currency property: `currency`.
   - Also add `subscription_renewed` and `refund_issued`, using the same properties. Refunds carry a negative `revenue`.
3. **Settings → Project → Filter out internal and test users:** add `app_environment = dev`.
   - Then tick "Filter out internal and test users" by default on new insights.
4. **Data management → Actions:** create an action `Paid conversion` = `purchase_completed` OR `subscription_started`.

## 1. Dashboard: Conversion

### 1a. Install → Paid funnel
- Type: Funnel.
- Steps, in order:
  1. `Application Installed`
  2. `onboarding_started`
  3. `onboarding_completed`
  4. `signup_completed`
  5. `first_scan_completed`
  6. `paywall_viewed`
  7. `checkout_started`
  8. `purchase_completed`
- Conversion window: 14 days.
- Step order: sequential. Switch to "any order" if sign-up happens before onboarding ends in a future build.
- Breakdowns, saved as separate tiles: `paywall_variant`, `country_bucket`, `app_version`.

### 1b. Paywall conversion
- Type: Funnel. Steps: `paywall_viewed` → `checkout_started` → `purchase_completed`.
- Conversion window: 1 hour.
- Breakdown:
  - `source_screen`: which placement converts best.
  - `billing_period` on the checkout step.
  - `experiment_variant`.

### 1c. Why purchases fail
- Type: Trends. Event: `purchase_failed`, total count, broken down by `failure_reason`.
- Chart: bar chart.

### 1d. Premium feature pressure
- Type: Trends. Event: `premium_feature_attempted`, broken down by `placement`.
- This shows which locked features push users to the paywall most.

## 2. Dashboard: Onboarding

The onboarding journey is: welcome slideshow (6 slides) → questionnaire (29 steps) → sign in →
best-version scan → app. Step lists come from `EntrySlideshowOnboardingView.pages` and
`EntryOnboardingFlowView.activePages`; `step_index` is the position in those lists.

### 2a. Onboarding funnel (headline)
- Type: Funnel. Aggregate by unique users. Conversion window: 7 days. Step order: sequential.
- Steps:
  1. `onboarding_started`
  2. `onboarding_intro_completed`
  3. `onboarding_step_viewed` where `step_index = 0` (gender)
  4. `onboarding_step_viewed` where `onboarding_step = symmetry` (face scan result)
  5. `onboarding_step_viewed` where `onboarding_step = notifications`
  6. `onboarding_step_viewed` where `onboarding_step = routineBuild`
  7. `onboarding_completed`
  8. `signup_completed`
- The funnel's "Average time to convert" and "Median time to convert" are shown per step.
- Breakdowns, saved as separate tiles: `app_version`, `country_bucket`.

### 2b. Step-by-step drop-off
- Type: Funnel, "Steps" view, but faster to build as a table:
  - Trends → `onboarding_step_viewed`, unique users, breakdown `onboarding_step`, display
    "Table". Add a second series `onboarding_step_completed`, same breakdown.
  - Sort by `step_index` to read it top to bottom. The gap between viewed and completed for a step
    is the drop-off on that screen.
- Welcome slides: same thing with `onboarding_intro_slide_viewed` broken down by `onboarding_step`.

### 2c. Average onboarding time
- Type: Trends. Event `onboarding_completed`.
  - Series A: aggregation "Property value – median" of `onboarding_active_seconds`.
  - Series B: aggregation "Property value – average" of `onboarding_active_seconds`.
  - Interval: week. Display: line. Divide by 60 in the formula (`A / 60`) to read minutes.
- `onboarding_active_seconds` is foreground time on onboarding screens only. It is the number to
  quote for "how long does onboarding take".
- `onboarding_duration_seconds` is wall clock from the first slide to completion. It includes time
  away from the app, so use the median, never the mean.

### 2d. Slowest screens
- Type: Trends. Event `onboarding_step_completed`, aggregation "Property value – median" of
  `step_duration_seconds`, breakdown `onboarding_step`, display "Table", last 30 days.
- Screens with high time *and* high drop-off in 2b are the first to simplify.

### 2e. Back-navigation hot spots
- Type: Trends. Event `onboarding_step_back`, unique users, breakdown `onboarding_step`, table.
- A screen people often go back from usually has confusing copy on the screen before it.

### 2f. Completion rate over time
- Type: Trends. Formula: `B / A * 100`.
  - A = `onboarding_started` (unique users)
  - B = `onboarding_completed` (unique users)
- Interval: week.

### 2g. Onboarding → sign-in → paid
- Type: Funnel, 14-day window: `onboarding_completed` → `signup_completed` →
  `first_scan_completed` → `paywall_viewed` → `purchase_completed`.

### 2h. Notification opt-in
- Type: Funnel. Steps: `notification_permission_prompted` → `notification_permission_granted`.

## 3. Dashboard: Revenue

- **3a. Revenue per week:** Trends. Event `purchase_completed` + `subscription_renewed` + `refund_issued`. Aggregation: property sum of `revenue`. Interval: week.
- **3b. New vs repeat purchases:** Trends. Event `purchase_completed`, broken down by `is_first_purchase`.
- **3c. Plan mix:** Trends. Event `purchase_completed`, broken down by `billing_period`. Chart: pie.
- **3d. Renewals vs refunds:** Trends. Events `subscription_renewed` and `refund_issued`, count, weekly.
- Use **Revenue analytics** (left nav) for MRR and ARPU once step 0.2 is configured.

## 4. Dashboard: Retention and engagement

- **4a. Core retention:** Retention.
  - Cohortising event: `onboarding_completed`.
  - Returning event: `meaningful_action_completed`.
  - Period: week, 8 periods.
  - Breakdown: person property `is_premium`.
- **4b. Scan retention:** same as 4a, with returning event `scan_completed`.
- **4c. Activation:** Trends. `activation_completed`, unique users per week.
- **4d. Stickiness:** Stickiness. Event `scan_completed`, last 30 days.
- **4e. Lifecycle:** Lifecycle insight on `Application Opened`. Shows new, returning, resurrecting and dormant users.

## 5. Dashboard: Product health

- **5a. Scan failures:** Trends. `scan_failed` broken down by `error_code`. Also plot `scan_started` on the same chart.
- **5b. Scan latency:** Trends. `first_scan_completed`, aggregation median of `latency_ms`.
- **5c. Auth health:**
  - Trends. `auth_failed` by `error_code`.
  - Funnel: `auth_started` → `auth_completed` OR `signup_completed`, broken down by `method`.
- **5d. Top screens:** Trends. `$screen` broken down by `$screen_name`.

## 6. Cohorts (People → Cohorts)

| Cohort | Definition |
|---|---|
| Paid users | Person property `is_premium = true` |
| Scanned, not paid | Performed `first_scan_completed` ever AND did not perform `purchase_completed` ever |
| Onboarding abandoners | Performed `onboarding_started` in last 7 days AND did not perform `onboarding_completed` in last 7 days |
| Paywall bouncers | Performed `paywall_viewed` ≥ 3 times in last 14 days AND did not perform `purchase_completed` |
| Churned premium | Performed `purchase_completed` ever AND did not perform `Application Opened` in last 14 days |

Use these cohorts as filters on any insight above, or as replay filters.

## 7. Session replay playlists (Replay → Playlists)

- **Paywall no-buy:** sessions with event `paywall_viewed` and without `purchase_completed`.
- **Scan failures:** sessions with `scan_failed`.
- **Onboarding abandon:** sessions with `onboarding_step_viewed`, without `onboarding_completed`, and duration over 30s.
- **Onboarding back-and-forth:** sessions with `onboarding_step_back` performed at least 3 times.

Replay privacy (see `PostHogBootstrapper`):
- Every image, camera preview and system picker is masked on device. Face photos never reach PostHog.
- Text and buttons are recorded so replays are readable. Free-text fields (name, notes, feedback)
  are masked with `.aiscendReplayMask()`; secure fields are always masked.
- Chat and the Protocol Tracker pause recording while open (`.aiscendReplayPrivate()`), so those
  parts of a replay show a gap.

## Event and property reference

| Event | Key properties |
|---|---|
| `onboarding_started` | once per install, on the first welcome slide |
| `onboarding_intro_slide_viewed` | `onboarding_step` (`welcome_*`), `step_index`, `total_steps` |
| `onboarding_intro_completed` | `onboarding_active_seconds`, `onboarding_duration_seconds` |
| `onboarding_step_viewed` | `onboarding_step`, `step_index`, `total_steps`, `seconds_since_onboarding_start` |
| `onboarding_step_completed` / `onboarding_step_back` | the above + `step_duration_seconds` (foreground time on that screen) |
| `onboarding_completed` | `onboarding_active_seconds`, `onboarding_duration_seconds`, `total_steps` |
| `auth_started` / `auth_completed` / `signup_completed` | `method` (`google`, `apple`) |
| `auth_failed` | `error_code` |
| `auth_signed_out`, `account_deleted` | |
| `scan_started` / `first_scan_started` | `scan_type`, `is_first_scan`, `entitlement` |
| `first_scan_completed` | `latency_ms` |
| `scan_failed` | `error_code`, `latency_ms`, `is_first_scan` |
| `scan_completed` | retention snapshot (`scans_count`, `current_streak`, …); fired on the results screen |
| `paywall_viewed`, `paywall_cta_clicked`, `checkout_started`, `checkout_completed` | `plan_id`, `price`, `currency`, `billing_period`, `source_screen`, `experiment_variant` |
| `purchase_completed` | the above + `revenue` (number), `is_first_purchase` |
| `purchase_failed` | `failure_reason` |
| `subscription_renewed` / `refund_issued` | `revenue` (refund negative), `transaction_id`; from StoreKit `Transaction.updates` |
| `notification_permission_prompted` / `_granted` | |
| `$screen` | `$screen_name`: `welcome`, `onboarding`, `sign_in`, `best_version`, `home`, `routine`, `scan`, `chat`, `more`, `paywall`, `scan_capture`, `scan_results`, `mog_battle`, `ratings`, `progress` |

**Super properties** (on every event):
- `platform`, `app_version`, `app_build`
- `app_environment`, `country_bucket`
- `paywall_variant`, `entitlement`, `is_premium`

**Person properties:**
- `entitlement`, `plan_duration`, `is_premium`
- `paywall_variant`, `anonymous_id`
- `first_seen_app_version` (set once)

**Known gaps:**
- Expirations and cancellations happen off-device, so they aren't tracked yet. Adding App Store Server Notifications to PostHog from the Apple webhook backend would fill this in.
- `sign_up` and `login` (Firebase-recommended names) are also sent alongside `signup_completed` and `auth_completed`, for Google Ads conversions. Use the `*_completed` events in PostHog.
