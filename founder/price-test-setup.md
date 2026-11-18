# Price test setup: £1.99/month + £14.99/year vs today's plans

**Control:** RevenueCat offering `default` (today: £2.49/wk "Most Popular", £5.99/mo, £49.99/yr).
**Variant:** offering `no_trial_199`: £1.99/month + £14.99/year, no weekly, no trial.
**Split:** 50/50, new customers only.

The app side is on branch `claude/price-test-199-61f14b`. Its paywalls show whatever plans the
current RevenueCat offering holds and log `offering_id` to PostHog. Everything below is a
dashboard or deploy step for you. Nothing has been changed in any dashboard.

New product IDs (they follow the existing `AIscend_Pro_*` names):

| Product ID | Period | GBR price | Group level |
|---|---|---|---|
| `AIscend_Pro_Monthly_199` | 1 month | £1.99 | 5 |
| `AIscend_Pro_Yearly_1499` | 1 year | £14.99 | 4 |

---

## 0. Before you start (order matters)

1. **Ship the app build first.** Merge the branch, then send it through TestFlight and App Review.
   Builds older than this one always show the control plans, so a variant user on an old build
   would see control prices and spoil the test. Start the experiment only once this build is live.
2. **Deploy the two servers.** Both reject unknown product IDs today, so a £1.99 buyer would get
   Premium through RevenueCat but no Firestore quota top-up (scans, chats):
   - `services/applewebhook/main.py` (Cloud Run `applewebhook`, the client verify endpoint):
     the new IDs are now in `VALID_APPLE_PRODUCTS`. Note that the live service may still be the
     older `main.deployed.py`. If so, deploying `main.py` also ships the other fixes made since then.
   - `backend/revenuecat_webhook.py` (`aiscend-backend-v2`): the new IDs map to `monthly`/`yearly`.

## 1. App Store Connect

My Apps → AIscend → Monetization → Subscriptions → group **AIscend subs** (the existing group,
so nobody can hold two plans at once).

For each of the two products:

1. **+** next to Subscriptions, fill in:
   - Reference name: `AIscend Monthly 1.99 (price test)` / `AIscend Yearly 14.99 (price test)`
   - Product ID: `AIscend_Pro_Monthly_199` / `AIscend_Pro_Yearly_1499` (exact, case-sensitive;
     they can never be reused or renamed).
2. **Subscription duration:** 1 Month / 1 Year.
3. **Subscription prices → Add subscription price:** country **United Kingdom (GBP)**, £1.99 /
   £14.99. Let Apple fill in the other storefronts from the UK price, or untick them if you only
   want UK buyers. The experiment can also be limited to the UK (step 2.4).
4. **Introductory offers:** leave empty. No free trial is the whole point of the variant.
5. **App Store localization (English (U.K.)):** display name `AIscend Pro Monthly` /
   `AIscend Pro Yearly`. Description: `Full AIscend Premium access, billed monthly.` /
   `… billed yearly.` (the same wording as the current products).
6. **Review information → screenshot:** a paywall screenshot showing the new plans. Get one from
   the simulator. Run the Debug app with the launch argument
   `-AIscendPaywallProducts AIscend_Pro_Yearly_1499,AIscend_Pro_Monthly_199` (Xcode → Edit
   Scheme → Run → Arguments), open the paywall and screenshot it. That argument makes the app
   show the variant offering from the local `.storekit` file. It is compiled out of Release.
7. **Review notes:** "Second price point for an A/B price test run through RevenueCat Offerings.
   Shown on the same paywall as the existing plans."
8. **Group level:** in the group's level list, put the new products **below** the existing three
   (Yearly 14.99 = 4, Monthly 1.99 = 5). The live products keep their levels, and the in-app
   "upgrade to yearly" card still counts £1.99/mo → £14.99/yr as an upgrade.
9. **Submit:** add both products to the next app version's submission ("In-App Purchases and
   Subscriptions" on the version page). This is simplest when they ship with the step 0 build.

Agreements, Tax and Banking are already active, since the current products sell.

