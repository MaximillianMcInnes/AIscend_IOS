"""
AIScend backend analytics logging for FastAPI.

Drop this module into the FastAPI backend, add `AnalyticsMiddleware`, and decorate
the AI routes with the endpoint-specific decorators below.

Example integration:

    app.add_middleware(AnalyticsMiddleware)

    @app.post("/scan")
    @track_scan_endpoint
    async def scan(request: Request, file: UploadFile):
        image_bytes = await file.read()
        quality = await log_scan_quality_events(
            request.state.user_id,
            image_bytes,
            upload_success=True,
            request_id=request.state.request_id,
            face_analysis=detected_face_payload,
        )
        ...
"""

from __future__ import annotations

import asyncio
import inspect
import math
import os
import time
import uuid
from collections.abc import Awaitable, Callable, Mapping
from datetime import UTC, datetime
from functools import wraps
from io import BytesIO
from typing import Any, ParamSpec, TypeVar

try:
    from fastapi import Request
except Exception:  # pragma: no cover - lets this module compile without FastAPI.
    Request = Any  # type: ignore

try:
    from starlette.middleware.base import BaseHTTPMiddleware
except Exception:  # pragma: no cover
    BaseHTTPMiddleware = object  # type: ignore

try:
    from PIL import Image, ImageStat
except Exception:  # pragma: no cover
    Image = None  # type: ignore
    ImageStat = None  # type: ignore

try:
    import cv2
except Exception:  # pragma: no cover
    cv2 = None  # type: ignore

try:
    import numpy as np
except Exception:  # pragma: no cover
    np = None  # type: ignore


ANALYTICS_EVENTS_COLLECTION = "analytics_events"
ANALYTICS_ENDPOINT_METRICS_COLLECTION = "analytics_endpoint_metrics"
AI_DAILY_AGGREGATES_COLLECTION = "ai_daily_aggregates"
REQUEST_ID_HEADER = "x-request-id"
APP_VERSION_HEADER = "x-app-version"
PLATFORM_HEADER = "x-platform"

TRACKED_AI_ENDPOINTS = {
    "/scan": "scan",
    "/improvement": "improvement",
    "/best-version": "best_version",
    "/chat": "chat",
}

SUBSCRIPTION_FUNNEL_EVENTS = {
    "paywall_viewed",
    "paywall_cta_clicked",
    "pricing_option_selected",
    "checkout_started",
    "checkout_completed",
    "purchase_completed",
    "purchase_failed",
    "subscription_started",
    "subscription_renewed",
    "subscription_cancelled",
    "subscription_expired",
    "refund_issued",
}

STRIPE_WEBHOOK_EVENT_MAP = {
    "checkout.session.completed": ("checkout_completed", "purchase_completed"),
    "customer.subscription.created": ("subscription_started",),
    "customer.subscription.updated": ("subscription_renewed",),
    "customer.subscription.deleted": ("subscription_cancelled", "subscription_expired"),
    "invoice.paid": ("subscription_renewed",),
    "invoice.payment_succeeded": ("subscription_renewed",),
    "invoice.payment_failed": ("purchase_failed",),
    "charge.refunded": ("refund_issued",),
    "refund.created": ("refund_issued",),
}

AI_MODEL_PRICING_USD = {
    # Approximate defaults per 1K text tokens plus per-image request cost.
    # Override with env vars such as:
    # AISCEND_AI_PRICE_OPENAI_GPT_4O_INPUT_PER_1K=0.005
    # AISCEND_AI_PRICE_OPENAI_GPT_4O_OUTPUT_PER_1K=0.015
    # AISCEND_AI_PRICE_OPENAI_GPT_4O_IMAGE=0.01
    ("openai", "gpt-4o"): {"input_per_1k": 0.005, "output_per_1k": 0.015, "image": 0.01},
    ("openai", "gpt-4o-mini"): {"input_per_1k": 0.00015, "output_per_1k": 0.0006, "image": 0.002},
    ("openai", "gpt-4.1"): {"input_per_1k": 0.002, "output_per_1k": 0.008, "image": 0.01},
    ("openai", "gpt-4.1-mini"): {"input_per_1k": 0.0004, "output_per_1k": 0.0016, "image": 0.002},
}

P = ParamSpec("P")
R = TypeVar("R")


def log_backend_event(
    user_id: str | None,
    event_name: str,
    properties: Mapping[str, Any] | None = None,
) -> str:
    """
    Store one backend analytics event in Firestore `analytics_events`.

    The caller can pass request metadata in `properties`; known keys are promoted
    to top-level fields while the remaining sanitized values stay in `properties`.
    """

    event_id = str(uuid.uuid4())
    properties = dict(properties or {})
    timestamp = _firestore_server_timestamp()

    promoted = {
        "request_id": properties.pop("request_id", None),
        "endpoint": properties.pop("endpoint", None),
        "status_code": properties.pop("status_code", None),
        "latency_ms": properties.pop("latency_ms", None),
        "error_message": properties.pop("error_message", None),
        "app_version": properties.pop("app_version", None),
        "platform": properties.pop("platform", None),
    }

    document = {
        "event_id": event_id,
        "user_id": _safe_string(user_id),
        "event_name": _normalize_event_name(event_name),
        "timestamp": timestamp,
        "created_at": datetime.now(UTC).isoformat(),
        **{key: value for key, value in promoted.items() if value is not None},
        "properties": _sanitize_properties(properties),
    }

    db = _firestore_client()
    db.collection(ANALYTICS_EVENTS_COLLECTION).document(event_id).set(document)
    return event_id


