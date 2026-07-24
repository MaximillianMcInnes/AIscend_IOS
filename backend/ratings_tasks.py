"""Celery jobs for cached rankings and delayed deletion completion."""

from datetime import UTC, datetime

from backend.ratings_service import RatingsService
from backend.scan_jobs import celery_app

celery_app.conf.beat_schedule.update({
    "ratings-global-snapshot-hourly": {"task": "backend.ratings_tasks.rebuild_rating_leaderboards", "schedule": 3600.0},
    "ratings-deletion-cleanup-daily": {"task": "backend.ratings_tasks.cleanup_deleted_rating_assets", "schedule": 86400.0},
})


@celery_app.task(name="backend.ratings_tasks.rebuild_rating_leaderboards")
def rebuild_rating_leaderboards() -> dict:
    return RatingsService().rebuild_leaderboards()


@celery_app.task(name="backend.ratings_tasks.cleanup_deleted_rating_assets")
def cleanup_deleted_rating_assets() -> dict:
    service = RatingsService()
    deleted = 0
    for status in ("deleted", "rejected"):
        for snapshot in service.db.collection("ratingSubmissions").where("status", "==", status).stream():
            data = snapshot.to_dict() or {}
            if status == "rejected" and data.get("updatedAt") and (datetime.now(UTC) - data["updatedAt"]).days < 7:
                continue
            for key in ("originalImageStoragePath", "processedImageStoragePath", "thumbnailStoragePath", "moderationImageStoragePath"):
                service._delete_blob(data.get(key))
            snapshot.reference.set({"assetsDeletedAt": datetime.now(UTC)}, merge=True)
            deleted += 1
    return {"submissionsChecked": deleted}
