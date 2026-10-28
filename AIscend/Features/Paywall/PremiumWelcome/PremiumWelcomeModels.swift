//
//  PremiumWelcomeModels.swift
//  AIscend
//

import Foundation

/// A group of premium features taught together in the post-purchase tour and
/// tracked as one quest on the Home premium checklist.
enum PremiumPillar: String, CaseIterable, Identifiable, Codable, Sendable {
    case scanReport
    case skinLabs
    case glowUpRoutine
    case progressTracking
    case aiCoach
    case battlesAndRatings
    case styleAndVoice
    case protocols

    var id: String { rawValue }

    init(feature: AIScendPremiumFeature) {
        switch feature {
        case .fullScanReport, .advancedHarmony, .lockedScanDiagnostics, .scanTransformation, .previousScanHistory:
            self = .scanReport
        case .personalisedSkinRoutine:
            self = .skinLabs
        case .fullRoutine, .glowUpRoutine, .dailyRoutineAdvanced, .routineSkinCare, .routineWeekly, .nutritionStrategy:
            self = .glowUpRoutine
        case .glowUpProgress, .dailyPhotoProgress:
            self = .progressTracking
        case .chatQuota:
            self = .aiCoach
        case .mogBattleGeneration, .advancedRatings, .routineLeaderboard, .challenge:
            self = .battlesAndRatings
        case .styleAnalysis, .voiceMaxxing:
            self = .styleAndVoice
        case .advancedPeptides:
            self = .protocols
        }
    }

    var title: String {
        switch self {
        case .scanReport: "Full Scan Report"
        case .skinLabs: "Skin Labs"
        case .glowUpRoutine: "Glow-Up Routine"
        case .progressTracking: "Progress Tracking"
        case .aiCoach: "Unlimited AI Coach"
        case .battlesAndRatings: "Mog Battle"
        case .styleAndVoice: "Style & Voice"
        case .protocols: "Protocols & Peptides"
        }
    }

    var symbol: String {
        switch self {
        case .scanReport: "viewfinder"
        case .skinLabs: "drop.fill"
        case .glowUpRoutine: "sparkles"
        case .progressTracking: "chart.line.uptrend.xyaxis"
        case .aiCoach: "bubble.left.and.text.bubble.right.fill"
        case .battlesAndRatings: "bolt.shield.fill"
        case .styleAndVoice: "tshirt.fill"
        case .protocols: "cross.vial.fill"
        }
    }

    var headline: String {
        switch self {
        case .scanReport: "Every layer of your scan is open"
        case .skinLabs: "A skin routine built from your face"
        case .glowUpRoutine: "Your full glow-up plan, day by day"
        case .progressTracking: "See your change over time"
        case .aiCoach: "Ask your coach anything, no limits"
        case .battlesAndRatings: "Go head-to-head with a friend"
        case .styleAndVoice: "Dress and sound the part"
        case .protocols: "Track protocols with precision"
        }
    }

    var bullets: [String] {
        switch self {
        case .scanReport:
            [
                "Jaw, side profile, eyes, lips and harmony breakdowns",
                "The explanation behind every score",
                "Your full scan history to compare against"
            ]
        case .skinLabs:
            [
                "Detailed skin findings from your photos",
                "Personalised AM and PM steps",
                "Rescan to see what's improving"
            ]
        case .glowUpRoutine:
            [
                "A routine generated from your scan results",
                "Advanced daily, skincare and weekly tasks",
                "Nutrition strategy aligned to your goals"
            ]
        case .progressTracking:
            [
                "Daily photo timeline with side-by-side comparisons",
                "Glow-up deltas between scans",
                "Streaks that keep you consistent"
            ]
        case .aiCoach:
            [
                "No monthly chat cap",
                "Answers that use your scan and routine",
                "Pick up past conversations any time"
            ]
        case .battlesAndRatings:
            [
                "Run head-to-head Mog Battles",
                "Advanced ratings analytics and leaderboards",
                "Join premium challenges"
            ]
        case .styleAndVoice:
            [
                "Colour analysis and clothing guidance for your features",
                "Voice analysis with daily training",
                "Recommendations that update as you progress"
            ]
        case .protocols:
            [
                "Advanced peptide and compound tracking",
                "Active level charts and dosing logs",
                "Bloodwork and journal insights"
            ]
        }
    }

    var questTitle: String {
        switch self {
        case .scanReport: "Run a full face scan"
        case .skinLabs: "Open Skin Labs"
        case .glowUpRoutine: "Open your glow-up routine"
        case .progressTracking: "Take your first progress photo"
        case .aiCoach: "Ask the AI coach a question"
        case .battlesAndRatings: "Start a Mog Battle"
        case .styleAndVoice: "Check your style guide"
        case .protocols: "Explore protocol tracking"
        }
    }

    /// The pillar the user bought from comes first, followed by the rest in declaration order.
    static func tourOrder(startingWith feature: AIScendPremiumFeature) -> [PremiumPillar] {
        let first = PremiumPillar(feature: feature)
        return [first] + allCases.filter { $0 != first }
    }
}
