//
//  PurchaseManager.swift
//  AIscend
//

import Foundation
import StoreKit

@MainActor
final class PurchaseManager: ObservableObject {
    static let shared = PurchaseManager()

    @Published private(set) var products: [Product] = []
    @Published private(set) var purchaseState: PurchaseState = .idle
    @Published private(set) var isLoadingProducts = false

    private var transactionListenerTask: Task<Void, Never>?
    private var activePlacement: PaywallPlacement = .onboardingResultReveal

    private init() {}

    var weeklyProduct: Product? { product(for: .weekly) }
    var yearlyProduct: Product? { product(for: .yearly) }
    var monthlyProduct: Product? { product(for: .monthly) }
    var singleReportProduct: Product? { product(for: .singleReport) }

    func configure(placement: PaywallPlacement) {
        activePlacement = placement
    }

    func product(for id: StoreProductID) -> Product? {
        products.first { $0.id == id.rawValue }
    }

    func loadProducts() async {
        guard !isLoadingProducts else {
            return
        }

        isLoadingProducts = true
        purchaseState = .loading
        // Resolve the offering inside the loading window so plans don't flash control → variant.
        await PremiumAccessManager.shared.refreshPaywallOffering()
        defer {
            isLoadingProducts = false
            if case .loading = purchaseState {
                purchaseState = .idle
            }
        }

        let requestedIDs = StoreProductID.premiumSubscriptions.map(\.rawValue)
        var loadedProducts: [Product] = []
        var lastError: Error?

        // StoreKit occasionally returns a partial catalog on the first request (e.g. right
        // after launch, before the on-device StoreKit daemon has fully synced). Retry a few
        // times before accepting a short result, so a plan doesn't silently vanish from the paywall.
        for attempt in 0..<3 {
            do {
                loadedProducts = try await Product.products(for: requestedIDs)
                lastError = nil
                let missingIDs = Set(requestedIDs).subtracting(loadedProducts.map(\.id))
                if missingIDs.isEmpty {
                    break
                }
                print("PurchaseManager: attempt \(attempt + 1) missing product IDs:", missingIDs.sorted())
            } catch {
                lastError = error
            }

            if attempt < 2 {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }

        if loadedProducts.isEmpty {
            products = []
            let reason = lastError?.localizedDescription ?? "Apple pricing is temporarily unavailable. Please try again or restore an existing purchase."
            purchaseState = .failed(reason)
            AnalyticsManager.logSubscriptionFunnelEvent(
                .purchaseFailed,
                sourceScreen: activePlacement.trigger,
                extra: [
                    AnalyticsPropertyKey.error.rawValue: reason,
                    AnalyticsPropertyKey.failureReason.rawValue: "products_unavailable"
                ]
            )
            return
        }

        let missingAfterRetries = Set(requestedIDs).subtracting(loadedProducts.map(\.id))
        if !missingAfterRetries.isEmpty {
            let missingList = missingAfterRetries.sorted().joined(separator: ",")
            print("PurchaseManager: StoreKit never returned:", missingList)
            AnalyticsManager.logSubscriptionFunnelEvent(
                .purchaseFailed,
                sourceScreen: activePlacement.trigger,
                extra: [AnalyticsPropertyKey.failureReason.rawValue: "partial_products_missing:\(missingList)"]
            )
        }

        products = loadedProducts.sorted { lhs, rhs in
            let lhsIndex = StoreProductID.premiumSubscriptions.firstIndex(where: { $0.rawValue == lhs.id }) ?? .max
            let rhsIndex = StoreProductID.premiumSubscriptions.firstIndex(where: { $0.rawValue == rhs.id }) ?? .max
            return lhsIndex < rhsIndex
        }
    }

    func purchase(product: Product) async -> Bool {
        guard let productID = StoreProductID(rawValue: product.id) else {
            purchaseState = .failed("Unknown product.")
            AnalyticsManager.logSubscriptionFunnelEvent(
                .purchaseFailed,
                planID: product.id,
                price: priceValue(for: product),
                currency: currencyCode(for: product),
                billingPeriod: product.aiscendPlan.analyticsValue,
                sourceScreen: activePlacement.trigger,
                extra: [AnalyticsPropertyKey.failureReason.rawValue: "unknown_product"]
            )
            return false
        }

        purchaseState = .purchasing(productID)
        AnalyticsManager.logPaywallCTAClicked(
            placement: activePlacement,
            product: productID,
            price: priceValue(for: product),
            currency: currencyCode(for: product)
        )
        AnalyticsManager.logPricingOptionSelected(
            placement: activePlacement,
            product: productID,
            price: priceValue(for: product),
            currency: currencyCode(for: product)
        )
        AnalyticsManager.logSubscriptionFunnelEvent(
            .checkoutStarted,
            placement: activePlacement,
            product: productID,
            price: priceValue(for: product),
            currency: currencyCode(for: product)
        )

        // Keep the legacy single-report product on its existing delivery path.
        // All recurring Premium products use the one verified entitlement owner.
        if productID != .singleReport {
            let unlocked = await PremiumAccessManager.shared.purchase(productID: productID.rawValue)
            purchaseState = unlocked
                ? .purchased(productID)
                : .failed(PremiumAccessManager.shared.lastErrorMessage ?? "Premium could not be unlocked.")
            return unlocked
        }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await EntitlementManager.shared.updateEntitlementAfterPurchase(productID: productID, transaction: transaction)
                await transaction.finish()
                purchaseState = .purchased(productID)
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .checkoutCompleted,
                    placement: activePlacement,
                    product: productID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: [
                        AnalyticsPropertyKey.transactionID.rawValue: String(transaction.id),
                        AnalyticsPropertyKey.originalTransactionID.rawValue: String(transaction.originalID)
                    ]
                )
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .purchaseCompleted,
                    placement: activePlacement,
                    product: productID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: [
                        AnalyticsPropertyKey.transactionID.rawValue: String(transaction.id),
                        AnalyticsPropertyKey.originalTransactionID.rawValue: String(transaction.originalID)
                    ]
                )
                if productID != .singleReport {
                    AnalyticsManager.logSubscriptionFunnelEvent(
                        .subscriptionStarted,
                        placement: activePlacement,
                        product: productID,
                        price: priceValue(for: product),
                        currency: currencyCode(for: product),
                        extra: [
                            AnalyticsPropertyKey.transactionID.rawValue: String(transaction.id),
                            AnalyticsPropertyKey.originalTransactionID.rawValue: String(transaction.originalID)
                        ]
                    )
                }
                return true