def add_analytics_middleware(app: Any) -> None:
    """Install request-count, latency, and failure-rate analytics middleware."""

    app.add_middleware(AnalyticsMiddleware)


class AnalyticsMiddleware(BaseHTTPMiddleware):  # type: ignore[misc]
    """FastAPI middleware for endpoint latency, failure rate, and request count."""

    async def dispatch(self, request: Request, call_next: Callable[..., Awaitable[Any]]) -> Any:
        request_id = request.headers.get(REQUEST_ID_HEADER) or str(uuid.uuid4())
        endpoint = request.url.path
        user_id = _extract_user_id(request)
        started_at = time.perf_counter()
        status_code = 500
        error_message: str | None = None

        request.state.request_id = request_id
        request.state.analytics_started_at = started_at

        try:
            response = await call_next(request)
            status_code = getattr(response, "status_code", 200)
            return response
        except Exception as exc:
            error_message = _safe_error_message(exc)
            raise
        finally:
            latency_ms = round((time.perf_counter() - started_at) * 1000, 2)
            failed = status_code >= 400 or error_message is not None
            event_name = "api_request_failed" if failed else "api_request_completed"

            await _safe_run_sync(
                log_backend_event,
                user_id,
                event_name,
                {
                    "request_id": request_id,
                    "endpoint": endpoint,
                    "status_code": status_code,
                    "latency_ms": latency_ms,
                    "error_message": error_message,
                    "app_version": request.headers.get(APP_VERSION_HEADER),
                    "platform": request.headers.get(PLATFORM_HEADER),
                    "method": request.method,
                    "ai_endpoint": TRACKED_AI_ENDPOINTS.get(endpoint),
                },
            )

            await _safe_run_sync(
                _update_endpoint_metrics,
                endpoint=endpoint,
                status_code=status_code,
                latency_ms=latency_ms,
                failed=failed,
            )


def track_ai_endpoint(endpoint_name: str, endpoint_path: str | None = None) -> Callable[[Callable[P, R]], Callable[P, R]]:
    """
    Decorator for AI routes such as `/scan`, `/improvement`, `/best-version`, `/chat`.

    Logs `<endpoint_name>_request_started`, `<endpoint_name>_request_completed`,
    and `<endpoint_name>_request_failed` around the route handler.
    """

    normalized_endpoint_name = _normalize_event_name(endpoint_name)

    def decorator(func: Callable[P, R]) -> Callable[P, R]:
        @wraps(func)
        async def async_wrapper(*args: P.args, **kwargs: P.kwargs) -> Any:
            request = _find_request(args, kwargs)
            context = _request_context(request, endpoint_path)
            user_id = _extract_user_id(request) if request is not None else None
            started_at = time.perf_counter()

            await _safe_log_backend_event_async(
                user_id,
                f"{normalized_endpoint_name}_request_started",
                context,
            )

            try:
                result = func(*args, **kwargs)
                if inspect.isawaitable(result):
                    result = await result

                await _safe_log_backend_event_async(
                    user_id,
                    f"{normalized_endpoint_name}_request_completed",
                    {
                        **context,
                        "latency_ms": round((time.perf_counter() - started_at) * 1000, 2),
                        "status_code": 200,
                    },
                )
                return result
            except Exception as exc:
                await _safe_log_backend_event_async(
                    user_id,
                    f"{normalized_endpoint_name}_request_failed",
                    {
                        **context,
                        "latency_ms": round((time.perf_counter() - started_at) * 1000, 2),
                        "status_code": 500,
                        "error_message": _safe_error_message(exc),
                    },
                )
                raise

        return async_wrapper  # type: ignore[return-value]

    return decorator


track_scan_endpoint = track_ai_endpoint("scan", "/scan")
track_improvement_endpoint = track_ai_endpoint("improvement", "/improvement")
track_best_version_endpoint = track_ai_endpoint("best_version", "/best-version")
track_chat_endpoint = track_ai_endpoint("chat", "/chat")


