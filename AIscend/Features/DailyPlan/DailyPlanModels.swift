//
//  DailyPlanModels.swift
//  AIscend
//
//  Schema for the personalised plan:
//  inputs → observations → recommendations → ranked priorities → today's actions → feedback.
//  Everything here is Codable so a plan version can be saved together with the
//  exact inputs that produced it.
//

import Foundation

// MARK: - Classification

enum PlanTrack: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case skinGrooming
    case styling
    case wellbeing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .skinGrooming: "Skin & grooming"
        case .styling: "Styling around your features"
        case .wellbeing: "General wellbeing habits"
        }
    }

    var subtitle: String {
        switch self {
        case .skinGrooming: "Actions for concerns your scans actually picked up."
        case .styling: "Reversible choices: haircut, facial hair, frames, colours. Options, not corrections."
        case .wellbeing: "General habits for everyone. Not based on your face scan."
        }
    }

    var symbol: String {
        switch self {
        case .skinGrooming: "drop.circle.fill"
        case .styling: "scissors"
        case .wellbeing: "moon.zzz.fill"
        }
    }

    var analyticsValue: String {
        switch self {
        case .skinGrooming: "skin_grooming"
        case .styling: "styling"
        case .wellbeing: "wellbeing"
        }
    }
}

enum PlanCadence: String, Codable, CaseIterable, Hashable, Sendable {
    case daily
    case weekly
    case oneOff
    case experiment

    var title: String {
        switch self {
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .oneOff: "One-off"
        case .experiment: "Optional experiment"
        }
    }

    var symbol: String {
        switch self {
        case .daily: "sun.max.fill"
        case .weekly: "calendar"
        case .oneOff: "checkmark.seal.fill"
        case .experiment: "flask.fill"
        }
    }

    var analyticsValue: String {
        switch self {
        case .daily: "daily"
        case .weekly: "weekly"
        case .oneOff: "one_off"
        case .experiment: "experiment"
        }
    }
}

enum PlanConfidence: Int, Codable, CaseIterable, Comparable, Hashable, Sendable {
    case low = 0
    case moderate = 1
    case high = 2

    static func < (lhs: PlanConfidence, rhs: PlanConfidence) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .low: "Tentative"
        case .moderate: "Moderate confidence"
        case .high: "High confidence"
        }
    }

    var weight: Double {
        switch self {
        case .low: 0.35
        case .moderate: 0.7
        case .high: 1
        }
    }

    var lowered: PlanConfidence {
        PlanConfidence(rawValue: max(rawValue - 1, 0)) ?? .low
    }
}

enum PlanCost: Int, Codable, CaseIterable, Comparable, Hashable, Sendable {
    case free = 0
    case low = 1
    case moderate = 2

    static func < (lhs: PlanCost, rhs: PlanCost) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .free: "Free"
        case .low: "Low cost"
        case .moderate: "Moderate cost"
        }
    }
}

// MARK: - Observations

enum ObservationSource: String, Codable, Hashable, Sendable {
    case faceScan
    case skinScan
    case profile
    case tracking

    var title: String {
        switch self {
        case .faceScan: "Face scan"
        case .skinScan: "Skin Labs scan"
        case .profile: "Your answers"
        case .tracking: "Your logs"
        }
    }
}

enum ObservationKind: String, Codable, Hashable, Sendable {
    /// Measured or detected directly in a scan.
    case observed
    /// A model estimate or an interpretation layered on top of a measurement.
    case inferred
    /// Something the user told us.
    case reported

    var title: String {
        switch self {
        case .observed: "Observed"
        case .inferred: "Tentative inference"
        case .reported: "You told us"
        }
    }
}

