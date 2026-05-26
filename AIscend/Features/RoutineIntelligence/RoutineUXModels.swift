//
//  RoutineUXModels.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

enum RoutineGoal: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case skin
    case jawline
    case hair
    case fitness
    case hydration
    case sleep
    case confidence
    case generalGlowUp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .skin:
            "Skin"
        case .jawline:
            "Jawline"
        case .hair:
            "Hair"
        case .fitness:
            "Fitness"
        case .hydration:
            "Hydration"
        case .sleep:
            "Sleep"
        case .confidence:
            "Confidence"
        case .generalGlowUp:
            "General glow-up"
        }
    }

    var symbol: String {
        switch self {
        case .skin:
            "sparkles"
        case .jawline:
            "triangle.bottomhalf.filled"
        case .hair:
            "scissors"
        case .fitness:
            "figure.strengthtraining.traditional"
        case .hydration:
            "drop.fill"
        case .sleep:
            "moon.stars.fill"
        case .confidence:
            "person.crop.circle.badge.checkmark"
        case .generalGlowUp:
            "wand.and.stars"
        }
    }
}

enum RoutineHabitCategory: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case mindset
    case planning
    case focus
    case movement
    case skincare
    case hydration
    case nutrition
    case grooming
    case recovery
    case reflection

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mindset:
            "Mindset"
        case .planning:
            "Planning"
        case .focus:
            "Focus"
        case .movement:
            "Movement"
        case .skincare:
            "Skincare"
        case .hydration:
            "Hydration"
        case .nutrition:
            "Nutrition"
        case .grooming:
            "Grooming"
        case .recovery:
            "Recovery"
        case .reflection:
            "Reflection"
        }
    }

    var symbol: String {
        switch self {
        case .mindset:
            "sun.horizon.fill"
        case .planning:
            "list.bullet.clipboard"
        case .focus:
            "scope"
        case .movement:
            "figure.walk"
        case .skincare:
            "sparkles"
        case .hydration:
            "drop.fill"
        case .nutrition:
            "fork.knife.circle.fill"
        case .grooming:
            "comb.fill"
        case .recovery:
            "moon.stars.fill"
        case .reflection:
            "sparkles.rectangle.stack"
        }
    }

    var goal: RoutineGoal {
        switch self {
        case .skincare:
            .skin
        case .hydration:
            .hydration
        case .movement:
            .fitness
        case .grooming:
            .hair
        case .recovery:
            .sleep
        case .mindset, .planning, .focus, .reflection:
            .confidence
        case .nutrition:
            .generalGlowUp
        }
    }
}

enum RoutineDifficultyLevel: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case beginner
    case standard
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beginner:
            "Beginner"
        case .standard:
            "Standard"
        case .advanced:
            "Advanced"
        }
    }
}

enum RoutineTimeWindow: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case morning
    case midday
    case evening
    case night
    case unknown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning:
            "Morning"
        case .midday:
            "Midday"
        case .evening:
            "Evening"
        case .night:
            "Night"
        case .unknown:
            "Anytime"
        }
    }

    static func resolved(from date: Date?) -> RoutineTimeWindow {
        guard let date else {
            return .unknown
        }

        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12:
            return .morning
        case 12..<17:
            return .midday
        case 17..<21:
            return .evening
        default:
            return .night
        }
    }
}

struct RoutineCompletionRecord: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let routineItemId: String
    let title: String
    let category: RoutineHabitCategory
    let completedAt: Date?
    let scheduledTime: Date?
    let difficulty: RoutineDifficultyLevel
    let estimatedDuration: Int
    let wasSkipped: Bool
    let date: String

    init(
        routineItemId: String,
        title: String,
        category: RoutineHabitCategory,
        completedAt: Date?,
        scheduledTime: Date?,
        difficulty: RoutineDifficultyLevel,
        estimatedDuration: Int,
        wasSkipped: Bool,
        date: String
    ) {
        self.id = "\(date):\(routineItemId)"
        self.routineItemId = routineItemId
        self.title = title
        self.category = category
        self.completedAt = completedAt
        self.scheduledTime = scheduledTime
        self.difficulty = difficulty
        self.estimatedDuration = estimatedDuration
        self.wasSkipped = wasSkipped
        self.date = date
    }
}

struct RoutineDaySummary: Identifiable, Hashable, Sendable {
    let dateKey: String
    let date: Date
    let completedItems: Int
    let totalItems: Int
    let missedItems: Int

    var id: String { dateKey }

    var completionRate: Double {
        guard totalItems > 0 else {
            return 0
        }

        return min(max(Double(completedItems) / Double(totalItems), 0), 1)
    }
}

struct HabitCategoryStats: Identifiable, Hashable, Sendable {
    let category: RoutineHabitCategory
    let completed: Int
    let expected: Int
    let missed: Int
    let previousCompletionRate: Double

    var id: RoutineHabitCategory { category }

    var completionRate: Double {
        guard expected > 0 else {
            return 0
        }

        return min(max(Double(completed) / Double(expected), 0), 1)
    }

    var improvement: Double {
        completionRate - previousCompletionRate
    }
}

struct RoutineWeeklySummary: Hashable, Sendable {
    let weekStart: String
    let weekEnd: String
    let completionRate: Double
    let totalCompletedRoutineItems: Int
    let fullRoutineCompletionDays: Int
    let missedHabitCount: Int
    let bestHabit: RoutineHabitCategory?
    let weakestArea: RoutineHabitCategory?
    let mostImprovedHabit: RoutineHabitCategory?
    let bestCompletionDay: RoutineDaySummary?
    let currentStreak: Int
    let previousWeekCompletionRate: Double

