//
//  PremiumAccessResolverTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct PremiumAccessResolverTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func milliseconds(_ date: Date) -> NSNumber {
        NSNumber(value: date.timeIntervalSince1970 * 1000)
    }

    private func appleUser(expiresAt: Date) -> [String: Any] {
        [
            "subscription": "Paid",
            "subscriptionSource": "apple",
            "apple": ["expiresDate": milliseconds(expiresAt)],
            "billing": ["provider": "apple", "currentPeriodEnd": milliseconds(expiresAt)]
        ]
    }

    @Test func activeAppleSubscriptionIsNotLapsed() {
        let data = appleUser(expiresAt: now.addingTimeInterval(3 * 86_400))
        #expect(!PremiumAccessResolver.hasLapsedAppleSubscription(data, now: now))
    }

    @Test func recentlyExpiredAppleSubscriptionIsWithinTolerance() {
        let data = appleUser(expiresAt: now.addingTimeInterval(-86_400))
        #expect(!PremiumAccessResolver.hasLapsedAppleSubscription(data, now: now))
    }

    @Test func staleAppleSubscriptionIsLapsed() {
        let data = appleUser(expiresAt: now.addingTimeInterval(-10 * 86_400))
        #expect(PremiumAccessResolver.hasLapsedAppleSubscription(data, now: now))
    }

    @Test func latestOfAppleAndBillingExpiryWins() {
        var data = appleUser(expiresAt: now.addingTimeInterval(-10 * 86_400))
        data["billing"] = ["provider": "apple", "currentPeriodEnd": milliseconds(now.addingTimeInterval(86_400))]
        #expect(!PremiumAccessResolver.hasLapsedAppleSubscription(data, now: now))
    }

    @Test func stripeSubscribersAreNeverJudgedByAppleExpiry() {
        var data = appleUser(expiresAt: now.addingTimeInterval(-30 * 86_400))
        data["stripeSubscriptionId"] = "sub_123"
        #expect(!PremiumAccessResolver.hasLapsedAppleSubscription(data, now: now))
    }

    @Test func nonAppleSourcesAreIgnored() {
        let data: [String: Any] = ["subscription": "Paid", "apple": ["expiresDate": milliseconds(now.addingTimeInterval(-30 * 86_400))]]
        #expect(PremiumAccessResolver.appleSubscriptionExpiry(in: data) == nil)
        #expect(!PremiumAccessResolver.hasLapsedAppleSubscription(data, now: now))
    }

    @Test func paidAndLifetimeStillResolveAsPremium() {
        #expect(PremiumAccessResolver.hasPremium(subscription: "Paid", premiumUntil: nil, lifetimePremium: false))
        #expect(PremiumAccessResolver.hasPremium(subscription: "free", premiumUntil: nil, lifetimePremium: true))
        #expect(!PremiumAccessResolver.hasPremium(subscription: "Free", premiumUntil: nil, lifetimePremium: false))
        #expect(!PremiumAccessResolver.hasPremium(subscription: "referralPremium", premiumUntil: now.addingTimeInterval(-1), lifetimePremium: false))
    }
}