/// One supported fact the plan is allowed to build on. Recommendations reference
/// these by `id`, so every personalised card can show the input behind it.
struct PlanObservation: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let source: ObservationSource
    /// The scan or record the value came from, when there is one.
    let sourceRecordID: String?
    let recordedAt: Date?
    /// Backend path or metric key, e.g. `front_profile.eyes.eyebrow_tilt`. Developer-facing.
    let field: String
    let label: String
    /// Plain-language value shown to the user.
    let value: String
    /// Literal value from the source, kept for the evidence inspector.
    let rawValue: String
    let kind: ObservationKind
    let confidence: PlanConfidence
    /// Short note when photo quality, lighting or pose makes this less reliable.
    let caveat: String?

    var sourceLine: String {
        var parts = [source.title]
        if let recordedAt {
            parts.append(recordedAt.formatted(.dateTime.day().month(.abbreviated)))
        }
        return parts.joined(separator: " · ")
    }
}

struct PlanEvidence: Codable, Hashable, Sendable {
    let observationID: String
    /// What the card shows, e.g. "Brow tilt: slopes down toward the outer ends".
    let summary: String
}

/// Ranking inputs, each 0...1. Saved so the evidence inspector can show why a
/// recommendation ranked where it did.
struct PlanScore: Codable, Hashable, Sendable {
    var relevance: Double
    var confidence: Double
    var usefulness: Double
    var effort: Double
    var compatibility: Double

    static let weights = (relevance: 0.3, confidence: 0.25, usefulness: 0.2, effort: 0.15, compatibility: 0.1)

    var total: Double {
        relevance * Self.weights.relevance
            + confidence * Self.weights.confidence
            + usefulness * Self.weights.usefulness
            + effort * Self.weights.effort
            + compatibility * Self.weights.compatibility
    }

    static let zero = PlanScore(relevance: 0, confidence: 0, usefulness: 0, effort: 0, compatibility: 0)
}

// MARK: - Recommendations

enum SkinActive: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case prescriptionRetinoid
    case retinol
    case salicylicAcid
    case glycolicOrLacticAcid
    case benzoylPeroxide
    case vitaminC
    case niacinamide
    case azelaicAcid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prescriptionRetinoid: "Prescribed retinoid (tretinoin, adapalene Rx)"
        case .retinol: "Retinol or retinal"
        case .salicylicAcid: "Salicylic acid (BHA)"
        case .glycolicOrLacticAcid: "Glycolic / lactic acid (AHA)"
        case .benzoylPeroxide: "Benzoyl peroxide"
        case .vitaminC: "Vitamin C serum"
        case .niacinamide: "Niacinamide"
        case .azelaicAcid: "Azelaic acid"
        }
    }

    var shortTitle: String {
        switch self {
        case .prescriptionRetinoid: "prescribed retinoid"
        case .retinol: "retinol"
        case .salicylicAcid: "salicylic acid"
        case .glycolicOrLacticAcid: "AHA"
        case .benzoylPeroxide: "benzoyl peroxide"
        case .vitaminC: "vitamin C"
        case .niacinamide: "niacinamide"
        case .azelaicAcid: "azelaic acid"
        }
    }

    /// Exfoliating or irritating actives that shouldn't be stacked with each other.
    var isExfoliatingOrRetinoid: Bool {
        switch self {
        case .prescriptionRetinoid, .retinol, .salicylicAcid, .glycolicOrLacticAcid, .benzoylPeroxide: true
        case .vitaminC, .niacinamide, .azelaicAcid: false
        }
    }
}

struct PlanRecommendation: Codable, Hashable, Identifiable, Sendable {
    /// Stable rule identifier, e.g. `skin.sunscreen`. Survives plan versions so
    /// completions and dismissals stay attached to the same action.
    let id: String
    let track: PlanTrack
    let title: String
    let evidence: [PlanEvidence]
    let confidence: PlanConfidence
    let confidenceNote: String
    let whyRelevant: String
    /// Exact, executable instruction.
    let action: String
    let cadence: PlanCadence
    let frequency: String
    let expectedBenefit: String
    /// What this realistically won't do.
    let limits: String
    let reviewAfterDays: Int?
    let reviewNote: String
    let progressMeasure: String
    let cost: PlanCost
    let costNote: String
    let minutesPerSession: Int
    let contraindications: [String]
    /// What to say at the barber / optician, for styling options.
    let askFor: String?
    /// A new skincare active this introduces, used for stacking checks.
    let introducesActive: SkinActive?
    /// Dedup and conflict tags (e.g. `haircut`, `exfoliant`, `pause_exfoliants`).
    let tags: [String]
    let goalLinks: [AnalysisGoal]
    /// Generic fallback, not based on analysis.
    let isStarter: Bool
    /// Base usefulness 0...1 set by the rule.
    let usefulness: Double
    var score: PlanScore = .zero
    var whyInPlan: String = ""

