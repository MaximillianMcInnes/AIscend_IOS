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
        defer {
            isLoadingProducts = false
            if case .loading = purchaseState {
                purchaseState = .idle
            }
        }

        do {
            let loadedProducts = try await Product.products(for: StoreProductID.allCases.map(\.rawValue))
            products = loadedProducts.sorted { lhs, rhs in
                let lhsIndex = StoreProductID.allCases.firstIndex(where: { $0.rawValue == lhs.id }) ?? .max
                let rhsIndex = StoreProductID.allCases.firstIndex(where: { $0.rawValue == rhs.id }) ?? .max
                return lhsIndex < rhsIndex
            }
        } catch {
            purchaseState = .failed(error.localizedDescription)
            AnalyticsManager.logSubscriptionFunnelEvent(
                .purchaseFailed,
                sourceScreen: activePlacement.trigger,
                extra: [
                    AnalyticsPropertyKey.error.rawValue: error.localizedDescription,
                    AnalyticsPropertyKey.failureReason.rawValue: "product_load_failed"
                ]
            )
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

        do {
            try await AppStore.sync()

            var restoredPremium = false
            for await result in Transaction.currentEntitlements {
                guard let transaction = try? checkVerified(result),
                      let productID = StoreProductID(rawValue: transaction.productID),
                      transaction.revocationDate == nil
                else {
                    continue
                }

                if let expirationDate = transaction.expirationDate, expirationDate <= Date() {
                    continue
                }

                await EntitlementManager.shared.updateEntitlementAfterPurchase(productID: productID, transaction: transaction)
                restoredPremium = restoredPremium || productID != .singleReport
            }

            if restoredPremium {
                purchaseState = .restored
                AnalyticsManager.logPaywallEvent(.restoreSuccess, placement: activePlacement)
            } else {
                purchaseState = .failed("No active Premium purchase found.")
            }

            return restoredPremium
        } catch {
            purchaseState = .failed(error.localizedDescription)
            AnalyticsManager.logPaywallEvent(
                .purchaseFailed,
                placement: activePlacement,
                extra: [AnalyticsPropertyKey.error.rawValue: error.localizedDescription]
            )
            return false
        }
    }

    func listenForTransactionUpdates() {
        guard transactionListenerTask == nil else {
            return
        }

        transactionListenerTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(transactionUpdate: result)
            }
        }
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
