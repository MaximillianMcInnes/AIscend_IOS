//
//  SubscriptionModels.swift
//  AIscend
//

import Foundation
import StoreKit

enum StoreProductID: String, CaseIterable, Codable, Hashable, Sendable {
    case weekly = "AIscend_Weekly_Yearly"
    case monthly = "AIscend_Pro_Monthly"
    case yearly = "AIscend_Pro_Yearly"
    // Price-test variant (RevenueCat offering `no_trial_199`): £1.99/month, £14.99/year.
    case monthly199 = "AIscend_Pro_Monthly_199"
    case yearly1499 = "AIscend_Pro_Yearly_1499"
    case singleReport = "aiscend_single_ai_report"

    /// Display order everywhere: weekly ("Most Popular"), then yearly ("Best Value"), then monthly.
    /// Yearly is ticked by default (buyers read a pre-ticked weekly plan as a trap). Which plans a user sees comes from the RevenueCat offering (`PaywallOffering`).
    /// Weekly's price (£2.49) is set in App Store Connect, never here.
    static let premiumSubscriptions: [StoreProductID] = [
        .weekly,
        .yearly,
        .monthly,
        .yearly1499,
        .monthly199
    ]

    static let defaultPaywallSelection: StoreProductID = .yearly

    var paywallBadge: String? {
        switch self {
        case .weekly: "Most Popular"
        case .yearly, .yearly1499: "Best Value"
        case .monthly, .monthly199, .singleReport: nil
        }
    }

    var plan: SubscriptionPlan {
        switch self {
        case .weekly:
            .weekly
        case .monthly, .monthly199:
            .monthly
        case .yearly, .yearly1499:
            .yearly
        case .singleReport:
            .singleReport
        }
    }
}

/// The plans the current RevenueCat offering sells, so a price test can swap plans
/// without an app update.
struct PaywallOffering: Equatable, Sendable {
    let identifier: String
    let plans: [StoreProductID]

    /// Today's plans, used when RevenueCat is off or its offering holds nothing this build sells.
    static let control = PaywallOffering(identifier: "local_default", plans: [.weekly, .yearly, .monthly])

    init(identifier: String, plans: [StoreProductID]) {
        self.identifier = identifier
        self.plans = plans
    }

    /// Nil when none of `productIDs` is a subscription this build knows.
    init?(identifier: String, productIDs: [String]) {
        let plans = StoreProductID.premiumSubscriptions.filter { productIDs.contains($0.rawValue) }
        guard !plans.isEmpty else { return nil }
        self.init(identifier: identifier, plans: plans)
    }

    /// The offering's yearly plan when it has one, otherwise its first plan.
    var defaultSelection: StoreProductID {
        plans.first { $0.plan == .yearly } ?? plans.first ?? StoreProductID.defaultPaywallSelection
    }
}

enum UserEntitlement: String, Codable, Hashable, Sendable {
    case free
    case premium
}

enum SubscriptionPlan: String, Codable, Hashable, Sendable {
    case weekly
    case monthly
    case yearly
    case singleReport = "single_report"
    case none

    var analyticsValue: String {
        switch self {
        case .weekly:
            "weekly"
        case .monthly:
            "monthly"
        case .yearly:
            "yearly"
        case .singleReport:
            "single_report"
        case .none:
            "none"
        }
    }
}

enum SubscriptionLifecycleStatus: String, Codable, Hashable, Sendable {
    case active
    case expired
    case billingIssue = "billing_issue"
    case cancelled
    case unknown
}

enum PurchaseState: Equatable, Sendable {
    case idle
    case loading
    case purchasing(StoreProductID)
    case purchased(StoreProductID)
    case restored
    case failed(String)
}

struct EntitlementSnapshot: Codable, Equatable, Sendable {
    var entitlement: UserEntitlement
    var plan: SubscriptionPlan
    var premiumUntil: Date?
    var subscriptionStatus: SubscriptionLifecycleStatus
    var updatedAt: Date

    static let free = EntitlementSnapshot(
        entitlement: .free,
        plan: .none,
        premiumUntil: nil,
        subscriptionStatus: .unknown,
        updatedAt: .now
    )
}

extension Product {
    var aiscendProductID: StoreProductID? {
        StoreProductID(rawValue: id)
    }

    var aiscendPlan: SubscriptionPlan {
        aiscendProductID?.plan ?? .none
    }
}