    var shortAction: String {
        let sentence = action.split(separator: ".", maxSplits: 1).first.map(String.init) ?? action
        return sentence.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum PlanQuestionID: String, Codable, CaseIterable, Hashable, Sendable {
    case currentActives
    case sensitivity
    case dailySunscreen
    case facialHair
    case glasses
}

struct PlanQuestionOption: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
}

struct PlanQuestion: Codable, Hashable, Identifiable, Sendable {
    let id: PlanQuestionID
    let prompt: String
    /// Why we're asking, tied to the recommendation it unlocks.
    let reason: String
    let options: [PlanQuestionOption]
    let allowsMultiple: Bool
    let unlocksRecommendationTitle: String
}

/// A rule that matched evidence but was held back, kept for the evidence inspector
/// and so the plan can explain what it is waiting on.
struct PlanHeldBack: Codable, Hashable, Sendable {
    let ruleID: String
    let reason: String
}

// MARK: - User preferences and feedback

enum SkinSensitivity: String, Codable, Hashable, Sendable {
    case notSensitive
    case sensitive
}

enum FacialHairPreference: String, Codable, CaseIterable, Hashable, Sendable {
    case cleanShaven
    case stubble
    case beard
    case cantGrow

    var title: String {
        switch self {
        case .cleanShaven: "I keep it clean-shaven"
        case .stubble: "Stubble"
        case .beard: "A beard"
        case .cantGrow: "I can't grow much"
        }
    }
}

enum PlanBudget: String, Codable, CaseIterable, Hashable, Sendable {
    case useWhatIHave
    case low
    case moderate

    var title: String {
        switch self {
        case .useWhatIHave: "Use what I have"
        case .low: "Low"
        case .moderate: "Moderate"
        }
    }

    var maxCost: PlanCost {
        switch self {
        case .useWhatIHave: .free
        case .low: .low
        case .moderate: .moderate
        }
    }
}

struct PlanPreferences: Codable, Equatable, Hashable, Sendable {
    var sensitivity: SkinSensitivity?
    /// `nil` = not answered yet; empty = "none".
    var currentActives: Set<SkinActive>?
    var usesDailySunscreen: Bool?
    var facialHair: FacialHairPreference?
    var wearsGlasses: Bool?
    var dailyMinutes: Int = 10
    var budget: PlanBudget = .low

    init(
        sensitivity: SkinSensitivity? = nil,
        currentActives: Set<SkinActive>? = nil,
        usesDailySunscreen: Bool? = nil,
        facialHair: FacialHairPreference? = nil,
        wearsGlasses: Bool? = nil,
        dailyMinutes: Int = 10,
        budget: PlanBudget = .low
    ) {
        self.sensitivity = sensitivity
        self.currentActives = currentActives
        self.usesDailySunscreen = usesDailySunscreen
        self.facialHair = facialHair
        self.wearsGlasses = wearsGlasses
        self.dailyMinutes = dailyMinutes
        self.budget = budget
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sensitivity = try container.decodeIfPresent(SkinSensitivity.self, forKey: .sensitivity)
        currentActives = try container.decodeIfPresent(Set<SkinActive>.self, forKey: .currentActives)
        usesDailySunscreen = try container.decodeIfPresent(Bool.self, forKey: .usesDailySunscreen)
        facialHair = try container.decodeIfPresent(FacialHairPreference.self, forKey: .facialHair)
        wearsGlasses = try container.decodeIfPresent(Bool.self, forKey: .wearsGlasses)
        dailyMinutes = try container.decodeIfPresent(Int.self, forKey: .dailyMinutes) ?? 10
        budget = try container.decodeIfPresent(PlanBudget.self, forKey: .budget) ?? .low
    }

