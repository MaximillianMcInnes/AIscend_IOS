//
//  PremiumValueContext.swift
//  AIscend
//

import Foundation

enum PremiumConversionSurface: String, Codable, Hashable, Sendable {
    case direct
    case contextual
    case onboarding
}

enum PremiumValueSourceKind: String, Codable, Hashable, Sendable {
    case completedResult = "completed_result"
    case savedScan = "saved_scan"
    case routineProgress = "routine_progress"
    case selectedGoals = "selected_goals"
    case preparedAction = "prepared_action"
    case quickCalibration = "quick_calibration"
    case featurePreview = "feature_preview"
}

struct PremiumValueSignal: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let value: String
    let detail: String
    let symbol: String

    init(id: String, title: String, value: String, detail: String, symbol: String) {
        self.id = id
        self.title = title
        self.value = value
        self.detail = detail
        self.symbol = symbol
    }
}

/// Display-only context for a conversion journey. Personal values may be shown
/// in memory, but this type is never persisted or merged into analytics.
struct PremiumValueContext: Codable, Hashable, Sendable {
    var projection: PremiumScanProjection? = nil
    let eyebrow: String
    let title: String
    let summary: String
    let sourceKind: PremiumValueSourceKind
    let hasRealData: Bool
    let signals: [PremiumValueSignal]
    let calibrationPrompt: String?
    let calibrationOptions: [String]

    var needsCalibration: Bool {
        calibrationPrompt != nil && !calibrationOptions.isEmpty
    }
}

struct PremiumScanProjection: Codable, Hashable, Sendable {
    let baseline: Double
    let potential: Double
}

enum PremiumValueContextFactory {
    static func onboarding(
        firstName: String?,
        goalTitles: [String],
        generatedBestVersion: Bool
    ) -> PremiumValueContext {
        let cleanName = firstName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let greeting = cleanName.flatMap { $0.isEmpty ? nil : $0 }.map { "\($0), your starting direction is ready" }
            ?? "Your starting direction is ready"
        let cleanGoals = sanitizedGoals(goalTitles)
        let priorities = cleanGoals.isEmpty ? "Your first scan" : cleanGoals.prefix(3).joined(separator: " · ")

        return PremiumValueContext(
            eyebrow: generatedBestVersion ? "YOUR BEST VERSION" : "YOUR AISCEND DIRECTION",
            title: greeting,
            summary: generatedBestVersion
                ? "You have already seen the visual direction. Premium connects that reveal to the report, routine, and progress loop that can help you act on it."
                : "AIscend has used the priorities you selected to shape what your first scan and improvement plan should focus on.",
            sourceKind: generatedBestVersion ? .completedResult : .selectedGoals,
            hasRealData: generatedBestVersion,
            signals: [
                PremiumValueSignal(
                    id: "onboarding-priorities",
                    title: "Priority direction",
                    value: priorities,
                    detail: cleanGoals.isEmpty ? "Your first real scan will establish the baseline." : "Taken directly from your onboarding choices.",
                    symbol: "scope"
                ),
                PremiumValueSignal(
                    id: "onboarding-system",
                    title: "Next layer",
                    value: "Report + routine",
                    detail: "Premium connects analysis to an actionable improvement loop.",
                    symbol: "point.3.connected.trianglepath.dotted"
                )
            ],
            calibrationPrompt: "What should Premium help you do first?",
            calibrationOptions: ["Understand my full analysis", "Follow a clear daily plan", "Track progress over time"]
        )
    }

    static func contextual(
        feature: AIScendPremiumFeature,
        goalTitles: [String] = [],
        realSignals: [PremiumValueSignal] = [],
        sourceKind: PremiumValueSourceKind? = nil
    ) -> PremiumValueContext? {
        guard feature.usesValueFirstJourney else { return nil }

        let goals = sanitizedGoals(goalTitles)
        let hasRealData = !realSignals.isEmpty
        let resolvedSource = sourceKind ?? (hasRealData ? .completedResult : (goals.isEmpty ? fallbackSource(for: feature) : .selectedGoals))
        let copy = copy(for: feature, goals: goals, hasRealData: hasRealData)

        return PremiumValueContext(
            eyebrow: copy.eyebrow,
            title: copy.title,
            summary: copy.summary,
            sourceKind: resolvedSource,
            hasRealData: hasRealData,
            signals: realSignals.isEmpty ? copy.fallbackSignals : realSignals,
            calibrationPrompt: copy.calibrationPrompt,
            calibrationOptions: copy.calibrationOptions
        )
    }

    private static func sanitizedGoals(_ values: [String]) -> [String] {
        Array(values.lazy
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(3))
    }

    private static func fallbackSource(for feature: AIScendPremiumFeature) -> PremiumValueSourceKind {
        switch feature {
        case .voiceMaxxing:
            .quickCalibration
        case .mogBattleGeneration:
            .preparedAction
        default:
            .featurePreview
        }
    }

