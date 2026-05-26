//
//  GamificationModels.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

enum XPRewardReason: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case routineItemCompleted
    case dailyRoutineCompleted
    case weeklyConsistencyBonus
    case streakMilestone
    case streakFreezeRecovered
    case achievementUnlocked

    var id: String { rawValue }

    var title: String {
        switch self {
        case .routineItemCompleted:
            "Routine item"
        case .dailyRoutineCompleted:
            "Mission complete"
        case .weeklyConsistencyBonus:
            "Weekly consistency"
        case .streakMilestone:
            "Streak milestone"
        case .streakFreezeRecovered:
            "Freeze recovery"
        case .achievementUnlocked:
            "Achievement"
        }
    }

    var symbol: String {
        switch self {
        case .routineItemCompleted:
            "checkmark.seal.fill"
        case .dailyRoutineCompleted:
            "sparkles.rectangle.stack.fill"
        case .weeklyConsistencyBonus:
            "calendar.circle.fill"
        case .streakMilestone:
            "flame.fill"
        case .streakFreezeRecovered:
            "shield.lefthalf.filled"
        case .achievementUnlocked:
            "medal.fill"
        }
    }
}

struct XPEvent: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let reason: XPRewardReason
    let title: String
    let baseXP: Int
    let multiplier: Double
    let awardedXP: Int
    let createdAt: Date
    let dateKey: String
    let routineItemID: String?

    init(
        id: UUID = UUID(),
        reason: XPRewardReason,
        title: String,
        baseXP: Int,
        multiplier: Double,
        awardedXP: Int,
        createdAt: Date,
        dateKey: String,
        routineItemID: String? = nil
    ) {
        self.id = id
        self.reason = reason
        self.title = title
        self.baseXP = baseXP
        self.multiplier = multiplier
        self.awardedXP = awardedXP
        self.createdAt = createdAt
        self.dateKey = dateKey
        self.routineItemID = routineItemID
    }

    var multiplierLabel: String {
        multiplier == 1 ? "1x" : String(format: "%.2gx", multiplier)
    }
}

struct LevelDefinition: Codable, Identifiable, Hashable, Sendable {
    let level: Int
    let title: String
    let totalXPRequired: Int
    let xpRequiredFromPreviousLevel: Int

    var id: Int { level }

    var identityText: String {
        "Level \(level) \(title)"
    }
}

struct StreakFreezeState: Codable, Hashable, Sendable {
    var availableCount: Int
    var lastUsedDateKey: String?
    var recoveredDateKeys: Set<String>

    static let `default` = StreakFreezeState(
        availableCount: 2,
        lastUsedDateKey: nil,
        recoveredDateKeys: []
    )
}

struct UserXPState: Codable, Hashable, Sendable {
    var totalXP: Int
    var weeklyXP: Int
    var weeklyXPWeekStart: String
    var currentLevel: Int
    var streakFreezeState: StreakFreezeState
    var recentXPEvents: [XPEvent]
    var completedRoutineItemKeys: Set<String>
    var completedRoutineDayKeys: Set<String>
    var totalCompletedRoutineItems: Int
    var totalCompletedRoutines: Int
    var weeklyRewardClaimKeys: Set<String>
    var celebratedStreakMilestones: Set<Int>
    var lastReconciledDateKey: String
    var isSoundFeedbackEnabled: Bool

    static func initial(now: Date = .now) -> UserXPState {
        let dateKey = DailyCheckInStore.ymd(for: now)
        let weekStart = XPSystem.weekStartKey(for: now)

        return UserXPState(
            totalXP: 0,
            weeklyXP: 0,
            weeklyXPWeekStart: weekStart,
            currentLevel: 1,
            streakFreezeState: .default,
            recentXPEvents: [],
            completedRoutineItemKeys: [],
            completedRoutineDayKeys: [],
            totalCompletedRoutineItems: 0,
            totalCompletedRoutines: 0,
            weeklyRewardClaimKeys: [],
            celebratedStreakMilestones: [],
            lastReconciledDateKey: dateKey,
            isSoundFeedbackEnabled: false
        )
    }

    var currentLevelDefinition: LevelDefinition {
        XPSystem.definition(for: currentLevel)
    }

    var nextLevelDefinition: LevelDefinition {
        XPSystem.definition(for: currentLevel + 1)
    }

    var xpIntoCurrentLevel: Int {
        max(totalXP - currentLevelDefinition.totalXPRequired, 0)
    }

    var xpRequiredForNextLevel: Int {
        max(nextLevelDefinition.totalXPRequired - currentLevelDefinition.totalXPRequired, 1)
    }

    var xpRemainingForNextLevel: Int {
        max(nextLevelDefinition.totalXPRequired - totalXP, 0)
    }

    var levelProgress: Double {
        min(max(Double(xpIntoCurrentLevel) / Double(xpRequiredForNextLevel), 0), 1)
    }
}

enum AchievementRarity: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case common
    case uncommon
    case rare
    case epic
    case legendary

    var id: String { rawValue }

    var title: String {
        switch self {
        case .common:
            "Common"
        case .uncommon:
            "Uncommon"
        case .rare:
            "Rare"
        case .epic:
            "Epic"
        case .legendary:
            "Legendary"
        }
    }
}

enum UserAchievementID: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case sevenDayConsistency
    case thirtyDayDiscipline
    case hundredRoutinesCompleted
    case glowUpInitiate
    case habitMachine
    case ironDiscipline

    var id: String { rawValue }
}

struct AchievementDefinition: Codable, Identifiable, Hashable, Sendable {
    let id: UserAchievementID
    let title: String
    let description: String
    let icon: String
    let rarity: AchievementRarity
    let requiredProgress: Int
}

struct UserAchievement: Codable, Identifiable, Hashable, Sendable {
    let id: UserAchievementID
    let unlockedDate: Date
    let progressAtUnlock: Int
}

struct AchievementDisplayItem: Identifiable, Hashable, Sendable {
    let definition: AchievementDefinition
    let unlockedDate: Date?
    let progressValue: Int

    var id: UserAchievementID { definition.id }

    var isUnlocked: Bool {
        unlockedDate != nil
    }

    var progress: Double {
        guard definition.requiredProgress > 0 else {
            return isUnlocked ? 1 : 0
        }

        return min(max(Double(progressValue) / Double(definition.requiredProgress), 0), 1)
    }

    var progressLabel: String {
        if isUnlocked {
            return "Unlocked"
        }

        return "\(min(progressValue, definition.requiredProgress))/\(definition.requiredProgress)"
    }
}

struct GamificationCompletionOutcome: Sendable {
    let xpEvents: [XPEvent]
    let didCompleteDailyRoutine: Bool
    let didLevelUp: Bool
    let unlockedAchievements: [UserAchievement]
    let streakMilestone: Int?

    static let empty = GamificationCompletionOutcome(
        xpEvents: [],
        didCompleteDailyRoutine: false,
        didLevelUp: false,
        unlockedAchievements: [],
        streakMilestone: nil
    )
}
