# Privacy claims check: pitch v13

Checked 2026-11-18 against `main` @ 9a896cc6 plus the live Google Cloud project `aiscend-14a48` (read-only `gcloud` listings). Code fixes are on branch `claude/privacy-claims-check-ed0d16`.

The claim, from `founder/pitch-v13.md` line 4:

> The AI parts ask permission before sending photos to OpenAI (OpenAI does not train on them); location data is stripped, photos are stored privately, never sold, and "Delete account" erases them.

## Verdicts

| # | Claim | Verdict | Blocking launch copy? |
|---|-------|---------|-----------------------|
| 1 | "Delete account" erases photos | **False in production today** | **Yes.** Deploy the deletion worker first. |
| 2 | Location data is stripped | **True** | No |
| 3 | Asks permission before sending photos to OpenAI | **True** | No |
| 4 | OpenAI does not train on them | **Partly**: true for the API, but worded too absolutely, and 2 of the 3 OpenAI paths can't be checked from this repo | Reword |
| 5 | Photos are stored privately | **Partly** (three exceptions) | Reword or fix |
| 6 | Never sold | **True** (nothing sells data; no ad SDKs) | No |
| 7 | Privacy policy matches | **False**: the live policy contradicts the in-app consent | **Yes.** Update the policy. |

---

## 1. "Delete account" erases them: FALSE today

**What the app does** (`AIscend/Features/Auth/AuthSessionStore.swift:304-390`):
1. Writes `accountDeletionRequests/{uid}` (`:349`). The comment at `:344` says this is needed because clients can't delete `Users/{uid}`, `Routines` or Storage photos, so a server worker finishes the job.
2. Calls the social and ratings delete endpoints (`:359`, `:366`).
3. Deletes the Firestore docs that the client rules allow (`:374`).
4. Deletes the Firebase Auth user (`:375`). The user then sees "Account deleted."

**The worker exists but isn't running.** `services/account-deletion/main.py` deletes `Users/{uid}` (including `localBackups`, `dailyPhotos` and the skin scans subtree), `Routines`, `Scans`, `MogBattles`, ratings, chats and claimed pre-login uploads. It also deletes the Storage prefixes `users/{uid}/`, `ratings/{uid}/` and `voice_recordings/{uid}/`, which cover scan images, uploads, daily progress photos, Skin Labs uploads, Best Version sources and avatars, plus the RevenueCat customer. It has emulator tests. But:
- `gcloud run jobs list` (europe-west1, europe-west2, us-central1) returns **no jobs**.
- The only Cloud Scheduler job is `cleanup-expired-premium`.
- There are **no** Firestore TTL policies and **no** bucket lifecycle rules. The `expiresAt` on `Scans` (`SCAN_RESULT_TTL_DAYS=30` in `backend/scan_jobs.py:57`) only sets a field; nothing ever acts on it.

So after "Delete account", every scan photo, progress photo, Skin Labs photo, the `Users/{uid}` doc and its subcollections, and `Routines` stay in place indefinitely. The requests pile up in `accountDeletionRequests` with nothing to process them.

**Code gap found and fixed:** Best Version results were not linked to the account. `services/best-version-api/app.py` stored the original and generated images under `users/preauth_{session}/scans/…` and the record under `preauthUsers/preauth_{session}`, even for signed-in users, so the worker could never find them.
- `services/best-version-api/app.py:417,489,505`: it now records `ownerUid`, taken from the source path `users/{uid}/best-version/…`, on the session and the scan record.
- `services/account-deletion/main.py:128-145`: it deletes Best Version sessions, their `preauthUsers` tree and their `users/preauth_{session}/` Storage folder. It finds them by `ownerUid`, or by the device of a claimed pre-login upload, but only when another account doesn't own them.
- `services/account-deletion/test_main.py`: the test is extended to cover signed-in and pre-login Best Version outputs being deleted, while another user's output survives. **Not run**: the Firebase emulators need Java, which isn't installed. The new branch logic was checked against stubbed Firestore and Storage instead.
- Added `services/account-deletion/requirements.txt` so the worker can be deployed from source.

