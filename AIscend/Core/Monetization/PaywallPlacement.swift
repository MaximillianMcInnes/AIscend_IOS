//
//  PaywallPlacement.swift
//  AIscend
//

import Foundation

enum PaywallPlacement: String, CaseIterable, Codable, Hashable, Sendable {
    case onboardingResultReveal
    case lockedScanSection
    case aiCoachLimit
    case progressComparison
    case premiumChallenge
    case routineGeneration
    case referralBoost
    case streakReward

    var title: String {
        switch self {
        case .onboardingResultReveal:
            "Your full AIscend plan is ready"
        case .lockedScanSection:
            "Unlock your full facial analysis"
        case .aiCoachLimit:
            "Keep your AI coach unlocked"
        case .progressComparison:
            "Unlock progress comparisons"
        case .premiumChallenge:
            "Enter the Premium challenge"
        case .routineGeneration:
            "Generate your custom glow-up routine"
        case .referralBoost:
            "Unlock referral boosts"
        case .streakReward:
            "Unlock premium streak rewards"
        }
    }

    var trigger: String {
        switch self {
        case .onboardingResultReveal:
            "onboarding_result_reveal"
        case .lockedScanSection:
            "locked_scan_section"
        case .aiCoachLimit:
            "ai_coach_free_limit"
        case .progressComparison:
            "progress_comparison"
        case .premiumChallenge:
            "premium_challenge"
        case .routineGeneration:
            "routine_generation"
        case .referralBoost:
            "referral_boost"
        case .streakReward:
            "streak_reward"
        }
    }

    var allowsSingleReportFallback: Bool {
        switch self {
        case .onboardingResultReveal, .lockedScanSection:
            true
        case .aiCoachLimit, .progressComparison, .premiumChallenge, .routineGeneration, .referralBoost, .streakReward:
            false
        }
    }
}
