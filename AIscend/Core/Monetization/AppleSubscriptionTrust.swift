//
//  AppleSubscriptionTrust.swift
//  AIscend
//
//  "You can't get trapped" controls for Apple subscribers: the renewal
//  reminder and the one-time "Don't renew" prompt after buying.
//  Web (Stripe) subscribers never reach any of this.
//

import Foundation
import StoreKit
import UserNotifications

/// The Apple subscription on this device's Apple ID, read straight from StoreKit
/// (RevenueCat purchases land in the same transaction history).
struct AppleSubscriptionSnapshot: Equatable {
    let transactionID: UInt64
    let renewalDate: Date?
    let willAutoRenew: Bool

    static func current() async -> AppleSubscriptionSnapshot? {
        let premiumIDs = Set(StoreProductID.premiumSubscriptions.map(\.rawValue))
        var latest: StoreKit.Transaction?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  premiumIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if (transaction.expirationDate ?? .distantPast) > (latest?.expirationDate ?? .distantPast) {
                latest = transaction
            }
        }
        guard let latest else { return nil }

        var willAutoRenew = false
        if let status = await latest.subscriptionStatus,
           case .verified(let renewal) = status.renewalInfo {
            willAutoRenew = renewal.willAutoRenew
        }
        return AppleSubscriptionSnapshot(
            transactionID: latest.id,
            renewalDate: latest.expirationDate,
            willAutoRenew: willAutoRenew
        )
    }
}

enum SubscriptionRenewalReminder {
    static let identifier = "aiscend.billing.renewalReminder"
    static let daysBefore = 2
    static let hour = 10

    /// 10:00 local, two calendar days before the renewal day.
    /// Rule: if that moment has already passed (renewal within ~2 days, e.g. a
    /// sandbox renewal or an app opened late), no reminder: a late "renews soon"
    /// at a random hour reads like spam, and Settings still shows the date.
    static func fireDate(
        renewalDate: Date?,
        willAutoRenew: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Date? {
        guard willAutoRenew, let renewalDate,
              let day = calendar.date(byAdding: .day, value: -daysBefore, to: calendar.startOfDay(for: renewalDate)),
              let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
              fire > now, fire < renewalDate else { return nil }
        return fire
    }

    static func request(renewalDate: Date, fireDate: Date, calendar: Calendar = .current) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Premium renews in 2 days"
        content.body = "Your plan renews on \(renewalDate.formatted(.dateTime.weekday(.wide).day().month(.wide))). "
            + "Want to stop it? Tap to manage or cancel. You keep Premium until then."
        content.sound = .default
        content.userInfo = ["deep_link": "aiscend://subscription"]
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        return UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }
}

/// One-shot "Don't renew?" prompt owed after an Apple purchase. The paywall's
/// welcome tour shows it inline; buyers who never see the tour (onboarding,
/// scan unlock) get it once on the main tabs.
enum DontRenewPrompt {
    private static let key = "aiscend.billing.dontRenewPromptPending"

    static var isPending: Bool { UserDefaults.standard.bool(forKey: key) }
    static func markPending() { UserDefaults.standard.set(true, forKey: key) }
    static func markShown() { UserDefaults.standard.removeObject(forKey: key) }
}
