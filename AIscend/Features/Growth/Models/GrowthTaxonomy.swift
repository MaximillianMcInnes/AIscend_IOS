//
//  GrowthTaxonomy.swift
//  AIscend
//

import Foundation

/// String-backed identifiers deliberately preserve unknown server values so new
/// domains can be introduced without breaking older clients.
struct GrowthDomain: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var id: String { rawValue }

    static let skin = GrowthDomain(rawValue: "skin")
    static let facialAesthetics = GrowthDomain(rawValue: "facial_aesthetics")
    static let fitnessBody = GrowthDomain(rawValue: "fitness_body")
    static let style = GrowthDomain(rawValue: "style")
    static let hair = GrowthDomain(rawValue: "hair")
    static let nutrition = GrowthDomain(rawValue: "nutrition")
    static let sleepRecovery = GrowthDomain(rawValue: "sleep_recovery")

    static let currentDomains: [GrowthDomain] = [
        .skin,
        .facialAesthetics,
        .fitnessBody,
        .style,
        .hair,
        .nutrition,
        .sleepRecovery
    ]
}

struct GrowthStage: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let start = GrowthStage(rawValue: "start")
    static let build = GrowthStage(rawValue: "build")
    static let ascend = GrowthStage(rawValue: "ascend")
    static let maintain = GrowthStage(rawValue: "maintain")
}

struct GrowthDifficulty: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let veryLow = GrowthDifficulty(rawValue: "very_low")
    static let low = GrowthDifficulty(rawValue: "low")
    static let moderate = GrowthDifficulty(rawValue: "moderate")
    static let challenging = GrowthDifficulty(rawValue: "challenging")
    static let adaptive = GrowthDifficulty(rawValue: "adaptive")
}

enum GrowthActionPriority: Int, Codable, CaseIterable, Hashable, Sendable {
    case low = 1
    case recommended = 2
    case core = 3
}

struct GrowthActionType: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let routine = GrowthActionType(rawValue: "routine")
    static let scan = GrowthActionType(rawValue: "scan")
    static let measurement = GrowthActionType(rawValue: "measurement")
    static let workout = GrowthActionType(rawValue: "workout")
    static let nutrition = GrowthActionType(rawValue: "nutrition")
    static let sleep = GrowthActionType(rawValue: "sleep")
    static let grooming = GrowthActionType(rawValue: "grooming")
    static let reflection = GrowthActionType(rawValue: "reflection")
    static let progressPhoto = GrowthActionType(rawValue: "progress_photo")
    static let checkIn = GrowthActionType(rawValue: "check_in")
    static let replacement = GrowthActionType(rawValue: "replacement")
    static let custom = GrowthActionType(rawValue: "custom")
}

struct GrowthCompletionCriteriaKind: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let acknowledgement = GrowthCompletionCriteriaKind(rawValue: "acknowledgement")
    static let duration = GrowthCompletionCriteriaKind(rawValue: "duration")
    static let quantity = GrowthCompletionCriteriaKind(rawValue: "quantity")
    static let checklist = GrowthCompletionCriteriaKind(rawValue: "checklist")
    static let measurement = GrowthCompletionCriteriaKind(rawValue: "measurement")
    static let scan = GrowthCompletionCriteriaKind(rawValue: "scan")
}

struct GrowthRecurrenceKind: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let oneOff = GrowthRecurrenceKind(rawValue: "one_off")
    static let daily = GrowthRecurrenceKind(rawValue: "daily")
    static let weekly = GrowthRecurrenceKind(rawValue: "weekly")
    static let interval = GrowthRecurrenceKind(rawValue: "interval")
}

struct GrowthPlanMode: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let full = GrowthPlanMode(rawValue: "full")
    static let light = GrowthPlanMode(rawValue: "light")
    static let minimum = GrowthPlanMode(rawValue: "minimum")
}

struct GrowthPlanCompletionState: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let notStarted = GrowthPlanCompletionState(rawValue: "not_started")
    static let inProgress = GrowthPlanCompletionState(rawValue: "in_progress")
    static let continuityQualified = GrowthPlanCompletionState(rawValue: "continuity_qualified")
    static let completed = GrowthPlanCompletionState(rawValue: "completed")
}

struct GrowthActionCompletionMode: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let full = GrowthActionCompletionMode(rawValue: "full")
    static let light = GrowthActionCompletionMode(rawValue: "light")
    static let minimum = GrowthActionCompletionMode(rawValue: "minimum")
}

struct GrowthProgressEventType: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let scan = GrowthProgressEventType(rawValue: "scan")
    static let measurement = GrowthProgressEventType(rawValue: "measurement")
    static let routineMilestone = GrowthProgressEventType(rawValue: "routine_milestone")
    static let skinImprovement = GrowthProgressEventType(rawValue: "skin_improvement")
    static let scoreImprovement = GrowthProgressEventType(rawValue: "score_improvement")
    static let fitnessMilestone = GrowthProgressEventType(rawValue: "fitness_milestone")
    static let visualProgress = GrowthProgressEventType(rawValue: "visual_progress")
    static let consistencyMilestone = GrowthProgressEventType(rawValue: "consistency_milestone")
    static let level = GrowthProgressEventType(rawValue: "level")
    static let transformation = GrowthProgressEventType(rawValue: "transformation")
}

struct RecoveryState: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let active = RecoveryState(rawValue: "ACTIVE")
    static let missedOnce = RecoveryState(rawValue: "MISSED_ONCE")
    static let missedMultiple = RecoveryState(rawValue: "MISSED_MULTIPLE")
    static let longAbsence = RecoveryState(rawValue: "LONG_ABSENCE")
    static let brokenContinuity = RecoveryState(rawValue: "BROKEN_CONTINUITY")
    static let repeatedFailure = RecoveryState(rawValue: "REPEATED_FAILURE")
    static let freshStart = RecoveryState(rawValue: "FRESH_START")
}
