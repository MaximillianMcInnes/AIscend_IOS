# RevenueCat webhook

`POST /api/revenuecat/webhook` (`backend/revenuecat_webhook.py`) mirrors RevenueCat's
`aiscend_pro` entitlement onto `Users/{uid}`. It writes the same fields the Apple webhook writes
(`subscription`, `subscriptionSource`, `entitlements`, `billing`, `premiumProductID`, quota top-up
on first activation), plus a server-only `revenueCat` map. The app needs no change.
The old `applewebhook` Cloud Run service (verify and Apple notifications) stays as it is.

## Setup

1. Make a long random secret: `openssl rand -hex 32`.
2. Set it on the Cloud Run service that runs `backend/app.py` (the app's `API_BASE_URL`,
   `aiscend-backend-v2`), then redeploy:
   - env var: `REVENUECAT_WEBHOOK_AUTH=<secret>`
   - Without it the endpoint answers 503 to everything (fails closed).
3. RevenueCat dashboard → Project → Integrations → Webhooks → Add:
   - **URL:** `https://aiscend-backend-v2-764650279068.europe-west1.run.app/api/revenuecat/webhook`
   - **Authorization header value:** the same secret (`Bearer <secret>` is also accepted).
   - **Environment:** Production and Sandbox (TestFlight and App Review buy in Sandbox, matching
     `applewebhook`, which accepts both).
   - **Events filter:** all apps, all events. Unhandled types return 200 and are ignored.
4. Send a test event from the dashboard. The response is `{"ok": true, "ignored": "unhandled_type"}`
   and nothing is written.

Check the deploy first: confirm `aiscend-backend-v2` is built from this repo's `Dockerfile`
before pasting the URL. If not, use the URL of the service that is.

## Behaviour

| Event | Effect |
|---|---|
| INITIAL_PURCHASE, RENEWAL, PRODUCT_CHANGE, UNCANCELLATION | `Paid` until `expiration_at_ms` (revoked if already past) |
| CANCELLATION | Auto-renew off: stays `Paid`, `billing.status = cancelled`. Already expired (refund): `Free` |
| BILLING_ISSUE | In grace: stays `Paid`, `billing.status = grace_period`. Otherwise only noted; EXPIRATION does the downgrade |
| EXPIRATION | `Free`, `billing.status = expired` |
| TRANSFER | Moves the subscription details from the `transferred_from` user to the `transferred_to` user |

Safety:
- The uid is the RevenueCat App User ID (the app calls `Purchases.logIn(firebaseUid)`).
  Anonymous `$RCAnonymousID:` ids fall back to `aliases`. Unknown users are never created.
- Users with `stripeSubscriptionId` (web) or `lifetimePremium` are never written.
- Downgrades only happen when `subscription == "Paid"`, `subscriptionSource` is `apple` or
  `revenuecat`, and no other App Store subscription on the account (`apple.originalTransactionId`
  or `revenueCat.originalTransactionId`) is still active. Manually granted `Paid` users with no source,
  and referral premium users, are left alone.
- Idempotent: each event id is stored in `_revenuecat_events/{id}` in the same transaction as the
  user write. Events older than the user's `revenueCat.lastEventAtMs` are skipped as stale.
- Ignored: `TEST_STORE` and `STRIPE` stores, and entitlements other than `aiscend_pro`.

Tests: `.venv/bin/python -m pytest backend/tests/test_revenuecat_webhook.py -q`
