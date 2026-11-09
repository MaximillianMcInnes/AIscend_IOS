import asyncio

import pytest
from fastapi import HTTPException

from backend import scan_jobs
from backend.scan_jobs import _distinct_faces, _photo_rejection, _rejected_photos


def test_same_face_found_twice_counts_as_one():
    # Profile cascade hit plus the mirrored-search hit on the same face.
    boxes = [(100.0, 80.0, 200.0, 200.0), (110.0, 90.0, 190.0, 195.0)]
    assert len(_distinct_faces(boxes)) == 1


def test_tiny_background_detection_is_ignored():
    boxes = [(100.0, 80.0, 300.0, 300.0), (900.0, 40.0, 60.0, 60.0)]
    assert _distinct_faces(boxes) == [(100.0, 80.0, 300.0, 300.0)]


def test_two_real_faces_stay_separate():
    boxes = [(50.0, 80.0, 250.0, 250.0), (500.0, 90.0, 240.0, 240.0)]
    assert len(_distinct_faces(boxes)) == 2


def test_no_boxes_means_no_face():
    assert _distinct_faces([]) == []


def test_photo_rejection_names_the_photo():
    exc = _photo_rejection("side", "no_face")
    assert exc.status_code == 400
    photos = _rejected_photos(exc)
    assert photos == [
        {
            "photo": "side",
            "reason": "no_face",
            "message": scan_jobs.PHOTO_REJECTION_MESSAGES["no_face_side"],
        }
    ]


def test_generic_http_errors_are_not_photo_rejections():
    assert _rejected_photos(HTTPException(500, "Face detector is unavailable on the scan server.")) is None


class _FakeRedis:
    def __init__(self, members):
        self.members = set(members)

    async def sismember(self, _key, value):
        return value in self.members


def _image(kind, sha):
    return scan_jobs.ValidatedImage(
        kind=kind,
        source_path=f"users/u/uploads/{kind}_x.jpg",
        sanitized_bytes=b"",
        sha256=sha,
        width=1000,
        height=1000,
        content_type="image/jpeg",
        face_count=1,
        face_area_ratio=0.2,
    )


def test_duplicate_check_only_flags_previously_completed_photos():
    redis = _FakeRedis({"used-side"})
    rejections = asyncio.run(
        scan_jobs._duplicate_image_rejections(redis, "u", [_image("front", "new-front"), _image("side", "used-side")])
    )
    assert [item["photo"] for item in rejections] == ["side"]
    assert rejections[0]["reason"] == "duplicate"


@pytest.mark.parametrize("reason", sorted({key.removesuffix("_front").removesuffix("_side") for key in scan_jobs.PHOTO_REJECTION_MESSAGES}))
def test_every_reason_has_a_message_for_both_photos(reason):
    for kind in ("front", "side"):
        item = scan_jobs._photo_rejection_item(kind, reason)
        assert kind in item["message"]
