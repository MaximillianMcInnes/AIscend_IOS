//
//  AIScendPremiumAccess.swift
//  AIscend
//

import Foundation

enum AIScendUserAccessPlan: String {
    case free
    case premium

    var isPremium: Bool {
        self == .premium
    }

    func canOpen(_ feature: AIScendPremiumFeature) -> Bool {
        isPremium || !feature.requiresPremium
    }
}

enum AIScendPremiumFeature: String, CaseIterable, Identifiable {
    case lockedScanDiagnostics
    case scanTransformation
    case glowUpRoutine
    case glowUpProgress
    case previousScanHistory
    case aiRoadmap
    case dailyPhotoProgress
    case dailyRoutineAdvanced
    case routineSkinCare
    case routineWeekly
    case routineLeaderboard
    case nutritionStrategy
    case chatQuota
    case challenge

    var id: String { rawValue }

    var requiresPremium: Bool {
        switch self {
        case .lockedScanDiagnostics,
             .scanTransformation,
             .glowUpRoutine,
             .glowUpProgress,
             .previousScanHistory,
             .aiRoadmap,
             .dailyPhotoProgress,
             .dailyRoutineAdvanced,
             .routineSkinCare,
             .routineWeekly,
             .routineLeaderboard,
             .nutritionStrategy,
             .chatQuota,
             .challenge:
            true
        }
    }

    var paywallVariant: AIScendPremiumPaywallVariant {
        switch self {
        case .lockedScanDiagnostics, .previousScanHistory:
            .diagnostics
        case .scanTransformation:
            .transformation
        case .glowUpRoutine,
             .glowUpProgress,
             .aiRoadmap,
             .dailyPhotoProgress,
             .dailyRoutineAdvanced,
             .routineSkinCare,
             .routineWeekly,
             .routineLeaderboard,
             .nutritionStrategy,
             .challenge:
            .progress
        case .chatQuota:
            .chat
        }
    }

    var paywallOffer: AIScendPremiumPaywallOffer {
        switch self {
        case .lockedScanDiagnostics, .scanTransformation, .glowUpRoutine, .glowUpProgress, .previousScanHistory, .aiRoadmap, .dailyPhotoProgress, .dailyRoutineAdvanced, .routineSkinCare, .routineWeekly, .routineLeaderboard, .nutritionStrategy, .chatQuota, .challenge:
            .threeDayTrial
        }
    }

    var paywallPlacement: String {
        switch self {
        case .chatQuota:
            return "chat_limit_reached"
        case .lockedScanDiagnostics:
            return "scan_results_premium_gate"
        case .previousScanHistory:
            return "previous_scan_locked"
        case .routineSkinCare:
            return "routine_skin_care_locked"
        case .routineWeekly:
            return "routine_weekly_locked"
        case .routineLeaderboard:
            return "routine_leaderboard_locked"
        case .dailyRoutineAdvanced:
            return "daily_routine_advanced_locked"
        case .challenge:
            return "challenge_locked"
        default:
            break
        }

        return "aiscend_paywall_\(rawValue)"
    }

    var analyticsParams: [String: Any] {
        [
            "feature": rawValue,
            "requires_premium": requiresPremium,
            "paywall_variant": paywallVariant.rawValue,
            "offer": paywallOffer.rawValue
        ]
    }
}
