# AIscend 1.2.2: resubmission after the Oct 14, 2026 rejection

Submission ID: bbd42462-79d1-4fc6-844f-70f419c804a6 (reviewed build 1.2.2 (12) on iPad Air 11-inch M3)

## Why build 12 was rejected again

Build 12 already had the in-app OpenAI permission screens and the peptide "Sources & citations" cards. Two problems remained:

1. **The live privacy policy contradicts the app.** https://aiscend.co.uk/privacy currently says *"AIscend does not use third-party AI providers to perform facial scan analysis"* and *"OpenAI API: used only for AIscend chat responses."* The app (correctly) tells users that photos and scan measurements go to OpenAI, and the scan, Best Version and ratings backends do call OpenAI. Apple checks the policy and requires it to name every AI recipient and confirm equal protection. **The website must be updated before you resubmit.** This is the main blocker, and it is not code.
2. **Citations were hard to find.** Citations only appeared at the bottom of individual profiles, and the protocol detail screen (half-life and decay model) had none.

## What changed in the app (needs a new build)

- A **Sources** button sits in the Peptide Tracking top bar on every tab (Home, Explore, Stacks, Levels, Journal). It opens a "Sources & citations" screen with every compound's studies (PubMed / DOI), FDA labels (DailyMed) and ClinicalTrials.gov links, and you can search it.
- The protocol detail screen now shows a "Half-life & research sources" card. The Levels tab always shows it too, and both now cite a pharmacokinetics reference for the decay model (StatPearls, "Elimination Half-Life of Drugs", PubMed 32119385).
- The photo permission screen now also says Best Version sends the goals and improvements the user picks. The consent version was bumped to `ai-photo-openai-consent-2026-10-15`, so everyone is asked again.

---

## 1. Privacy policy: replace the AI / third-party sections on aiscend.co.uk/privacy

Delete both sentences quoted above and add this section (edit the retention line if you have a zero-data-retention agreement with OpenAI):

> ### Third-party AI processing (OpenAI)
>
> AIscend uses OpenAI, L.L.C. ("OpenAI") as a third-party AI service provider. AIscend asks for your permission inside the app before any of your data is sent to OpenAI. If you choose "Don't Allow", nothing is sent and the feature stays off.
>
> **What is sent to OpenAI, and why:**
>
> - **Face scan, Skin Labs, Mog Battle:** the photos you choose to upload and the measurements AIscend derives from them (facial landmarks, ratios, symmetry, placement/harmony, skin and style signals). Used only to produce your AI ratings, written feedback and results.
> - **Best Version:** the photo you choose plus the goals and improvements you select. Used only to generate your "best version" image.
> - **AI Coach chat:** the messages you type, plus the scan results, goals and routine details AIscend adds so answers fit you. Chat does not send photos or payment details. Used only to write each answer.
>
> **How we collect it:** only from photos you capture or select and text you type in these features, after you tap "Allow" on the in-app permission screen.
>
> **What is not sent:** your payment details are never sent to OpenAI, and chat does not send your photos.
>
> **Protection:** OpenAI processes this data on AIscend's behalf under its API data-processing terms. It provides the same or equal protection of your data as described in this policy, does not use API data to train its models, and may keep it for a limited period (up to 30 days) only for abuse monitoring before deleting it. AIscend does not sell your data, and does not use face data for advertising, identity verification or surveillance.
>
> **Withdrawing permission:** you can withdraw either permission at any time in the app under Profile › Privacy & reset › AI data sharing. AIscend will ask again before anything else is sent.

Also update the service-provider list. Replace "OpenAI API: used only for AIscend chat responses" with:

> **OpenAI API:** AI analysis of photos and scan measurements you choose to share (face scan, Skin Labs, Mog Battle), Best Version image generation, and AI Coach chat responses. Only after you give permission in the app.

---

## 2. Reply to App Review (Resolution Center)

> Hello,
>
> Thank you for the feedback. We have addressed both issues in build 1.2.2 (13):
>
> **Guideline 1.4.1 (citations)**
> Peptide Tracking now has a "Sources" button in the top bar on every tab (More › Peptide Tracking). It opens a "Sources & citations" page listing every peptide and compound with tappable links to peer-reviewed studies (PubMed / DOI), FDA prescribing information on DailyMed, and ClinicalTrials.gov. Each compound profile (Explore › any compound) also shows its own "Sources & citations" card, the list shows an "N sources" badge, and the protocol detail and Levels screens cite the sources for half-life and level estimates.
>
> **Guidelines 5.1.1(i) and 5.1.2(i) (third-party AI)**
> AIscend sends data to one third-party AI service, OpenAI. Before anything is sent, the app shows a permission screen that explains what is sent, names OpenAI as the recipient, and asks the user to Allow or Don't Allow. If the user declines, nothing is sent.
> - Photos: the first time you start a Face Scan, Skin Labs analysis, Best Version, or Mog Battle, the screen "Allow AIscend to share your photos with OpenAI?" appears before any upload.
> - Chat: the first time you send a message in AI Coach, the screen "Allow AI Coach to share your data with OpenAI?" appears before the message is sent.
> - Users can withdraw either permission in Profile › Privacy & reset › AI data sharing.
>
> Our privacy policy (https://aiscend.co.uk/privacy) now names OpenAI and describes what data is sent for each feature, how it is collected, how it is used, and confirms that OpenAI provides the same or equal protection.
>
> Thank you.

---

## 3. App Store Connect › App Review Information › Notes (add to the existing notes)

> Third-party AI: AIscend uses OpenAI. A permission screen naming OpenAI appears before the first photo upload (Face Scan / Skin Labs / Best Version / Mog Battle) and before the first AI Coach message. Withdraw in Profile › Privacy & reset › AI data sharing.
> Medical citations: More › Peptide Tracking › "Sources" button (top right, every tab), plus a "Sources & citations" card on each compound profile.

## Before resubmitting

1. Publish the privacy policy change and check the live page no longer contains "does not use third-party AI providers".
2. Archive a new build (Xcode will assign 13) and upload it.
3. On an iPad, check the Sources button and the photo consent screen once.
4. Paste section 3 into App Review Information, then reply with section 2.
