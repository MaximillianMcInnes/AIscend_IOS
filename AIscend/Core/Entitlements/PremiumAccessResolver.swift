//
//  PremiumAccessResolver.swift
//  AIscend
//

import Foundation

enum PremiumAccessResolver {
    static func hasPremium(subscription: String?, premiumUntil: Date?, lifetimePremium: Bool) -> Bool {
        if lifetimePremium {
            return true
        }

        let normalizedSubscription = subscription?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if normalizedSubscription == "paid" || normalizedSubscription == "lifetime" {
            return true
        }

        if normalizedSubscription == "referralpremium",
           let premiumUntil,
           premiumUntil > Date()
        {
            return true
        }

        return false
    }

    /// Covers clock skew and a renewal notification that is still in flight.
    static let appleExpiryTolerance: TimeInterval = 2 * 24 * 60 * 60

    /// Expiry of an App Store subscription recorded on Users/{uid} by the verify
    /// endpoint/webhook (`apple.expiresDate` or `billing.currentPeriodEnd`, epoch
    /// milliseconds). Nil for Stripe, referral, lifetime or unknown sources.
    static func appleSubscriptionExpiry(in data: [String: Any]) -> Date? {
        let billing = data["billing"] as? [String: Any] ?? [:]
        let apple = data["apple"] as? [String: Any] ?? [:]
        let source = ((data["subscriptionSource"] as? String) ?? (billing["provider"] as? String))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let hasStripe = ["stripeSubscriptionId", "stripeSubscriptionID"].contains {
            !((data[$0] as? String)?.isEmpty ?? true)
        }
        guard source == "apple", !hasStripe else { return nil }

        let milliseconds = [apple["expiresDate"], billing["currentPeriodEnd"]]
            .compactMap { ($0 as? NSNumber)?.doubleValue }
            .filter { $0 > 0 }
            .max()
        return milliseconds.map { Date(timeIntervalSince1970: $0 / 1000) }
    }

    /// The Apple webhook only downgrades the account a subscription is currently
    /// mapped to, so a "Paid" flag can outlive the subscription. Past Apple's
    /// expiry (plus tolerance) the server flag no longer grants Premium; StoreKit
    /// and RevenueCat still do for the Apple ID that actually pays.
    static func hasLapsedAppleSubscription(_ data: [String: Any], now: Date = Date()) -> Bool {
        guard let expiry = appleSubscriptionExpiry(in: data) else { return false }
        return expiry.addingTimeInterval(appleExpiryTolerance) < now
    }
}
