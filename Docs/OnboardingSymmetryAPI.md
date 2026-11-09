# Onboarding symmetry integration

Set `AISCEND_SYMMETRY_FUNCTION_URL` to the complete HTTPS function URL in the Debug and Release build configuration. A scheme environment variable with the same name is supported for development. `AISCEND_SYMMETRY_API_URL` remains a temporary fallback for older local configurations. If neither value is configured, onboarding shows an explicit unavailable state and still lets the user continue.

During the frontal-photo stage, the client sends the selected JPEG via `POST multipart/form-data` in the `frontal` field. The request has no authentication header, Firebase token, API key, image-URL upload, or Redis dependency.

The response body is:

```json
{
  "score": 84.5,
  "best_point": {
    "name": "Eye symmetry",
    "score": 91.0
  },
  "weakest_point": {
    "name": "Jaw symmetry",
    "score": 72.0
  }
}
```

All three scores must be finite values from 0 through 100, and both feature names must be non-empty. The app uses `score` for the overall baseline and displays the `best_point` and `weakest_point` objects exactly as returned. It does not calculate, sort, or choose either feature client-side.

The selected frontal photo is stored atomically in the protected pending onboarding draft directory, which is excluded from device backups. Consent is not restored automatically after relaunch. Never return a placeholder score as a successful result.
