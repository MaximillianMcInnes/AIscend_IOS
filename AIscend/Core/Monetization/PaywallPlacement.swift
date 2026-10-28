//
//  PaywallPlacement.swift
//  AIscend
//

import Foundation

/// Privacy-safe product moments used for paywall copy, analytics, and experiments.
/// Raw scan identifiers and user-generated values never belong in this type.
enum PaywallPlacement: String, CaseIterable, Codable, Hashable, Sendable {
    case onboardingResultReveal
    case postSignInWelcome
    case scanPremiumPush
    case lockedScanSection
    case aiCoachLimit
    case progressComparison
    case premiumChallenge
    case routineGeneration
    case mogBattleReview
    case skinRoutine
    case styleAnalysis
    case voiceAnalysis
    case ratingsAnalytics
    case peptidesAnalytics
    case profileUpgrade
    case referralBoost
    case streakReward
    case widgetUnlock
    case dailyNudge

    var title: String {
        switch self {
        case .onboardingResultReveal: "Your personalised preview is ready"
        case .postSignInWelcome: "Turn your first scan into a complete plan"
        case .scanPremiumPush: "Keep exploring your completed scan"
        case .lockedScanSection: "Unlock the rest of your facial analysis"
        case .aiCoachLimit: "Continue your AI coaching"
        case .progressComparison: "Compare your progress over time"
        case .premiumChallenge: "Enter the Premium challenge"
        case .routineGeneration: "Open your complete adaptive routine"
        case .mogBattleReview: "Run the matchup you prepared"
        case .skinRoutine: "Build a routine from your skin findings"
        case .styleAnalysis: "Open your scan-derived style guidance"
        case .voiceAnalysis: "Analyse the recording you prepared"
        case .ratingsAnalytics: "See the detail behind your ratings"
        case .peptidesAnalytics: "Add long-term insight to daily tracking"
        case .profileUpgrade: "Choose the Premium plan that fits you"
        case .referralBoost: "Unlock referral boosts"
        case .streakReward: "Unlock Premium streak rewards"
        case .widgetUnlock: "Unlock every Home Screen widget"
        case .dailyNudge: "Unlock everything in AIscend"
        }
    }

    var trigger: String {
        switch self {
        case .onboardingResultReveal: "onboarding_result_reveal"
        case .postSignInWelcome: "post_sign_in_welcome"
        case .scanPremiumPush: "scan_premium_push"
        case .lockedScanSection: "locked_scan_section"
        case .aiCoachLimit: "ai_coach_free_limit"
        case .progressComparison: "progress_comparison"
        case .premiumChallenge: "premium_challenge"
        case .routineGeneration: "routine_generation"
        case .mogBattleReview: "mog_battle_review"
        case .skinRoutine: "skin_routine"
        case .styleAnalysis: "style_analysis"
        case .voiceAnalysis: "voice_analysis"
        case .ratingsAnalytics: "ratings_analytics"
        case .peptidesAnalytics: "peptides_analytics"
        case .profileUpgrade: "profile_upgrade"
        case .referralBoost: "referral_boost"
        case .streakReward: "streak_reward"
        case .widgetUnlock: "widget_unlock"
        case .dailyNudge: "daily_nudge"
        }
    }

    var defaultFeature: AIScendPremiumFeature {
        switch self {
        case .onboardingResultReveal, .postSignInWelcome, .scanPremiumPush:
            .scanTransformation
        case .lockedScanSection:
            .lockedScanDiagnostics
        case .aiCoachLimit:
            .chatQuota
        case .progressComparison:
            .glowUpProgress
        case .premiumChallenge:
            .challenge
        case .routineGeneration:
            .fullRoutine
        case .mogBattleReview:
            .mogBattleGeneration
        case .skinRoutine:
            .personalisedSkinRoutine
        case .styleAnalysis:
            .styleAnalysis
        case .voiceAnalysis:
            .voiceMaxxing
        case .ratingsAnalytics:
            .advancedRatings
        case .peptidesAnalytics:
            .advancedPeptides
        case .profileUpgrade, .referralBoost, .widgetUnlock, .dailyNudge:
            .glowUpProgress
        case .streakReward:
            .dailyRoutineAdvanced
        }
    }
}
