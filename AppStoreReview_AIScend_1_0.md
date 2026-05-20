# AIScend 1.0 App Review Remediation

## App Store Connect Metadata

- App Information -> Age Rating -> Age Assurance / In-App Controls: set to `None`.
- Do not claim parental controls or age assurance mechanisms unless those features are added later.
- App Privacy -> Tracking: `No`.
- Crash Data: do not mark as used for tracking.
- Diagnostics: disclose only if collected, and not as tracking.
- Face images: disclose as user content / sensitive data.
- Email/user ID: disclose for account functionality.
- Purchases: disclose because iOS subscriptions are offered.

## Business Model / Review Notes

AIScend offers optional auto-renewable subscriptions using Apple In-App Purchase only on iOS. Users purchase subscriptions inside the app through Apple's payment sheet. Premium unlocks advanced facial analysis sections, extended scan insights, and other AI-powered app features. No paid digital content is unlocked through external payment methods on iOS.

## Privacy Policy Section

### Facial Data, Scan Images & Biometric-Related Information

AIScend collects front and side facial photos only when the user voluntarily uploads or captures them for scan analysis. AIScend may generate facial landmark data, facial ratios, symmetry metrics, placement and harmony metrics, feature classifications, scan metadata, timestamps, and analysis outputs from those images.

AIScend uses this data to provide the requested scan result, display analysis inside the app, maintain scan history where enabled, operate app functionality, protect security, debug issues, and meet legal obligations.

AIScend does not use face data for identity verification, authentication, surveillance, advertising, or matching users against external databases. AIScend does not sell face data.

Facial scan analysis is handled by AIScend's own backend infrastructure. Facial scan photos are not sent to OpenAI for facial scan analysis. OpenAI is only used for chat responses where the user chooses to use the chat feature.

Face data may be stored in Firebase Storage and Firebase Firestore, and processed through Google Cloud Run / Google Cloud infrastructure. Service providers only process data as needed to operate the service and must protect data appropriately.

Facial photos, scan records, and derived facial analysis outputs are retained only as long as necessary to provide scan history, app functionality, security, debugging, legal compliance, or until deletion is requested.

Users can request deletion through the in-app account deletion flow or by emailing maxmcinnes08@gmail.com.

## App Review Response Draft

Hello App Review Team,

Thank you for the detailed feedback.

We have updated the app and metadata to address each issue:

1. Age Rating metadata has been corrected. The app does not include Age Assurance or Parental Controls, so these selections have been set to None.

2. App Privacy information has been updated. AIScend does not track users across apps or websites owned by other companies, does not collect IDFA, and does not use Crash Data for tracking.

3. Scan generation reliability has been improved, especially on iPad devices. Uploaded images are now normalized before processing, upload states are handled more reliably, and scan generation errors are surfaced clearly to the user.

4. AIScend uses Apple In-App Purchase only for iOS subscriptions. Premium features unlocked in the app include advanced facial analysis sections, extended scan insights, and AI-powered premium features. No iOS digital content is unlocked through external payment methods.

5. We added clearer face-data disclosures in-app before scan generation. Users are informed what data is collected, why it is collected, where it is stored and processed, retention/deletion options, and that facial scan photos are not sent to OpenAI for facial scan analysis.

6. Users must now provide explicit consent before their face images are uploaded or processed for scan generation.

7. The Privacy Policy has been updated to include a dedicated section covering facial photos, derived facial metrics, AIscend backend processing, Firebase/Google Cloud storage and processing, retention, and deletion.

Face data collected:
- Voluntary front and side facial photos uploaded or captured by the user
- Facial landmark data, facial ratios, symmetry metrics, placement/harmony metrics, feature classifications, scan metadata, timestamps, and analysis outputs
- Scan records and saved scan history data

Use:
- To generate the user-requested facial scan analysis
- To display results in the app
- To save scan history where enabled
- To support app functionality, security, debugging, legal compliance, and reliability

Sharing/storage:
- Facial scan analysis is handled by AIScend's own backend infrastructure.
- Facial scan photos are not sent to OpenAI for facial scan analysis.
- OpenAI is only used for chat responses where the user chooses to use the chat feature.
- Face data may be stored in Firebase Storage and Firebase Firestore, and processed through Google Cloud Run / Google Cloud infrastructure.
- Service providers only process data as needed to operate the service and must protect data appropriately.
- AIScend does not sell face data.

Retention:
- Facial photos, scan records, and derived facial analysis outputs are retained only as long as necessary to provide scan history, app functionality, security, debugging, legal compliance, or until deletion is requested.
- Users can request deletion through the in-app account deletion flow or by emailing maxmcinnes08@gmail.com.

The relevant Privacy Policy section is titled "Facial Data, Scan Images & Biometric-Related Information."

Thank you.

## Final Quality Checklist

- Test fresh install on iPhone.
- Test fresh install on iPad simulator and real iPad if available.
- Test front + side scan upload.
- Test consent modal blocks upload until accepted.
- Test subscriptions use only Apple IAP.
- Test free user gating.
- Test premium user access.
- Test old scan archive loading.
- Confirm App Privacy labels match actual data usage.
- Confirm Age Rating selections are correct.
- Add Review Notes explaining where consent appears: Scan -> select front and side images -> Generate -> face data consent sheet appears before upload.
