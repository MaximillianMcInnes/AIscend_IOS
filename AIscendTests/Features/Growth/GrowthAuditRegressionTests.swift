import Foundation
import Testing
@testable import AIscend

struct GrowthAuditRegressionTests {
    @Test func dismissedInsightDoesNotReturnAfterRelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = GrowthInsightStore(directoryURL: directory)
        let insight = GrowthInsight(
            id: "insight-1",
            userID: "user-1",
            category: .consistency,
            title: "Consistency",
            detail: "Evidence-backed detail",
            generatedAt: .now,
            fingerprint: "consistency|one",
            evidenceCount: 8,
            metadata: [:]
        )

        try await store.recordGenerated(insight)
        try await store.dismiss(insightID: insight.id, userID: insight.userID, hideCategory: false)

        #expect(try await store.latestInsight(userID: insight.userID) == nil)
    }

    @Test func retentionWeeksUseISOWeekInsteadOfCalendarMonthPrefix() throws {
        let first = try #require(ISO8601DateFormatter().date(from: "2026-01-31T12:00:00Z"))
        let second = try #require(ISO8601DateFormatter().date(from: "2026-02-01T12:00:00Z"))
        let completions = [
            completion(id: "one", dateKey: "2026-01-31", timestamp: first),
            completion(id: "two", dateKey: "2026-02-01", timestamp: second)
        ]

        let metrics = GrowthRetentionMetrics.calculate(
            completions: completions,
            timeZoneIdentifier: "UTC"
        )

        #expect(metrics.meaningfulActionsPerWeek == 2)
        #expect(metrics.meaningfulDaysPerWeek == 2)
    }

    @Test func preferredDeliveryTimeIsValidatedAgainstQuietHours() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-08-28T12:00:00Z"))
        var preferences = NotificationIntelligencePreferences()
        preferences.experimentWithholdPercentage = 0
        let input = NotificationDecisionInput(
            now: now,
            timeZoneIdentifier: "UTC",
            opportunity: NotificationOpportunity(
                id: "routine-2026-08-28",
                category: .routine,
                action: nil,
                title: "Daily Ascend",
                preferredTime: GrowthClockTime(hour: 23, minute: 0),
                deepLink: "aiscend://growth/next-move"
            ),
            completedActionIDs: [],
            recentCompletions: [],
            history: [],
            recoveryState: .active,
            unpromptedActionRate: 0,
            preferences: preferences
        )

        let decision = NotificationDecisionEngine().decision(for: input)

        #expect(decision.suppressionReason == .quietHours)
    }

    private func completion(id: String, dateKey: String, timestamp: Date) -> GrowthActionCompletion {
        GrowthActionCompletion(
            id: id,
            actionID: id,
            userID: "user-1",
            dateKey: dateKey,
            timeZoneIdentifier: "UTC",
            timestamp: timestamp,
            completionMode: .full,
            initiatedFromPushNotification: false,
            initiatedUnprompted: true,
            xpGained: 10,
            outcomeMetadata: ["meaningful": "true"]
        )
    }
}
