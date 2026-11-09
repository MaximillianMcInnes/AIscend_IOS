# AIscend App Store Release Audit — 7 September 2026

## Decision

**Not ready to submit yet.** The local Ratings and subscription configuration work is implemented, but the release remains blocked until the live App Store Connect subscription and listing checks, signed archive validation, and representative-device smoke checks are completed.

## Fixed

| Area | Result | Evidence |
| --- | --- | --- |
| Ratings branding | Fixed | One non-interactive `AIscend.co.uk` capsule is shown beneath the Ratings navigation. It has a VoiceOver label and stable UI-test identifier. |
| Ranking availability | Fixed | A single internal authority defaults rankings to unavailable. Ranking navigation is disabled and ranking view models and both API/Firestore leaderboard entry points refuse to start. The underlying ranking models and backend contracts remain preserved. |
| Ratings presentation | Fixed | Position, percentile, league, Elo, movement, leaderboard chips, settings, and user-facing copy are removed from active Ratings and paywall presentation. Rating, comparison count, voting, photo upload, moderation, and privacy controls remain. |
| Weekly subscription | Fixed locally | `AIscend_Pro_Weekly` is included with monthly/yearly through the existing StoreKit and Premium entitlement path. Monthly remains recommended, yearly best value, and weekly tertiary. The local UK StoreKit storefront is set to £2.49/week with corrected metadata. No trial or discount is declared. |
| Privacy manifest | Fixed | Required-reason declarations were added for app-container file timestamps (`C617.1`), elapsed-time/boot-time access (`35F9.1`), and app-only UserDefaults (`CA92.1`). Manifest syntax validates. |
| Release compile blocker | Fixed | Removed an undeclared PostHog startup dependency from the duplicate app delegate path and replaced an unavailable Firebase App Check factory with the SDK-supported production provider. |

## Passed locally

| Area | Result | Evidence |
| --- | --- | --- |
| Debug build | Passed | Clean arm64 iOS Simulator build completed with `BUILD SUCCEEDED`. |
| Focused tests | Passed | Ratings service/model/anti-spam/Elo compatibility tests and Premium policy tests completed with `TEST SUCCEEDED`. Ranking calculations remain preserved for later reactivation. |
| StoreKit source behavior | Passed | The paywall renders Apple `Product.displayPrice`; all three recurring identifiers are requested in monthly/yearly/weekly order and resolve through the same Premium path. |
| Identifiers and signing settings | Passed by inspection | Bundle ID `uk.co.aiscend.AIscend`, automatic signing team `XG4ZNJKHN3`, deployment target iOS 18.2, version/build `1.1.1`. |
| App presentation assets | Passed by inspection | Universal, dark, and tinted 1024px App Store icon assets exist; launch presentation is configured in the app target. |
| Permissions and account controls | Passed by inspection | Camera, microphone, photo-library strings exist. Sign in with Apple and in-app account deletion/reauthentication paths are present. |
| Legal endpoints | Passed | `https://aiscend.co.uk/privacy` and `https://aiscend.co.uk/privacy/terms` returned HTTP 200 during the audit. |
| Primary service reachability | Passed narrowly | Main backend and Best Version service roots responded. This is reachability only, not end-to-end production certification. |

## App Store Connect action required

- Create or finish `AIscend_Pro_Weekly` in the same subscription group at **£2.49/week**, then complete display name, description, UK availability, pricing, review screenshot, and review notes.
- Confirm `AIscend_Pro_Monthly` and `AIscend_Pro_Yearly` metadata is complete and exactly matches the identifiers in the app. The supplied links showed Approved, but the live pages did not render enough detail during this audit to independently verify them.
- Add the weekly product to the intended review submission. Do not assume the local StoreKit configuration creates or changes the live App Store Connect product.
- Verify Paid Apps Agreement, tax and banking status, subscription group ordering, territories, localization, and cleared-for-sale state.
- Complete or re-check app name/subtitle/description/keywords, category, age rating, privacy and support URLs, review contact, review notes, demo credentials, export compliance, privacy labels, screenshots, and selected build.
- Ensure App Store privacy labels match Firebase Analytics/Auth/Firestore/Storage, Google Sign-In, camera/photo usage, account data, diagnostics, and any backend-retained scan or Ratings data.

## Submission blockers

1. **Live StoreKit not verified:** all three products must load in Sandbox/TestFlight with Apple-localized prices; weekly must show £2.49 in the UK storefront. Purchase, pending, cancellation, failure, expiry, offline, and restore flows require real account testing, and each successful purchase/restore must resolve to Premium.
2. **Signed archive/upload validation not complete:** perform a Distribution-signed archive, Xcode Validate App, and upload/preflight against the selected App Store Connect record.
3. **Manual app smoke pass incomplete:** verify launch, signed-out onboarding resume, authentication, deletion, all main tabs, scans, Ratings, paywalls, permissions, notifications, deep links, offline/error states, and VoiceOver on representative small and large physical iPhones.
4. **Ratings UI test requires a final simulator/device run:** the focused UI assertion was added for the watermark, disabled Ranking control, retained Rate/My Photo controls, and absent ranking labels, but it must complete reliably in the release candidate environment.
5. **One production dependency needs investigation:** the configured RAG service root timed out during the audit. Confirm whether the shipping app requires it at launch or only on demand, and verify the real authenticated flow before submission.

## Final submission gate

Submit only after every blocker above is closed and the App Store Connect actions have been checked against the exact build being submitted. A local build or local StoreKit test is not evidence that Apple-side products, purchase restoration, backend entitlement verification, or production endpoints work in TestFlight.
