//
//  SubscriptionModels.swift
//  AIscend
//

import Foundation
import StoreKit

enum StoreProductID: String, CaseIterable, Codable, Hashable, Sendable {
    case monthly = "aiscend_premium_monthly"
    case yearly = "aiscend_premium_yearly"
    case singleReport = "aiscend_single_ai_report"

    var plan: SubscriptionPlan {
        switch self {
        case .monthly:
            .monthly
        case .yearly:
            .yearly
        case .singleReport:
            .singleReport
        }
    }
}

enum UserEntitlement: String, Codable, Hashable, Sendable {
    case free
    case premium
}

enum SubscriptionPlan: String, Codable, Hashable, Sendable {
    case monthly
    case yearly
    case singleReport = "single_report"
    case none

    var analyticsValue: String {
        switch self {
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