**Still needed before this claim can ship (not done here; no deploys):**
1. Deploy the worker as a Cloud Run job, and schedule it hourly. Start with a dry run on a test account: `python main.py delete <test-uid> --dry-run`. The deploy commands below are untested. The job's service account needs Firestore, Storage Object Admin and Firebase Auth Admin roles.
   ```bash
   gcloud run jobs deploy account-deletion --source services/account-deletion --region europe-west1 --command python --args main.py,sweep --set-env-vars FIREBASE_STORAGE_BUCKET=aiscend-14a48.firebasestorage.app --task-timeout 15m
   ```
   ```bash
   gcloud scheduler jobs create http account-deletion-sweep --location europe-west1 --schedule "0 * * * *" --http-method POST --uri "https://run.googleapis.com/v2/projects/aiscend-14a48/locations/europe-west1/jobs/account-deletion:run" --oauth-service-account-email <job-sa>
   ```
   Also set `REVENUECAT_SECRET_KEY` as a secret if the RevenueCat customer should be deleted too.
2. Redeploy `aiscend-best-version-api` so new results carry `ownerUid`.
3. Clean up existing Best Version results from before this fix. Run a one-off pass over `preauthUsers/*/bestVersionScans` whose `sourceImageUrl` contains `users%2F{uid}%2F` for already-deleted accounts. Without this, earlier results stay.
4. Run the first sweep. It will also process every request that has piled up so far.
5. Note that the bucket has 7-day soft delete, so a deleted object can be recovered for 7 days. Copy should say "within 7 days", not "instantly".

**Suggested wording:**

> "Delete account" in Settings erases your photos and scans from our servers within 7 days.

## 2. Location data is stripped: TRUE

- Every upload path decodes the photo to a `UIImage` and re-encodes it, which drops EXIF and GPS. The library-picker raw data is never uploaded as-is.
  - Face scan: `AIscend/Features/Scan/Supporting/ScanPhotoLayout.swift:281-283`. The comment there says the original container is never sent to Storage.
  - Skin Labs: `AIscend/Features/Scan/SkinLabs/SkinLabsScanSteps.swift:265` → `aiscendPreparedScanImage`.
  - Mog Battle: `AIscend/Features/MogBattle/Utils/ValidateMogBattleImages.swift`.
  - Ratings: `AIscend/Features/Ratings/RatingsImagePipeline.swift`, uploaded with `metadataStripped=true` (`RatingsPhotoService.swift:107`).
  - Daily photos: `DailyPhotoViews.swift:721`, `aiscendDailyPhotoJPEGData`.
- The face-scan backend in this repo re-saves with Pillow without EXIF (`backend/scan_jobs.py:594-600`) and deletes the raw upload.
- Caveat: no test feeds in a GPS-tagged photo and checks the output. Low risk, since UIImage re-encoding never writes GPS.

**Suggested wording:**

> Location and camera data are removed from every photo before it's uploaded.

## 3. Asks permission before sending photos to OpenAI: TRUE

- There is a versioned consent sheet (`AIscend/Features/Scan/Consent/ScanFaceDataConsent.swift`, version `ai-photo-openai-consent-2026-10-28`). It says what is sent, who receives it (OpenAI is named) and why. "Don't Allow" means no upload (`:180`). Consent can be withdrawn in Profile › Privacy & reset.
- It is enforced in the shared scan upload service (`AIscend/Features/Scan/ScanAnalysisService.swift:69` throws `faceDataConsentRequired`) and before each feature: face scan (`ScanCaptureFlowView.swift:489,551`), Mog Battle (`MogBattleView.swift:932`), Skin Labs (`SkinAnalysisFlowView.swift:942`) and Best Version (`EntryBestVersionScanOnboardingPage.swift:988`).
- Minor: for Skin Labs the check is in the view only, and `SkinAnalysisFlowService.start` doesn't check again. That's fine today, but if Skin Labs is ever started from somewhere else, add the guard to the service.
- Chat sends no photos and has its own OpenAI consent (`AIscendChatDataConsent.swift`).

**Suggested wording:**

> We ask before any photo is uploaded, and tell you exactly what goes to OpenAI.

## 4. OpenAI does not train on them: PARTLY

