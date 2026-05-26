//
//  ReferralModels.swift
//  AIscend
//

import Foundation

struct ReferralCodeResponse: Codable, Equatable {
    let success: Bool
    let referralCode: String?
    let message: String?
    let error: String?
}

struct ReferralActivationResponse: Codable, Equatable {
    let success: Bool
    let alreadyProcessed: Bool?
    let message: String?
    let referrerUid: String?
    let newReferralCount: Int?
    let error: String?
}

struct ReferralRedeemResponse: Codable, Equatable {
    let success: Bool
    let redeemed: Bool?
    let message: String?
    let qualifiedCount: Int?
    let newMilestones: [Int]?
    let premiumDaysAdded: Int?
    let rewards: [String]?
    let error: String?
}

struct ReferralAccessStatus: Codable, Equatable {
    let success: Bool
    let hasPremium: Bool
    let subscription: String?
    let lifetimePremium: Bool?
    let premiumUntil: String?
    let error: String?
}

struct ReferralMilestone: Identifiable, Hashable {
    let count: Int
    let title: String
    let description: String

    var id: Int { count }

    static let all: [ReferralMilestone] = [
        ReferralMilestone(count: 3, title: "Starter Boost", description: "3 days of Premium"),
        ReferralMilestone(count: 10, title: "Referral Badge", description: "14 Premium Days + Referral Badge"),
        ReferralMilestone(count: 20, title: "Glow Status", description: "1 Month Premium + Animated Profile Glow"),
        ReferralMilestone(count: 35, title: "Theme Unlock", description: "Dashboard Theme + Premium Month"),
        ReferralMilestone(count: 50, title: "Founder Tier", description: "Founder Badge, Beta Access and Premium Boost"),
        ReferralMilestone(count: 100, title: "AIscend Ambassador", description: "Lifetime Premium + Ambassador Status")
    ]
}

