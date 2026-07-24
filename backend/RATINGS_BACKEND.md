# Community Ratings backend

This service is server-authoritative. Clients upload only to the one-time Storage path returned by `POST /api/ratings/submissions/initiate`; every rating, comparison count, moderation state, fraud flag, percentile and leaderboard position is written by the backend.

## Data paths and privacy boundary

| Path | Purpose | Client access |
| --- | --- | --- |
| `Users/{uid}/private/ratingsProfile` | Preferences, blocks, hidden submissions, active/previous IDs and voting stats | Owner read; backend write |
| `ratingSubmissions/{id}` | Source submission, private storage paths, validation/moderation, rating state and risk fields | Backend only |
| `ratingSubmissions/{id}/ratingHistory/{eventId}` | Immutable per-vote history | Backend only; owner reads through API |
| `ratingComparisons/{id}` | Short-lived server-issued pair and nonce hash | Backend only |
| `ratingVotes/{id}` | Immutable vote and ELO inputs/outputs | Backend only |
| `ratingReports/{id}` | Reports and resolution state | Backend only |
| `ratingBlocks/{id}` | Bidirectional matchmaking exclusion lookup | Backend only |
| `ratingModerationQueue/{id}` | Manual-review work | Backend only |
| `publicRatingSubmissions/{id}` | Minimal active-state projection | Authenticated read |
| `ratingLeaderboardEntries/{pool_submission}` | Privacy-filtered cached ranks | Authenticated read/API |
| `ratingLeaderboardSnapshots/{id}` | Snapshot metadata | Authenticated read |
| `ratingAuditEvents`, `ratingIdempotency` | Structured audit and replay prevention | Backend only |
| `ratingOperationalMetrics`, `ratingMetricUniqueVoters`, `ratingExposureMetrics` | Aggregate operational counters | Backend only |

Public/API projections contain only an ID, short-lived signed processed-image URLs, allowed rating/rank/count fields, confidence tier and active time. They never contain Firebase UID, email, storage path, moderation detail, reports, risk signals, device data, precise location, demographics, landmarks or embeddings.

Storage uses `ratings/{uid}/{submissionId}/{nonce}/original.jpg`, `processed.jpg`, `thumbnail.jpg` and `moderation.jpg`. Originals and derivatives are denied by Storage Rules; display URLs are signed for ten minutes by the backend. Normalization strips EXIF/ICC/GPS metadata.

## Ranking and matching

Algorithm version: `ratings-elo-v1`. Every eligible submission starts at 1500. `expectedA = 1 / (1 + 10^((ratingB-ratingA)/400))`, then `newA = oldA + K × voteWeight × (actualA-expectedA)`. K is 48 for comparisons 0–9, 36 for 10–29, 24 for 30–99, and 16 for 100+. Exact rank starts at 30 comparisons.

Matchmaking removes the voter's own, blocked, inactive, unapproved, non-public, recently seen and repeated-pair candidates. It combines comparison deficit, time since shown, recent exposure penalty, ELO proximity and 12% exploration. A two-minute, owner-bound comparison and hashed nonce are issued. The Firestore transaction verifies all invariants, creates one immutable vote, atomically updates both contestants, creates both history records, and commits the idempotency result.

Integrity signals support weights 1.0, 0.5, 0.1 and 0.0. Rapid, mechanical, repeated-pair, compromised App Check and coordinated-cluster hooks produce audit events without permanently punishing a user for one weak signal. Redis applies separate mutation, matchmaking, vote, report and read limits.

Cached views are `global`, `new_this_week`, `rising`, `most_compared` and server-assigned coarse `region:CODE` pools. Region membership is accepted only from the backend-owned private profile, never a public submission or client rating mutation. Eligibility requires an active approved public submission, 30 comparisons, activity within 30 days and no risk flags. Ratings do not decay; inactive entries simply leave current snapshots. Privacy settings can remove discovery/rank or suppress exact rating and vote counts.

## Moderation and deletion

The upload pipeline validates MIME/bytes/pixels/corruption/decompression, normalizes images, requires one sufficiently large visible face, checks blur/lighting/screens/synthetic flags, checks exact and perceptual duplicates, and accepts external explicit-content, violence and adult-eligibility decisions through `AISCEND_RATINGS_VALIDATOR_CALLABLE=module:function`. Anything not decisively approved enters `ratingModerationQueue`; the local OpenCV fallback never auto-approves age or moderation.

Pause immediately removes the projection and leaderboard entries. Submission deletion also marks the source deleted, removes the active-profile link, deletes all assets and prevents future matches. Daily cleanup retries deleted assets and removes rejected assets after seven days. `DELETE /api/ratings/me` deletes every owned submission, removes the profile, strips report detail/device/session data and pseudonymizes votes needed for aggregate integrity. The iOS account deletion flow calls it before Firebase Auth deletion.

## Configuration and run commands

Required production environment: `FIREBASE_STORAGE_BUCKET`, `REDIS_URL`, Application Default Credentials, `AISCEND_REQUIRE_APP_CHECK=true`, and a production `AISCEND_RATINGS_VALIDATOR_CALLABLE`. Optional limits are `AISCEND_RATINGS_MAX_IMAGE_BYTES`, `AISCEND_RATINGS_MAX_PIXELS`, `AISCEND_RATINGS_MIN_DIMENSION` and `AISCEND_RATINGS_MIN_FACE_RATIO`.

Enable App Attest for the production iOS app in Firebase App Check. Debug builds use Firebase's debug provider; register the emitted local debug token in the Firebase console before testing protected routes.

```bash
python3 -m venv .venv
.venv/bin/pip install -r backend/requirements.txt pytest
.venv/bin/pytest -q backend/tests
.venv/bin/uvicorn backend.app:app --host 0.0.0.0 --port 8080
```

Deploy Firebase schema and rules (select the Firebase project first):

```bash
firebase use YOUR_FIREBASE_PROJECT
firebase deploy --only firestore:rules,firestore:indexes,storage
```

Build and deploy the API image:

```bash
export PROJECT_ID=YOUR_GCP_PROJECT REGION=europe-west1 REPOSITORY=aiscend IMAGE=ratings-api
gcloud builds submit --tag "$REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/$IMAGE:latest" .
gcloud run deploy aiscend-api --image "$REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/$IMAGE:latest" --region "$REGION" --service-account YOUR_RUNTIME_SERVICE_ACCOUNT --set-env-vars AISCEND_REQUIRE_APP_CHECK=true,FIREBASE_STORAGE_BUCKET=YOUR_BUCKET,REDIS_URL=YOUR_REDIS_URL --allow-unauthenticated
```

Cloud Run accepts the network request while every Ratings route independently requires a verified Firebase bearer token and App Check token. The runtime service account needs Firestore and Storage object permissions; secrets should be supplied with Secret Manager rather than committed environment files.

Run the existing worker and schedules:

```bash
celery -A backend.scan_jobs.celery_app worker --loglevel=info
celery -A backend.scan_jobs.celery_app beat --loglevel=info
```

Celery Beat rebuilds all leaderboard snapshots hourly and retries/deletes assets daily. Deploy `firestore.indexes.json` before enabling traffic; it contains the status/rating, raw-hash, perceptual-hash, owner/history, comparison-voter, leaderboard-pagination, vote-voter and report-queue composites.
