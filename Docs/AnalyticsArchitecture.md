# AIScend Analytics Architecture

AIScend uses event-based analytics. Every meaningful user, backend, payment, and AI scan action should be logged as a structured event with a stable name, standard metadata, and privacy-safe properties. This lets dashboards, funnels, retention, and cohort analysis be built later without changing product code again.

## Goals

- Use one canonical event catalog across iOS, web, backend, Stripe, Firestore, and AI scan flows.
- Attach Firebase UID after signup while preserving anonymous pre-signup activity.
- Keep event payloads small, typed, and privacy-safe.
- Prefer stable event names and additive properties over one-off dashboard-specific events.
- Make every event usable for funnel, retention, and cohort analysis.

## Canonical Event Catalog

The iOS source of truth is `AnalyticsEventName` in `AIscend/Core/Analytics/AnalyticsManager.swift`. It is aliased as `AnalyticsEvent` for new call sites.

Use typed events whenever possible:

```swift
AnalyticsManager.log(.scanRequested, parameters: [
    AnalyticsPropertyKey.scanType.rawValue: "face_scan",
    AnalyticsPropertyKey.source.rawValue: "onboarding"
])
```

Use `logRaw` only while migrating legacy events or when a backend/web event has not yet been added to the enum:

```swift
AnalyticsManager.logRaw("routine_step_completed", parameters: [
    "routine_id": routineID,
    "step_type": "hydration"
])
```

Any durable new event must be added to the central enum before release.

## iOS Example Calls

Use the provider-agnostic `logEvent(name:properties:)` API for simple events:

```swift
AnalyticsManager.logEvent(name: "app_opened")

AnalyticsManager.logEvent(name: "onboarding_started", properties: [
    "source": "first_launch"
])

AnalyticsManager.logEvent(name: "onboarding_completed", properties: [
    "steps_completed": 12
])

AnalyticsManager.logEvent(name: "signup_completed", properties: [
    "provider": "apple"
])

AnalyticsManager.logEvent(name: "first_scan_started", properties: [
    "scan_type": "face_scan",
    "source": "onboarding"
])

AnalyticsManager.logEvent(name: "first_scan_completed", properties: [
    "scan_type": "face_scan",
    "duration_ms": 18420
])

AnalyticsManager.logEvent(name: "paywall_viewed", properties: [
    "placement": "scan_results",
    "paywall_variant": "default"
])

AnalyticsManager.logEvent(name: "purchase_completed", properties: [
    "product_id": productID,
    "currency": "USD",
    "plan_duration": "yearly"
])
```

For authenticated users:

```swift
AnalyticsManager.identifyUser(firebaseUID: firebaseUser.uid)
```

On logout:

```swift
AnalyticsManager.resetUser()
```

## Event Naming Convention

Use lowercase `snake_case`.

Preferred shape:

```text
domain_object_action
```

Examples:

- `onboarding_step_completed`
- `scan_requested`
- `scan_completed`
- `paywall_viewed`
- `checkout_started`
- `subscription_renewed`
- `ai_coach_message_sent`
- `notification_opened`

Rules:

- Use verbs in past tense for completed facts: `completed`, `viewed`, `opened`, `started`, `failed`.
- Do not include dynamic values in event names. Put them in properties.
- Do not create separate events for variants. Use properties such as `source`, `placement`, `paywall_variant`, `scan_type`.
- Avoid vague names such as `clicked`, `success`, or `event`.
- Keep names under 40 characters for Firebase compatibility.

## Standard Payload Shape

Every event should resolve to this logical shape before it reaches an analytics warehouse:

```json
{
  "event_name": "scan_completed",
  "event_id": "uuid",
  "schema_version": 1,
  "occurred_at": "2026-06-21T10:15:30Z",
  "received_at": "2026-06-21T10:15:31Z",
  "identity": {
    "firebase_uid": "firebase uid when authenticated",
    "anonymous_id": "device/browser scoped uuid",
    "auth_state": "anonymous|authenticated"
  },
  "context": {
    "platform": "ios|web|backend",
    "app_version": "1.1.1",
    "app_build": "1.1.1",
    "os_version": "iOS 18.2",
    "environment": "dev|prod",
    "session_id": "uuid"
  },
  "properties": {
    "source": "onboarding",
    "scan_type": "face_scan",
    "duration_ms": 18420,
    "result": "success"
  }
}
```

Firebase Analytics has a flat parameter model, so the iOS app sends the payload as flat keys:

- `analytics_schema_version`
- `client_event_id`
- `client_timestamp`
- `timestamp`
- `user_id` when authenticated
- `anonymous_id` when anonymous
- `auth_state`
- `platform`
- `os_version`
- `app_version`
- `app_build`
- `build_number`
- `app_environment`
- `device_type`
- `session_id`
- event-specific properties

## Identity Handling

### Firebase UID

After Firebase Auth resolves a user, call:

