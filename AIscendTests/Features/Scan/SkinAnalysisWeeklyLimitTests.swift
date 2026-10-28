//
//  SkinAnalysisWeeklyLimitTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SkinAnalysisWeeklyLimitTests {
    @Test func appDefaultCountsCompletedAnalysesInTheCurrentWeek() throws {
        let now = try #require(Self.date("2026-08-21T12:00:00Z"))
        let allowance = SkinAnalysisWeeklyLimitPolicy.appDefault.allowance(for: [now, now], now: now)

        #expect(allowance.used == 2)
        #expect(allowance.remaining == 0)
        #expect(!allowance.canStartAnalysis)
    }

    @Test func allowsTwoAnalysesAndBlocksTheThirdWithinTheSameWeek() throws {
        let calendar = Self.calendar
        let now = try #require(Self.date("2026-08-21T12:00:00Z"))
        let first = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        let second = try #require(calendar.date(byAdding: .day, value: -2, to: now))
        let policy = SkinAnalysisWeeklyLimitPolicy(calendar: calendar)

        let allowance = policy.allowance(for: [first, second], now: now)

        #expect(allowance.used == 2)
        #expect(allowance.remaining == 0)
        #expect(!allowance.canStartAnalysis)
    }

    @Test func usageResetsAtTheStartOfTheNextCalendarWeek() throws {
        let calendar = Self.calendar
        let previousFriday = try #require(Self.date("2026-08-21T12:00:00Z"))
        let nextMonday = try #require(Self.date("2026-08-24T12:00:00Z"))
        let policy = SkinAnalysisWeeklyLimitPolicy(calendar: calendar)

        let allowance = policy.allowance(for: [previousFriday, previousFriday], now: nextMonday)

        #expect(allowance.used == 0)
        #expect(allowance.remaining == 2)
        #expect(allowance.canStartAnalysis)
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private static func date(_ value: String) -> Date? {
        ISO8601DateFormatter().date(from: value)
    }
}
