from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def feedback_rule_block() -> str:
    rules = (ROOT / "database_rules.md").read_text()
    start = rules.index("match /feedback/{feedbackId}")
    return rules[start : rules.index("match /profile/{doc}", start)]


def feedback_validator_block() -> str:
    rules = (ROOT / "database_rules.md").read_text()
    start = rules.index("function validAppFeedbackCreate(uid)")
    return rules[start : rules.index("function isLegacyEmailOwnerExisting()", start)]


def test_feedback_subcollection_is_owner_scoped_and_append_only():
    block = feedback_rule_block()
    assert "request.auth.uid == uid" in block
    assert "allow create: if validAppFeedbackCreate(uid);" in block
    assert "allow update, delete: if false;" in block


def test_feedback_validator_rejects_cross_account_and_unexpected_fields():
    rule = feedback_rule_block()
    validator = feedback_validator_block()
    assert "request.auth.uid == uid" in rule
    assert "onlyIncoming([" in validator
    assert "'schemaVersion'" in validator
    assert "request.resource.data.schemaVersion == 1" in validator


def test_feedback_validator_rejects_unknown_fields_and_bounds_payload():
    block = feedback_validator_block()
    assert "onlyIncoming([" in block
    assert "request.resource.data.score >= 1" in block
    assert "request.resource.data.score <= 5" in block
    assert "request.resource.data.message.size() <= 1000" in block
    assert "request.resource.data.message.size() >= 10" in block
    assert "request.resource.data.serverCreatedAt == request.time" in block
    assert "request.resource.data.source == 'meaningful_action'" in block


def test_low_feedback_requires_both_category_and_message():
    block = feedback_validator_block()
    assert "request.resource.data.score >= 4" in block
    assert "hasIncoming('category')" in block
    assert "hasIncoming('message')" in block


def test_feedback_diagnostics_have_strict_types_and_lengths():
    block = feedback_validator_block()
    assert "request.resource.data.appVersion.size() <= 40" in block
    assert "request.resource.data.appBuild.size() <= 40" in block
    assert "request.resource.data.operatingSystemVersion.size() <= 160" in block
    assert "request.resource.data.localeIdentifier.size() <= 100" in block
    assert "request.resource.data.clientCreatedAt is timestamp" in block
