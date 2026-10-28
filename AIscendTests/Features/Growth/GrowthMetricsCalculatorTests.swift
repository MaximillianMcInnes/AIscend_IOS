//
//  GrowthMetricsCalculatorTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct GrowthMetricsCalculatorTests {
    @Test func dateKeysUseTheProfileTimezoneInsteadOfTheDeviceDay() throws {
        let date = try #require(ISO8601DateFormatter().date(from: "2026-08-28T00:30:00Z"))

        #expect(GrowthCalendar(timeZoneIdentifier: "America/Los_Angeles").dateKey(for: date) == "2026-08-27")
        #expect(GrowthCalendar(timeZoneIdentifier: "Asia/Tokyo").dateKey(for: date) == "2026-08-28")
    }

    @Test func dayGapRemainsCalendarSafeAcrossDaylightSavingChanges() {
        let calendar = GrowthCalendar(timeZoneIdentifier: "America/New_York")

        #expect(calendar.dayGap(from: "2026-03-07", to: "2026-03-08") == 1)
        #expect(calendar.dayGap(from: "2026-03-08", to: "2026-03-09") == 1)
    }

    @Test func currentAndLongestContinuityUseQualifiedMeaningfulDays() throws {
        let now = try date("2026-08-28", timeZone: "Europe/Madrid")
        let snapshot = GrowthMetricsCalculator().calculate(
            evidence: [day("2026-08-25"), day("2026-08-26"), day("2026-08-27"), day("2026-08-28")],
            now: now,
            timeZoneIdentifier: "Europe/Madrid"
        )

        #expect(snapshot.continuity.currentDays == 4)
        #expect(snapshot.continuity.longestDays == 4)
        #expect(snapshot.consistency.sevenDayRate == 1)
        #expect(snapshot.recoveryState == .active)
    }

    @Test func oneMissDoesNotEraseHistoricalContinuity() throws {
        let now = try date("2026-08-28")
        let snapshot = GrowthMetricsCalculator().calculate(
            evidence: [day("2026-08-24"), day("2026-08-25"), day("2026-08-26")],
            now: now,
            timeZoneIdentifier: "UTC"
        )

        #expect(snapshot.continuity.currentDays == 0)
        #expect(snapshot.continuity.longestDays == 3)
        #expect(snapshot.consecutiveMissedDays == 1)
        #expect(snapshot.recoveryState == .missedOnce)
    }

    @Test func multipleMissesEnterMissedMultipleRecovery() throws {
        let now = try date("2026-08-28")
        let snapshot = GrowthMetricsCalculator().calculate(
            evidence: [day("2026-08-25")],
            now: now,
            timeZoneIdentifier: "UTC"
        )

        #expect(snapshot.consecutiveMissedDays == 2)
        #expect(snapshot.recoveryState == .missedMultiple)
    }

    @Test func longAbsenceTakesPrecedence() throws {
        let now = try date("2026-08-28")
        let snapshot = GrowthMetricsCalculator().calculate(
            evidence: [day("2026-08-13")],
            now: now,
            timeZoneIdentifier: "UTC"
        )

        #expect(snapshot.consecutiveMissedDays == 14)
        #expect(snapshot.recoveryState == .longAbsence)
    }

    @Test func establishedContinuityUsesBrokenContinuityRecoveryAfterALapse() throws {
        let now = try date("2026-08-28")
        let previous = GrowthContinuityInfo(
            currentDays: 7,
            longestDays: 7,
            lastQualifiedDateKey: "2026-08-26",
            graceDaysRemaining: 0,
            lastRecoveryAt: nil
        )
        let snapshot = GrowthMetricsCalculator().calculate(
            evidence: [day("2026-08-26")],
            previousContinuity: previous,
            now: now,
            timeZoneIdentifier: "UTC"
        )

        #expect(snapshot.recoveryState == .brokenContinuity)
        #expect(snapshot.continuity.longestDays == 7)
    }

    @Test func repeatedScheduledFailuresUseRepeatedFailureRecovery() throws {
        let now = try date("2026-08-28")
        let evidence = [
            failedDay("2026-08-21"), failedDay("2026-08-22"),
            failedDay("2026-08-23"), failedDay("2026-08-24"),
            day("2026-08-25"), day("2026-08-26"), day("2026-08-27")
        ]
        let snapshot = GrowthMetricsCalculator().calculate(
            evidence: evidence,
            now: now,
            timeZoneIdentifier: "UTC"
        )

        #expect(snapshot.recoveryState == .repeatedFailure)
    }

    @Test func emptyHistoryAndExplicitResetUseFreshStart() throws {
        let now = try date("2026-08-28")
        let empty = GrowthMetricsCalculator().calculate(
            evidence: [],
            now: now,
            timeZoneIdentifier: "UTC"
        )
        let explicit = GrowthMetricsCalculator().calculate(
            evidence: [day("2026-08-28")],
            now: now,
            timeZoneIdentifier: "UTC",
            freshStartRequested: true
        )

        #expect(empty.recoveryState == .freshStart)
        #expect(explicit.recoveryState == .freshStart)
    }

    @Test func legacyProfileDecodingDefaultsMissingFieldsAndPreservesFutureDomains() throws {
        let data = Data(
            """
            {
              "userID": "user-1",
              "selectedDomains": ["voice_training"],
              "xp": 42,
              "futureField": {"keptOnServer": true}
            }
            """.utf8
        )
        let profile = try JSONDecoder().decode(UserGrowthProfile.self, from: data)

        #expect(profile.userID == "user-1")
        #expect(profile.selectedDomains == [GrowthDomain(rawValue: "voice_training")])
        #expect(profile.recoveryState == .freshStart)
        #expect(profile.ascendLevel == 1)
        #expect(profile.xp == 42)
    }

    private func day(_ key: String) -> GrowthDayEvidence {
        GrowthDayEvidence(
            dateKey: key,
            meaningfulActionCount: 1,
            continuityActionCount: 1,
            scheduledCoreActionCount: 1,
            completedCoreActionCount: 1,
            mode: .full
        )
    }

    private func failedDay(_ key: String) -> GrowthDayEvidence {
        GrowthDayEvidence(
            dateKey: key,
            meaningfulActionCount: 0,
            continuityActionCount: 0,
            scheduledCoreActionCount: 1,
            completedCoreActionCount: 0,
            mode: .full
        )
    }

    private func date(_ key: String, timeZone: String = "UTC") throws -> Date {
        try #require(GrowthCalendar(timeZoneIdentifier: timeZone).date(from: key))
    }
}
