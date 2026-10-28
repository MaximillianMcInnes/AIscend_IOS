//
//  LongTermRoutineModels.swift
//  AIscend
//

import Foundation

enum HabitPhase: String, Codable, CaseIterable, Hashable, Sendable {
    case start
    case build
    case ascend
    case maintain

    var userFacingTitle: String {
        switch self {
        case .start: "Getting established"
        case .build: "Building consistency"
        case .ascend: "Optimising your system"
        case .maintain: "Everything on track"
        }
    }
}

struct HabitPhaseConfiguration: Codable, Hashable, Sendable {
    let startThroughDay: Int
    let buildThroughDay: Int
    let ascendThroughDay: Int

    static let standard = HabitPhaseConfiguration(
        startThroughDay: 7,
        buildThroughDay: 42,
        ascendThroughDay: 183
    )
}

enum RoutineGamificationIntensity: String, Codable, Hashable, Sendable {
    case high
    case supportive
    case restrained
    case minimal
}

enum PersonalBaselineWindow: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case sevenDays = "7d"
    case thirtyDays = "30d"
    case ninetyDays = "90d"
    case sixMonths = "6m"
    case oneYear = "1y"
    case allTime = "all_time"

    var id: String { rawValue }

    var lookbackDays: Int? {
        switch self {
        case .sevenDays: 7
        case .thirtyDays: 30
        case .ninetyDays: 90
        case .sixMonths: 183
        case .oneYear: 365
        case .allTime: nil
        }
    }
}

struct RoutineHistoryDayBucket: Identifiable, Codable, Hashable, Sendable {
    let dateKey: String
    let active: Bool
    let meaningfulActions: Int
    let scheduledActions: Int
    let qualified: Bool

    var id: String { dateKey }
}

struct RoutineHistorySummary: Codable, Hashable, Sendable {
    static let schemaVersion = 1

    var firstActivityAt: Date?
    var lastActivityAt: Date?
    var activeDays: Int
    var meaningfulActions: Int
    var scheduledActions: Int
    var qualifiedDays: Int
    var longestStreak: Int
    var recentDays: [RoutineHistoryDayBucket]
    var achievedMilestoneIDs: Set<String>
    let schemaVersion: Int

    static let empty = RoutineHistorySummary(
        firstActivityAt: nil,
        lastActivityAt: nil,
        activeDays: 0,
        meaningfulActions: 0,
        scheduledActions: 0,
        qualifiedDays: 0,
        longestStreak: 0,
        recentDays: [],
        achievedMilestoneIDs: [],
        schemaVersion: schemaVersion
    )
}

struct RoutineWindowStatistics: Hashable, Sendable {
    let window: PersonalBaselineWindow
    let activeDays: Int
    let meaningfulActions: Int
    let adherence: Double
}

enum LongTermMilestoneKind: String, Codable, CaseIterable, Hashable, Sendable {
    case firstWeek = "first_week"
    case thirtyDays = "thirty_days"
    case hundredActions = "hundred_actions"
    case threeMonths = "three_months"
    case sixMonths = "six_months"
    case oneYear = "one_year"

    var title: String {
        switch self {
        case .firstWeek: "First week established"
        case .thirtyDays: "30 days of progress"
        case .hundredActions: "100 meaningful actions"
        case .threeMonths: "Three-month system"
        case .sixMonths: "Six-month transformation"
        case .oneYear: "One year of Ascension"
        }
    }
}

struct LongTermMilestone: Identifiable, Codable, Hashable, Sendable {
    let kind: LongTermMilestoneKind
    let reachedAt: Date
    let dayNumber: Int
    let activeDays: Int
    let meaningfulActions: Int

    var id: String { kind.rawValue }
}

enum RoutineRecoveryState: Hashable, Sendable {
    case active
    case gentleReturn(daysAway: Int)
    case baselineRefresh(daysAway: Int)

    var daysAway: Int {
        switch self {
        case .active: 0
        case .gentleReturn(let days), .baselineRefresh(let days): days
        }
    }
}

struct WeeklyRoutineReview: Hashable, Sendable {
    let weekNumber: Int
    let adherence: Double
    let meaningfulActions: Int
    let currentStreak: Int
    let strongestArea: String?
    let areaNeedingAttention: String?
    let isDue: Bool
    let scanIsDue: Bool
}

enum RoutineAdaptationChangeKind: String, Codable, Hashable, Sendable {
    case moveTimeWindow = "move_time_window"
    case simplifyTask = "simplify_task"
    case removeTask = "remove_task"
    case reduceReminder = "reduce_reminder"
    case reprioritise = "reprioritise"
    case introduceOpportunity = "introduce_opportunity"
}

struct RoutineAdaptationProposal: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let kind: RoutineAdaptationChangeKind
    let taskID: String?
    let title: String
    let reason: String
    let confidence: Double
    let requiresConfirmation: Bool
    let createdAt: Date
}

enum NotificationEffectivenessOutcome: String, Codable, Hashable, Sendable {
    case scheduled
    case opened
    case completedAfterOpen = "completed_after_open"
    case completedWithoutPrompt = "completed_without_prompt"
    case dismissed
}

struct NotificationEffectivenessEvent: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let category: String
    let outcome: NotificationEffectivenessOutcome
    let occurredAt: Date
}

enum NextBestActionKind: String, Codable, Hashable, Sendable {
    case routineTask = "routine_task"
    case scan
    case weeklyReview = "weekly_review"
    case updateGoal = "update_goal"
    case progressReview = "progress_review"
    case rest
    case nothingRequired = "nothing_required"
}

struct NextBestAction: Identifiable, Hashable, Sendable {
    let kind: NextBestActionKind
    let title: String
    let detail: String
    let routineTask: RoutineTask?
    let reason: String

    var id: String { "\(kind.rawValue)|\(routineTask?.id ?? title)" }
}

struct RoutineMaturitySnapshot: Hashable, Sendable {
    let journeyDay: Int
    let phase: HabitPhase
    let gamificationIntensity: RoutineGamificationIntensity
    let history: RoutineHistorySummary
    let ninetyDayStatistics: RoutineWindowStatistics
    let weeklyReview: WeeklyRoutineReview
    let recoveryState: RoutineRecoveryState
    let nextBestAction: NextBestAction
    let ninetyDayScoreDelta: Double?
    let nextCheckDate: Date
    let newlyReachedMilestones: [LongTermMilestone]
}
