//
//  EntitlementManager.swift
//  AIscend
//

import Foundation
import StoreKit

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class EntitlementManager: ObservableObject {
    static let shared = EntitlementManager()

    @Published private(set) var snapshot: EntitlementSnapshot
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastErrorMessage: String?

    var currentEntitlement: UserEntitlement { snapshot.entitlement }
    var currentPlan: SubscriptionPlan { snapshot.plan }
    var isPremium: Bool { snapshot.entitlement == .premium }

    private let cacheKey = "aiscend.entitlement.cache.v1"

    private init() {
        snapshot = Self.loadCachedSnapshot(key: cacheKey) ?? .free
        AnalyticsManager.updateEntitlementProperties(entitlement: snapshot.entitlement, plan: snapshot.plan)
    }

    func refreshEntitlementFromFirestore(userID: String? = nil) async {
        isRefreshing = true
        defer { isRefreshing = false }

        guard let uid = resolvedUserID(userID) else {
            apply(Self.loadCachedSnapshot(key: cacheKey) ?? .free)
            return
        }

        #if canImport(FirebaseFirestore)
        do {
            let document = try await getDocument(
                Firestore.firestore().collection("Users").document(uid),
                source: .server
            )
            let data = document.data() ?? [:]
            let refreshed = entitlementSnapshot(from: data)
            apply(refreshed)
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = error.localizedDescription
            apply(Self.loadCachedSnapshot(key: cacheKey) ?? snapshot)
        }
        #else
        _ = uid
        apply(Self.loadCachedSnapshot(key: cacheKey) ?? snapshot)
        #endif
    }

    func updateEntitlementAfterPurchase(productID: StoreProductID, transaction: StoreKit.Transaction? = nil) async {
        let now = Date()
        let entitlement: UserEntitlement = productID == .singleReport ? .free : .premium
        let status: SubscriptionLifecycleStatus = productID == .singleReport ? .unknown : .active
        let updated = EntitlementSnapshot(
            entitlement: entitlement,
            plan: productID.plan,
            premiumUntil: transaction?.expirationDate,
            subscriptionStatus: status,
            updatedAt: now
        )

        apply(updated)
        await syncEntitlementToFirestore(source: "storekit", transaction: transaction)
    }

    func syncEntitlementToFirestore(
        userID: String? = nil,
        source: String = "storekit",
        transaction: StoreKit.Transaction? = nil
    ) async {
        guard let uid = resolvedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        var data: [String: Any] = [
            "subscription": snapshot.entitlement.rawValue,
            "plan": snapshot.plan == .none ? NSNull() : snapshot.plan.rawValue,
            "entitlementSource": source,
            "subscriptionStatus": snapshot.subscriptionStatus.rawValue,
            "updatedAt": FieldValue.serverTimestamp()
        ]

        if let premiumUntil = snapshot.premiumUntil {
            data["premiumUntil"] = Timestamp(date: premiumUntil)
        } else {
            data["premiumUntil"] = NSNull()
        }

        if let transaction {
            data["lastPurchaseAt"] = Timestamp(date: transaction.purchaseDate)
            data["premiumProductID"] = transaction.productID
            data["premiumTransactionID"] = String(transaction.id)
            data["premiumOriginalTransactionID"] = String(transaction.originalID)
        } else if snapshot.entitlement == .premium {
            data["lastPurchaseAt"] = FieldValue.serverTimestamp()
        }

        do {
            try await setData(data, on: Firestore.firestore().collection("Users").document(uid), merge: true)
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = error.localizedDescription
        }
        #else
        _ = uid
        _ = source
        _ = transaction
        #endif
    }

    func requirePremium(placement: PaywallPlacement) async -> Bool {
        if isPremium || PremiumAccessManager.shared.isPremium {
            AnalyticsManager.log(.premiumFeatureUnlocked, parameters: AnalyticsManager.commonPaywallParameters(placement: placement))
            return true
        }

        return false
    }

    private func apply(_ next: EntitlementSnapshot) {
        snapshot = next
        cache(next)
        AnalyticsManager.updateEntitlementProperties(entitlement: next.entitlement, plan: next.plan)
    }

    private func entitlementSnapshot(from data: [String: Any]) -> EntitlementSnapshot {
        let subscription = stringValue(["subscription", "tier", "plan"], in: data)?.lowercased()
        let planValue = stringValue(["plan"], in: data)?.lowercased()
        let statusValue = stringValue(["subscriptionStatus"], in: data)?.lowercased()
        let premiumUntil = dateValue(["premiumUntil", "premiumExpiresAt", "subscriptionExpiresAt"], in: data)
        let now = Date()
        let hasActiveDate = premiumUntil.map { $0 > now } ?? false
        let entitlement: UserEntitlement = subscription == "premium" || hasActiveDate ? .premium : .free

        return EntitlementSnapshot(
            entitlement: entitlement,
            plan: SubscriptionPlan(rawValue: planValue ?? "") ?? .none,
            premiumUntil: premiumUntil,
            subscriptionStatus: SubscriptionLifecycleStatus(rawValue: statusValue ?? "") ?? .unknown,
            updatedAt: dateValue(["updatedAt"], in: data) ?? now
        )
    }

    private func resolvedUserID(_ explicit: String?) -> String? {
        let explicitTrimmed = explicit?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let explicitTrimmed, !explicitTrimmed.isEmpty {
            return explicitTrimmed
        }

        #if canImport(FirebaseAuth)
        return Auth.auth().currentUser?.uid
        #else
        return nil
        #endif
    }

    private func cache(_ snapshot: EntitlementSnapshot) {
        do {
            let data = try JSONEncoder().encode(snapshot)
            UserDefaults.standard.set(data, forKey: cacheKey)
        } catch {
            #if DEBUG
            print("AIScend entitlement cache failed:", error.localizedDescription)
            #endif
        }
    }

    private static func loadCachedSnapshot(key: String) -> EntitlementSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return nil
        }
        return try? JSONDecoder().decode(EntitlementSnapshot.self, from: data)
    }

    private func stringValue(_ keys: [String], in data: [String: Any]) -> String? {
        for key in keys {
            if let value = data[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }
        return nil
    }

    private func dateValue(_ keys: [String], in data: [String: Any]) -> Date? {
        for key in keys {
            if let date = data[key] as? Date {
                return date
            }

            #if canImport(FirebaseFirestore)
            if let timestamp = data[key] as? Timestamp {
                return timestamp.dateValue()
            }
            #endif

            if let timeInterval = data[key] as? TimeInterval {
                return Date(timeIntervalSince1970: timeInterval)
            }
        }
        return nil
    }
}

#if canImport(FirebaseFirestore)
private extension EntitlementManager {
    func getDocument(_ reference: DocumentReference, source: FirestoreSource) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument(source: source) { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendEntitlement", code: -1))
                }
            }
        }
    }

    func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
#endif
