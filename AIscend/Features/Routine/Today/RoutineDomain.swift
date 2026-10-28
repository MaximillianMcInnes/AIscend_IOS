//
//  RoutineDomain.swift
//  AIscend
//

import Foundation

enum RoutineTaskStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case upcoming
    case available
    case inProgress = "in_progress"
    case completed
    case skipped
}

enum RoutineTaskTimeWindow: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case morning
    case today
    case evening
    case flexible

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Morning"
        case .today: "Today"
        case .evening: "Evening"
        case .flexible: "Any time"
        }
    }

    var sortRank: Int {
        switch self {
        case .morning: 0
        case .today, .flexible: 1
        case .evening: 2
        }
    }

    static func current(at date: Date, calendar: Calendar = .current) -> RoutineTaskTimeWindow {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<12: return .morning
        case 12..<17: return .today
        default: return .evening
        }
    }
}

enum RoutineTaskPriority: Int, Codable, CaseIterable, Hashable, Sendable {
    case low = 1
    case medium = 2
    case high = 3
}

enum RoutineTaskSource: String, Codable, CaseIterable, Hashable, Sendable {
    case ascensionPlan = "ascension_plan"
    case appRoutine = "app_routine"
    case scanGenerated = "scan_generated"
    case skinCare = "skin_care"
    case manual
}

enum RoutineDayMode: String, Codable, CaseIterable, Hashable, Sendable {
    case standard
    case minimum
    case rest
    case travel
    case illness
}

struct AscensionGoal: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let category: String
    let relevanceWeight: Double
    let source: String
}

struct RoutineTask: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let sourceTaskID: String
    let title: String
    let description: String
    let category: String
    let reason: String
    let estimatedDuration: Int
    let scheduledDate: Date
    let timeWindow: RoutineTaskTimeWindow
    let priority: RoutineTaskPriority
    var status: RoutineTaskStatus
    var completionTimestamp: Date?
    let source: RoutineTaskSource
    let goalID: String?
    let optionalDeepLink: String?
    let xpValue: Int
    let isMinimumRoutineEligible: Bool
    let dependencyIDs: [String]
    let goalRelevance: Double
    let isCurrentlyAppropriate: Bool

    var isComplete: Bool { status == .completed }
    var isActionable: Bool { status == .available || status == .inProgress }

    var durationLabel: String {
        if estimatedDuration < 60 {
            return "~\(max(estimatedDuration, 1)) sec"
        }

        let minutes = Int(ceil(Double(estimatedDuration) / 60.0))
        return "~\(minutes) min"
    }
}

struct RoutineCompletion: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let taskID: String
    let sourceTaskID: String
    let completedAt: Date
    let dateKey: String
    let xpAwarded: Int
    let source: RoutineTaskSource

    static func id(taskID: String, dateKey: String) -> String {
        "\(dateKey)|\(taskID)"
    }
}

struct RoutineSchedule: Codable, Hashable, Sendable {
    let fullDayCompletionThreshold: Double
    let minimumMeaningfulTaskCount: Int
    let minimumRoutineMaximumTaskCount: Int
    let morningStartHour: Int
    let eveningStartHour: Int

    static let standard = RoutineSchedule(
        fullDayCompletionThreshold: 0.70,
        minimumMeaningfulTaskCount: 2,
        minimumRoutineMaximumTaskCount: 3,
        morningStartHour: 5,
        eveningStartHour: 17
    )
}

struct Routine: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let userID: String
    let journeyDay: Int
    let scheduledDate: Date
    let goals: [AscensionGoal]
    let schedule: RoutineSchedule
    var mode: RoutineDayMode
    var activeMinimumTaskIDs: [String] = []
    var tasks: [RoutineTask]

    var activeTasks: [RoutineTask] {
        switch mode {
        case .minimum:
            let selectedIDs = Set(activeMinimumTaskIDs)
            return tasks.filter {
                $0.isMinimumRoutineEligible && (selectedIDs.isEmpty || selectedIDs.contains($0.id))
            }
        case .rest:
            return []
        case .standard, .travel, .illness:
            return tasks
        }
    }

    var completedTaskCount: Int { activeTasks.filter(\.isComplete).count }
    var totalTaskCount: Int { activeTasks.count }

    var progress: Double {
        guard totalTaskCount > 0 else { return 0 }
        return min(max(Double(completedTaskCount) / Double(totalTaskCount), 0), 1)
    }
}

enum RoutineDayQualification: String, Codable, CaseIterable, Hashable, Sendable {
    case fullDay = "full_day"
    case minimumDay = "minimum_day"
    case missedDay = "missed_day"
    case pending

    var qualifiesForStreak: Bool {
        self == .fullDay || self == .minimumDay
    }
}

struct RoutineStreakDay: Identifiable, Codable, Hashable, Sendable {
    let dateKey: String
    let qualification: RoutineDayQualification
    let completedMeaningfulTaskCount: Int
    let totalScheduledTaskCount: Int
    let mode: RoutineDayMode
    let evaluatedAt: Date

    var id: String { dateKey }
}

struct RoutineStreakHistory: Codable, Hashable, Sendable {
    var days: [RoutineStreakDay]
    var currentStreak: Int
    var longestStreak: Int

    static let empty = RoutineStreakHistory(days: [], currentStreak: 0, longestStreak: 0)
}

enum RoutineDateKey {
    static func value(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}