def log_ai_request(
    user_id: str | None,
    *,
    provider: str,
    model: str,
    endpoint: str,
    scan_id: str | None = None,
    input_tokens: int | float | None = None,
    output_tokens: int | float | None = None,
    image_count: int | float | None = None,
    estimated_cost: int | float | None = None,
    latency_ms: int | float | None = None,
    success: bool = True,
    error_message: str | None = None,
    request_id: str | None = None,
    app_version: str | None = None,
    platform: str | None = None,
    properties: Mapping[str, Any] | None = None,
) -> str:
    """
    Log cost, usage, latency, and outcome for one AI provider request.

    The raw event is written to `analytics_events`, and the same payload updates
    the current UTC day in `ai_daily_aggregates` for fast admin dashboards.
    """

    resolved_input_tokens = _non_negative_int(input_tokens)
    resolved_output_tokens = _non_negative_int(output_tokens)
    resolved_image_count = _non_negative_int(image_count)
    resolved_cost = (
        _rounded(estimated_cost, digits=6)
        if estimated_cost is not None
        else estimate_ai_cost(
            provider=provider,
            model=model,
            input_tokens=resolved_input_tokens,
            output_tokens=resolved_output_tokens,
            image_count=resolved_image_count,
        )
    )

    payload = {
        "provider": _normalize_ai_dimension(provider),
        "model": _safe_string(model),
        "endpoint": endpoint,
        "user_id": user_id,
        "scan_id": scan_id,
        "input_tokens": resolved_input_tokens,
        "output_tokens": resolved_output_tokens,
        "image_count": resolved_image_count,
        "estimated_cost": resolved_cost,
        "latency_ms": _rounded(latency_ms, digits=2),
        "success": bool(success),
        "error_message": error_message,
        "request_id": request_id,
        "app_version": app_version,
        "platform": platform,
        **dict(properties or {}),
    }

    event_name = "ai_request_completed" if success else "ai_request_failed"
    event_id = log_backend_event(user_id, event_name, payload)
    _update_ai_daily_aggregate(payload)
    return event_id


def estimate_ai_cost(
    *,
    provider: str,
    model: str,
    input_tokens: int | float | None = None,
    output_tokens: int | float | None = None,
    image_count: int | float | None = None,
) -> float:
    """Estimate AI request cost in USD from token/image usage."""

    provider_key = _normalize_ai_dimension(provider)
    model_key = _normalize_model_key(model)
    pricing = AI_MODEL_PRICING_USD.get((provider_key, model_key), {})
    input_price = _ai_price_env(provider_key, model_key, "input_per_1k", pricing.get("input_per_1k", 0.0))
    output_price = _ai_price_env(provider_key, model_key, "output_per_1k", pricing.get("output_per_1k", 0.0))
    image_price = _ai_price_env(provider_key, model_key, "image", pricing.get("image", 0.0))

    cost = (
        (_non_negative_int(input_tokens) / 1000) * input_price
        + (_non_negative_int(output_tokens) / 1000) * output_price
        + _non_negative_int(image_count) * image_price
    )
    return round(cost, 6)


def track_ai_request(
    *,
    provider: str,
    model: str,
    endpoint: str | None = None,
    usage_getter: Callable[[Any], Mapping[str, Any] | None] | None = None,
) -> Callable[[Callable[P, R]], Callable[P, R]]:
    """
    Decorator for individual provider calls when the route-level AI decorator is
    too coarse. The wrapped function may return usage keys directly or via
    `usage_getter`: input_tokens, output_tokens, image_count, scan_id, model.
    """

    def decorator(func: Callable[P, R]) -> Callable[P, R]:
        @wraps(func)
        async def async_wrapper(*args: P.args, **kwargs: P.kwargs) -> Any:
            request = _find_request(args, kwargs)
            context = _request_context(request, endpoint)
            user_id = _extract_user_id(request) if request is not None else _safe_string(kwargs.get("user_id"))
            started_at = time.perf_counter()

            try:
                result = func(*args, **kwargs)
                if inspect.isawaitable(result):
                    result = await result
                usage = _ai_usage_payload(result, kwargs, usage_getter)
                await _safe_log_ai_request_async(
                    user_id,
                    provider=provider,
                    model=_safe_string(usage.get("model")) or model,
                    endpoint=_safe_string(context.get("endpoint")) or endpoint or "ai_request",
                    scan_id=_safe_string(usage.get("scan_id")),
                    input_tokens=usage.get("input_tokens"),
                    output_tokens=usage.get("output_tokens"),
                    image_count=usage.get("image_count"),
                    estimated_cost=usage.get("estimated_cost"),
                    latency_ms=round((time.perf_counter() - started_at) * 1000, 2),
                    success=True,
                    request_id=_safe_string(context.get("request_id")),
                    app_version=_safe_string(context.get("app_version")),
                    platform=_safe_string(context.get("platform")),
                )
                return result
            except Exception as exc:
                await _safe_log_ai_request_async(
                    user_id,
                    provider=provider,
                    model=model,
                    endpoint=_safe_string(context.get("endpoint")) or endpoint or "ai_request",
                    latency_ms=round((time.perf_counter() - started_at) * 1000, 2),
                    success=False,
                    error_message=_safe_error_message(exc),
                    request_id=_safe_string(context.get("request_id")),
                    app_version=_safe_string(context.get("app_version")),
                    platform=_safe_string(context.get("platform")),
                )
                raise

        return async_wrapper  # type: ignore[return-value]

    return decorator


def log_subscription_event(
    user_id: str | None,
    event_name: str,
    *,
    plan_id: str | None = None,
    price: str | int | float | None = None,
    currency: str | None = None,
    billing_period: str | None = None,
    source_screen: str | None = None,
    experiment_variant: str | None = None,
    properties: Mapping[str, Any] | None = None,
) -> str:
    """Log one canonical subscription funnel event."""

    if event_name not in SUBSCRIPTION_FUNNEL_EVENTS:
        raise ValueError(f"Unsupported subscription event: {event_name}")

    payload = {
        "plan_id": plan_id,
        "price": price,
        "currency": currency,
        "billing_period": billing_period,
        "source_screen": source_screen,
        "experiment_variant": experiment_variant,
        **dict(properties or {}),
    }
    return log_backend_event(user_id, event_name, payload)


