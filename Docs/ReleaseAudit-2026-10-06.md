# AIscend pre-release audit (2026-10-06)

**Verdict: NOT READY.** The repository fixes are in place, but critical server-side fixes still need approved production deploys. Payments have not been tested in Apple sandbox.

## Stack (verified)
- iOS: SwiftUI app `uk.co.aiscend.AIscend` version 1.2.2 (build 1), with a widget extension. Firebase Auth (Apple/Google), Firestore, Storage, App Check (DeviceCheck), PostHog with session replay, RevenueCat 5.x (`appl_` key in Release) alongside StoreKit 2.
- Firebase project `aiscend-14a48`. The deployed Firestore and Storage rules are identical to `database_rules.md` and `Imagestore_rules.md` (checked with the Rules API).
- Cloud Run services, mostly not in this repo: `applewebhook` (Apple verify and notifications, APPLE_ENVIRONMENT=PRODUCTION), `aiscend-backend-v2` (face scan and Mog Battle, OpenAI), `aiscend-best-version-api` (pre-login, OpenAI image generation), `skin`, `aiscend-rag` (chat), `onboarding-ratings`, `aiscend-referral`.
- The GitHub repo `MaximillianMcInnes/AIscend_IOS` is **public**.

## Findings

| # | Sev | Area | Finding | Status | Evidence |
|---|-----|------|---------|--------|----------|
| 1 | Critical | Payments | The deployed `applewebhook` drops `notificationType`/`data` in `obj_to_dict`, so **every** App Store notification is ignored: renewals, expiries, refunds and revocations are never applied. | FAIL (live). Fix prepared: `services/applewebhook/main.py` | Reproduced with library objects: notification→`{'signedDate': 1}` |
| 2 | Critical | Payments | The verify endpoint accepts Production only, so App Review, TestFlight and sandbox purchases are rejected (400). It also ignores `revocationDate`. | FAIL (live). Fixed in patch (Production first, Sandbox fallback on INVALID_ENVIRONMENT) | 12/12 emulator tests in `services/applewebhook/test_main.py` |
| 3 | High | Payments | One Apple subscription could make any number of app accounts "Paid" permanently (mapping moved, old account never downgraded). The client also trusted `subscription: Paid` past its Apple expiry. | Client FIXED (`PremiumAccessResolver.hasLapsedAppleSubscription`, account-switch reset). Server fix in patch (transfer policy) | Unit tests `PremiumAccessResolverTests`; webhook test `second_account_takes_over…` |
| 4 | High | Payments | No billing-grace handling, out-of-order guard, or retry-safe dedupe. Exception details were leaked in responses. | Fixed in patch | webhook tests |
| 5 | Critical | Secrets | The Best Version API source/image contains a Firebase Admin service-account key (`…9fad5e4691`, **active**). There are 9 active user-managed Admin SDK keys in total. | OPEN – needs rotation (production action) | `gcloud iam service-accounts keys list` |
| 6 | High | Secrets | `.env` containing `AISCEND_REFERRAL_CRON_KEY` is committed to a public repo (commit 5524c54f). History has no private keys, `sk-`, `sk_live_` or `whsec_`. | OPEN – rotate the key, then `git rm --cached .env` | `git log -S` scan |
| 7 | High | Backend | Best Version API (unauthenticated, OpenAI): fetches any URL (SSRF); rate limit keyed on the spoofable first `X-Forwarded-For` entry, so paid generations are unlimited; outputs are `make_public()`. | Patch prepared: `services/best-version-api/app.py` (Storage-path allowlist, last-hop IP, App Check log→enforce, daily budget, private token URLs, ADC instead of key file). App now sends App Check tokens. | allowlist/IP sanity test (SSRF, other bucket, other user, traversal all rejected) |
| 8 | High | Backend | Scan backend (latest Cloud Build source) downloads `gs://`/Firebase URLs with admin credentials and no ownership check (cross-user photo processing). There is no server-side premium or free-quota check. | OPEN – patch not yet written | `routes/face_scan.py`, `utils/download.py` |
| 9 | High | Firestore | Clients could write `entitlements`, `apple`, `billing`, `stripe*`, `scansLeft`, `monthlyChatsLeft`, `role`/`isAdmin`. `ReferralDirectory` was listable (emails). `ratingsProfiles` could be created already public. | FIXED in `database_rules.md` (not deployed) | `firebase-tests`: 76/76 pass on new rules; the deployed rules fail 21 attack cases |
| 10 | High | Storage | "Immutable" uploads could be overwritten. Preauth paths were listable, with no size/ID checks. | FIXED in `Imagestore_rules.md` (`resource == null`, get-only preauth) | same suite |
| 11 | High | Privacy 5.1.1(v) | Account deletion left `Users/{uid}`, `Routines`, Storage photos, the public ratings profile and subscription mappings behind. | Client FIXED (durable `accountDeletionRequests` + ratings withdrawal). Worker prepared: `services/account-deletion` | 5/5 emulator tests (deletes owner data; other users untouched) |
| 12 | High | Privacy 5.1.2(i) | No consent before photos were sent to OpenAI (Best Version pre-login, Skin Labs, Mog Battle). The face-scan consent did not name the third-party AI. | FIXED: consent copy names OpenAI, version bumped, gates added. Chat now discloses OpenAI. | code review; needs device check |
| 13 | Medium | Privacy | Real Apple/Google names were copied to world-readable `ratingsProfiles`. Face uploads used `Cache-Control: public`. | FIXED (new writes). Existing names need a migration. | code |
| 14 | Medium | Review 2.1 | "Coming soon" placeholders (Ratings, Lookalike, Gymaxxing, Hormones, Jaw/Facial Training). | FIXED: hidden. Ratings UGC is therefore NOT APPLICABLE this release. | code |
| 15 | Low | Hygiene | UI-test forced sign-in compiled into Release. Unused `SubscriptionManager` had a second transaction listener. Mic/camera strings were vague. | FIXED | code |
| 16 | Medium | Privacy | The privacy policy doesn't mention PostHog (session replay) or RevenueCat. `aiscend.co.uk/support` returns 404. | OPEN – legal/web | curl |
| 17 | – | Data | Counts of users stuck "Paid" or with leaked names in production. | BLOCKED (production reads were denied in this session) | — |

