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

enum AIScendPremiumGateMode: String, CaseIterable, Sendable {
    case fullLock
    case partialPreview
    case blurredContent
    case lockedAction
    case postActionPaywall
}

enum AIScendPremiumFeature: String, CaseIterable, Identifiable {
    case fullScanReport
    case advancedHarmony
    case mogBattleGeneration
    case personalisedSkinRoutine
    case advancedRatings
    case advancedPeptides
    case fullRoutine
    case styleAnalysis
    case voiceMaxxing
    case lockedScanDiagnostics
    case scanTransformation
    case glowUpRoutine
    case glowUpProgress
    case previousScanHistory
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
        case .fullScanReport,
             .advancedHarmony,
             .mogBattleGeneration,
             .personalisedSkinRoutine,
             .advancedRatings,
             .advancedPeptides,
             .fullRoutine,
             .styleAnalysis,
             .voiceMaxxing,
             .lockedScanDiagnostics,
             .scanTransformation,
             .glowUpRoutine,
             .glowUpProgress,
             .previousScanHistory,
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
        case .fullScanReport, .advancedHarmony, .lockedScanDiagnostics, .previousScanHistory:
            .diagnostics
        case .mogBattleGeneration:
            .mogBattle
        case .personalisedSkinRoutine:
            .skin
        case .advancedRatings:
            .ratings
        case .advancedPeptides:
            .peptides
        case .fullRoutine:
            .routine
        case .styleAnalysis:
            .style
        case .voiceMaxxing:
            .voice
        case .scanTransformation:
            .transformation
        case .glowUpRoutine,
             .glowUpProgress,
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
        case .fullScanReport, .advancedHarmony, .mogBattleGeneration, .personalisedSkinRoutine,
             .advancedRatings, .advancedPeptides, .fullRoutine, .styleAnalysis, .voiceMaxxing,
             .lockedScanDiagnostics, .scanTransformation, .glowUpRoutine, .glowUpProgress,
             .previousScanHistory, .dailyPhotoProgress, .dailyRoutineAdvanced, .routineSkinCare,
             .routineWeekly, .routineLeaderboard, .nutritionStrategy, .chatQuota, .challenge:
            .standard
        }
    }

    var canonicalPaywallPlacement: PaywallPlacement {
        switch self {
        case .fullScanReport, .advancedHarmony, .lockedScanDiagnostics, .previousScanHistory:
            .lockedScanSection
        case .scanTransformation:
            .scanPremiumPush
        case .mogBattleGeneration:
            .mogBattleReview
        case .personalisedSkinRoutine:
            .skinRoutine
        case .styleAnalysis:
            .styleAnalysis
        case .voiceMaxxing:
            .voiceAnalysis
        case .advancedRatings:
            .ratingsAnalytics
        case .advancedPeptides:
            .peptidesAnalytics
        case .chatQuota:
            .aiCoachLimit
        case .glowUpProgress, .dailyPhotoProgress:
            .progressComparison
        case .challenge:
            .premiumChallenge
        case .fullRoutine, .glowUpRoutine, .dailyRoutineAdvanced, .routineSkinCare,
             .routineWeekly, .routineLeaderboard, .nutritionStrategy:
            .routineGeneration
        }
    }

    var paywallPlacement: String {
        switch self {
        case .fullScanReport:
            return "full_scan_report"
        case .advancedHarmony:
            return "advanced_harmony"
        case .mogBattleGeneration:
            return "mog_battle_generation"
        case .personalisedSkinRoutine:
            return "personalised_skin_routine"
        case .advancedRatings:
            return "advanced_ratings"
        case .advancedPeptides:
            return "advanced_peptides"
        case .fullRoutine:
            return "full_routine"
        case .styleAnalysis:
            return "style_analysis"
        case .voiceMaxxing:
            return "voice_maxxing"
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

/// Pure, testable access policy. Runtime entitlement still comes exclusively from
/// `PremiumAccessManager.isPremium`; this type only defines feature boundaries.
enum AIScendPremiumAccessPolicy {
    static func canAccess(_ feature: AIScendPremiumFeature, isPremium: Bool) -> Bool {
        isPremium || !feature.requiresPremium
    }

    static let freeHarmonySections: Set<ScanResultsPageID> = [
        .overview, .facialScoring, .harmony, .eyes, .jaw, .premiumPush, .done
    ]

    static let freePillarCount = 2
    static let freeRepresentativeRankingCount = 2
    static let freeRoutineTaskLimit = 5

    static func gateMode(for feature: AIScendPremiumFeature) -> AIScendPremiumGateMode {
        switch feature {
        case .mogBattleGeneration, .voiceMaxxing:
            .lockedAction
        case .scanTransformation:
            .postActionPaywall
        case .fullScanReport, .advancedHarmony, .lockedScanDiagnostics,
             .personalisedSkinRoutine, .advancedRatings, .advancedPeptides,
             .fullRoutine, .previousScanHistory, .dailyPhotoProgress,
             .glowUpProgress, .routineWeekly:
            .partialPreview
        case .styleAnalysis, .glowUpRoutine, .dailyRoutineAdvanced,
             .routineSkinCare, .routineLeaderboard, .nutritionStrategy,
             .chatQuota, .challenge:
            .fullLock
        }
    }
}

/// Prevents an automatic conversion screen from reopening for the same completed
/// action. Explicit taps on locked features deliberately bypass this store.
@MainActor
final class AIScendAutomaticPaywallSuppressionStore {
    static let shared = AIScendAutomaticPaywallSuppressionStore()

    private let defaults: UserDefaults
    private let storageKey: String
    private var presentedThisSession: Set<String> = []

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "aiscend.premium.automatic-paywalls.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    func shouldPresent(
        feature: AIScendPremiumFeature,
        contextID: String,
        userID: String?,
        isPremium: Bool
    ) -> Bool {
        guard !isPremium else { return false }

        let trimmedContext = contextID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContext.isEmpty else { return false }

        let key = Self.stableKey(
            "\(userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "anonymous")|\(feature.rawValue)|\(trimmedContext)"
        )
        var persisted = Set(defaults.stringArray(forKey: storageKey) ?? [])
        guard !presentedThisSession.contains(key), !persisted.contains(key) else {
            return false
        }

        presentedThisSession.insert(key)
        persisted.insert(key)
        defaults.set(Array(persisted.suffix(256)), forKey: storageKey)
        return true
    }

    private static func stableKey(_ value: String) -> String {
        // Stable FNV-1a avoids writing account or scan identifiers to defaults.
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }
}
