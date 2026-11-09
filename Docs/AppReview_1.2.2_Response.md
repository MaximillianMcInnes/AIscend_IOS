# AIscend 1.2.2 — App Review response (Submission bbd42462)

## 1. Reply to paste into App Store Connect (Resolution Center)

> Thank you for the review. We have addressed both issues in the new build.
>
> **Guidelines 5.1.1(i) / 5.1.2(i) — third-party AI consent**
> AIscend uses OpenAI as its third-party AI provider. The app now asks permission in-app before any personal data is sent:
> - Photos: before the first upload in Face Scan, Skin Labs, Best Version or Mog Battle, a screen titled "Allow AIscend to share your photos with OpenAI?" explains what is sent (the selected photos and measurements taken from them), who receives it (OpenAI), and why. It offers "Allow" and "Don't Allow". If the user declines, nothing is uploaded. Onboarding face analysis uses an opt-in toggle that names OpenAI and is off by default.
> - AI Coach chat: before the first message, a screen titled "Allow AI Coach to share your data with OpenAI?" explains what is sent (messages plus scan/goal context), names OpenAI, and offers "Allow" / "Don't Allow". If the user declines, no message is sent.
> - Users can withdraw either permission at any time in Profile > Privacy & reset > AI data sharing.
>
> Our privacy policy (https://aiscend.co.uk/privacy) now identifies the data we collect, how it is collected, every use of it, and that it is shared with OpenAI, which processes it on our behalf under data-processing terms that provide equal protection.
>
> **Guideline 1.4.1 — citations for medical information**
> Every peptide and compound profile now shows a "Sources & citations" section next to the information. It has tappable links to peer-reviewed studies (PubMed / DOI), FDA prescribing information (DailyMed) for approved medicines, and ClinicalTrials.gov. List cards show a "sources" badge so citations are easy to find. We also removed research dosing ranges from the app; AIscend records only what the user enters.
>
> To see these: open Peptide Tracking > Explore, then open any compound or stack. Open AI Coach and send a message to see the chat consent. Start a Face Scan to see the photo consent.

## 2. Privacy policy section to add at https://aiscend.co.uk/privacy

Apple requires this on the policy page as well as in the app.

### Third-party AI processing (OpenAI)

AIscend uses OpenAI, L.L.C. ("OpenAI") as a third-party AI service provider. We only send data to OpenAI after you give permission in the app, and you can withdraw it at any time in Profile › Privacy & reset › AI data sharing.

**What we send and why**

| Feature | Data sent to OpenAI | Purpose |
| --- | --- | --- |
| Face Scan, Skin Labs, Best Version, Mog Battle, onboarding face analysis | The photos you choose to upload and measurements derived from them (facial landmarks, ratios, symmetry, skin and style signals) | To generate AI ratings, written feedback and generated images you request |
| AI Coach chat | The messages you type plus relevant scan results, goals and routine details | To write answers to your questions |

**How it is collected:** directly from you, when you take or pick a photo or type a message in the app.

**How OpenAI protects it:** OpenAI processes this data on AIscend's behalf under its API data-processing terms. Under those terms it may not use the data to train its models, and it must protect the data with safeguards at least equal to those in this policy. [Check this against your OpenAI agreement and its current API data-retention terms before publishing.]

**If you decline:** nothing is sent to OpenAI. The feature that needs it stays unavailable, and the rest of the app keeps working.

Also confirm the policy covers: Firebase (Google) storage of photos, scan results and account data; Google Cloud Run processing; Apple HealthKit data (read for personalisation, never used for advertising, never sold, and never shared with OpenAI); PostHog and Firebase Analytics usage analytics; RevenueCat / Apple for subscriptions; retention; and deletion (in-app Delete Account or email).

## 3. App Store Connect checks before resubmitting

- **App Privacy (nutrition label):** make sure Photos, Health, Fitness, Email, Name, User ID, Other User Content (chat), Product Interaction, Purchase History and Device ID are declared. These now match `AIscend/PrivacyInfo.xcprivacy`.
- **Build number:** bump past 11 before archiving.
- **App Review Information notes:** paste the updated "Privacy And AI Processing" and "Medical Information Citations" sections from `APP_REVIEW_NOTES.md`.