def log_stripe_webhook_event(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> list[str]:
    """
    Log canonical subscription analytics from a Stripe webhook event.

    Pass the verified Stripe event after signature validation. `user_id` may be
    supplied from your own customer lookup; otherwise this tries common metadata
    fields such as `firebase_uid` and `user_id`.
    """

    event_type = _stripe_value(stripe_event, "type")
    stripe_object = _stripe_object(stripe_event)
    event_names = STRIPE_WEBHOOK_EVENT_MAP.get(str(event_type), ())

    if event_type == "customer.subscription.updated":
        event_names = (_subscription_updated_event_name(stripe_object),)

    logged_event_ids: list[str] = []
    for event_name in event_names:
        if event_name is None:
            continue
        logged_event_ids.append(
            _log_stripe_subscription_event(
                event_name,
                stripe_event,
                stripe_object,
                user_id=user_id,
                experiment_variant=experiment_variant,
            )
        )
    return logged_event_ids


def log_stripe_checkout_completed(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> list[str]:
    stripe_object = _stripe_object(stripe_event)
    return [
        _log_stripe_subscription_event(
            event_name,
            stripe_event,
            stripe_object,
            user_id=user_id,
            experiment_variant=experiment_variant,
        )
        for event_name in ("checkout_completed", "purchase_completed")
    ]


def log_stripe_subscription_started(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> str:
    return _log_stripe_subscription_event(
        "subscription_started",
        stripe_event,
        _stripe_object(stripe_event),
        user_id=user_id,
        experiment_variant=experiment_variant,
    )


def log_stripe_subscription_renewed(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> str:
    return _log_stripe_subscription_event(
        "subscription_renewed",
        stripe_event,
        _stripe_object(stripe_event),
        user_id=user_id,
        experiment_variant=experiment_variant,
    )


def log_stripe_subscription_cancelled(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> str:
    return _log_stripe_subscription_event(
        "subscription_cancelled",
        stripe_event,
        _stripe_object(stripe_event),
        user_id=user_id,
        experiment_variant=experiment_variant,
    )


def log_stripe_subscription_expired(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> str:
    return _log_stripe_subscription_event(
        "subscription_expired",
        stripe_event,
        _stripe_object(stripe_event),
        user_id=user_id,
        experiment_variant=experiment_variant,
    )


def log_stripe_purchase_failed(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> str:
    return _log_stripe_subscription_event(
        "purchase_failed",
        stripe_event,
        _stripe_object(stripe_event),
        user_id=user_id,
        experiment_variant=experiment_variant,
    )


def log_stripe_refund_issued(
    stripe_event: Mapping[str, Any] | Any,
    *,
    user_id: str | None = None,
    experiment_variant: str | None = None,
) -> str:
    return _log_stripe_subscription_event(
        "refund_issued",
        stripe_event,
        _stripe_object(stripe_event),
        user_id=user_id,
        experiment_variant=experiment_variant,
    )


async def log_scan_quality_events(
    user_id: str | None,
    image_bytes: bytes,
    *,
    upload_success: bool,
    upload_failure_reason: str | None = None,
    rejected_reason: str | None = None,
    request_id: str | None = None,
    endpoint: str = "/scan",
    app_version: str | None = None,
    platform: str | None = None,
    face_analysis: Mapping[str, Any] | None = None,
    min_blur_score: float = 80.0,
    min_brightness_score: float = 18.0,
    max_brightness_score: float = 92.0,
    min_contrast_score: float = 12.0,
) -> dict[str, Any]:
    """
    Calculate and log scan image/face quality analytics.

    `face_analysis` should come from the scan pipeline's face detector and may
    include: face_detected, face_detection_confidence, landmark_confidence,
    face_box, face_occlusion_score, head_pose_yaw, head_pose_pitch,
    head_pose_roll.
    """

    metrics = calculate_scan_quality_metrics(image_bytes, face_analysis=face_analysis)
    resolved_rejected_reason = rejected_reason or _quality_rejected_reason(
        metrics,
        upload_success=upload_success,
        upload_failure_reason=upload_failure_reason,
        min_blur_score=min_blur_score,
        min_brightness_score=min_brightness_score,
        max_brightness_score=max_brightness_score,
        min_contrast_score=min_contrast_score,
    )

    payload = {
        **metrics,
        "upload_success": upload_success,
        "upload_failure_reason": upload_failure_reason,
        "rejected_reason": resolved_rejected_reason,
        "request_id": request_id,
        "endpoint": endpoint,
        "app_version": app_version,
        "platform": platform,
    }

    await _safe_log_backend_event_async(user_id, "image_quality_checked", payload)
    if resolved_rejected_reason:
        await _safe_log_backend_event_async(user_id, "image_quality_failed", payload)
    else:
        await _safe_log_backend_event_async(user_id, "image_quality_passed", payload)

    return payload


def calculate_scan_quality_metrics(
    image_bytes: bytes,
    *,
    face_analysis: Mapping[str, Any] | None = None,
) -> dict[str, Any]:
    """Calculate AIScend scan quality metrics from uploaded image bytes."""

    image_metrics = _calculate_image_metrics(image_bytes)
    face_metrics = _calculate_face_metrics(image_metrics, face_analysis or {})
    return {**image_metrics, **face_metrics}


def _calculate_image_metrics(image_bytes: bytes) -> dict[str, Any]:
    file_size_mb = round(len(image_bytes) / (1024 * 1024), 4)

    if Image is None or ImageStat is None:
        return {
            "blur_score": None,
            "brightness_score": None,
            "contrast_score": None,
            "image_width": None,
            "image_height": None,
            "file_size_mb": file_size_mb,
        }

    with Image.open(BytesIO(image_bytes)) as image:
        image = image.convert("RGB")
        image_width, image_height = image.size
        grayscale = image.convert("L")
        stat = ImageStat.Stat(grayscale)
        brightness_score = round((stat.mean[0] / 255) * 100, 2)
        contrast_score = round((stat.stddev[0] / 128) * 100, 2)
        blur_score = _blur_score(grayscale)

    return {
        "blur_score": blur_score,
        "brightness_score": brightness_score,
        "contrast_score": contrast_score,
        "image_width": image_width,
        "image_height": image_height,
        "file_size_mb": file_size_mb,
    }


def _calculate_face_metrics(image_metrics: Mapping[str, Any], face_analysis: Mapping[str, Any]) -> dict[str, Any]:
    image_width = image_metrics.get("image_width")
    image_height = image_metrics.get("image_height")
    face_box = face_analysis.get("face_box")

    return {
        "face_detected": bool(face_analysis.get("face_detected", False)),
        "face_detection_confidence": _rounded(face_analysis.get("face_detection_confidence")),
        "landmark_confidence": _rounded(face_analysis.get("landmark_confidence")),
        "face_centering_score": _rounded(
            face_analysis.get("face_centering_score")
            if face_analysis.get("face_centering_score") is not None
            else _face_centering_score(face_box, image_width, image_height)
        ),
        "face_occlusion_score": _rounded(face_analysis.get("face_occlusion_score")),
        "head_pose_yaw": _rounded(face_analysis.get("head_pose_yaw")),
        "head_pose_pitch": _rounded(face_analysis.get("head_pose_pitch")),
        "head_pose_roll": _rounded(face_analysis.get("head_pose_roll")),
    }


def _blur_score(grayscale_image: Any) -> float | None:
    if np is None:
        return None

    pixels = np.array(grayscale_image)
    if cv2 is not None:
        return round(float(cv2.Laplacian(pixels, cv2.CV_64F).var()), 2)

    gradient_y, gradient_x = np.gradient(pixels.astype(float))
    return round(float(np.var(gradient_x) + np.var(gradient_y)), 2)


def _face_centering_score(face_box: Any, image_width: Any, image_height: Any) -> float | None:
    if not face_box or not image_width or not image_height:
        return None

    try:
        if isinstance(face_box, Mapping):
            x = float(face_box["x"])
            y = float(face_box["y"])
            width = float(face_box["width"])
            height = float(face_box["height"])
        else:
            x, y, width, height = [float(value) for value in face_box]
    except Exception:
        return None

    face_center_x = x + width / 2
    face_center_y = y + height / 2
    image_center_x = float(image_width) / 2
    image_center_y = float(image_height) / 2
    max_distance = math.sqrt(image_center_x**2 + image_center_y**2)
    distance = math.sqrt((face_center_x - image_center_x) ** 2 + (face_center_y - image_center_y) ** 2)
    return max(0.0, round((1 - distance / max_distance) * 100, 2))


def _quality_rejected_reason(
    metrics: Mapping[str, Any],
    *,
    upload_success: bool,
    upload_failure_reason: str | None,
    min_blur_score: float,
    min_brightness_score: float,
    max_brightness_score: float,
    min_contrast_score: float,
) -> str | None:
    if not upload_success:
        return upload_failure_reason or "upload_failed"

    if metrics.get("face_detected") is False:
        return "face_not_detected"

    blur_score = metrics.get("blur_score")
    if blur_score is not None and float(blur_score) < min_blur_score:
        return "image_too_blurry"

    brightness_score = metrics.get("brightness_score")
    if brightness_score is not None and float(brightness_score) < min_brightness_score:
        return "image_too_dark"

    if brightness_score is not None and float(brightness_score) > max_brightness_score:
        return "image_too_bright"

    contrast_score = metrics.get("contrast_score")
    if contrast_score is not None and float(contrast_score) < min_contrast_score:
        return "image_low_contrast"

    return None


async def _log_backend_event_async(
    user_id: str | None,
    event_name: str,
    properties: Mapping[str, Any] | None = None,
) -> str:
    return await _run_sync(log_backend_event, user_id, event_name, properties)


async def _safe_log_backend_event_async(
    user_id: str | None,
    event_name: str,
    properties: Mapping[str, Any] | None = None,
) -> str | None:
    try:
        return await _log_backend_event_async(user_id, event_name, properties)
    except Exception as exc:  # pragma: no cover
        print(f"AIScend analytics logging failed for {event_name}: {_safe_error_message(exc)}")
        return None


async def _safe_log_ai_request_async(
    user_id: str | None,
    **kwargs: Any,
) -> str | None:
    try:
        return await _run_sync(log_ai_request, user_id, **kwargs)
    except Exception as exc:  # pragma: no cover
        print(f"AIScend AI cost logging failed: {_safe_error_message(exc)}")
        return None


async def _run_sync(func: Callable[..., R], *args: Any, **kwargs: Any) -> R:
    loop = asyncio.get_running_loop()
    return await loop.run_in_executor(None, lambda: func(*args, **kwargs))


async def _safe_run_sync(func: Callable[..., R], *args: Any, **kwargs: Any) -> R | None:
    try:
        return await _run_sync(func, *args, **kwargs)
    except Exception as exc:  # pragma: no cover
        print(f"AIScend analytics task failed: {_safe_error_message(exc)}")
        return None


def _update_endpoint_metrics(*, endpoint: str, status_code: int, latency_ms: float, failed: bool) -> None:
    db = _firestore_client()
    document_id = _safe_document_id(endpoint)
    increment = _firestore_increment()
    data = {
        "endpoint": endpoint,
        "request_count": increment(1),
        "total_latency_ms": increment(latency_ms),
        "failure_count": increment(1 if failed else 0),
        "last_status_code": status_code,
        "last_latency_ms": latency_ms,
        "updated_at": _firestore_server_timestamp(),
    }
    db.collection(ANALYTICS_ENDPOINT_METRICS_COLLECTION).document(document_id).set(data, merge=True)


def _update_ai_daily_aggregate(payload: Mapping[str, Any]) -> None:
    db = _firestore_client()
    increment = _firestore_increment()
    today = datetime.now(UTC).date().isoformat()
    cost = _non_negative_float(payload.get("estimated_cost"))
    input_tokens = _non_negative_int(payload.get("input_tokens"))
    output_tokens = _non_negative_int(payload.get("output_tokens"))
    image_count = _non_negative_int(payload.get("image_count"))
    latency_ms = _non_negative_float(payload.get("latency_ms"))
    success = bool(payload.get("success", True))
    endpoint = _safe_string(payload.get("endpoint")) or "unknown"
    user_id = _safe_string(payload.get("user_id"))
    is_scan_request = _is_scan_ai_request(endpoint, payload.get("scan_id"))
    is_best_version_request = _is_best_version_ai_request(endpoint)

    aggregate = {
        "date": today,
        "total_ai_cost_today": increment(cost),
        "total_ai_requests": increment(1),
        "failed_ai_requests": increment(0 if success else 1),
        "input_tokens": increment(input_tokens),
        "output_tokens": increment(output_tokens),
        "image_count": increment(image_count),
        "total_latency_ms": increment(latency_ms),
        "scan_ai_requests": increment(1 if is_scan_request else 0),
        "scan_ai_cost": increment(cost if is_scan_request else 0),
        "best_version_ai_requests": increment(1 if is_best_version_request else 0),
        "best_version_ai_cost": increment(cost if is_best_version_request else 0),
        "updated_at": _firestore_server_timestamp(),
    }
    db.collection(AI_DAILY_AGGREGATES_COLLECTION).document(today).set(aggregate, merge=True)

    if not user_id:
        return

    user_document_id = _safe_document_id(user_id)
    user_payload = {
        "date": today,
        "user_id": user_id,
        "total_ai_cost": increment(cost),
        "request_count": increment(1),
        "failed_ai_requests": increment(0 if success else 1),
        "input_tokens": increment(input_tokens),
        "output_tokens": increment(output_tokens),
        "image_count": increment(image_count),
        "last_endpoint": endpoint,
        "updated_at": _firestore_server_timestamp(),
    }
    (
        db.collection(AI_DAILY_AGGREGATES_COLLECTION)
        .document(today)
        .collection("users")
        .document(user_document_id)
        .set(user_payload, merge=True)
    )


def _ai_usage_payload(
    result: Any,
    kwargs: Mapping[str, Any],
    usage_getter: Callable[[Any], Mapping[str, Any] | None] | None,
) -> dict[str, Any]:
    usage = usage_getter(result) if usage_getter is not None else None
    payload = dict(usage or {})

    if isinstance(result, Mapping):
        source = result.get("usage") if isinstance(result.get("usage"), Mapping) else result
        payload.update({key: value for key, value in source.items() if key not in payload})
    else:
        usage_attr = getattr(result, "usage", None)
        if usage_attr is not None:
            for key in ("input_tokens", "output_tokens", "image_count", "estimated_cost", "model", "scan_id"):
                value = getattr(usage_attr, key, None)
                if value is not None and key not in payload:
                    payload[key] = value

    for key in ("input_tokens", "output_tokens", "image_count", "estimated_cost", "model", "scan_id"):
        if key not in payload and kwargs.get(key) is not None:
            payload[key] = kwargs[key]

    return payload


def _is_scan_ai_request(endpoint: str, scan_id: Any) -> bool:
    normalized_endpoint = endpoint.lower().replace("_", "-")
    return bool(scan_id) or "scan" in normalized_endpoint


def _is_best_version_ai_request(endpoint: str) -> bool:
    normalized_endpoint = endpoint.lower().replace("_", "-")
    return "best-version" in normalized_endpoint or "bestversion" in normalized_endpoint


def _log_stripe_subscription_event(
    event_name: str,
    stripe_event: Mapping[str, Any] | Any,
    stripe_object: Mapping[str, Any] | Any,
    *,
    user_id: str | None,
    experiment_variant: str | None,
) -> str:
    details = _stripe_subscription_details(stripe_event, stripe_object)
    resolved_user_id = user_id or details.pop("user_id", None)
    return log_subscription_event(
        resolved_user_id,
        event_name,
        plan_id=details.pop("plan_id", None),
        price=details.pop("price", None),
        currency=details.pop("currency", None),
        billing_period=details.pop("billing_period", None),
        source_screen="stripe_webhook",
        experiment_variant=experiment_variant or details.pop("experiment_variant", None),
        properties={
            **details,
            "stripe_event_type": _stripe_value(stripe_event, "type"),
            "stripe_event_id": _stripe_value(stripe_event, "id"),
        },
    )


def _stripe_subscription_details(
    stripe_event: Mapping[str, Any] | Any,
    stripe_object: Mapping[str, Any] | Any,
) -> dict[str, Any]:
    metadata = _stripe_metadata(stripe_object)
    price_info = _stripe_price_info(stripe_object)
    amount = (
        _stripe_value(stripe_object, "amount_total")
        or _stripe_value(stripe_object, "amount_paid")
        or _stripe_value(stripe_object, "amount_due")
        or _stripe_value(stripe_object, "amount_refunded")
        or _stripe_value(stripe_object, "amount")
        or price_info.get("price")
    )

    return {
        "user_id": metadata.get("firebase_uid") or metadata.get("user_id") or metadata.get("uid"),
        "plan_id": metadata.get("plan_id") or price_info.get("plan_id") or _stripe_value(stripe_object, "price_id"),
        "price": _stripe_amount_to_decimal_string(amount),
        "currency": (_stripe_value(stripe_object, "currency") or price_info.get("currency") or metadata.get("currency")),
        "billing_period": (
            metadata.get("billing_period")
            or price_info.get("billing_period")
            or _stripe_value(stripe_object, "interval")
        ),
        "experiment_variant": metadata.get("experiment_variant"),
        "stripe_customer_id": _stripe_value(stripe_object, "customer"),
        "stripe_subscription_id": _stripe_value(stripe_object, "subscription") or _stripe_value(stripe_object, "id"),
        "stripe_invoice_id": _stripe_value(stripe_object, "invoice"),
        "stripe_checkout_session_id": _stripe_value(stripe_object, "id")
        if _stripe_value(stripe_event, "type") == "checkout.session.completed"
        else None,
        "cancel_at_period_end": _stripe_value(stripe_object, "cancel_at_period_end"),
        "canceled_at": _stripe_value(stripe_object, "canceled_at"),
        "current_period_end": _stripe_value(stripe_object, "current_period_end"),
        "failure_reason": _stripe_value(stripe_object, "failure_message")
        or _stripe_value(stripe_object, "last_payment_error"),
    }


def _subscription_updated_event_name(stripe_object: Mapping[str, Any] | Any) -> str:
    status = str(_stripe_value(stripe_object, "status") or "")
    cancel_at_period_end = bool(_stripe_value(stripe_object, "cancel_at_period_end"))
    canceled_at = _stripe_value(stripe_object, "canceled_at")

    if status in {"canceled", "cancelled"} or cancel_at_period_end or canceled_at:
        return "subscription_cancelled"
    if status in {"incomplete_expired", "unpaid", "past_due"}:
        return "subscription_expired"
    return "subscription_renewed"


def _stripe_object(stripe_event: Mapping[str, Any] | Any) -> Mapping[str, Any] | Any:
    data = _stripe_value(stripe_event, "data")
    return _stripe_value(data, "object") or {}


def _stripe_metadata(stripe_object: Mapping[str, Any] | Any) -> dict[str, Any]:
    metadata = _stripe_value(stripe_object, "metadata") or {}
    return dict(metadata) if isinstance(metadata, Mapping) else {}


def _stripe_price_info(stripe_object: Mapping[str, Any] | Any) -> dict[str, Any]:
    lines = _stripe_value(stripe_object, "lines")
    data = _stripe_value(lines, "data")
    first_line = data[0] if isinstance(data, list) and data else None
    price = _stripe_value(first_line, "price") or _stripe_value(stripe_object, "price") or {}
    recurring = _stripe_value(price, "recurring") or {}
    unit_amount = _stripe_value(price, "unit_amount") or _stripe_value(price, "unit_amount_decimal")

    return {
        "plan_id": _stripe_value(price, "id") or _stripe_value(_stripe_value(price, "product"), "id"),
        "price": unit_amount,
        "currency": _stripe_value(price, "currency"),
        "billing_period": _stripe_value(recurring, "interval"),
    }


def _stripe_value(source: Mapping[str, Any] | Any, key: str) -> Any:
    if source is None:
        return None
    if isinstance(source, Mapping):
        return source.get(key)
    return getattr(source, key, None)


def _stripe_amount_to_decimal_string(value: Any) -> str | None:
    if value is None:
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return _safe_string(value)

    if number.is_integer():
        return f"{number / 100:.2f}"
    return str(number)


def _firestore_client() -> Any:
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore
    except Exception as exc:  # pragma: no cover
        raise RuntimeError("firebase-admin is required for backend analytics logging") from exc

    try:
        firebase_admin.get_app()
    except ValueError:
        firebase_admin.initialize_app(credentials.ApplicationDefault())

    return firestore.client()


def _firestore_server_timestamp() -> Any:
    try:
        from firebase_admin import firestore

        return getattr(firestore, "SERVER_TIMESTAMP", datetime.now(UTC).isoformat())
    except Exception:  # pragma: no cover
        return datetime.now(UTC).isoformat()


def _firestore_increment() -> Callable[[float], Any]:
    try:
        from google.cloud.firestore_v1 import Increment

        return Increment
    except Exception:  # pragma: no cover
        return lambda value: value


def _request_context(request: Request | None, endpoint_path: str | None) -> dict[str, Any]:
    if request is None:
        return {"endpoint": endpoint_path}

    return {
        "request_id": getattr(request.state, "request_id", None) or request.headers.get(REQUEST_ID_HEADER),
        "endpoint": endpoint_path or request.url.path,
        "app_version": request.headers.get(APP_VERSION_HEADER),
        "platform": request.headers.get(PLATFORM_HEADER),
    }


def _find_request(args: tuple[Any, ...], kwargs: Mapping[str, Any]) -> Request | None:
    for value in list(args) + list(kwargs.values()):
        if _looks_like_request(value):
            return value
    return None


def _looks_like_request(value: Any) -> bool:
    return hasattr(value, "headers") and hasattr(value, "url") and hasattr(value, "state")


def _extract_user_id(request: Request | None) -> str | None:
    if request is None:
        return None

    state_user_id = getattr(request.state, "user_id", None)
    if state_user_id:
        return str(state_user_id)

    user = getattr(request.state, "user", None)
    for attr in ("uid", "user_id", "id"):
        value = getattr(user, attr, None)
        if value:
            return str(value)

    return request.headers.get("x-user-id")


def _sanitize_properties(properties: Mapping[str, Any]) -> dict[str, Any]:
    sanitized: dict[str, Any] = {}
    for key, value in properties.items():
        normalized_key = _normalize_property_key(str(key))
        if value is None or _blocked_property_key(normalized_key):
            continue
        sanitized[normalized_key] = _sanitize_value(value)
    return sanitized


def _sanitize_value(value: Any) -> Any:
    if isinstance(value, (bool, int, float)):
        return value
    if isinstance(value, datetime):
        return value.isoformat()
    if isinstance(value, Mapping):
        return _sanitize_properties(value)
    if isinstance(value, (list, tuple)):
        return [_sanitize_value(item) for item in value[:25]]
    return _safe_string(str(value), max_length=500)


def _ai_price_env(provider: str, model: str, metric: str, fallback: float) -> float:
    env_key = f"AISCEND_AI_PRICE_{provider}_{model}_{metric}".upper()
    env_key = "".join(character if character.isalnum() else "_" for character in env_key)
    try:
        return float(os.getenv(env_key, ""))
    except ValueError:
        return float(fallback)


def _normalize_ai_dimension(value: str) -> str:
    return _normalize_event_name(value) or "unknown"


def _normalize_model_key(value: str) -> str:
    return (_safe_string(value) or "unknown").strip().lower()


def _non_negative_int(value: Any) -> int:
    number = _non_negative_float(value)
    return int(number)


def _non_negative_float(value: Any) -> float:
    if value is None:
        return 0.0
    try:
        return max(0.0, float(value))
    except (TypeError, ValueError):
        return 0.0


def _normalize_event_name(value: str) -> str:
    normalized = "".join(character if character.isalnum() or character == "_" else "_" for character in value.lower())
    normalized = "_".join(part for part in normalized.split("_") if part)
    return (normalized or "backend_event")[:80]


def _normalize_property_key(value: str) -> str:
    normalized = "".join(character if character.isalnum() or character == "_" else "_" for character in value.lower())
    normalized = "_".join(part for part in normalized.split("_") if part)
    return (normalized or "property")[:80]


def _blocked_property_key(key: str) -> bool:
    blocked_fragments = (
        "email",
        "phone",
        "password",
        "token",
        "secret",
        "api_key",
        "authorization",
        "image_url",
        "selfie_url",
        "face_image",
    )
    return any(fragment in key for fragment in blocked_fragments)


def _safe_string(value: Any, max_length: int = 250) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    return text[:max_length]


def _safe_error_message(exc: Exception) -> str:
    return _safe_string(type(exc).__name__ + ": " + str(exc), max_length=500) or type(exc).__name__


def _safe_document_id(value: str) -> str:
    normalized = _normalize_property_key(value.strip("/") or "root")
    return normalized.replace("/", "_")[:120]


def _rounded(value: Any, digits: int = 4) -> float | None:
    if value is None:
        return None
    try:
        return round(float(value), digits)
    except Exception:
        return None
