"""FastAPI app entrypoint for AIScend backend routes."""

from __future__ import annotations

from fastapi import FastAPI

from backend.scan_jobs import router as scan_router
from backend.ratings_api import router as ratings_router
from backend.voice_api import router as voice_router
from backend.growth_social_api import router as growth_social_router
from backend.feature_board_api import router as feature_board_router
from backend.revenuecat_webhook import router as revenuecat_router
import backend.ratings_tasks  # noqa: F401 - registers Celery Beat jobs

try:
    from backend.admin_analytics import router as admin_analytics_router
except Exception:  # pragma: no cover
    admin_analytics_router = None

app = FastAPI(title="AIScend API")
app.include_router(scan_router)
app.include_router(ratings_router)
app.include_router(voice_router)
app.include_router(growth_social_router)
app.include_router(feature_board_router)
app.include_router(revenuecat_router)

if admin_analytics_router is not None:
    app.include_router(admin_analytics_router)
