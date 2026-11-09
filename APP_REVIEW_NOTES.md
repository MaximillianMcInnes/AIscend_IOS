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
- AIscend uses OpenAI, a third-party AI provider, for two things: (1) checking that face scan photos are real and not AI-generated or spam, and (2) generating the Best Version image from the user's Best Version photo and the goals/improvements they pick (OpenAI image editing). OpenAI does not score faces. Skin Labs, Mog Battle photos and AI Coach chat messages are not sent to OpenAI. Before any data is sent, the app shows an in-app permission screen that says what is sent and who receives it, and offers Allow / Don't Allow. Nothing is sent if the user declines.
  - Photos: face scan, Skin Labs, Best Version and Mog Battle show "Allow AIscend to analyse your photos?" before the first upload; the screen names OpenAI as the recipient of face scan photos (authenticity check) and of the Best Version photo and chosen goals (image generation). The consent version was bumped to `ai-photo-openai-consent-2026-10-28`, so every user is asked again. Onboarding face analysis uses an opt-in toggle that names OpenAI and is off by default.
  - AI Coach chat: "Allow AI Coach to use your data?" appears before the first message is sent. Declining keeps the message on the device.
  - Users can withdraw either permission in Profile > Privacy & reset > AI data sharing; they are asked again before the next upload or message.
- Face data may be stored in Firebase Storage and Firebase Firestore, and processed through Google Cloud Run / Google Cloud infrastructure.
- AIscend does not sell face data and does not use face data for identity verification, authentication, surveillance, advertising, or matching users against external databases.
- Facial photos, scan records, and derived facial analysis outputs are retained only as long as necessary to provide scan history, app functionality, security, debugging, legal compliance, or until deletion is requested.
- Users can request deletion through the in-app account deletion flow or by emailing maxmcinnes08@gmail.com.
- Privacy Policy: https://aiscend.co.uk/privacy
- Terms: https://aiscend.co.uk/privacy/terms

## Medical Information Citations (Guideline 1.4.1)

- Every peptide / compound profile in Peptide Tracking (Explore > catalogue profile, stack templates, tracker templates, Add protocol reference values, Active levels) shows a "Sources & citations" card with tappable links: peer-reviewed studies (PubMed / DOI), FDA prescribing information on DailyMed for approved medicines, and ClinicalTrials.gov.
- Catalogue list cards show a "N sources" badge so citations are visible before opening a profile.
- A "Sources" button in the Peptide Tracking top bar (every tab) opens a searchable "Sources & citations" page covering every compound, plus the half-life / active-level modelling reference.
- Protocol detail and Levels screens show "Half-life & research sources".
- Research dosing ranges are no longer shown or pre-filled; AIscend only records what the user enters.

## Reviewer Notes

- Scan submissions currently send backend access as paid so the backend returns the full payload; the iOS client applies free/premium presentation based on the signed-in account entitlement.
- Free users are limited to one saved advisor conversation. Starting another new chat opens the Premium paywall.
- Old scan lookup temporarily supports `ownerUid`, `email`, `email_lower`, and `emailLower` while legacy records are migrated.
- Before submission, verify `AISCEND_VERIFY_APPLE_SUBSCRIPTION_URL` points at the production subscription verification endpoint.
