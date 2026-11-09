//
//  RetentionNotificationPlannerTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct RetentionNotificationPlannerTests {
    private let calendar = Calendar.current

    private func date(_ ymd: String, hour: Int) throws -> Date {
        let day = try #require(DailyCheckInStore.date(from: ymd))
        return try #require(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day))
    }

    private func plan(
        streak: Int,
        best: Int,
        freezes: Int = 2,
        coveredThrough: String?,
        now: Date
    ) -> [RetentionNotification] {
        RetentionNotificationPlanner.plan(
            currentStreak: streak,
            bestStreak: best,
            freezesRemaining: freezes,
            streakCoveredThrough: coveredThrough,
            reminderHour: 20,
            reminderMinute: 30,
            includeDailyNudges: true,
            includeEveningStreakCheck: true,
            includeComebacks: true,
            finishedToday: false,
            now: now,
            calendar: calendar
        )
    }

    @Test func completingTodayStillSchedulesTomorrowsReminder() throws {
        let now = try date("2026-09-27", hour: 9)
        let result = plan(streak: 4, best: 4, coveredThrough: "2026-09-27", now: now)

        let tomorrow = try #require(result.first { $0.identifier == "aiscend.retention.dailyNudge.1" })
        #expect(calendar.isDate(tomorrow.fireDate, inSameDayAs: try date("2026-09-28", hour: 0)))
        #expect(tomorrow.title == "Day 5 of 9")
    }

    @Test func coversFirstWeekAndMonthWithComebacks() throws {
        let now = try date("2026-09-27", hour: 9)
        let result = plan(streak: 1, best: 1, coveredThrough: "2026-09-27", now: now)
        let comebackOffsets = result.filter { $0.kind == .comeback }.map {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: $0.fireDate)).day
        }

        #expect(comebackOffsets == [5, 7, 14, 30])
        #expect(result.filter { $0.kind == .dailyNudge }.count == RetentionNotificationPlanner.dailyNudgeDays)
    }

    @Test func missedDayProjectsFreezeUsage() throws {
        let now = try date("2026-09-27", hour: 9)
        // Covered through yesterday; today not done yet, so tomorrow needs one freeze.
        let result = plan(streak: 6, best: 6, freezes: 1, coveredThrough: "2026-09-26", now: now)

        let tomorrow = try #require(result.first { $0.identifier == "aiscend.retention.dailyNudge.1" })
        #expect(tomorrow.title == "A freeze kept your 6-day streak")
        #expect(!tomorrow.body.lowercased().contains("no freezes"))

        // The streak is gone by then: a fresh start, never "your streak reset".
        let dayAfter = try #require(result.first { $0.identifier == "aiscend.retention.dailyNudge.2" })
        #expect(["Fresh start today", "Ready when you are"].contains(dayAfter.title))
        #expect(dayAfter.body.contains("saved") || dayAfter.body.contains("still here") || dayAfter.body.contains("all here"))
    }

    @Test func finalKickstartDayMentionsReward() throws {
        let now = try date("2026-09-27", hour: 9)
        let result = plan(streak: 8, best: 8, coveredThrough: "2026-09-27", now: now)

        let tomorrow = try #require(result.first { $0.identifier == "aiscend.retention.dailyNudge.1" })
        #expect(tomorrow.title == "Day 9 of 9")
        #expect(tomorrow.body.contains("streak freeze"))
    }

    @Test func completedKickstartUsesPlainStreakCopy() throws {
        let now = try date("2026-09-27", hour: 9)
        let result = plan(streak: 12, best: 12, coveredThrough: "2026-09-27", now: now)

        let tomorrow = try #require(result.first { $0.identifier == "aiscend.retention.dailyNudge.1" })
        // Rotates by day between two lines; both state tomorrow's real streak.
        #expect(tomorrow.title == "12-day streak" || tomorrow.body.contains("Day 13"))
    }

    @Test func eveningCheckSkippedWithoutLiveStreak() throws {
        let now = try date("2026-09-27", hour: 9)
        let result = plan(streak: 0, best: 0, coveredThrough: nil, now: now)

        #expect(!result.contains { $0.kind == .streakEvening })
        #expect(result.first { $0.kind == .dailyNudge }?.title == "Day 1 of 9")
    }

    @Test func plannedIdentifiersAreAllCancellable() throws {
        let now = try date("2026-09-27", hour: 9)
        let result = plan(streak: 3, best: 3, coveredThrough: "2026-09-27", now: now)
        let known = Set(RetentionNotificationPlanner.allIdentifiers)

        #expect(result.allSatisfy { known.contains($0.identifier) })
    }

    @Test func reachingNineDaysGrantsOneFreezeOnce() throws {
        let manager = StreakManager()
        let now = try date("2026-09-27", hour: 9)
        let state = StreakState(streak: 8, lastDate: "2026-09-26", longest: 8, freezes: 1)

        let reached = manager.recordCheckIn(state: state, now: now)
        #expect(reached.streak == 9)
        #expect(reached.freezes == 2)

        let later = StreakState(streak: 8, lastDate: "2026-09-26", longest: 20, freezes: 1)
        #expect(manager.recordCheckIn(state: later, now: now).freezes == 1)
    }
}