    var fingerprint: String {
        [
            sensitivity?.rawValue ?? "-",
            currentActives.map { $0.map(\.rawValue).sorted().joined(separator: "+") } ?? "-",
            usesDailySunscreen.map { $0 ? "y" : "n" } ?? "-",
            facialHair?.rawValue ?? "-",
            wearsGlasses.map { $0 ? "y" : "n" } ?? "-",
            "\(dailyMinutes)",
            budget.rawValue
        ].joined(separator: "|")
    }
}

enum PlanDismissReason: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case alreadyDoing
    case noTime
    case tooExpensive
    case irritation
    case dontAgree
    case notInterested

    var id: String { rawValue }

    var title: String {
        switch self {
        case .alreadyDoing: "I already do this"
        case .noTime: "Takes too much time"
        case .tooExpensive: "Too expensive"
        case .irritation: "It irritated my skin"
        case .dontAgree: "Doesn't fit how I look"
        case .notInterested: "Just not for me"
        }
    }
}

enum PlanFeedbackKind: String, Codable, Hashable, Sendable {
    case dismissed
    case replaced
}

struct PlanFeedbackEntry: Codable, Hashable, Sendable {
    let recommendationID: String
    let kind: PlanFeedbackKind
    let reason: PlanDismissReason?
    let replacementID: String?
    let at: Date
}

enum PlanActionStatus: String, Codable, Hashable, Sendable {
    case completed
    case skipped
}

struct PlanActionRecord: Codable, Hashable, Sendable {
    let itemID: String
    let dayKey: String
    let status: PlanActionStatus
    let at: Date
}

// MARK: - Inputs

struct FaceScanPlanInput: Codable, Hashable, Sendable {
    let scanID: String
    let capturedAt: Date?
    /// Backend label values keyed by path, e.g. `front_profile.face.face_shape` → `Round`.
    let labels: [String: String]
    let skinScore: Double?
    let yawDegrees: Double?
    let pitchDegrees: Double?
    let rollDegrees: Double?
    let faceVisibility: Double?
    let qualityWarnings: [String]
}

struct SkinMetricPlanInput: Codable, Hashable, Sendable {
    let key: String
    let displayName: String
    /// 0...10, higher = more visible concern.
    let concernScore: Double?
    let severity: String
    let confidence: Double?
    let isReliable: Bool
}

struct SkinScanPlanInput: Codable, Hashable, Sendable {
    let scanID: String
    let capturedAt: Date
    let metrics: [SkinMetricPlanInput]
    let warnings: [String]
}

struct PlanInputs: Codable, Hashable, Sendable {
    var faceScan: FaceScanPlanInput?
    var skinScan: SkinScanPlanInput?
    var goals: [AnalysisGoal]
    var preferences: PlanPreferences
    var plannedBedMinutes: Int?
    var plannedWakeMinutes: Int?
    var sleepGoalMinutes: Int
    /// Average estimated sleep over the last nights logged, when at least 3 exist.
    var recentSleepAverageMinutes: Int?
    var recentSleepNights: Int
    var wakeTimeSpreadMinutes: Int?
    var waterGoalMl: Int

    init(
        faceScan: FaceScanPlanInput? = nil,
        skinScan: SkinScanPlanInput? = nil,
        goals: [AnalysisGoal] = [],
        preferences: PlanPreferences = PlanPreferences(),
        plannedBedMinutes: Int? = nil,
        plannedWakeMinutes: Int? = nil,
        sleepGoalMinutes: Int = 480,
        recentSleepAverageMinutes: Int? = nil,
        recentSleepNights: Int = 0,
        wakeTimeSpreadMinutes: Int? = nil,
        waterGoalMl: Int = HydrationGoalProfile.defaultTargetMl
    ) {
        self.faceScan = faceScan
        self.skinScan = skinScan
        self.goals = goals
        self.preferences = preferences
        self.plannedBedMinutes = plannedBedMinutes
        self.plannedWakeMinutes = plannedWakeMinutes
        self.sleepGoalMinutes = sleepGoalMinutes
        self.recentSleepAverageMinutes = recentSleepAverageMinutes
        self.recentSleepNights = recentSleepNights
        self.wakeTimeSpreadMinutes = wakeTimeSpreadMinutes
        self.waterGoalMl = waterGoalMl
    }

