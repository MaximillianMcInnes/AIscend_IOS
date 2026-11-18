//
//  PremiumAccessManager.swift
//  AIscend
//

import Foundation
import Observation
import StoreKit
import UIKit

enum PremiumPurchaseOutcome: Equatable, Sendable {
    case none
    case completed
    case cancelled
    case pending
    case failed(String)

    var failureCategory: String {
        switch self {
        case .none: "unknown"
        case .completed: "none"
        case .cancelled: "user_cancelled"
        case .pending: "pending"
        case .failed(let category): category
        }
    }
}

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
    /// Premium bought on the website (Stripe). Apple can't manage or upgrade it.
    @Published private(set) var isWebSubscriber = false
    @Published private(set) var premiumExpiresAt: Date?
    @Published private(set) var premiumTransactionID: String?
    @Published private(set) var premiumOriginalTransactionID: String?
    @Published private(set) var premiumLastVerifiedAt: Date?
    @Published private(set) var scansLeft: Int?
    @Published private(set) var freeScansUsedThisWeek = 0
    @Published private(set) var monthlyChatsLeft: Int?
    @Published private(set) var products: [Product] = []
    /// Which plans paywalls show; RevenueCat Experiments swap the offering per user.
    @Published private(set) var paywallOffering = PaywallOffering.control
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var isSyncing = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var lastPurchaseOutcome: PremiumPurchaseOutcome = .none

    private let productIDs: [String]
    private var entitlementListenerTask: Task<Void, Never>?
    private var syncedUserID: String?
    private var syncedEmail: String?
    private var backendVerifiedTransactionIDs: Set<String> = []
    private var revenueCatState: RevenueCatPremiumState?
    private var revenueCatListenerTask: Task<Void, Never>?
    private let scanQuotaRepository: ScanResultsRepositoryProtocol = ScanResultsRepository()

    static let weeklyFreeScanLimit = 2

    private init() {
        productIDs = Self.configuredProductIDs
        print("AIscend Premium product IDs configured:", productIDs.joined(separator: ", "))
    }

    deinit {
        entitlementListenerTask?.cancel()
        revenueCatListenerTask?.cancel()
    }

    /// The launch path (ContentView) and the tab shell both start the manager moments
    /// apart. Share one run per account instead of loading products, identifying with
    /// RevenueCat and reading Users/{uid} twice.
    private var startTask: (userID: String?, task: Task<Void, Never>)?
    private var lastStart: (userID: String?, at: Date)?
    private static let startReuseWindow: TimeInterval = 120

    func start(userID: String?, email: String?) async {
        let nextUserID = normalizedUserID(userID)
        if let running = startTask, running.userID == nextUserID {
            await running.task.value
            return
        }
        if let last = lastStart, last.userID == nextUserID,
           Date().timeIntervalSince(last.at) < Self.startReuseWindow {
            return
        }
        let task = Task { await performStart(userID: userID, email: email) }
        startTask = (nextUserID, task)
        await task.value
        if startTask?.userID == nextUserID {
            startTask = nil
            lastStart = (nextUserID, Date())
        }
    }

    private func performStart(userID: String?, email: String?) async {
        let nextUserID = normalizedUserID(userID)
        if nextUserID != syncedUserID {
            resetForAccountChange()
        }
        syncedUserID = nextUserID
        syncedEmail = normalizedEmail(email)
        RevenueCatService.configureIfNeeded(appUserID: syncedUserID)
        startListeningForTransactionsIfNeeded()
        startListeningForRevenueCatIfNeeded()
        await loadProducts()
        revenueCatState = await RevenueCatService.identify(userID: syncedUserID)
        // After identify: an Experiment assigns its offering per RevenueCat user.
        await refreshPaywallOffering()
        await refreshPremiumStateFromFirestore()
        await migrateExistingSubscriberToRevenueCatIfNeeded()
    }

    /// Another account must never inherit the previous one's Premium, even for the
    /// moment before its own Firestore/StoreKit/RevenueCat state has loaded.
    private func resetForAccountChange() {
        revenueCatState = nil
        apply(.free(verifiedAt: Date()))
        backendVerifiedTransactionIDs.removeAll()
        isWebSubscriber = false
        scansLeft = nil
        monthlyChatsLeft = nil
        lastErrorMessage = nil
    }

    func refresh(userID: String?, email: String?) async {
        syncedUserID = normalizedUserID(userID)
        syncedEmail = normalizedEmail(email)
        await refreshPremiumStateFromFirestore()
        await refreshScanQuota()
    }

    func purchase(productID: String) async -> Bool {
        let normalizedProductID = productID.trimmingCharacters(in: .whitespacesAndNewlines)
        lastPurchaseOutcome = .none

        guard productIDs.contains(normalizedProductID) else {
            lastPurchaseOutcome = .failed("invalid_product")
            lastErrorMessage = "Invalid Premium product ID: \(normalizedProductID)"
            logPurchaseStage("purchase_failed_invalid_product_id", productID: normalizedProductID)
            return false
        }

        guard !isPurchasing else {
            lastPurchaseOutcome = .failed("already_in_progress")
            lastErrorMessage = "A Premium purchase is already in progress."
            logPurchaseStage("purchase_ignored_already_in_progress", productID: normalizedProductID)
            return false
        }

        isPurchasing = true
        lastErrorMessage = nil
        defer { isPurchasing = false }

        logPurchaseStage("purchase_started", productID: normalizedProductID)

        if RevenueCatService.isConfigured {
            switch await RevenueCatService.purchase(productID: normalizedProductID) {
            case .completed(let state):
                revenueCatState = state
                logPurchaseStage("revenuecat_purchase_completed", productID: normalizedProductID)
                // Keep the server-owned Users/{uid} premium fields in sync until a
                // RevenueCat webhook replaces the verify endpoint.
                await verifyActiveStoreKitEntitlementWithBackendIfPossible()
                await refreshPremiumStateFromFirestore()
                lastPurchaseOutcome = isPremium ? .completed : .failed("entitlement_verification")
                if isPremium { noteSubscriptionPurchased(normalizedProductID) }
                if !isPremium {
                    lastErrorMessage = "Purchase received but Premium is not active yet. Please try Restore Purchases."
                }
                return isPremium
            case .cancelled:
                lastPurchaseOutcome = .cancelled
                logPurchaseStage("purchase_cancelled", productID: normalizedProductID)
                lastErrorMessage = nil
                return false
            case .pending:
                lastPurchaseOutcome = .pending
                logPurchaseStage("purchase_pending", productID: normalizedProductID)
                lastErrorMessage = "Purchase pending approval. Premium will unlock once Apple approves it."
                return false
            case .failed(let error):
                lastPurchaseOutcome = .failed("revenuecat_error")
                lastErrorMessage = error.localizedDescription
                logPurchaseStage("purchase_failed", productID: normalizedProductID, error: error)
                return false
            case .productUnavailable:
                // e.g. a Test Store without this product ID; fall back to StoreKit directly.
                logPurchaseStage("revenuecat_product_unavailable_using_storekit", productID: normalizedProductID)
            }
        }

        // StoreKit can return a partial catalog at launch (e.g. only the weekly plan),
        // so reload and then ask Apple for this exact product before giving up on it.
        if !products.contains(where: { $0.id == normalizedProductID }) {
            await loadProducts()
        }
        if !products.contains(where: { $0.id == normalizedProductID }),
           let fetched = try? await Product.products(for: [normalizedProductID]).first {
            products.append(fetched)
        }

        guard let product = products.first(where: { $0.id == normalizedProductID }) else {
            lastPurchaseOutcome = .failed("product_unavailable")
            let loadedIDs = products.map(\.id).joined(separator: ", ")
            lastErrorMessage = """
            Apple did not return the Premium product "\(normalizedProductID)".
            Loaded products: \(loadedIDs.isEmpty ? "none" : loadedIDs).
            Expected: \(productIDs.joined(separator: ", ")).
            Check App Store Connect, bundle ID, sandbox account, agreements/tax/banking, and StoreKit config.
            """
            logPurchaseStage("purchase_product_unavailable", productID: normalizedProductID)
            return false
        }

        do {
            logPurchaseStage("apple_checkout_requested", productID: normalizedProductID)
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    logPurchaseStage("purchase_success_verified", transaction: transaction)
                    let delivered = await verifyDeliverAndFinish(transaction, signedTransactionInfo: verification.jwsRepresentation)
                    lastPurchaseOutcome = delivered ? .completed : .failed("entitlement_verification")
                    if delivered { noteSubscriptionPurchased(normalizedProductID) }
                    return delivered
                case .unverified(_, let error):
                    lastPurchaseOutcome = .failed("unverified_transaction")
                    logPurchaseStage("purchase_unverified", productID: normalizedProductID, error: error)
                    lastErrorMessage = "Purchase could not be verified by Apple. Please try again."
                    return false
                }

            case .userCancelled:
                lastPurchaseOutcome = .cancelled
                logPurchaseStage("purchase_cancelled", productID: normalizedProductID)
                lastErrorMessage = nil
                return false

            case .pending:
                lastPurchaseOutcome = .pending
                logPurchaseStage("purchase_pending", productID: normalizedProductID)
                lastErrorMessage = "Purchase pending approval. Premium will unlock once Apple approves it."
                return false

            @unknown default:
                lastPurchaseOutcome = .failed("unknown_result")
                logPurchaseStage("purchase_unknown_result", productID: normalizedProductID)
                lastErrorMessage = "Apple returned an unknown purchase result. Please try again."
                return false
            }
        } catch {
            lastPurchaseOutcome = .failed("storekit_error")
            lastErrorMessage = error.localizedDescription
            logPurchaseStage("purchase_failed", productID: normalizedProductID, error: error)
            return false
        }
    }

    func restorePurchases() async -> Bool {
        do {
            lastErrorMessage = nil
            logPurchaseStage("restore_started")
            if RevenueCatService.isConfigured {
                // RevenueCat's restore already syncs with the App Store.
                revenueCatState = try await RevenueCatService.restore()
            } else {
                try await AppStore.sync()
            }

            var backendPremium = false
            var backendPremiumTransaction: StoreKit.Transaction?
            var sawActivePremiumEntitlement = false

            for await result in StoreKit.Transaction.currentEntitlements {
                switch result {
                case .verified(let transaction):
                    guard isActivePremiumTransaction(transaction) else { continue }

                    sawActivePremiumEntitlement = true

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
                        if Self.canDeferBackendVerification(for: error) {
                            apply(entitlementSnapshot(from: transaction))
                            AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: true)
                            backendPremium = true
                            backendPremiumTransaction = backendPremiumTransaction ?? transaction
                            await finishIfOwned(transaction)
                            logPurchaseStage("backend_verify_deferred_until_sign_in", transaction: transaction)
                            continue
                        }

                        logPurchaseStage("backend_verify_failed", transaction: transaction, error: error)
                        lastErrorMessage = "Purchase received but premium could not be verified. Please try Restore Purchases or contact support."
                    }

                case .unverified(_, let error):
                    logPurchaseStage("purchase_unverified", error: error)
                }
            }

            if backendPremium {
                await refreshPremiumStateFromFirestore(backendPremiumTransaction: backendPremiumTransaction)
            } else {
                await refreshPremiumStateFromFirestore()
            }

            if sawActivePremiumEntitlement && !isPremium {
                await refreshPremiumStateFromFirestore()
            }

            if !isPremium, !sawActivePremiumEntitlement {
                lastErrorMessage = "No active Premium subscription was found for this Apple ID."
                logPurchaseStage("restore_no_active_entitlement")
            }

            return isPremium
        } catch {
            lastErrorMessage = error.localizedDescription
            logPurchaseStage("restore_failed", error: error)
            return false
        }
    }

    func canStartScan() -> Bool {
        isPremium || freeScansUsedThisWeek < Self.weeklyFreeScanLimit || bonusScanCredits > 0
    }

    /// Free scans still available this week, including earned bonus scans.
    var remainingFreeScans: Int {
        max(Self.weeklyFreeScanLimit - freeScansUsedThisWeek, 0) + bonusScanCredits
    }

    func recordFreeScanUsedIfNeeded() async {
        guard !isPremium else { return }
        scansLeft = 0
        if freeScansUsedThisWeek >= Self.weeklyFreeScanLimit, bonusScanCredits > 0 {
            bonusScanCredits -= 1
        }
        freeScansUsedThisWeek += 1
    }

    /// Extra free scans earned from challenges (Ascend Sprints). Spent only once
    /// the weekly allowance is used up, and kept until spent.
    @Published private(set) var bonusScanCredits: Int = UserDefaults.standard.integer(forKey: PremiumAccessManager.bonusScanCreditsKey) {
        didSet { UserDefaults.standard.set(bonusScanCredits, forKey: Self.bonusScanCreditsKey) }
    }

    private static let bonusScanCreditsKey = "aiscend.premium.bonusScanCredits.v1"

    func grantBonusScans(_ count: Int) {
        guard count > 0 else { return }
        bonusScanCredits += count
    }

    func refreshScanQuota() async {
        guard !isPremium else { return }

        let archive = await scanQuotaRepository.loadPersistedArchive()
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        freeScansUsedThisWeek = archive.filter { record in
            record.isDisplayable && (record.savedAt ?? .distantPast) >= weekAgo
        }.count
    }

    /// Web (Stripe) subscriptions are billed and cancelled on the website, not by Apple.
    static let webBillingURL = URL(string: "https://aiscend.co.uk")!

    func openWebBilling() {
        UIApplication.shared.open(Self.webBillingURL)
    }

    /// Every new Apple subscriber is owed one "Don't renew?" prompt (see DontRenewPrompt).
    private func noteSubscriptionPurchased(_ productID: String) {
        guard StoreProductID.premiumSubscriptions.contains(where: { $0.rawValue == productID }) else { return }
        DontRenewPrompt.markPending()
    }

    func openManageSubscriptions() {
        guard let url = URL(string: "https://apps.apple.com/account/subscriptions") else { return }
        UIApplication.shared.open(url)
    }

    /// Called by plan pickers on appear so a partial launch catalog heals itself.
    func ensureProductsLoaded() async {
        await refreshPaywallOffering()
        guard !Set(productIDs).isSubset(of: products.map(\.id)) else { return }
        await loadProducts()
    }

    /// Keeps the last good offering when RevenueCat can't answer (RevenueCat caches offerings itself).
    func refreshPaywallOffering() async {
        if let offering = await RevenueCatService.currentPaywallOffering(), offering != paywallOffering {
            paywallOffering = offering
        }
    }

    private func loadProducts() async {
        guard !productIDs.isEmpty else {
            lastErrorMessage = "No Premium product IDs are configured in the app."
            logPurchaseStage("products_load_skipped_no_product_ids")
            return
        }

        var loaded: [Product] = []
        var lastError: Error?

        // StoreKit occasionally returns a partial catalog right after launch. Retry so
        // monthly/yearly don't silently go missing for the whole session.
        for attempt in 0..<3 {
            do {
                let batch = try await Product.products(for: productIDs)
                loaded = Self.merged(loaded, batch)
                lastError = nil
            } catch {
                lastError = error
            }

            if Set(productIDs).isSubset(of: loaded.map(\.id)) { break }
            if attempt < 2 {
                try? await Task.sleep(nanoseconds: 600_000_000 * UInt64(attempt + 1))
            }
        }

        // Ask for any still-missing products one at a time; a single bad ID must not
        // hide the others.
        for missingID in Set(productIDs).subtracting(loaded.map(\.id)) {
            if let product = try? await Product.products(for: [missingID]).first {
                loaded = Self.merged(loaded, [product])
            }
        }

        guard !loaded.isEmpty || products.isEmpty else {
            // Keep what we already had rather than wiping a working catalog.
            if let lastError { logPurchaseStage("products_load_failed", error: lastError) }
            return
        }

        products = Self.merged(products, loaded).sorted {
            Self.displayIndex(of: $0.id) < Self.displayIndex(of: $1.id)
        }

        let loadedIDs = products.map(\.id).joined(separator: ", ")
        print("AIscend loaded StoreKit products:", loadedIDs.isEmpty ? "none" : loadedIDs)

        if let lastError, products.isEmpty {
            lastErrorMessage = lastError.localizedDescription
            logPurchaseStage("products_load_failed", error: lastError)
        } else {
            lastErrorMessage = nil
            logPurchaseStage("products_loaded", productID: loadedIDs)
        }
    }

    private static func merged(_ existing: [Product], _ incoming: [Product]) -> [Product] {
        var byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        for product in incoming { byID[product.id] = product }
        return Array(byID.values)
    }

    private static func displayIndex(of productID: String) -> Int {
        StoreProductID.premiumSubscriptions.firstIndex { $0.rawValue == productID } ?? Int.max
    }

    func processVerifiedTransactionUpdate(_ transaction: StoreKit.Transaction, signedTransactionInfo: String) async {
        logSubscriptionLifecycle(for: transaction)
        guard isActivePremiumTransaction(transaction) else { return }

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

        // Sign-out/sign-in can start a new refresh while this one is suspended. Drop results
        // that belong to the previous account instead of applying them to the new one.
        let requestedUserID = syncedUserID

        let loadedFromFirestore = await loadFirestorePremiumState()
        guard syncedUserID == requestedUserID else { return }

        if loadedFromFirestore {
            if isPremium {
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
        if entitlement.isPremium {
            await verifyActiveStoreKitEntitlementWithBackendIfPossible()
        }
        guard syncedUserID == requestedUserID else { return }
        apply(entitlement)
        AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: entitlement.isPremium)
        await loadFirestoreCompatibilityFields()
    }

    private func currentStoreKitEntitlement() async -> PremiumEntitlementSnapshot {
        var activeTransactions: [StoreKit.Transaction] = []
        let now = Date()

        for await result in StoreKit.Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }
            guard productIDs.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }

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

    /// Renewals and refunds only reach the app through `Transaction.updates`, so this is where
    /// they are reported. The first purchase has `id == originalID` and is logged by the paywall.
    private func logSubscriptionLifecycle(for transaction: StoreKit.Transaction) {
        guard productIDs.contains(transaction.productID) else { return }

        let event: AnalyticsEventName
        if transaction.revocationDate != nil {
            event = .refundIssued
        } else if transaction.id != transaction.originalID {
            event = .subscriptionRenewed
        } else {
            return
        }

        AnalyticsManager.logSubscriptionLifecycleEvent(
            event,
            productID: transaction.productID,
            transactionID: String(transaction.id),
            price: transaction.price.map { NSDecimalNumber(decimal: $0).stringValue },
            currency: transaction.currency?.identifier
        )
    }

    private func apply(_ entitlement: PremiumEntitlementSnapshot) {
        // While migrating, either source can grant Premium: Firestore/StoreKit for
        // subscribers RevenueCat hasn't seen yet, RevenueCat for everything it has.
        let entitlement = entitlement.isPremium ? entitlement : (revenueCatEntitlement ?? entitlement)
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
            lastErrorMessage = "This purchase is not an active AIscend subscription."
            return false
        }

        if backendVerifiedTransactionIDs.contains(transactionKey(transaction)) {
            await refreshPremiumStateFromFirestore(backendPremiumTransaction: transaction)
            await finishIfOwned(transaction)
            logPurchaseStage("transaction_finished", transaction: transaction)
            return isPremium
        }

        do {
            _ = try await verifyAppleTransactionWithBackend(
                transaction: transaction,
                signedTransactionInfo: signedTransactionInfo
            )

            backendVerifiedTransactionIDs.insert(transactionKey(transaction))
            await refreshPremiumStateFromFirestore(backendPremiumTransaction: transaction)
            await finishIfOwned(transaction)
            logPurchaseStage("transaction_finished", transaction: transaction)
            return isPremium
        } catch {
            if Self.canDeferBackendVerification(for: error) {
                apply(entitlementSnapshot(from: transaction))
                AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: true)
                await finishIfOwned(transaction)
                logPurchaseStage("backend_verify_deferred_until_sign_in", transaction: transaction)
                lastErrorMessage = nil
                return true
            }

            logPurchaseStage("backend_verify_failed", transaction: transaction, error: error)
            lastErrorMessage = "Purchase received but premium could not be verified. Please try Restore Purchases or contact support."
            return false
        }
    }

    private func verifyActiveStoreKitEntitlementWithBackendIfPossible() async {
        guard syncedUserID != nil else { return }

        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  isActivePremiumTransaction(transaction),
                  !backendVerifiedTransactionIDs.contains(transactionKey(transaction))
            else {
                continue
            }

            do {
                _ = try await verifyAppleTransactionWithBackend(
                    transaction: transaction,
                    signedTransactionInfo: result.jwsRepresentation
                )
                backendVerifiedTransactionIDs.insert(transactionKey(transaction))
                logPurchaseStage("backend_verify_success_after_sign_in", transaction: transaction)
            } catch {
                if Self.canDeferBackendVerification(for: error) {
                    logPurchaseStage("backend_verify_still_deferred", transaction: transaction)
                } else {
                    logPurchaseStage("backend_verify_failed", transaction: transaction, error: error)
                    lastErrorMessage = "Premium is active on this device, but account sync could not complete yet. Try Restore Purchases after signing in."
                }
            }

            return
        }
    }

    private func isActivePremiumTransaction(_ transaction: StoreKit.Transaction) -> Bool {
        guard productIDs.contains(transaction.productID) else { return false }
        guard transaction.revocationDate == nil else { return false }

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

    private static func canDeferBackendVerification(for error: Error) -> Bool {
        guard let accessError = error as? PremiumAccessError else {
            return false
        }

        switch accessError {
        case .missingAuthenticatedUser:
            return true
        default:
            return false
        }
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

        print("AIscend purchase stage:", stage, metadata.joined(separator: " "))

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
            guard syncedUserID == userID else { return }
            let data = snapshot.data() ?? [:]
            scansLeft = Self.intValue(for: ["scansLeft", "ScansLeft"], in: data)
            monthlyChatsLeft = Self.intValue(for: ["monthlyChatsLeft", "MonthlyChatsLeft"], in: data)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
        #endif
    }

    /// RevenueCat finishes App Store transactions itself once configured with a real
    /// key; finishing them here too could race its receipt upload.
    private func finishIfOwned(_ transaction: StoreKit.Transaction) async {
        guard !RevenueCatService.completesStoreKitTransactions else { return }
        await transaction.finish()
    }

    private var revenueCatEntitlement: PremiumEntitlementSnapshot? {
        guard let revenueCatState, revenueCatState.isActive else { return nil }
        return PremiumEntitlementSnapshot(
            isPremium: true,
            status: .active,
            productID: revenueCatState.productID,
            expiresAt: revenueCatState.expiresAt,
            transactionID: premiumTransactionID,
            originalTransactionID: premiumOriginalTransactionID,
            verifiedAt: Date()
        )
    }

    private func startListeningForRevenueCatIfNeeded() {
        guard revenueCatListenerTask == nil, RevenueCatService.isConfigured else { return }

        revenueCatListenerTask = Task { [weak self] in
            for await state in RevenueCatService.premiumStateUpdates() {
                guard let self else { return }
                await self.handleRevenueCatUpdate(state)
            }
        }
    }

    private func handleRevenueCatUpdate(_ state: RevenueCatPremiumState) async {
        let wasActive = revenueCatState?.isActive ?? false
        revenueCatState = state

        if state.isActive, !isPremium, let entitlement = revenueCatEntitlement {
            apply(entitlement)
            AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: true)
        } else if wasActive, !state.isActive {
            // Expired or refunded in RevenueCat; let Firestore/StoreKit decide again.
            await refreshPremiumStateFromFirestore()
        }
    }

    /// Subscribers from before RevenueCat are unknown to it until their purchases are synced.
    private func migrateExistingSubscriberToRevenueCatIfNeeded() async {
        guard let userID = syncedUserID,
              isPremium || premiumOriginalTransactionID != nil,
              let state = await RevenueCatService.syncExistingPurchasesOnce(userID: userID)
        else { return }

        logPurchaseStage("revenuecat_existing_subscriber_synced", productID: state.productID)
        await handleRevenueCatUpdate(state)
    }

    private func startListeningForTransactionsIfNeeded() {
        guard entitlementListenerTask == nil else { return }

        entitlementListenerTask = Task.detached { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else { return }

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
        let defaults = StoreProductID.premiumSubscriptions.map(\.rawValue)

        let configured = stringValue(for: "AISCEND_PREMIUM_PRODUCT_IDS")?
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let configured, !configured.isEmpty {
            return Array(Set(configured + defaults)).sorted()
        }

        let weekly = stringValue(for: "AISCEND_PREMIUM_WEEKLY_PRODUCT_ID") ?? StoreProductID.weekly.rawValue
        let monthly = stringValue(for: "AISCEND_PREMIUM_MONTHLY_PRODUCT_ID") ?? StoreProductID.monthly.rawValue
        let yearly = stringValue(for: "AISCEND_PREMIUM_YEARLY_PRODUCT_ID") ?? StoreProductID.yearly.rawValue

        return Array(Set([weekly, monthly, yearly] + defaults)).sorted()
    }

    private static func stringValue(for key: String) -> String? {
        if let environmentValue = ProcessInfo.processInfo.environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !environmentValue.isEmpty {
            return environmentValue
        }

        if let infoValue = Bundle.main.object(forInfoDictionaryKey: key) as? String {
            let trimmed = infoValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        return nil
    }

    private static var verifyAppleSubscriptionURL: URL? {
        guard let value = stringValue(for: "AISCEND_VERIFY_APPLE_SUBSCRIPTION_URL")
            ?? stringValue(for: "VERIFY_APPLE_SUBSCRIPTION_URL") else {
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
            return "Missing AISCEND_VERIFY_APPLE_SUBSCRIPTION_URL."
        case .missingAuthenticatedUser:
            return "No authenticated Firebase user is available."
        case .missingFirebaseIDToken:
            return "Firebase did not return an ID token."
        case .firebaseAuthUnavailable:
            return "FirebaseAuth is not available in this build."
        case .invalidBackendResponse:
            return "The subscription backend returned an invalid response."
        case .backendRejected(let statusCode):
            return "The subscription backend rejected the transaction with HTTP \(statusCode)."
        case .backendDidNotGrantPremium:
            return "The subscription backend did not grant premium."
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
            isWebSubscriber = false
            return false
        }

        do {
            let snapshot = try await getDocument(
                Firestore.firestore().collection("Users").document(userID),
                source: .server
            )
            guard syncedUserID == userID else { return false }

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

            var serverPremium = resolvedPremium
                || (Self.boolValue(for: ["isPremium", "premium", "paid", "hasPremium"], in: data)
                    ?? ["paid", "premium", "pro", "active", "trialing"].contains(normalizedPlan ?? ""))

            // The Apple webhook only downgrades the account the subscription is
            // currently mapped to, so a "Paid" flag can outlive the subscription.
            // Past Apple's expiry, StoreKit/RevenueCat decide instead.
            if serverPremium, !lifetimePremium, PremiumAccessResolver.hasLapsedAppleSubscription(data) {
                serverPremium = false
            }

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

            isWebSubscriber = serverPremium
                && Self.stringValue(for: ["stripeSubscriptionId", "stripeSubscriptionID"], in: data) != nil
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
                    // Lets advisory readers (chat quota) reuse this fresh copy for a minute.
                    if !snapshot.metadata.isFromCache {
                        FirestoreRecentReads.markFetched(reference.path)
                    }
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