    var weeklyComparisonDelta: Double {
        completionRate - previousWeekCompletionRate
    }
}

struct RoutineAnalyticsSnapshot: Hashable, Sendable {
    let weeklySummary: RoutineWeeklySummary
    let daySummaries: [RoutineDaySummary]
    let previousWeekDaySummaries: [RoutineDaySummary]
    let categoryStats: [HabitCategoryStats]
    let insightText: String
    let hasEnoughData: Bool

    static let empty = RoutineAnalyticsSnapshot(
        weeklySummary: RoutineWeeklySummary(
            weekStart: "",
            weekEnd: "",
            completionRate: 0,
            totalCompletedRoutineItems: 0,
            fullRoutineCompletionDays: 0,
            missedHabitCount: 0,
            bestHabit: nil,
            weakestArea: nil,
            mostImprovedHabit: nil,
            bestCompletionDay: nil,
            currentStreak: 0,
            previousWeekCompletionRate: 0
        ),
        daySummaries: [],
        previousWeekDaySummaries: [],
        categoryStats: [],
        insightText: "Complete your first mission to unlock insights.",
        hasEnoughData: false
    )
}

struct RoutineReminderPreference: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let category: RoutineHabitCategory
    var preferredWindow: RoutineTimeWindow
    var isEnabled: Bool
    var updatedAt: Date
}

enum RoutineBehaviourPattern: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case frequentlySkippedCategory
    case bestCompletionWindow
    case weakestHabitArea
    case strongestHabitArea
    case repeatedMissedHabit
    case overloadedRoutine
    case consistencyImproving
    case difficultyReady

    var id: String { rawValue }
}

enum RoutineAdaptationAction: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case moveHabitEarlier
    case reduceDifficulty
    case increaseDifficulty
    case addReminder
    case simplifyRoutine
    case addNewChallenge
    case focusWeakestArea
    case celebrateStrongestArea

    var id: String { rawValue }
}

enum RoutineSuggestionType: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case moveHabitEarlier
    case reduceDifficulty
    case increaseDifficulty
    case addReminder
    case simplifyRoutine
    case addNewChallenge
    case focusWeakestArea
    case celebrateStrongestArea
    case enableNotifications

    var id: String { rawValue }
}

struct RoutineSuggestion: Identifiable, Hashable, Sendable {
    let id: String
    let type: RoutineSuggestionType
    let title: String
    let detail: String
    let category: RoutineHabitCategory?
    let action: RoutineAdaptationAction
    let recommendedWindow: RoutineTimeWindow?
    let priority: Int
    let createdAt: Date

    var primaryActionTitle: String {
        switch type {
        case .addReminder, .enableNotifications:
            "Set Reminder"
        case .moveHabitEarlier:
            "Try Earlier"
        case .reduceDifficulty:
            "Simplify"
        case .increaseDifficulty, .addNewChallenge:
            "Add Challenge"
        case .simplifyRoutine:
            "Simplify Tonight"
        case .focusWeakestArea:
            "Focus Here"
        case .celebrateStrongestArea:
            "Keep It"
        }
    }
}

struct RoutinePersonalisationInsight: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let detail: String
    let pattern: RoutineBehaviourPattern
    let category: RoutineHabitCategory?
    let confidence: Double
}

extension RoutineHabitCategory {
    static func inferred(stepID: String, title: String, sectionID: String? = nil) -> RoutineHabitCategory {
        let searchable = "\(stepID) \(title) \(sectionID ?? "")".lowercased()

        if searchable.contains("skin") || searchable.contains("care") {
            return .skincare
        }

        if searchable.contains("water") || searchable.contains("hydration") || searchable.contains("electrolyte") {
            return .hydration
        }

        if searchable.contains("movement") || searchable.contains("walk") || searchable.contains("fitness") || searchable.contains("exercise") {
            return .movement
        }

        if searchable.contains("wake") || searchable.contains("sleep") || searchable.contains("pace") {
            return .recovery
        }

        if searchable.contains("deep") || searchable.contains("focus") || searchable.contains("noise") {
            return .focus
        }

        if searchable.contains("plan") || searchable.contains("mission") || searchable.contains("statement") {
            return .planning
        }

        if searchable.contains("reflection") || searchable.contains("close") {
            return .reflection
        }

        return .mindset
    }
}

extension RoutineDifficultyLevel {
    static func inferred(stepID: String, category: RoutineHabitCategory) -> RoutineDifficultyLevel {
        if stepID.contains("deep") || category == .focus {
            return .advanced
        }

        if category == .planning || category == .mindset {
            return .beginner
        }

        return .standard
    }
}

extension RoutineGoal {
    static func goals(from analysisGoals: [AnalysisGoal]) -> [RoutineGoal] {
        let mapped = analysisGoals.map { goal in
            switch goal {
            case .jawline:
                RoutineGoal.jawline
            case .skin:
                RoutineGoal.skin
            case .hair:
                RoutineGoal.hair
            case .eyes, .symmetry:
                RoutineGoal.confidence
            case .overallAttractiveness:
                RoutineGoal.generalGlowUp
            }
        }

        return mapped.isEmpty ? [.generalGlowUp, .confidence] : Array(Set(mapped)).sorted { $0.title < $1.title }
    }
}
