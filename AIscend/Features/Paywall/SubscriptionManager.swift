//
//  SubscriptionManager.swift
//  AIscend
//

import Foundation
import StoreKit
import SwiftUI

@MainActor
final class SubscriptionManager: ObservableObject {

    static let shared = SubscriptionManager()

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPremium = false
    @Published private(set) var isLoading = false
    @Published private(set) var isPurchasing = false
    @Published var errorMessage: String?

    enum ProductID {
        // These must EXACTLY match App Store Connect:
        // Monetization -> Subscriptions -> AIscend subs -> Product ID
        static let weekly = StoreProductID.weekly.rawValue
        static let monthly = StoreProductID.monthly.rawValue
        static let yearly = StoreProductID.yearly.rawValue
        static let singleReport = StoreProductID.singleReport.rawValue

        static let all = [
            weekly,
            monthly,
            yearly,
            singleReport
        ]
    }

    private var transactionListenerTask: Task<Void, Never>?

    private init() {
        transactionListenerTask = Task { [weak self] in
            await self?.listenForTransactions()
        }

        Task {
            await loadProducts()
            await updatePremiumStatus()
        }
    }

    deinit {
        transactionListenerTask?.cancel()
    }

    var monthlyProduct: Product? {
        product(for: ProductID.monthly)
    }

    var weeklyProduct: Product? {
        product(for: ProductID.weekly)
    }

    var yearlyProduct: Product? {
        product(for: ProductID.yearly)
    }

    func product(for productID: String) -> Product? {
        products.first { $0.id == productID }
    }

    func displayPrice(for productID: String, fallback: String) -> String {
        product(for: productID)?.displayPrice ?? fallback
    }

    // MARK: - Load Products

    func loadProducts() async {
        guard !isLoading else { return }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loadedProducts = try await Product.products(for: ProductID.all)

            products = loadedProducts.sorted { lhs, rhs in
                let lhsIndex = ProductID.all.firstIndex(of: lhs.id) ?? 999
                let rhsIndex = ProductID.all.firstIndex(of: rhs.id) ?? 999
                return lhsIndex < rhsIndex
            }

            print("✅ StoreKit products loaded:", products.map(\.id))

            if products.isEmpty {
                print("""
                ⚠️ StoreKit returned zero products.
                Check:
                1. Product IDs exactly match StoreProductID, including AIscend_Pro_Weekly and AIscend_Pro_Yearly.
                2. Xcode target has In-App Purchase capability.
                3. Local Xcode uses a .storekit config OR TestFlight uses App Store Connect products.
                4. Paid Apps Agreement, tax, and banking are complete.
                5. Bundle ID matches the App Store Connect app.
                """)
            }
        } catch {
            errorMessage = "Could not load subscription products."
            print("❌ Failed loading StoreKit products:", error)
        }
    }

    // MARK: - Purchase

    func purchase(productID: String) async {
        print("🔥 SubscriptionManager.purchase called:", productID)

        guard !isPurchasing else {
            print("⚠️ Purchase ignored because another purchase is already running.")
            return
        }

        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }

        let unlocked = await PremiumAccessManager.shared.purchase(productID: productID)
        isPremium = PremiumAccessManager.shared.isPremium
        errorMessage = PremiumAccessManager.shared.lastErrorMessage

        if unlocked {
            print("⭐ Premium unlocked.")
        }
    }

    // MARK: - Restore

    func restorePurchases() async {
        errorMessage = nil

        print("🔁 Starting restore purchases")
        _ = await PremiumAccessManager.shared.restorePurchases()
        isPremium = PremiumAccessManager.shared.isPremium
        errorMessage = PremiumAccessManager.shared.lastErrorMessage
        print("✅ Restore complete. Premium:", isPremium)
    }

    // MARK: - Premium Status

    func updatePremiumStatus() async {
        var premiumActive = false

        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)

                guard ProductID.all.contains(transaction.productID) else {
                    continue
                }

                if let expirationDate = transaction.expirationDate, expirationDate < Date() {
                    continue
                }

                if transaction.revocationDate != nil {
                    continue
                }

                premiumActive = true
            } catch {
                print("❌ Entitlement verification failed:", error)
            }
        }

        isPremium = premiumActive
        print("⭐ Premium active:", premiumActive)
    }

    // MARK: - Transaction Listener

    private func listenForTransactions() async {
        for await result in Transaction.updates {
            do {
                let transaction = try checkVerified(result)

                print("🔄 Transaction update received:", transaction.productID)

                await PremiumAccessManager.shared.processVerifiedTransactionUpdate(
                    transaction,
                    signedTransactionInfo: result.jwsRepresentation
                )
                isPremium = PremiumAccessManager.shared.isPremium
                errorMessage = PremiumAccessManager.shared.lastErrorMessage
            } catch {
                print("❌ Transaction listener verification failed:", error)
            }
        }
    }

    // MARK: - Verification

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe):
            return safe
        case .unverified:
            throw StoreError.failedVerification
        }
    }
}

enum StoreError: Error {
    case failedVerification
}
