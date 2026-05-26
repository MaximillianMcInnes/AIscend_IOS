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
}

