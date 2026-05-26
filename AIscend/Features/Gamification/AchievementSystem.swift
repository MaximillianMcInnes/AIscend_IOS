//
//  AchievementSystem.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

enum AchievementSystem {
    static let definitions: [AchievementDefinition] = [
        AchievementDefinition(
            id: .glowUpInitiate,
            title: "Glow-Up Initiate",
            description: "Complete your first full daily routine.",
            icon: "sparkles",
            rarity: .common,
            requiredProgress: 1
        ),
        AchievementDefinition(
            id: .sevenDayConsistency,
            title: "7 Day Consistency",
            description: "Protect a 7-day streak.",
            icon: "flame.fill",
            rarity: .uncommon,
            requiredProgress: 7
        ),
        AchievementDefinition(
            id: .habitMachine,
            title: "Habit Machine",
            description: "Complete 5 full routine days in one week.",
            icon: "bolt.shield.fill",
            rarity: .rare,
            requiredProgress: 5
        ),
        AchievementDefinition(
            id: .thirtyDayDiscipline,
            title: "30 Day Discipline",
            description: "Hold the line for a 30-day streak.",
            icon: "calendar.badge.checkmark",
            rarity: .epic,
            requiredProgress: 30
        ),
        AchievementDefinition(
            id: .hundredRoutinesCompleted,
            title: "100 Routines Completed",
            description: "Finish 100 full daily routines.",
            icon: "checkmark.seal.fill",
            rarity: .epic,
            requiredProgress: 100
        ),
        AchievementDefinition(
            id: .ironDiscipline,
            title: "Iron Discipline",
            description: "Reach a 60-day streak or higher.",
            icon: "crown.fill",
            rarity: .legendary,
            requiredProgress: 60
        )
    ]

    static func definition(for id: UserAchievementID) -> AchievementDefinition {
        definitions.first(where: { $0.id == id }) ?? AchievementDefinition(
            id: id,
            title: id.rawValue,
            description: "Keep building consistency.",
            icon: "sparkles",
            rarity: .common,
            requiredProgress: 1
        )
    }

    static func evaluateUnlocks(
        xpState: UserXPState,
        achievements: [UserAchievement],
        streakSnapshot: StreakSnapshot?,
        now: Date = .now
    ) -> [UserAchievement] {
        let unlockedIDs = Set(achievements.map(\.id))

        return definitions.compactMap { definition in
            guard !unlockedIDs.contains(definition.id) else {
                return nil
            }

            let progress = progressValue(
                for: definition.id,
                xpState: xpState,
                streakSnapshot: streakSnapshot,
                now: now
            )

            guard progress >= definition.requiredProgress else {
                return nil
            }

            return UserAchievement(
                id: definition.id,
                unlockedDate: now,
                progressAtUnlock: progress
            )
        }
    }

    static func displayItems(
        xpState: UserXPState,
        achievements: [UserAchievement],
        streakSnapshot: StreakSnapshot?,
        now: Date = .now
    ) -> [AchievementDisplayItem] {
        definitions.map { definition in
            let unlocked = achievements.first(where: { $0.id == definition.id })
            return AchievementDisplayItem(
                definition: definition,
                unlockedDate: unlocked?.unlockedDate,
                progressValue: progressValue(
                    for: definition.id,
                    xpState: xpState,
                    streakSnapshot: streakSnapshot,
                    now: now
                )
            )
        }
    }

    static func progressValue(
        for id: UserAchievementID,
        xpState: UserXPState,
        streakSnapshot: StreakSnapshot?,
        now: Date = .now
    ) -> Int {
        let streak = streakSnapshot?.currentStreak ?? 0
        let weeklyFullRoutineDays = XPSystem.routineDayKeys(
            inWeekOf: now,
            completedRoutineDayKeys: xpState.completedRoutineDayKeys
        ).count

        switch id {
        case .sevenDayConsistency:
            return min(streak, 7)
        case .thirtyDayDiscipline:
            return min(streak, 30)
        case .hundredRoutinesCompleted:
            return min(xpState.totalCompletedRoutines, 100)
        case .glowUpInitiate:
            return min(xpState.totalCompletedRoutines, 1)
        case .habitMachine:
            return min(weeklyFullRoutineDays, 5)
        case .ironDiscipline:
            return min(streak, 60)
        }
    }
}
