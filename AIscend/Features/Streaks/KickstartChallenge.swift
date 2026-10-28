//
//  KickstartChallenge.swift
//  AIscend
//
//  The first-run habit goal: nine straight days. It rides on the normal
//  daily streak (freezes count), so there is no separate state to keep in sync.
//

import Foundation

enum KickstartChallenge {
    static let goalDays = 9
    /// Streak freezes granted the first time a user reaches the goal.
    static let freezeReward = 1

    static func isComplete(bestStreak: Int) -> Bool {
        bestStreak >= goalDays
    }

    /// The kickstart day the user is working on today (1...goalDays).
    static func currentDay(currentStreak: Int, checkedInToday: Bool) -> Int {
        let day = checkedInToday ? currentStreak : currentStreak + 1
        return min(max(day, 1), goalDays)
    }

    static func completedDays(currentStreak: Int) -> Int {
        min(max(currentStreak, 0), goalDays)
    }
}

/// One notification scheduled ahead of time, on the assumption the user does
/// not open the app again. Any app open rebuilds the whole plan.
struct RetentionNotification: Hashable, Sendable {
    enum Kind: String, Hashable, Sendable {
        case dailyNudge
        case streakEvening
        case comeback
    }

    let identifier: String
    let kind: Kind
    let fireDate: Date
    let title: String
    let body: String
}

enum RetentionNotificationPlanner {
    static let identifierPrefix = "aiscend.retention."
    /// Days after the last open that still get a daily nudge.
    static let dailyNudgeDays = 3
    /// Lower-frequency win-back pings after daily nudges stop (days after last open).
    static let comebackDays = [5, 7, 14, 30]

    static var allIdentifiers: [String] {
        (1...dailyNudgeDays).map { identifier(.dailyNudge, offset: $0) }
            + [identifier(.streakEvening, offset: 1)]
            + comebackDays.map { identifier(.comeback, offset: $0) }
    }

    /// - Parameters:
    ///   - streakCoveredThrough: `StreakSnapshot.lastCompletedDateKey`, the last day
    ///     (checked in or freeze-protected) the streak is safe through.
    static func plan(
        currentStreak: Int,
        bestStreak: Int,
        freezesRemaining: Int,
        streakCoveredThrough: String?,
        reminderHour: Int,
        reminderMinute: Int,
        includeDailyNudges: Bool,
        includeEveningStreakCheck: Bool,
        includeComebacks: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [RetentionNotification] {
        let today = calendar.startOfDay(for: now)
        let kickstartActive = !KickstartChallenge.isComplete(bestStreak: bestStreak)
        var plan: [RetentionNotification] = []

        func fireDate(offset: Int, hour: Int, minute: Int) -> Date? {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            return calendar.date(bySettingHour: min(max(hour, 0), 23), minute: min(max(minute, 0), 59), second: 0, of: day)
        }

        func projection(offset: Int) -> (streak: Int, freezesUsed: Int, freezesLeft: Int) {
            guard currentStreak > 0,
                  let coveredKey = streakCoveredThrough,
                  let coveredDate = DailyCheckInStore.date(from: coveredKey),
                  let target = calendar.date(byAdding: .day, value: offset, to: today),
                  let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: coveredDate), to: target).day
            else {
                return (0, 0, freezesRemaining)
            }

            let missed = max(gap - 1, 0)
            guard missed <= freezesRemaining else {
                return (0, 0, freezesRemaining)
            }
            return (currentStreak, missed, freezesRemaining - missed)
        }

        if includeDailyNudges {
            for offset in 1...dailyNudgeDays {
                guard let date = fireDate(offset: offset, hour: reminderHour, minute: reminderMinute) else { continue }
                let projected = projection(offset: offset)
                let copy = dailyNudgeCopy(
                    streak: projected.streak,
                    freezesUsed: projected.freezesUsed,
                    freezesLeft: projected.freezesLeft,
                    hadStreak: currentStreak > 0,
                    kickstartActive: kickstartActive
                )
                plan.append(RetentionNotification(
                    identifier: identifier(.dailyNudge, offset: offset),
                    kind: .dailyNudge,
                    fireDate: date,
                    title: copy.title,
                    body: copy.body
                ))
            }
        }

        if includeEveningStreakCheck {
            let projected = projection(offset: 1)
            let eveningHour = max(min(reminderHour + 2, 22), 21)
            if projected.streak > 0, let date = fireDate(offset: 1, hour: eveningHour, minute: 10) {
                let body = projected.freezesLeft > 0
                    ? "One action before midnight saves a streak freeze."
                    : "No freezes left. One action before midnight keeps it alive."
                plan.append(RetentionNotification(
                    identifier: identifier(.streakEvening, offset: 1),
                    kind: .streakEvening,
                    fireDate: date,
                    title: "Your \(projected.streak)-day streak is on the line",
                    body: body
                ))
            }
        }

        if includeComebacks {
            for offset in comebackDays {
                guard let date = fireDate(offset: offset, hour: 12, minute: 30) else { continue }
                let copy = comebackCopy(offset: offset, kickstartActive: kickstartActive)
                plan.append(RetentionNotification(
                    identifier: identifier(.comeback, offset: offset),
                    kind: .comeback,
                    fireDate: date,
                    title: copy.title,
                    body: copy.body
                ))
            }
        }

        return plan.filter { $0.fireDate > now }
    }

    private static func identifier(_ kind: RetentionNotification.Kind, offset: Int) -> String {
        "\(identifierPrefix)\(kind.rawValue).\(offset)"
    }

    private static func dailyNudgeCopy(
        streak: Int,
        freezesUsed: Int,
        freezesLeft: Int,
        hadStreak: Bool,
        kickstartActive: Bool
    ) -> (title: String, body: String) {
        let goal = KickstartChallenge.goalDays

        if streak > 0, freezesUsed > 0 {
            let remaining = freezesLeft > 0
                ? "\(freezesLeft) \(freezesLeft == 1 ? "freeze" : "freezes") left."
                : "No freezes left."
            return ("A freeze saved your \(streak)-day streak", "\(remaining) Check in today to keep it going.")
        }

        if streak > 0, kickstartActive {
            let day = streak + 1
            if day >= goal {
                return ("Day \(goal) of \(goal)", "Finish the kickstart today and earn a streak freeze.")
            }
            return ("Day \(day) of \(goal)", "Two minutes keeps your kickstart alive. \(goal - day) to go after today.")
        }

        if streak > 0 {
            return ("\(streak)-day streak", "One action today keeps the chain going.")
        }

        if hadStreak {
            return (
                "Your streak reset",
                kickstartActive
                    ? "Restart the \(goal)-day kickstart today. Day 1 takes two minutes."
                    : "Start a new run today. Day 1 takes two minutes."
            )
        }

        return (
            kickstartActive ? "Day 1 of \(goal)" : "Your routine is ready",
            kickstartActive
                ? "Two minutes today starts your \(goal)-day kickstart."
                : "One small step today starts a new streak."
        )
    }

    private static func comebackCopy(offset: Int, kickstartActive: Bool) -> (title: String, body: String) {
        switch offset {
        case ..<7:
            return kickstartActive
                ? ("Your kickstart is waiting", "Your plan and progress are saved. Start day 1 with one step.")
                : ("Your progress is still here", "Your plan is saved. Pick it back up with one step.")
        case 7:
            return ("One week away", "A quick routine check-in starts a new streak today.")
        case 14:
            return ("Two weeks since your last visit", "Run a new scan and see what changed.")
        default:
            return ("It's been a month", "A month is enough time to see real change. Take a fresh scan.")
        }
    }
}