## 2. RevenueCat

1. **Product catalog → Products → + New → App Store:** add `AIscend_Pro_Monthly_199` and
   `AIscend_Pro_Yearly_1499` (or press "Import" once ASC has them).
2. **Entitlements → `aiscend_pro` → Attach:** attach both new products. Without this, buyers
   get no Premium.
3. **Offerings → + New:**
   - Identifier: `no_trial_199`. Display name: `£1.99/mo + £14.99/yr, no trial`.
   - Packages: **Monthly** (`$rc_monthly`) → `AIscend_Pro_Monthly_199`,
     **Annual** (`$rc_annual`) → `AIscend_Pro_Yearly_1499`. No weekly package.
   - Do **not** make it the current/default offering. `default` stays current.
4. **Experiments → + New experiment:**
   - Name: `Price test: no trial £1.99`.
   - Variant A (control): `default`. Variant B (treatment): `no_trial_199`.
   - Traffic: 50% / 50%.
   - Enrolment: new customers only (that is how RevenueCat Experiments enrol). If the form
     offers filters, set **country = United Kingdom** and **app version ≥ the step 0 build**.
   - Start it only after step 0 is done.
5. **Check it before trusting it.** Use a TestFlight build with a sandbox account. If your
   RevenueCat plan offers an offering override on a customer's page, set it to `no_trial_199`
   for your test user. Confirm the paywall shows only Yearly £14.99 ("Best Value", "Save 37%")
   and Monthly £1.99, with no trial wording. Buy the monthly plan, then confirm Premium unlocks
   and `Users/{uid}` gets `premiumProductID = AIscend_Pro_Monthly_199` plus the scan top-up.

## 3. What to measure

| Metric | Where | Why |
|---|---|---|
| **Initial conversion** (new customers who buy) | RevenueCat Experiment results | The variant's whole bet: the CFO model needs ×2.6–×4 to break even |
| **Month-2 retention** (monthly buyers who renew once) | RevenueCat Experiment results / Charts → subscription retention, by offering | A £1.99 buyer who churns in month 2 is worth £1.99 |
| **Revenue per new user** (realized LTV per customer) | RevenueCat Experiment results | **The deciding number.** Conversion alone can't pick the winner |

PostHog backstop: every paywall event (`paywall_viewed`, `paywall_cta_clicked`,
`purchase_completed`, `purchase_failed`, the onboarding `paywall_shown` / `paywall_purchase`)
now has an `offering_id` property: `default`, `no_trial_199`, or `local_default` when RevenueCat
gave no usable offering. Builds from before this change send no `offering_id`, so filter
on it to leave them out. A share of `local_default` above a few percent means RevenueCat is
failing to load and the split is leaking.

## 4. How long to run it

- **Enrolment:** at least **2 full weeks**, so both arms see every weekday and a payday. Keep
  enrolling until each arm has at least **1,000 new users who reached a paywall** and **50
  purchases**. Detecting the ×2.6 lift the CFO needs (assuming a ~2% control baseline) takes about
  500–550 paywall viewers per arm (95% confidence, 80% power). Revenue per user is noisier, so
  plan on about double that.
- **Follow-up:** after enrolment closes, wait **another 5 weeks** before reading month-2
  retention and revenue per user. The last monthly cohort needs a first renewal (day 30) plus
  Apple's billing-retry days.
- **Total:** about 7–8 weeks at minimum. Don't stop early because conversion looks great in
  week 1. The variant should win on conversion. The open question is revenue per user.
- **Decision rule:** ship the variant only if its revenue per new user at day ~60 is at least
  the control's, and its confidence interval doesn't sit mostly below the control's.
  Otherwise keep `default`. Either way, stop the experiment and leave the losing offering unused.
  Don't delete products: existing buyers keep renewing on them.

## 5. Rollback

Stop the experiment in RevenueCat. Every new user then gets `default` again, with no app
update needed. Variant subscribers keep their £1.99/£14.99 plans, and the app and both servers
keep recognising them.