            case .pending:
                purchaseState = .failed("Purchase pending approval.")
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .purchaseFailed,
                    placement: activePlacement,
                    product: productID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: [AnalyticsPropertyKey.failureReason.rawValue: "pending"]
                )
                return false

            case .userCancelled:
                purchaseState = .idle
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .purchaseFailed,
                    placement: activePlacement,
                    product: productID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: [AnalyticsPropertyKey.failureReason.rawValue: "user_cancelled"]
                )
                return false

            @unknown default:
                purchaseState = .failed("Unknown purchase result.")
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .purchaseFailed,
                    placement: activePlacement,
                    product: productID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: [AnalyticsPropertyKey.failureReason.rawValue: "unknown_result"]
                )
                return false
            }
        } catch {
            purchaseState = .failed(error.localizedDescription)
            AnalyticsManager.logSubscriptionFunnelEvent(
                .purchaseFailed,
                placement: activePlacement,
                product: productID,
                price: priceValue(for: product),
                currency: currencyCode(for: product),
                extra: [AnalyticsPropertyKey.error.rawValue: error.localizedDescription]
            )
            return false
        }
    }

    func restorePurchases() async -> Bool {
        AnalyticsManager.logPaywallEvent(.restoreTapped, placement: activePlacement)
        let restoredPremium = await PremiumAccessManager.shared.restorePurchases()
        if restoredPremium {
            purchaseState = .restored
            AnalyticsManager.logPaywallEvent(.restoreSuccess, placement: activePlacement)
        } else {
            purchaseState = .failed(PremiumAccessManager.shared.lastErrorMessage ?? "No active Premium purchase found.")
        }
        return restoredPremium
    }

    func listenForTransactionUpdates() {
        // PremiumAccessManager owns the StoreKit transaction listener.
    }

    private func handle(transactionUpdate result: VerificationResult<StoreKit.Transaction>) async {
        do {
            let transaction = try checkVerified(result)
            guard let productID = StoreProductID(rawValue: transaction.productID) else {
                await transaction.finish()
                return
            }

            if transaction.revocationDate != nil {
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .refundIssued,
                    placement: activePlacement,
                    product: productID,
                    extra: [AnalyticsPropertyKey.transactionID.rawValue: String(transaction.id)]
                )
                await EntitlementManager.shared.refreshEntitlementFromFirestore()
                await transaction.finish()
                return
            }

            if let expirationDate = transaction.expirationDate, expirationDate <= Date() {
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .subscriptionExpired,
                    placement: activePlacement,
                    product: productID,
                    extra: [
                        AnalyticsPropertyKey.transactionID.rawValue: String(transaction.id),
                        "expiration_date": expirationDate
                    ]
                )
                await EntitlementManager.shared.refreshEntitlementFromFirestore()
                await transaction.finish()
                return
            }

            await EntitlementManager.shared.updateEntitlementAfterPurchase(productID: productID, transaction: transaction)
            if productID != .singleReport {
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .subscriptionRenewed,
                    placement: activePlacement,
                    product: productID,
                    extra: [AnalyticsPropertyKey.transactionID.rawValue: String(transaction.id)]
                )
            }
            await transaction.finish()
        } catch {
            AnalyticsManager.logSubscriptionFunnelEvent(
                .purchaseFailed,
                sourceScreen: activePlacement.trigger,
                extra: [AnalyticsPropertyKey.error.rawValue: error.localizedDescription]
            )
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

    private func currencyCode(for product: Product) -> String {
        product.priceFormatStyle.currencyCode
    }

    private func priceValue(for product: Product) -> String {
        NSDecimalNumber(decimal: product.price).stringValue
    }
}
