from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def test_mog_battle_uploads_are_owner_scoped_and_validated():
    rules = (ROOT / "Imagestore_rules.md").read_text()

    assert "match /users/{uid}/mog-battle/{filename}" in rules
    assert "request.resource.contentType == 'image/jpeg'" in rules
    assert "request.resource.size <= 5 * 1024 * 1024" in rules
    assert "request.resource.metadata.uid == uid" in rules
    assert "request.resource.metadata.kind in ['image-1', 'image-2']" in rules
    assert "allow get: if isOwner(uid)" in rules
    assert "allow list: if false" in rules