- **Best Version** uses the OpenAI **API** (`services/best-version-api/prompt.py:165`, `client.images.edit(model="gpt-image-2")`, with an API key). Not ChatGPT. ✅
- **Face scan authenticity check**: the consent copy says face-scan photos go to OpenAI for this. The live `aiscend-backend-v2` has an `OPENAI_API_KEY`, but its deployed code is **not this repo's `backend/`**. Its env vars (`FIREBASE_SERVICE_ACCOUNT_FILE`, `FIRESTORE_COLLECTION`) aren't read anywhere in `backend/`, and it has no `REDIS_URL`, which `scan_jobs.py` requires. It uses an API key, so it is the API, but the exact calls can't be audited here.
- **Skin Labs**: the live `skin` service also has an `OPENAI_API_KEY`, while the consent copy says "Skin Labs and Mog Battle photos are not sent to OpenAI". **Check the `skin` service source before launch.** If it sends photos, the consent copy is wrong.
- **OpenAI's published policy** (https://developers.openai.com/api/docs/guides/your-data): data sent to the API "is not used to train or improve OpenAI models" unless you opt in. Abuse-monitoring logs are kept up to 30 days. Image edits keep no application state. Zero Data Retention needs OpenAI's approval. Business terms: https://openai.com/enterprise-privacy/.
- **Check the OpenAI org's Data controls**: make sure "share inputs and outputs with OpenAI" (the free-tokens opt-in) is **off**. If it's on, the claim is false.
- An absolute "OpenAI does not train on them" overstates it. The API policy is a default and can be changed by an opt-in.

**Suggested wording:**

> Photos sent to OpenAI go through its API, which doesn't use them to train its models. OpenAI may keep them for up to 30 days for abuse checks, then deletes them.

## 5. Photos are stored privately: PARTLY

True for the core: the Storage rules (`Imagestore_rules.md`) make every user path owner-only. Scan images are backend-only (`:71`). Public access is not granted, and PostHog session replay masks images (`AIscend/Core/Services/PostHogBootstrapper.swift:68`). There are three exceptions:
1. **Pre-login Best Version uploads** (`preauth/{deviceId}/best-version/face.jpg`) have `allow get: if true` (`Imagestore_rules.md:193`). Anyone with the path can read them; the path is unguessable. The rules comment says they need a short bucket lifecycle rule, but **none is set**. If a user never signs in, these photos are kept forever and can't be deleted by anyone. Fix: add a GCS lifecycle rule, `matchesPrefix: ["preauth/"]`, age 1 day.
2. **Firebase download URLs** with tokens are bearer links: anyone holding the URL can open the image. Best Version records store them (`originalImageUrl`, `generatedImageUrl`). This is normal for Firebase, but it isn't strictly "private".
3. **Ratings photos** that a user chooses to enter are shown to other voters. This is opt-in and by design.

Spot-check one PostHog replay that covers the scan results and Skin Labs screens, to confirm the face photos appear masked.

**Suggested wording:**

> Your photos are kept in private storage that only your account can access.

The ratings feature is opt-in and public, so make sure the copy doesn't suggest otherwise.

## 6. Never sold: TRUE

Nothing in the code sells or shares data with advertisers. The third-party SDKs are PostHog, Firebase Analytics and RevenueCat, and there are no ad SDKs. The consent copy says "Never sold" (`ScanFaceDataConsent.swift:179`), and so does the policy. This is a policy promise rather than something the code can prove.

## 7. Privacy policy (https://aiscend.co.uk/privacy, "last updated May 19, 2026"): mismatches

The policy text isn't in the repo; it was fetched live.

| Policy says | Code / consent says |
|---|---|
| "AIscend does not use third-party AI providers to perform facial scan analysis"; OpenAI is used **only for chat**; "Facial scan photos are not sent to OpenAI" | Face-scan photos go to OpenAI (authenticity check), and Best Version photos go to OpenAI image generation (`ScanFaceDataConsent.swift:171,178`; `prompt.py:165`). **Direct contradiction: fix first.** |
| Nothing about AI training | Should state that OpenAI's API doesn't train on the data, with 30-day abuse logs |
| Nothing about location/EXIF | It is stripped on every path, so say so |
| No retention periods; "delete or anonymise … where reasonably possible", with no timeline | Should give the deletion timeline (within 7 days, once the worker is live) and say how long scans and photos are kept |
| Names no SDKs | PostHog (including session replay), Firebase Analytics, RevenueCat and Apple Health should be named |
| No mention of Best Version, Skin Labs, Mog Battle, public Ratings photos, VoiceMaxxing audio or sleep/health data | All of these exist in the app |
| Last updated May 19, 2026 | Consent copy was revised on 2026-10-28 |

## Suggested pitch line

Use this once item 1 is deployed and the `skin` service is confirmed:

> Before any photo is uploaded, the app asks your permission. Photos sent to OpenAI go through its API, which doesn't use them to train its models. Location data is removed from every photo, your photos are kept in private storage and never sold, and "Delete account" in Settings erases them from our servers within 7 days.

If the worker isn't live by launch, drop the "Delete account erases them" clause entirely.