```swift
AnalyticsManager.setUserID(firebaseUser.uid)
```

`AuthSessionStore` already does this in the auth state listener. Firebase UID is the canonical authenticated user identity for analytics.

### Anonymous Pre-Signup Tracking

iOS creates a random UUID in `UserDefaults` under `aiscend.analytics.anonymous_id`. This ID is included on every event before and after signup so anonymous onboarding and scan intent can be stitched to the Firebase UID after authentication.

Rules:

- Never use IDFA, email, phone number, display name, or photo metadata as the anonymous ID.
- Do not reset the anonymous ID on sign out.
- On account deletion, delete server-side user analytics as required by policy. Client anonymous analytics may remain only as aggregate, non-identifying telemetry.

### Web Frontend

If a Next.js app is present, store `anonymous_id` in a first-party cookie or local storage value generated with `crypto.randomUUID()`.

Recommended helper shape:

```ts
type AnalyticsEventName =
  | "screen_viewed"
  | "auth_started"
  | "auth_completed"
  | "checkout_started"
  | "scan_requested";

export function track(eventName: AnalyticsEventName, properties: Record<string, unknown> = {}) {
  return fetch("/api/analytics/events", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      event_name: eventName,
      event_id: crypto.randomUUID(),
      schema_version: 1,
      occurred_at: new Date().toISOString(),
      identity: {
        firebase_uid: currentFirebaseUser?.uid ?? null,
        anonymous_id: getOrCreateAnonymousId(),
        auth_state: currentFirebaseUser ? "authenticated" : "anonymous"
      },
      context: {
        platform: "web",
        app_version: process.env.NEXT_PUBLIC_APP_VERSION ?? "unknown",
        environment: process.env.NODE_ENV === "production" ? "prod" : "dev",
        session_id: getOrCreateSessionId()
      },
      properties
    })
  });
}
```

## FastAPI Backend Contract

Backend events should use the same event names and payload shape. Validate with a Pydantic model and enrich with server metadata.

```py
from datetime import datetime, timezone
from typing import Any, Literal
from uuid import uuid4

from pydantic import BaseModel, Field

class AnalyticsIdentity(BaseModel):
    firebase_uid: str | None = None
    anonymous_id: str | None = None
    auth_state: Literal["anonymous", "authenticated", "service"]

class AnalyticsContext(BaseModel):
    platform: Literal["ios", "web", "backend"]
    app_version: str = "unknown"
    app_build: str | None = None
    environment: Literal["dev", "prod"]
    session_id: str | None = None

class AnalyticsEvent(BaseModel):
    event_name: str = Field(pattern=r"^[a-z0-9_]{1,40}$")
    event_id: str = Field(default_factory=lambda: str(uuid4()))
    schema_version: int = 1
    occurred_at: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))
    identity: AnalyticsIdentity
    context: AnalyticsContext
    properties: dict[str, Any] = Field(default_factory=dict)
```

For authenticated API calls, verify the Firebase ID token and set `identity.firebase_uid` from the verified token. Do not accept a client-provided Firebase UID as authoritative unless it matches the verified token.

## Firestore Storage

Firebase Analytics can be the primary event sink. If Firestore event storage is needed for internal analysis or debugging, use append-only documents:

```text
analyticsEvents/{event_id}
```

Recommended fields:

- `eventName`
- `schemaVersion`
- `occurredAt`
- `receivedAt`
- `firebaseUid`
- `anonymousId`
- `platform`
- `environment`
- `properties`

Avoid writing high-volume client events into user subcollections unless there is a product reason. Keep `Users/{uid}/analyticsSummary/main` for rollups such as sessions, active days, scan counts, purchase counts, and activation state.

## Stripe Payment Events

Client events should describe user intent:

- `paywall_viewed`
- `plan_selected`
- `checkout_started`
- `checkout_completed`
- `purchase_failed`
- `restore_tapped`
- `restore_success`

Stripe webhook events should describe authoritative billing facts from the backend:

- `trial_started`
- `initial_purchase`
- `subscription_renewed`
- `billing_issue_started`
- `grace_period_recovered`
- `subscription_expired`
- `refund_issued`

Backend Stripe properties may include:

- `stripe_event_type`
- `product_id`
- `plan_duration`
- `currency`
- `amount_cents`
- `result`
- `reason`

Do not send card details, billing address, customer email, or raw Stripe payloads into analytics.

## AI Scan Endpoint Events

Track AI scan funnels with client and backend events:

- `scan_started`: user enters scan flow.
- `scan_photo_captured`: local capture succeeds.
- `scan_photo_uploaded`: upload succeeds, without photo URL.
- `scan_requested`: backend/AI scan request starts.
- `scan_completed`: scan result is available.
- `scan_failed`: scan cannot complete.
- `scan_retried`: user or backend retries.
- `scan_result_viewed`: user sees results.

Recommended properties:

- `scan_id`
- `scan_type`
- `source`
- `endpoint`
- `http_status`
- `duration_ms`
- `request_id`
- `result`
- `reason`

Never log raw images, image URLs, face landmarks, biometric templates, model prompts, user-uploaded text containing PII, or full AI responses. Log only coarse result/status metadata needed for product analytics.

## Privacy-Safe Tracking Rules

Allowed:

- Firebase UID after auth.
- Anonymous UUID generated by AIScend.
- Coarse product metadata such as `source`, `screen`, `placement`, `feature`, `plan_duration`.
- Operational metadata such as `duration_ms`, `http_status`, `result`, `reason`.
- Aggregated counts and buckets.

Not allowed:

- Email, phone, display name, full name, postal address.
- ID tokens, auth tokens, nonces, secrets, API keys.
- Raw image URLs, selfies, face images, image storage paths.
- Raw payment details or Stripe payloads.
- Free-form user text unless it has been explicitly reviewed and scrubbed.
- Exact location. Use coarse country bucket only when needed.

The iOS `AnalyticsManager` normalizes keys, truncates long values, redacts email-looking string values, and drops obvious sensitive parameter keys centrally. Developers are still responsible for choosing safe event properties.

## Adding A New Event

1. Add the event to `AnalyticsEventName` in `AIscend/Core/Analytics/AnalyticsManager.swift`.
2. Choose a name using `domain_object_action`.
3. Add only event-specific properties. Do not add app version, platform, auth state, anonymous ID, or timestamps manually.
4. Use `AnalyticsPropertyKey` for common properties. Add a new key there if it will be reused.
5. Verify the event contains no PII, secrets, raw image data, or raw payment data.
6. Log it from the narrowest point where the action is known to have happened.
7. For funnel events, include a consistent `source`, `screen`, `placement`, or `scan_type` so downstream analysis can group them.
8. If the event also exists in web/backend, update the shared event type/list in that project to match the same string.

Example:

```swift
AnalyticsManager.log(.userActionCompleted, parameters: [
    AnalyticsPropertyKey.feature.rawValue: "daily_check_in",
    AnalyticsPropertyKey.action.rawValue: "mood_saved",
    AnalyticsPropertyKey.source.rawValue: "dashboard"
])
```

## Initial Dashboard/Funnel Targets

Recommended first dashboards:

- Activation funnel: `app_opened` -> `onboarding_started` -> `scan_started` -> `scan_completed` -> `result_preview_seen` -> `paywall_viewed` -> `checkout_started` -> `initial_purchase`.
- Scan health: `scan_requested`, `scan_completed`, `scan_failed`, grouped by `endpoint`, `http_status`, `reason`.
- Paywall funnel: `paywall_viewed`, `plan_selected`, `checkout_started`, `checkout_completed`, `initial_purchase`, `purchase_failed`.
- Retention: `session_started`, `weekly_active`, `d1_retention_seen`, `d7_retention_seen`, `d30_retention_seen`.
- Feature usage: `ai_coach_message_sent`, `routine_generated`, `core_action_completed`, `progress_comparison_viewed`.

## PostHog

PostHog (EU cloud) receives every `AnalyticsManager` event alongside Firebase. Setup lives in
`AIscend/Core/Services/PostHogBootstrapper.swift`. The token and host come from `POSTHOG_PROJECT_TOKEN` /
`POSTHOG_HOST` in `Config/*.xcconfig`.

- **Gate:** `PostHogBootstrapper.shouldCollect` is on in every build. Debug events carry
  `app_environment = dev`. Launch with `--disable-posthog` to silence a local run. Firebase keeps its own
  debug gate (`--enable-firebase-analytics`).
- **Identity:** events before sign-in use PostHog's anonymous ID. `identifyUser(firebaseUID:)` merges
  them into the Firebase UID person, and sign-out calls `reset()`. Person profiles are created for
  anonymous users too (`personProfiles = .always`), so onboarding cohorts work.
- **Screens:** SwiftUI screens are named with `.aiscendScreen("name")`. UIKit screen autocapture is off.
- **Session replay:** screenshot mode, because wireframe mode can't render SwiftUI. Every image, text input and
  sandboxed view is masked. Live camera previews also use `.aiscendReplayMask()` (or
  the `ph-no-capture` accessibility identifier for UIKit pickers). Network telemetry is off.
- **Revenue:** `purchase_completed`, `subscription_renewed` and `refund_issued` carry a numeric
  `revenue` plus `currency`. Renewals and refunds come from StoreKit `Transaction.updates` and are
  deduplicated per transaction.
- **Sanitiser:** keys and values are checked word-by-word, so `screen_name` and `onboarding_page` pass
  while `email`, `face_image_url` and medical terms are blocked or redacted. Values under
  `trustedCategoricalKeys` (enum-derived, e.g. `onboarding_step`) skip free-text redaction.

Dashboard, funnel and cohort definitions: `Docs/PostHogDashboards.md`.