## Verification not done (cannot be PASS)
- Release build: started (`.derivedData/release-build.log`); the result was not confirmed before the session ended. Unit tests were not run.
- Sandbox/TestFlight purchase, restore, cancel, refund and expiry flows; App Store Connect products and metadata; device journeys; profiling.

## Production changes prepared, not deployed (each needs approval)
1. `firebase deploy --only firestore:rules,storage --project aiscend-14a48`. Rollback: redeploy the previous rulesets `43c55156…` (Firestore) and `dae7bfd7…` (Storage). Behaviour change: new `ratingsProfiles` can't be created already public. Old app builds use the same cooldown-probe path.
2. Deploy `services/applewebhook` (keep `ALLOW_SANDBOX=true`). Then reconcile users left "Paid" with no active subscription (script still to write, with dry-run).
3. Deploy `services/best-version-api` with `APP_CHECK_MODE=log`, a runtime service account with Storage/Firestore access, and the dlib model fetched at build time. Switch to `enforce` once the new app version is widely installed.
4. Deploy `services/account-deletion` as a scheduled Cloud Run job (`python main.py sweep`). Set `REVENUECAT_SECRET_KEY` to also delete RevenueCat customers.
5. Rotate or disable the Admin SDK keys (start with `…9fad5e4691`) and the referral cron key. Move services to ADC.
6. GCS lifecycle delete rules for `preauth/` and `users/preauth_` (retention to be decided).

## TestFlight checklist (real iPhone + sandbox account)
- Buy weekly, monthly and yearly. Confirm Premium unlocks, and that `Users/{uid}` becomes Paid only after the webhook fix is deployed.
- Cancel, interrupted purchase, Ask to Buy (pending), double-tap Buy, offline purchase.
- Restore on a reinstall and on a second device. Sign out, sign into another account, and confirm no Premium leak.
- Accelerated renewal/expiry in sandbox; refund via a StoreKit test transaction.
- Consent appears once before a Best Version, Skin Labs or Mog Battle upload, and before a face scan for existing users.
- Delete an account, then confirm the request doc, the worker run, and that Storage and Firestore are cleaned.
- Bump the build number above any already-uploaded 1.2.2 build. Archive → Validate.
