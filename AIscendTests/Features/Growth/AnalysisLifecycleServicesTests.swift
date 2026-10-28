//
//  AnalysisLifecycleServicesTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct GrowthTimelineServiceTests {
    @Test func timelinePaginatesDeterministicallyWithoutRepeatingCursor() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let events = [
            event(id: "c", at: now),
            event(id: "b", at: now.addingTimeInterval(-60)),
            event(id: "a", at: now.addingTimeInterval(-120))
        ]
        let service = GrowthTimelineService()

        let first = service.page(from: events, period: .allTime, limit: 2, now: now)
        let second = service.page(from: events, period: .allTime, cursor: first.nextCursor, limit: 2, now: now)

        #expect(first.events.map(\.id) == ["c", "b"])
        #expect(first.hasMore)
        #expect(second.events.map(\.id) == ["a"])
        #expect(!second.hasMore)
    }

    @Test func percentageChangeIsWithheldUnlessBothMeasurementsSupportIt() throws {
        let earlier = try instant("2026-08-01T12:00:00Z")
        let later = try instant("2026-08-28T12:00:00Z")
        var first = event(id: "first", at: earlier, value: 4)
        var last = event(id: "last", at: later, value: 3)
        first.metadata["metricID"] = "acne"
        last.metadata["metricID"] = "acne"

        let comparison = ProgressComparisonService().comparison(metricID: "acne", events: [first, last])

        #expect(comparison?.absoluteChange == -1)
        #expect(comparison?.percentageChange == nil)
        #expect(comparison?.observational == true)
    }

    @Test func dayOneContainsOnlyTheFirstLocalCalendarDay() throws {
        let first = try instant("2026-01-01T09:00:00Z")
        let later = try instant("2026-01-03T09:00:00Z")
        let page = GrowthTimelineService().page(
            from: [event(id: "later", at: later), event(id: "first", at: first)],
            period: .dayOne,
            now: later
        )

        #expect(page.events.map(\.id) == ["first"])
    }

    private func event(id: String, at date: Date, value: Double? = nil) -> GrowthProgressEvent {
        GrowthProgressEvent(
            id: id,
            userID: "user",
            type: GrowthProgressEventType(rawValue: "measurement"),
            domain: .skin,
            title: "Skin measurement",
            summary: "Observed skin measurement.",
            occurredAt: date,
            currentValue: value,
            unit: "severity_0_10"
        )
    }
}

struct WeeklyAscendReportServiceTests {
    @Test func sparseEvidenceProducesHonestLightReportWithoutInventedProgress() throws {
        let end = try instant("2026-08-28T23:00:00Z")
        let unpairedMeasurement = GrowthProgressEvent(
            id: "measurement",
            userID: "user",
            type: GrowthProgressEventType(rawValue: "measurement"),
            domain: .skin,
            title: "Skin measurement",
            summary: "One measurement only.",
            occurredAt: end.addingTimeInterval(-3600),
            currentValue: 4,
            unit: "severity_0_10"
        )
        let input = WeeklyAscendReportInput(
            userID: "user",
            weekEndingAt: end,
            timeZoneIdentifier: "UTC",
            dayEvidence: [],
            completions: [],
            progressEvents: [unpairedMeasurement],
            recoveryState: .active
        )

        let report = WeeklyAscendReportService().generate(input, now: end)

        #expect(report.isLightReport)
        #expect(report.meaningfulDays == 0)
        #expect(report.eligibleDays == 0)
        #expect(report.measuredProgress.isEmpty)
        #expect(report.mostImprovedBehaviour == nil)
    }
}

struct NotificationDecisionEngineTests {
    @Test func quietHoursSuppressNotificationEvenWhenCategoryIsEnabled() throws {
        let now = try instant("2026-08-28T23:00:00Z")
        let decision = NotificationDecisionEngine().decision(for: input(now: now))

        #expect(!decision.isEligible)
        #expect(decision.suppressionReason == .quietHours)
    }

    @Test func duplicateOpportunityIsNeverSentAgain() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let history = IntelligentNotificationHistoryEntry(
            id: "sent",
            opportunityID: "weekly-report-2026-08-28",
            category: .weeklyReport,
            cue: .context,
            sentAt: now.addingTimeInterval(-3600),
            openedAt: nil,
            actionCompletedAt: nil
        )
        let decision = NotificationDecisionEngine().decision(for: input(now: now, history: [history]))

        #expect(decision.suppressionReason == .duplicate)
    }

    private func input(
        now: Date,
        history: [IntelligentNotificationHistoryEntry] = []
    ) -> NotificationDecisionInput {
        var preferences = NotificationIntelligencePreferences()
        preferences.experimentWithholdPercentage = 0
        return NotificationDecisionInput(
            now: now,
            timeZoneIdentifier: "UTC",
            opportunity: NotificationOpportunity(
                id: "weekly-report-2026-08-28",
                category: .weeklyReport,
                action: nil,
                title: "Weekly report",
                preferredTime: nil,
                deepLink: "aiscend://growth/weekly-report/2026-08-28"
            ),
            completedActionIDs: [],
            recentCompletions: [],
            history: history,
            recoveryState: .active,
            unpromptedActionRate: 0,
            preferences: preferences
        )
    }
}

struct BehavioralContextPlanTests {
    @Test func customChoicesRequireRealUserValuesBeforePermissionPrompt() {
        var plan = BehavioralContextPlan(
            opportunity: .custom,
            anchor: .custom,
            fallback: .custom
        )

        #expect(!plan.isComplete)

        plan.customOpportunity = "Lunch break"
        plan.customAnchor = "I put my plate away"
        plan.customFallback = "Do the one-minute version before bed"

        #expect(plan.isComplete)
        #expect(plan.implementationIntention.contains("Lunch break"))
        #expect(plan.notificationPrompt.contains("remind you"))
    }
}

private func instant(_ value: String) throws -> Date {
    try #require(ISO8601DateFormatter().date(from: value))
}