    private static func copy(
        for feature: AIScendPremiumFeature,
        goals: [String],
        hasRealData: Bool
    ) -> (eyebrow: String, title: String, summary: String, fallbackSignals: [PremiumValueSignal], calibrationPrompt: String?, calibrationOptions: [String]) {
        let goalLine = goals.isEmpty ? nil : goals.joined(separator: " · ")
        let prioritySignal = goalLine.map {
            PremiumValueSignal(id: "selected-goals", title: "Your priorities", value: $0, detail: "Taken from your onboarding choices.", symbol: "scope")
        }

        switch feature.paywallVariant {
        case .transformation, .diagnostics:
            return ("YOUR SCAN", "You've already unlocked something real. Don't stop here.", "Everything above is genuinely yours — real scores from your actual scan, not a preview. Premium turns it into the full picture: every score, the reasoning behind it, and what to actually do next.", [prioritySignal, PremiumValueSignal(id: "scan-depth", title: "Report depth", value: "More sections ready", detail: "Only source-backed sections from your completed scan are unlocked.", symbol: "waveform.path.ecg.rectangle.fill")].compactMap { $0 }, "What matters most from your full report?", ["Deeper scan detail", "Highest-impact next actions", "Track change over time"])
        case .style:
            return ("YOUR STYLE DIRECTION", hasRealData ? "Your scan has style signals ready" : "Calibrate your style direction", "AIscend can map a completed scan into colour, contrast, and outfit guidance without inventing a profile before the source data exists.", [prioritySignal, PremiumValueSignal(id: "style-source", title: "Analysis source", value: hasRealData ? "Saved scan" : "Scan required", detail: "No season or confidence is guessed before analysis.", symbol: "swatchpalette.fill")].compactMap { $0 }, "What do you want Style to solve first?", ["Colours near my face", "Outfit contrast", "A repeatable wardrobe"])
        case .voice:
            return ("VOICE CALIBRATION", "Shape the analysis around your goal", "Choose the outcome you care about first. This creates a tailored analysis plan; it is not a measured voice result yet.", [PremiumValueSignal(id: "voice-status", title: "Measurement status", value: "Baseline needed", detail: "Hz and range stay unavailable until you record a reliable sample.", symbol: "waveform.badge.mic")], "What should your first voice baseline optimize for?", ["Steadier delivery", "Clearer speech", "Track my range"])
        case .skin:
            return ("YOUR SKIN PLAN", hasRealData ? "Your visible findings can become a routine" : "Set the direction for your skin routine", "Premium connects genuine Skin Labs findings to an AM/PM routine and progress review. It does not diagnose a medical condition.", [prioritySignal, PremiumValueSignal(id: "skin-plan", title: "Routine layer", value: hasRealData ? "Findings ready" : "Needs analysis", detail: "Recommendations stay tied to visible source findings.", symbol: "drop.fill")].compactMap { $0 }, "What should the routine prioritise?", ["Clarity", "Texture", "Barrier support"])
        case .ratings:
            return ("YOUR RATINGS CONTEXT", "See what sits behind the visible rating", "The free rating loop remains available. Premium adds source-backed history and comparison context.", [prioritySignal, PremiumValueSignal(id: "ratings-depth", title: "Deeper layer", value: hasRealData ? "History ready" : "Context preview", detail: "No score is generated for this screen.", symbol: "chart.bar.xaxis")].compactMap { $0 }, "What do you want to understand first?", ["My score breakdown", "How results change", "My rating patterns"])
        case .routine:
            return ("YOUR ADAPTIVE PLAN", "Turn your priorities into a complete routine", "Your core actions remain free. Premium adds the complete adaptive sequence and richer weekly review.", [prioritySignal, PremiumValueSignal(id: "routine-layer", title: "Plan layer", value: "Adaptive sequence", detail: "Built around available goals and completed actions.", symbol: "checklist")].compactMap { $0 }, "What should your plan optimise first?", ["Stay consistent", "Prioritise high-impact actions", "Review weekly progress"])
        case .progress:
            return ("YOUR PROGRESS", hasRealData ? "Your trend has another layer" : "Set up a progress baseline", "Premium connects repeat scans, routine completion, and comparisons so progress is easier to read over time.", [prioritySignal, PremiumValueSignal(id: "progress-layer", title: "Tracking layer", value: hasRealData ? "Trend ready" : "Baseline needed", detail: "Only saved scans and completed actions become analytics.", symbol: "chart.line.uptrend.xyaxis")].compactMap { $0 }, "Which progress view matters most?", ["Compare scans", "See routine consistency", "Choose my next actions"])
        case .mogBattle:
            return ("PREPARED MATCHUP", "Your comparison setup is ready", "Keep the photos you selected in place. Premium runs the prepared comparison and reveals its genuine result breakdown.", [PremiumValueSignal(id: "mog-status", title: "Matchup status", value: "Prepared", detail: "No winner or score is claimed before the comparison runs.", symbol: "person.2.fill")], "What do you want from this comparison?", ["Run this matchup", "See the result breakdown", "Keep comparison history"])
        case .chat:
            return ("YOUR AI COACH", "Continue with the context you have built", "Premium keeps the conversation connected to the goals and AIscend data you choose to use.", [prioritySignal, PremiumValueSignal(id: "chat-context", title: "Conversation layer", value: hasRealData ? "Context ready" : "Ready for your focus", detail: "No result or recommendation is invented for this preview.", symbol: "message.badge.waveform.fill")].compactMap { $0 }, "What should your coach help with next?", ["Ask follow-up questions", "Use my scan context", "Adjust my routine"])
        case .peptides:
            return ("YOUR TRACKING VIEW", "Choose the depth that matters to you", "Daily logging and safety information remain available. Premium adds longer-term views built only from data you record.", [prioritySignal, PremiumValueSignal(id: "peptide-context", title: "Tracking status", value: hasRealData ? "History ready" : "Start with a baseline", detail: "No adherence trend or active level is fabricated for this preview.", symbol: "chart.xyaxis.line")].compactMap { $0 }, "What should your tracker make clearer?", ["Longer-term trends", "Active-level estimates", "Inventory and bloodwork context"])
        }
    }
}

extension AIScendPremiumFeature {
    var usesValueFirstJourney: Bool {
        true
    }
}
