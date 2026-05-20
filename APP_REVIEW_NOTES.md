# AIscend App Review Notes

## Test Account

- Use the App Store Connect review test account configured for the submission.
- Premium is account-based in AIScend. The reviewer account should be a Firebase/Auth account with premium entitlement data in `Users/{uid}` before submission.
- Set one of these fields on the reviewer account document so Premium unlocks immediately after login: `isPremium: true`, `premium: true`, `hasPremium: true`, or `subscription` / `plan` / `tier` / `subscriptionStatus` set to `premium`, `paid`, `active`, or `trialing`.
- Include the reviewer login path and credentials in App Review notes. Do not add guest purchase mode for this build.

## Review Flow

1. Launch AIscend and sign in or create an account.
2. Complete onboarding.
3. Open Face Scan.
4. Upload one front-facing image and one side-profile image.
5. Confirm the face-data consent sheet before upload.
6. Submit the scan and wait for the Cloud Run analysis response.
7. Free accounts should see the overall result, facial harmony preview, eyes preview, and premium prompts for deeper sections.
8. Premium accounts should see the complete scan report and saved scan history.

## Subscriptions

- AIscend uses Apple In-App Purchase for iOS subscriptions.
- Premium is linked to the signed-in AIScend account and unlocks iOS plus web access, cloud scan history, progress tracking, saved routines, and AI features.
- Current product IDs in code are `AIscend_Pro_Monthly`, `AIscend_Yearly`, and the legacy fallback `AIscend_Pro_Yearly`.
- Restore Purchases is available from the Premium paywall and the Profile/Subscription area.
- Subscription cancellation is handled by Apple account settings.

## Privacy And AI Processing

- The scan flow shows consent before facial images are uploaded.
- The consent copy explains that AIscend processes front and side facial photos only when the user voluntarily uploads or captures them for scan analysis.
- AIscend may generate facial landmark data, facial ratios, symmetry metrics, placement/harmony metrics, feature classifications, scan metadata, timestamps, and analysis outputs.
- Facial scan analysis is handled by AIscend's own backend infrastructure. Facial scan photos are not sent to OpenAI for facial scan analysis.
- OpenAI is only used for chat responses where the user chooses to use the chat feature.
- Face data may be stored in Firebase Storage and Firebase Firestore, and processed through Google Cloud Run / Google Cloud infrastructure.
- AIscend does not sell face data and does not use face data for identity verification, authentication, surveillance, advertising, or matching users against external databases.
- Facial photos, scan records, and derived facial analysis outputs are retained only as long as necessary to provide scan history, app functionality, security, debugging, legal compliance, or until deletion is requested.
- Users can request deletion through the in-app account deletion flow or by emailing maxmcinnes08@gmail.com.
- Privacy Policy: https://aiscend.co.uk/privacy
- Terms: https://aiscend.co.uk/privacy/terms

## Reviewer Notes

- Scan submissions currently send backend access as paid so the backend returns the full payload; the iOS client applies free/premium presentation based on the signed-in account entitlement.
- Free users are limited to one saved advisor conversation. Starting another new chat opens the Premium paywall.
- Old scan lookup temporarily supports `ownerUid`, `email`, `email_lower`, and `emailLower` while legacy records are migrated.
- Before submission, verify `AISCEND_VERIFY_APPLE_SUBSCRIPTION_URL` points at the production subscription verification endpoint.
