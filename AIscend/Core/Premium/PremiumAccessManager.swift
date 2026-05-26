//
//  PremiumAccessManager.swift
//  AIscend
//

import Foundation
import Observation
import StoreKit
import UIKit

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class PremiumAccessManager: ObservableObject {
    static let shared = PremiumAccessManager()

    @Published private(set) var isPremium = false
    @Published private(set) var subscriptionStatus: AIScendSubscriptionStatus = .free
    @Published private(set) var premiumProductID: String?
    @Published private(set) var premiumExpiresAt: Date?
    @Published private(set) var premiumTransactionID: String?
    @Published private(set) var premiumOriginalTransactionID: String?
    @Published private(set) var premiumLastVerifiedAt: Date?
    @Published private(set) var scansLeft: Int?
    @Published private(set) var monthlyChatsLeft: Int?
    @Published private(set) var products: [Product] = []
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var isSyncing = false

    private let productIDs: [String]
    private var entitlementListenerTask: Task<Void, Never>?
    private var syncedUserID: String?
    private var syncedEmail: String?
    private var backendVerifiedTransactionIDs: Set<String> = []

    private init() {
        productIDs = Self.configuredProductIDs
    }

    deinit {
        entitlementListenerTask?.cancel()
    }

    func start(userID: String?, email: String?) async {
        syncedUserID = normalizedUserID(userID)
        syncedEmail = normalizedEmail(email)
        startListeningForTransactionsIfNeeded()
        await loadProducts()
        await refreshPremiumStateFromFirestore()
    }

    func refresh(userID: String?, email: String?) async {
        syncedUserID = normalizedUserID(userID)
        syncedEmail = normalizedEmail(email)
        await refreshPremiumStateFromFirestore()
    }

    func purchase(productID: String) async -> Bool {
        logPurchaseStage("purchase_started", productID: productID)

        let normalizedProductID = productID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedProductID.isEmpty else {
            return false
        }

        if products.isEmpty {
            await loadProducts()
        }

        guard let product = products.first(where: { $0.id == normalizedProductID }) else {
            lastErrorMessage = "This Premium product is not available yet."
            return false
        }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    logPurchaseStage("purchase_success_verified", transaction: transaction)
                    return await verifyDeliverAndFinish(transaction, signedTransactionInfo: verification.jwsRepresentation)
                case .unverified(_, let error):
                    logPurchaseStage("purchase_unverified", productID: normalizedProductID, error: error)
                    lastErrorMessage = "Purchase could not be verified by Apple. Please try again."
                    return false
                }
            case .userCancelled:
                logPurchaseStage("purchase_cancelled", productID: normalizedProductID)
                lastErrorMessage = nil
                return false
            case .pending:
                logPurchaseStage("purchase_pending", productID: normalizedProductID)
                lastErrorMessage = "Purchase pending approval. Premium will unlock once Apple approves it."
                return false
            @unknown default:
                return false
            }
        } catch {
            lastErrorMessage = error.localizedDescription
            logPurchaseStage("backend_verify_failed", productID: normalizedProductID, error: error)
            return false
        }
    }

    func restorePurchases() async -> Bool {
        do {
            try await AppStore.sync()
            var backendPremium = false
            var backendPremiumTransaction: StoreKit.Transaction?

            for await result in StoreKit.Transaction.currentEntitlements {
                switch result {
                case .verified(let transaction):
                    guard isActivePremiumTransaction(transaction) else {
                        continue
                    }

                    do {
                        let verifiedPremium = try await verifyAppleTransactionWithBackend(
                            transaction: transaction,
                            signedTransactionInfo: result.jwsRepresentation
                        )
                        if verifiedPremium {
                            backendPremium = true
                            backendPremiumTransaction = backendPremiumTransaction ?? transaction
                        }
                    } catch {
                        logPurchaseStage("backend_verify_failed", transaction: transaction, error: error)
                        lastErrorMessage = "Purchase received but premium could not be verified. Please try Restore Purchases or contact support."
                    }
                case .unverified(_, let error):
                    logPurchaseStage("purchase_unverified", error: error)
                }
            }

            if backendPremium {
                logPurchaseStage("premium_state_refresh_started")
                await refreshPremiumStateFromFirestore(backendPremiumTransaction: backendPremiumTransaction)
            } else {
                await refreshPremiumStateFromFirestore()
            }

            return isPremium
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    func canStartScan() -> Bool {
        if isPremium {
            return true
        }

        guard let scansLeft else {
            return true
        }

        return scansLeft > 0
    }

    func recordFreeScanUsedIfNeeded() async {
        guard !isPremium else {
            return
        }

        guard let userID = syncedUserID, !userID.isEmpty else {
            return
        }

        #if canImport(FirebaseFirestore)
        do {
            try await updateData(
                [
                    "scansLeft": FieldValue.increment(Int64(-1)),
                    "premiumLastSyncedAt": FieldValue.serverTimestamp()
                ],
                on: Firestore.firestore().collection("Users").document(userID)
            )
            if let scansLeft {
                self.scansLeft = max(scansLeft - 1, 0)
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
        #endif
    }

    func openManageSubscriptions() {
        guard let url = URL(string: "https://apps.apple.com/account/subscriptions") else {
            return
        }

        UIApplication.shared.open(url)
    }

    private func loadProducts() async {
        guard !productIDs.isEmpty else {
            return
        }

        do {
            products = try await Product.products(for: productIDs)
                .sorted {
                    let lhsIndex = productIDs.firstIndex(of: $0.id) ?? Int.max
                    let rhsIndex = productIDs.firstIndex(of: $1.id) ?? Int.max
                    return lhsIndex < rhsIndex
                }
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func processVerifiedTransactionUpdate(_ transaction: StoreKit.Transaction, signedTransactionInfo: String) async {
        guard isActivePremiumTransaction(transaction) else {
            return
        }

        logPurchaseStage("purchase_success_verified", transaction: transaction)
        _ = await verifyDeliverAndFinish(transaction, signedTransactionInfo: signedTransactionInfo)
    }

    func verifyAppleTransactionWithBackend(transaction: StoreKit.Transaction, signedTransactionInfo: String) async throws -> Bool {
        logPurchaseStage("backend_verify_started", transaction: transaction)

        guard let url = Self.verifyAppleSubscriptionURL else {
            throw PremiumAccessError.missingVerifyAppleSubscriptionURL
        }

        #if canImport(FirebaseAuth)
        guard let currentUser = Auth.auth().currentUser else {
            throw PremiumAccessError.missingAuthenticatedUser
        }

        let idToken = try await currentUser.getIDToken(forcingRefresh: true)
        #else
        throw PremiumAccessError.firebaseAuthUnavailable
        #endif

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            AppleSubscriptionVerificationRequest(
                signedTransactionInfo: signedTransactionInfo
            )
        )

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw PremiumAccessError.invalidBackendResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw PremiumAccessError.backendRejected(statusCode: httpResponse.statusCode)
        }

        let decoded = try JSONDecoder().decode(AppleSubscriptionVerificationResponse.self, from: data)
        let premium = decoded.ok && decoded.premium

        if premium {
            logPurchaseStage("backend_verify_success", transaction: transaction)
        } else {
            throw PremiumAccessError.backendDidNotGrantPremium
        }

        return premium
    }

    private func refreshPremiumStateFromFirestore(backendPremiumTransaction: StoreKit.Transaction? = nil) async {
        isSyncing = true
        defer { isSyncing = false }

        if await loadFirestorePremiumState() {
            if isPremium || backendPremiumTransaction == nil {
                AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: isPremium)
                return
            }
        }

        if let transaction = backendPremiumTransaction {
            let entitlement = entitlementSnapshot(from: transaction)
            apply(entitlement)
            AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: true)
            await loadFirestoreCompatibilityFields()
            return
        }

        let entitlement = await currentStoreKitEntitlement()
        apply(entitlement)
        AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: entitlement.isPremium)
        await loadFirestoreCompatibilityFields()
    }

    private func currentStoreKitEntitlement() async -> PremiumEntitlementSnapshot {
        var activeTransactions: [StoreKit.Transaction] = []
        let now = Date()

        for await result in StoreKit.Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else {
                continue
            }

            guard productIDs.contains(transaction.productID) else {
                continue
            }

            guard transaction.revocationDate == nil else {
                continue
            }

            if let expirationDate = transaction.expirationDate, expirationDate <= now {
                continue
            }

            activeTransactions.append(transaction)
        }

        guard let transaction = activeTransactions.sorted(by: {
            ($0.expirationDate ?? $0.purchaseDate) > ($1.expirationDate ?? $1.purchaseDate)
        }).first else {
            return PremiumEntitlementSnapshot(
                isPremium: false,
                status: .expired,
                productID: premiumProductID,
                expiresAt: premiumExpiresAt,
                transactionID: premiumTransactionID,
                originalTransactionID: premiumOriginalTransactionID,
                verifiedAt: now
            )
        }

        return PremiumEntitlementSnapshot(
            isPremium: true,
            status: .active,
            productID: transaction.productID,
            expiresAt: transaction.expirationDate,
            transactionID: String(transaction.id),
            originalTransactionID: String(transaction.originalID),
            verifiedAt: now
        )
    }

    private func apply(_ entitlement: PremiumEntitlementSnapshot) {
        isPremium = entitlement.isPremium
        subscriptionStatus = entitlement.status
        premiumProductID = entitlement.productID
        premiumExpiresAt = entitlement.expiresAt
        premiumTransactionID = entitlement.transactionID
        premiumOriginalTransactionID = entitlement.originalTransactionID
        premiumLastVerifiedAt = entitlement.verifiedAt
    }

    private func verifyDeliverAndFinish(_ transaction: StoreKit.Transaction, signedTransactionInfo: String) async -> Bool {
        guard isActivePremiumTransaction(transaction) else {
            lastErrorMessage = "This purchase is not an active AIScend subscription."
            return false
        }

        if backendVerifiedTransactionIDs.contains(transactionKey(transaction)) {
            logPurchaseStage("premium_state_refresh_started", transaction: transaction)
            await refreshPremiumStateFromFirestore(backendPremiumTransaction: transaction)
            await transaction.finish()
            logPurchaseStage("transaction_finished", transaction: transaction)
            return isPremium
        }

        do {
            _ = try await verifyAppleTransactionWithBackend(
                transaction: transaction,
                signedTransactionInfo: signedTransactionInfo
            )
            backendVerifiedTransactionIDs.insert(transactionKey(transaction))
            logPurchaseStage("premium_state_refresh_started", transaction: transaction)
            await refreshPremiumStateFromFirestore(backendPremiumTransaction: transaction)
            await transaction.finish()
            logPurchaseStage("transaction_finished", transaction: transaction)
            return isPremium
        } catch {
            logPurchaseStage("backend_verify_failed", transaction: transaction, error: error)
            lastErrorMessage = "Purchase received but premium could not be verified. Please try Restore Purchases or contact support."
            return false
        }
    }

    private func isActivePremiumTransaction(_ transaction: StoreKit.Transaction) -> Bool {
        guard productIDs.contains(transaction.productID) else {
            return false
        }

        guard transaction.revocationDate == nil else {
            return false
        }

        if let expirationDate = transaction.expirationDate, expirationDate <= Date() {
            return false
        }

        return true
    }

    private func entitlementSnapshot(from transaction: StoreKit.Transaction) -> PremiumEntitlementSnapshot {
        PremiumEntitlementSnapshot(
            isPremium: true,
            status: .active,
            productID: transaction.productID,
            expiresAt: transaction.expirationDate,
            transactionID: String(transaction.id),
            originalTransactionID: String(transaction.originalID),
            verifiedAt: Date()
        )
    }

    private func transactionKey(_ transaction: StoreKit.Transaction) -> String {
        String(transaction.id)
    }

    private func logPurchaseStage(_ stage: String, productID: String? = nil, transaction: StoreKit.Transaction? = nil, error: Error? = nil) {
        var metadata: [String] = []

        if let productID {
            metadata.append("product_id=\(productID)")
        }

        if let transaction {
            metadata.append("product_id=\(transaction.productID)")
            metadata.append("transaction_id=\(transaction.id)")
            metadata.append("original_transaction_id=\(transaction.originalID)")
        }

        if let error {
            metadata.append("error=\(error.localizedDescription)")
        }

        print("AIScend purchase stage:", stage, metadata.joined(separator: " "))
    }

    private func loadFirestoreCompatibilityFields() async {
        guard let userID = syncedUserID, !userID.isEmpty else {
            scansLeft = nil
            monthlyChatsLeft = nil
            return
        }

        #if canImport(FirebaseFirestore)
        do {
            let snapshot = try await getDocument(Firestore.firestore().collection("Users").document(userID))
            let data = snapshot.data() ?? [:]
            scansLeft = Self.intValue(for: ["scansLeft", "ScansLeft"], in: data)
            monthlyChatsLeft = Self.intValue(for: ["monthlyChatsLeft", "MonthlyChatsLeft"], in: data)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
        #endif
    }

    private func startListeningForTransactionsIfNeeded() {
        guard entitlementListenerTask == nil else {
            return
        }

        entitlementListenerTask = Task.detached { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else {
                    return
                }

                switch result {
                case .verified(let transaction):
                    await self.processVerifiedTransactionUpdate(
                        transaction,
                        signedTransactionInfo: result.jwsRepresentation
                    )
                case .unverified(_, let error):
                    await self.logPurchaseStage("purchase_unverified", error: error)
                }
            }
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe):
            return safe
        case .unverified(_, let error):
            throw error
        }
    }

    private func normalizedUserID(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private func normalizedEmail(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed.lowercased()
    }

    private static var configuredProductIDs: [String] {
        let configured = stringValue(for: "AISCEND_PREMIUM_PRODUCT_IDS")?
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let configured, !configured.isEmpty {
            return Array(Set(configured + defaultProductIDs))
        }

        let monthly = stringValue(for: "AISCEND_PREMIUM_MONTHLY_PRODUCT_ID") ?? StoreProductID.monthly.rawValue
        let yearly = stringValue(for: "AISCEND_PREMIUM_YEARLY_PRODUCT_ID") ?? StoreProductID.yearly.rawValue
        return Array(Set([monthly, yearly] + defaultProductIDs))
    }

    private static var defaultProductIDs: [String] {
        [
            StoreProductID.monthly.rawValue,
            StoreProductID.yearly.rawValue
        ]
    }

    private static func stringValue(for key: String) -> String? {
        if let environmentValue = ProcessInfo.processInfo.environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !environmentValue.isEmpty
        {
            return environmentValue
        }

        if let infoValue = Bundle.main.object(forInfoDictionaryKey: key) as? String {
            let trimmed = infoValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        return nil
    }

    private static var verifyAppleSubscriptionURL: URL? {
        guard let value = stringValue(for: "AISCEND_VERIFY_APPLE_SUBSCRIPTION_URL") ?? stringValue(for: "VERIFY_APPLE_SUBSCRIPTION_URL") else {
            return nil
        }

        guard !value.contains("<"), !value.contains("$(") else {
            return nil
        }

        return URL(string: value)
    }
}

enum AIScendSubscriptionStatus: String, Sendable {
    case active
    case trialing
    case expired
    case free
}

private struct AppleSubscriptionVerificationRequest: Encodable {
    let signedTransactionInfo: String
}

private struct AppleSubscriptionVerificationResponse: Decodable {
    let ok: Bool
    let premium: Bool
}

private enum PremiumAccessError: LocalizedError {
    case missingVerifyAppleSubscriptionURL
    case missingAuthenticatedUser
    case missingFirebaseIDToken
    case firebaseAuthUnavailable
    case invalidBackendResponse
    case backendRejected(statusCode: Int)
    case backendDidNotGrantPremium

    var errorDescription: String? {
        switch self {
        case .missingVerifyAppleSubscriptionURL:
            "Missing AISCEND_VERIFY_APPLE_SUBSCRIPTION_URL."
        case .missingAuthenticatedUser:
            "No authenticated Firebase user is available."
        case .missingFirebaseIDToken:
            "Firebase did not return an ID token."
        case .firebaseAuthUnavailable:
            "FirebaseAuth is not available in this build."
        case .invalidBackendResponse:
            "The subscription backend returned an invalid response."
        case .backendRejected(let statusCode):
            "The subscription backend rejected the transaction with HTTP \(statusCode)."
        case .backendDidNotGrantPremium:
            "The subscription backend did not grant premium."
        }
    }
}

private struct PremiumEntitlementSnapshot: Sendable {
    let isPremium: Bool
    let status: AIScendSubscriptionStatus
    let productID: String?
    let expiresAt: Date?
    let transactionID: String?
    let originalTransactionID: String?
    let verifiedAt: Date

    static func free(verifiedAt: Date) -> PremiumEntitlementSnapshot {
        PremiumEntitlementSnapshot(
            isPremium: false,
            status: .free,
            productID: nil,
            expiresAt: nil,
            transactionID: nil,
            originalTransactionID: nil,
            verifiedAt: verifiedAt
        )
    }
}

#if canImport(FirebaseFirestore)
private extension PremiumAccessManager {
    func loadFirestorePremiumState() async -> Bool {
        guard let userID = syncedUserID, !userID.isEmpty else {
            return false
        }

        do {
            let snapshot = try await getDocument(
                Firestore.firestore().collection("Users").document(userID),
                source: .server
            )
            let data = snapshot.data() ?? [:]

            scansLeft = Self.intValue(for: ["scansLeft", "ScansLeft"], in: data)
            monthlyChatsLeft = Self.intValue(for: ["monthlyChatsLeft", "MonthlyChatsLeft"], in: data)

            let plan = Self.stringValue(for: ["subscription", "plan", "tier", "subscriptionStatus"], in: data)
            let normalizedPlan = plan?.lowercased()
            let premiumUntil = Self.dateValue(for: ["premiumUntil", "premiumExpiresAt", "subscriptionExpiresAt", "expiresAt", "expirationDate"], in: data)
            let lifetimePremium = Self.boolValue(for: ["lifetimePremium"], in: data) ?? false
            let resolvedPremium = PremiumAccessResolver.hasPremium(
                subscription: plan,
                premiumUntil: premiumUntil,
                lifetimePremium: lifetimePremium
            )
            let serverPremium = resolvedPremium
                || (Self.boolValue(for: ["isPremium", "premium", "paid", "hasPremium"], in: data)
                    ?? ["paid", "premium", "pro", "active", "trialing"].contains(normalizedPlan ?? ""))
            let status: AIScendSubscriptionStatus

            if serverPremium {
                status = normalizedPlan == "trialing" ? .trialing : .active
            } else if let normalizedPlan, ["expired", "cancelled", "canceled"].contains(normalizedPlan) {
                status = .expired
            } else {
                status = .free
            }

            let entitlement = PremiumEntitlementSnapshot(
                isPremium: serverPremium,
                status: status,
                productID: Self.stringValue(for: ["premiumProductID", "productID", "appleProductID", "storeKitProductID"], in: data),
                expiresAt: premiumUntil,
                transactionID: Self.stringValue(for: ["premiumTransactionID", "transactionID", "appleTransactionID"], in: data),
                originalTransactionID: Self.stringValue(for: ["premiumOriginalTransactionID", "originalTransactionID", "appleOriginalTransactionID"], in: data),
                verifiedAt: Date()
            )

            apply(entitlement)
            return true
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await getDocument(reference, source: .default)
    }

    func getDocument(_ reference: DocumentReference, source: FirestoreSource) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument(source: source) { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendPremium", code: -1))
                }
            }
        }
    }

    func updateData(_ data: [AnyHashable: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.updateData(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    static func stringValue(for keys: [String], in data: [String: Any]) -> String? {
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

    static func intValue(for keys: [String], in data: [String: Any]) -> Int? {
        for key in keys {
            if let value = data[key] as? Int {
                return value
            }

            if let value = data[key] as? NSNumber {
                return value.intValue
            }

            if let value = data[key] as? String, let intValue = Int(value) {
                return intValue
            }
        }

        return nil
    }

    static func boolValue(for keys: [String], in data: [String: Any]) -> Bool? {
        for key in keys {
            if let value = data[key] as? Bool {
                return value
            }

            if let value = data[key] as? NSNumber {
                return value.boolValue
            }

            if let value = data[key] as? String {
                switch value.lowercased() {
                case "true", "1", "yes", "active", "premium", "paid":
                    return true
                case "false", "0", "no", "free", "inactive", "expired":
                    return false
                default:
                    break
                }
            }
        }

        return nil
    }

    static func dateValue(for keys: [String], in data: [String: Any]) -> Date? {
        for key in keys {
            guard let rawValue = data[key] else {
                continue
            }

            switch rawValue {
            case let timestamp as Timestamp:
                return timestamp.dateValue()
            case let date as Date:
                return date
            case let number as NSNumber:
                return Date(timeIntervalSince1970: number.doubleValue)
            case let string as String:
                if let interval = TimeInterval(string) {
                    return Date(timeIntervalSince1970: interval)
                }

                if let date = ISO8601DateFormatter().date(from: string) {
                    return date
                }
            default:
                continue
            }
        }

        return nil
    }
}
#endif
