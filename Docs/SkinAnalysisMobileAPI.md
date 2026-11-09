# AIScend Skin Analysis API — Mobile Contract

Audience: iOS and Android teams  
Production base URL: `https://skin-764650279068.europe-west1.run.app`

Native clients do not need CORS configuration.

## Required client flow

1. Sign in with Firebase Authentication and obtain a current Firebase ID token.
2. Validate the source image: JPEG, PNG, or WebP; no more than 10 MB; each side from 128 through 4096 pixels; no more than 12 million pixels.
3. Upload directly with the Firebase Storage SDK to `users/{firebase_uid}/uploads/{unique_filename}.jpg`.
4. Send the Storage object path to the create endpoint. Do not send a download URL or any user ID field.
5. Generate one UUID idempotency key per scan. Reuse it if the same create request is retried.
6. Save the returned `analysis_id`, then poll until `completed` or `failed`. Respect `Retry-After` on every response (currently 3 seconds).

Every API request requires:

```http
Authorization: Bearer <firebase-id-token>
```

Never include `uid`, `user_id`, or `user_uuid` in an API request body. The backend obtains the user ID from the verified Firebase token.

## Create an analysis

```http
POST /api/v1/skin/analyses
Authorization: Bearer <firebase-id-token>
Content-Type: application/json
Accept: application/json
Idempotency-Key: <uuid-generated-once-per-scan>
```

```json
{
  "image_path": "users/abc123/uploads/550e8400-e29b-41d4-a716-446655440000.jpg",
  "request_id": "550e8400-e29b-41d4-a716-446655440000"
}
```

Send the same idempotency value in `request_id` and `Idempotency-Key`; the API rejects a request when both are present but differ.

Success is `202 Accepted` with `Location` and `Retry-After` headers:

```json
{
  "analysis_id": "9da17f52-a192-4881-b540-c85a88185612",
  "status": "processing"
}
```

The response is asynchronous; Google Cloud Tasks performs the analysis in the background.

## Poll an analysis

```http
GET /api/v1/skin/analyses/{analysis_id}
Authorization: Bearer <firebase-id-token>
Accept: application/json
```

Processing responses have `status: "processing"`, `skin_analysis: null`, and `enhanced_image_url: null`. Continue after the response's `Retry-After` delay.

Completed responses have `status: "completed"` and may contain these `skin_analysis` fields:

- `blemishes`
- `crows_feet`
- `forehead_lines`
- `hydration`
- `hyperpigmentation`
- `nasolabial_folds`
- `oiliness`
- `pores`
- `uneven_pigmentation`
- `sun_spots`
- `rosacea_like_redness`
- `eczema_like_irritation`
- `milia`
- `under_eye`
- `skin_type.skin_type`
- `skin_type.skin_type_model_probability`
- `skin_type.skin_type_scores.{dry,normal,oily}`

The top-level response also includes `analysis_version`, `created_at`, `completed_at`, `error`, and a temporary `enhanced_image_url`. If that URL expires, call this status endpoint again to obtain a fresh URL.

Failed responses have `status: "failed"`, null result/image fields, and an error such as:

```json
{
  "code": "INVALID_IMAGE",
  "message": "The source image could not be analysed."
}
```

## Request errors

All request errors use this envelope:

```json
{
  "error": {
    "code": "INVALID_REQUEST",
    "message": "The request body is invalid.",
    "details": {}
  }
}
```

| HTTP | Meaning | Mobile handling |
| --- | --- | --- |
| 400 | Invalid path or idempotency key | Fix the request; do not retry unchanged |
| 401 | Missing or invalid Firebase token | Refresh authentication, then retry |
| 403 | Image belongs to another user | Reject the path and start a new upload |
| 404 | Image or analysis not found | Start a new upload/analysis |
| 409 | Source image changed | Start a new upload/analysis |
| 413 | Image or request too large | Ask for another image |
| 415 | Unsupported content/image type | Ask for a JPEG, PNG, or WebP image |
| 422 | Corrupt or invalid image | Ask for another image |
| 429 | Rate or capacity limit | Retry only after `Retry-After` |
| 503 | Dependency/background processing unavailable | Preserve state and offer retry/resume |

## Health endpoints

`GET /health` returns `{"status":"ok"}` and `GET /ready` returns `{"status":"ready"}`. The mobile apps normally use only the two authenticated analysis endpoints.

## Implementations

The iOS implementation is in `AIscend/Features/Scan/SkinLabs/SkinAnalysisAPIClient.swift` and `AIscend/Features/Scan/SkinLabs/SkinAnalysisFlowService.swift`.

The Android implementation should use Firebase Auth `getIdToken(...)`, Firebase Storage `putFile`/`putBytes`, and an HTTP client such as Retrofit/OkHttp. Keep the generated idempotency UUID in the scan state object so process or network retries submit the same key and Storage path. Persist `analysis_id` once accepted so polling can resume after app backgrounding or process recreation.