    var hasAnalysis: Bool { faceScan != nil || skinScan != nil }

    /// True when logged sleep runs clearly under the user's own goal.
    var sleepRunsShort: Bool {
        guard recentSleepNights >= 3, let average = recentSleepAverageMinutes else { return false }
        return average < sleepGoalMinutes - 40
    }

    var wakeTimeIsIrregular: Bool {
        guard recentSleepNights >= 4, let spread = wakeTimeSpreadMinutes else { return false }
        return spread > 75
    }

    /// Only inputs that should change the plan. Day-to-day logging is reduced to two
    /// flags so the plan isn't rebuilt every time a glass of water is logged.
    var fingerprint: String {
        [
            "engine:\(DailyPlanEngine.engineVersion)",
            "face:\(faceScan?.scanID ?? "-")",
            "skin:\(skinScan?.scanID ?? "-")",
            "goals:\(goals.map(\.rawValue).sorted().joined(separator: "+"))",
            "prefs:\(preferences.fingerprint)",
            "bed:\(plannedBedMinutes.map(String.init) ?? "-")",
            "wake:\(plannedWakeMinutes.map(String.init) ?? "-")",
            "sleepGoal:\(sleepGoalMinutes)",
            "sleepShort:\(sleepRunsShort)",
            "wakeIrregular:\(wakeTimeIsIrregular)"
        ].joined(separator: ";")
    }
}

// MARK: - Plan versions

enum PlanGenerationTrigger: String, Codable, Hashable, Sendable {
    case initial
    case inputsChanged
    case userRequested
    case feedback

    var title: String {
        switch self {
        case .initial: "First plan"
        case .inputsChanged: "Your scans or answers changed"
        case .userRequested: "You asked for a refresh"
        case .feedback: "Updated from your feedback"
        }
    }
}

struct PlanVersion: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let number: Int
    let createdAt: Date
    let trigger: PlanGenerationTrigger
    let inputs: PlanInputs
    let inputsFingerprint: String
    let observations: [PlanObservation]
    /// All eligible recommendations, scored.
    let recommendations: [PlanRecommendation]
    /// Up to three recommendation IDs, best first.
    let priorityIDs: [String]
    let pendingQuestion: PlanQuestion?
    let heldBack: [PlanHeldBack]
    /// Photo/pose caveats worth telling the user about.
    let qualityNotes: [String]
    let isStarter: Bool
    /// Short "what changed" lines compared with the previous version.
    let changeSummary: [String]

    var priorities: [PlanRecommendation] {
        priorityIDs.compactMap { id in recommendations.first { $0.id == id } }
    }

    func recommendation(_ id: String) -> PlanRecommendation? {
        recommendations.first { $0.id == id }
    }

    func observation(_ id: String) -> PlanObservation? {
        observations.first { $0.id == id }
    }
}

// MARK: - Today

enum TodayPlanItemKind: String, Codable, Hashable, Sendable {
    case recommendation
    case sleepCheckIn
    case waterGoal
}

enum TodayPlanItemStatus: Hashable, Sendable {
    case pending
    case done
    case skipped
}

struct TodayPlanItem: Identifiable, Hashable, Sendable {
    let id: String
    let kind: TodayPlanItemKind
    let recommendationID: String?
    let title: String
    let detail: String
    let cadence: PlanCadence
    let track: PlanTrack
    let isOptional: Bool
    var status: TodayPlanItemStatus

    static let sleepCheckInID = "habit.sleep_check_in"
    static let waterGoalID = "habit.water_goal"
}
