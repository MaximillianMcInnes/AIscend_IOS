//
//  XPSystem.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

enum XPSystem {
    static let fullRoutineCompletionBonus = 70

    static func baseXP(forRoutineItemID itemID: String) -> Int {
        switch itemID {
        case "mission", "pace":
            14
        case "deep-work", "noise-down":
            22
        case "primary-anchor", "secondary-anchor":
            18
        default:
            14
        }
    }

    static func streakMultiplier(for streakDays: Int) -> Double {
        switch streakDays {
        case 30...:
            1.50
        case 7...:
            1.25
        case 3...:
            1.10
        default:
            1.0
        }
    }

    static func weeklyBonusXP(for completedRoutineDays: Int) -> Int? {
        switch completedRoutineDays {
        case 7...:
            150
        case 5:
            90
        case 3:
            45
        default:
            nil
        }
    }

    static func weeklyRewardThreshold(for completedRoutineDays: Int) -> Int? {
        switch completedRoutineDays {
        case 7...:
            7
        case 5:
            5
        case 3:
            3
        default:
            nil
        }
    }

    static func definition(for level: Int) -> LevelDefinition {
        let safeLevel = max(level, 1)
        let previousTotal = totalXPRequired(for: safeLevel)
        let nextTotal = totalXPRequired(for: safeLevel + 1)

        return LevelDefinition(
            level: safeLevel,
            title: title(for: safeLevel),
            totalXPRequired: previousTotal,
            xpRequiredFromPreviousLevel: max(nextTotal - previousTotal, 1)
        )
    }

    static func level(for totalXP: Int) -> Int {
        var level = 1
        while totalXP >= totalXPRequired(for: level + 1), level < 100 {
            level += 1
        }

        return level
    }

    static func totalXPRequired(for level: Int) -> Int {
        let safeLevel = max(level, 1)
        guard safeLevel > 1 else {
            return 0
        }

        return (1..<safeLevel).reduce(0) { total, completedLevel in
            total + xpRequiredToAdvance(from: completedLevel)
        }
    }

    static func xpRequiredToAdvance(from level: Int) -> Int {
        let safeLevel = max(level, 1)
        return 90 + (safeLevel * 38) + Int(pow(Double(safeLevel), 1.35) * 12)
    }

    static func title(for level: Int) -> String {
        switch level {
        case 1...2:
            "Foundation Builder"
        case 3...4:
            "Self-Improver"
        case 5...7:
            "Momentum Architect"
        case 8...11:
            "Discipline Builder"
        case 12...14:
            "Consistency Operator"
        case 15...19:
            "Glow-Up Machine"
        case 20...29:
            "Identity Engineer"
        default:
            "Ascension Elite"
        }
    }

    static func weekStartKey(for date: Date, calendar: Calendar = .current) -> String {
        var isoCalendar = calendar
        isoCalendar.firstWeekday = 2
        isoCalendar.minimumDaysInFirstWeek = 4
        let start = isoCalendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        return DailyCheckInStore.ymd(for: start)
    }

    static func routineDayKeys(inWeekOf date: Date, completedRoutineDayKeys: Set<String>, calendar: Calendar = .current) -> [String] {
        guard let weekStartDate = DailyCheckInStore.date(from: weekStartKey(for: date, calendar: calendar)) else {
            return []
        }

        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStartDate) else {
                return nil
            }

            let key = DailyCheckInStore.ymd(for: day)
            return completedRoutineDayKeys.contains(key) ? key : nil
        }
    }
}
