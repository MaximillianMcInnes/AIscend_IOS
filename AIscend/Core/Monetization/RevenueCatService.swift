//
//  RevenueCatService.swift
//  AIscend
//

import Foundation
import RevenueCat

/// The Premium entitlement as RevenueCat reports it, without leaking RevenueCat types.
struct RevenueCatPremiumState: Equatable, Sendable {
    let isActive: Bool
    let productID: String?
    let expiresAt: Date?

    static let inactive = RevenueCatPremiumState(isActive: false, productID: nil, expiresAt: nil)
}

enum RevenueCatPurchaseResult {
    case completed(RevenueCatPremiumState)
    case cancelled
    case pending
    case productUnavailable
    case failed(Error)
}

/// Thin wrapper so the rest of the app never imports RevenueCat directly.
/// With no `REVENUECAT_API_KEY` every call is a no-op and PremiumAccessManager
/// keeps its direct StoreKit path.
@MainActor
enum RevenueCatService {
    /// Entitlement identifier configured in the RevenueCat dashboard.
    static let premiumEntitlementID = "aiscend_pro"

    static var isConfigured: Bool { Purchases.isConfigured }

    /// Test Store keys never see App Store transactions, so the app still owns
    /// (and must finish) any StoreKit transaction it makes in that mode.
    static var completesStoreKitTransactions: Bool {
        isConfigured && !(apiKey?.hasPrefix("test_") ?? false)
    }

    static func configureIfNeeded(appUserID: String?) {
        guard !Purchases.isConfigured, let apiKey else { return }
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        #if DEBUG
        Purchases.logLevel = .debug
        #endif

        Purchases.configure(
            with: Configuration.Builder(withAPIKey: apiKey)
                .with(appUserID: appUserID)
                .with(storeKitVersion: .storeKit2)
                .build()
        )
    }

    /// Points RevenueCat at the signed-in Firebase user (or back to anonymous on sign-out).
    static func identify(userID: String?) async -> RevenueCatPremiumState? {
        guard isConfigured else { return nil }

        do {
            let info: CustomerInfo
            if let userID {
                if Purchases.shared.appUserID == userID {
                    info = try await Purchases.shared.customerInfo()
                } else {
                    info = try await Purchases.shared.logIn(userID).customerInfo
                }
                // PostHog identifies people by the Firebase uid too.
                Purchases.shared.attribution.setPostHogUserID(userID)
            } else if !Purchases.shared.isAnonymous {
                info = try await Purchases.shared.logOut()
            } else {
                info = try await Purchases.shared.customerInfo()
            }
            return premiumState(from: info)
        } catch {
            print("AIscend RevenueCat identify failed:", error.localizedDescription)
            return nil
        }
    }

    static func purchase(productID: String) async -> RevenueCatPurchaseResult {
        guard isConfigured else { return .productUnavailable }
        guard let product = await storeProduct(for: productID) else {
            return .productUnavailable
        }

        do {
            let result = try await Purchases.shared.purchase(product: product)
            return result.userCancelled ? .cancelled : .completed(premiumState(from: result.customerInfo))
        } catch let error as RevenueCat.ErrorCode where error == .purchaseCancelledError {
            return .cancelled
        } catch let error as RevenueCat.ErrorCode where error == .paymentPendingError {
            return .pending
        } catch {
            return .failed(error)
        }
    }

    /// The plans in the offering RevenueCat serves this user (an Experiment picks it).
    /// Nil when RevenueCat is off or the offering has no product this build sells,
    /// e.g. the Test Store's own product IDs in Debug.
    static func currentPaywallOffering() async -> PaywallOffering? {
        #if DEBUG
        // Simulator test of the variant against the local .storekit file:
        // launch with `-AIscendPaywallProducts AIscend_Pro_Yearly_1499,AIscend_Pro_Monthly_199`.
        if let override = UserDefaults.standard.string(forKey: "AIscendPaywallProducts") {
            return PaywallOffering(
                identifier: "debug_override",
                productIDs: override.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            )
        }
        #endif

        guard isConfigured, let offering = try? await Purchases.shared.offerings().current else { return nil }
        return PaywallOffering(
            identifier: offering.identifier,
            productIDs: offering.availablePackages.map(\.storeProduct.productIdentifier)
        )
    }

    static func restore() async throws -> RevenueCatPremiumState? {
        guard isConfigured else { return nil }
        return premiumState(from: try await Purchases.shared.restorePurchases())
    }

    /// Subscribers who bought before RevenueCat was added are unknown to it until their
    /// StoreKit history is uploaded. Do that once per account per install.
    static func syncExistingPurchasesOnce(userID: String) async -> RevenueCatPremiumState? {
        guard completesStoreKitTransactions else { return nil }

        let key = "aiscend.revenuecat.migrated.\(userID)"
        guard !UserDefaults.standard.bool(forKey: key) else { return nil }

        do {
            let info = try await Purchases.shared.syncPurchases()
            UserDefaults.standard.set(true, forKey: key)
            return premiumState(from: info)
        } catch {
            print("AIscend RevenueCat migration sync failed:", error.localizedDescription)
            return nil
        }
    }

    static func premiumStateUpdates() -> AsyncStream<RevenueCatPremiumState> {
        AsyncStream { continuation in
            guard isConfigured else {
                continuation.finish()
                return
            }

            let task = Task { @MainActor in
                for await info in Purchases.shared.customerInfoStream {
                    continuation.yield(premiumState(from: info))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Looks the plan up by App Store product ID first, then by package type in the
    /// current offering — the Test Store uses its own IDs (weekly/monthly/yearly).
    private static func storeProduct(for productID: String) async -> StoreProduct? {
        if let product = await Purchases.shared.products([productID]).first {
            return product
        }

        let packageType: PackageType
        switch StoreProductID(rawValue: productID) {
        case .weekly: packageType = .weekly
        case .monthly: packageType = .monthly
        case .yearly: packageType = .annual
        default: return nil
        }

        let offering = try? await Purchases.shared.offerings().current
        return offering?.availablePackages.first { $0.packageType == packageType }?.storeProduct
    }

    private static func premiumState(from info: CustomerInfo) -> RevenueCatPremiumState {
        guard let entitlement = info.entitlements[premiumEntitlementID], entitlement.isActive else {
            return .inactive
        }
        return RevenueCatPremiumState(
            isActive: true,
            productID: entitlement.productIdentifier,
            expiresAt: entitlement.expirationDate
        )
    }

    private static var apiKey: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_API_KEY") as? String else {
            return nil
        }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains("$(") else { return nil }

        #if !DEBUG
        // The SDK crashes on purpose when a Test Store key reaches a release/TestFlight build.
        guard !key.hasPrefix("test_") else {
            print("AIscend RevenueCat: ignoring Test Store key in a release build.")
            return nil
        }
        #endif

        return key
    }
}
