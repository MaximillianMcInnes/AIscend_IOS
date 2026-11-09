from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def _function_body(source: str, name: str, next_name: str) -> str:
    start = source.index(f"function {name}")
    end = source.index(f"function {next_name}", start)
    return source[start:end]


def test_user_entitlement_aliases_are_server_authoritative() -> None:
    rules = (ROOT / "database_rules.md").read_text()
    guard = _function_body(rules, "planImmutable", "referralsCountImmutable")

    assert "affectedKeys().hasAny" in guard
    for field in (
        "plan",
        "subscription",
        "tier",
        "subscriptionStatus",
        "premiumUntil",
        "premiumExpiresAt",
        "subscriptionExpiresAt",
        "expiresAt",
        "expirationDate",
        "lifetimePremium",
        "isPremium",
        "premium",
        "paid",
        "hasPremium",
        "premiumProductID",
        "premiumTransactionID",
        "premiumOriginalTransactionID",
    ):
        assert f"'{field}'" in guard

    users_rule = rules[rules.index("match /Users/{uid}") :]
    assert "allow read: if signedIn() && request.auth.uid == uid;" in users_rule
    assert "&& planImmutable()" in users_rule
    assert "allow create: if validFreeUserCreate(uid);" in users_rule


def test_skin_scan_history_has_an_explicit_owner_rule() -> None:
    rules = (ROOT / "database_rules.md").read_text()
    users_rule = rules[rules.index("match /Users/{uid}") :]
    skin_rule = users_rule[
        users_rule.index("match /skinScans/{scanId}") :
        users_rule.index("match /profile/{doc}")
    ]

    assert "allow read: if signedIn() && request.auth.uid == uid;" in skin_rule
    assert "allow create: if validSkinScanWrite(uid, scanId);" in skin_rule
    assert "request.resource.data.createdAt == resource.data.createdAt" in skin_rule


def test_legacy_entitlement_manager_cannot_write_firestore_entitlements() -> None:
    source = (
        ROOT / "AIscend/Core/Monetization/EntitlementManager.swift"
    ).read_text()

    assert "Compatibility mirror only" in source
    assert "syncEntitlementToFirestore" not in source
    assert "setData(" not in source
