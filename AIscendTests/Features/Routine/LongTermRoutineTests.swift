import Foundation
import Testing

@testable import AIscend

@Suite("Long-term routine intelligence")
struct LongTermRoutineTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test func configurableHabitPhasesTransitionAtBoundaries() {
        let service = HabitPhaseService(configuration: .init(
            startThroughDay: 7,
            buildThroughDay: 42,
            ascendThroughDay: 183
        ))

        #expect(service.phase(onJourneyDay: 1) == .start)
        #expect(service.phase(onJourneyDay: 7) == .start)
        #expect(service.phase(onJourneyDay: 8) == .build)
        #expect(service.phase(onJourneyDay: 43) == .ascend)
        #expect(service.phase(onJourneyDay: 184) == .maintain)
        #expect(service.gamificationIntensity(onJourneyDay: 365) == .minimal)
    }

    @Test func returnAfterInactivityIsRecoveryNotFailure() {
        let now = date(2026, 8, 27)
        let service = RoutineRecoveryService(gentleReturnAfterDays: 7, refreshBaselineAfterDays: 28)

        #expect(service.state(lastActivityAt: utc.date(byAdding: .day, value: -6, to: now), now: now, calendar: utc) == .active)
        #expect(service.state(lastActivityAt: utc.date(byAdding: .day, value: -12, to: now), now: now, calendar: utc) == .gentleReturn(daysAway: 12))
        #expect(service.state(lastActivityAt: utc.date(byAdding: .day, value: -43, to: now), now: now, calendar: utc) == .baselineRefresh(daysAway: 43))
    }

    @Test func oldTasksExpireWithoutCreatingAnOverdueBacklog() {
        let now = date(2026, 8, 27)
        let old = task("old", scheduledDate: utc.date(byAdding: .day, value: -43, to: now)!)
        let today = task("today", scheduledDate: now)
        var inProgress = task("started", scheduledDate: utc.date(byAdding: .day, value: -2, to: now)!)
        inProgress.status = .inProgress

        let expired = RoutineLifecycleService().expiredTaskIDs(
            in: [old, today, inProgress],
            now: now,
            calendar: utc
        )

        #expect(expired == Set(["old"]))
        #expect(RoutineLifecycleService().lightweightRecoveryTasks(from: [old, today]).count <= 3)
    }

    @Test func repeatedSkipsProduceAReviewableRemovalProposal() {
        let now = date(2026, 8, 27)
        let records = (0..<6).map { offset in
            completionRecord(
                taskID: "late-task",
                date: utc.date(byAdding: .day, value: -offset, to: now)!,
                skipped: true
            )
        } + [
            completionRecord(taskID: "late-task", date: utc.date(byAdding: .day, value: -7, to: now)!, skipped: false)
        ]

        let proposals = RoutineAdaptationService().proposals(
            records: records,
            now: now,
            calendar: utc
        )

        let removal = proposals.first { $0.kind == .removeTask }
        #expect(removal?.taskID == "late-task")
        #expect(removal?.requiresConfirmation == true)
    }

    @Test func subsequentScanProducesComparisonUpdatedPlanAndNextTask() throws {
        let previousDate = date(2026, 7, 27)
        let currentDate = date(2026, 8, 27)
        let previous = scan(id: "previous", date: previousDate, overall: 62, skin: 54)
        let current = scan(id: "current", date: currentDate, overall: 72, skin: 67)
        var currentPlan = AscensionScanAdapter.makeSnapshot(from: previous, userID: "user", now: previousDate)
        currentPlan.selectedGoalID = AscensionGoalKind.improveSkin.rawValue
        currentPlan.tasks = AscensionPlanGenerator.tasks(for: currentPlan, now: previousDate)
        currentPlan.onboardingStage = .completed

        let proposal = try #require(ScanToAscensionPlanService().proposal(
            records: [current, previous],
            currentPlan: currentPlan,
            userID: "user",
            now: currentDate,
            calendar: utc
        ))

        #expect(proposal.comparison.baseline.id == "previous")
        #expect(proposal.comparison.latest.id == "current")
        #expect(proposal.comparison.overallDelta == 10)
        #expect(proposal.proposedPlan.sourceScanID == "current")
        #expect(proposal.proposedPlan.selectedGoalID == AscensionGoalKind.improveSkin.rawValue)
        #expect(proposal.nextTask != nil)
    }

    @Test func historicalComparisonUsesOldestValidPointInWindow() throws {
        let now = date(2026, 8, 27)
        let points = [
            PersonalProgressPoint(id: "latest", date: now, overallScore: 82, metrics: ["skin": 78]),
            PersonalProgressPoint(id: "middle", date: utc.date(byAdding: .day, value: -30, to: now)!, overallScore: 76, metrics: ["skin": 70]),
            PersonalProgressPoint(id: "baseline", date: utc.date(byAdding: .day, value: -89, to: now)!, overallScore: 70, metrics: ["skin": 65]),
            PersonalProgressPoint(id: "too-old", date: utc.date(byAdding: .day, value: -200, to: now)!, overallScore: 60, metrics: ["skin": 55])
        ]

        let comparison = try #require(ProgressService().comparison(
            points: points,
            window: .ninetyDays,
            now: now,
            calendar: utc
        ))

        #expect(comparison.baseline.id == "baseline")
        #expect(comparison.overallDelta == 12)
        #expect(comparison.metricDeltas["skin"] == 13)
        #expect(comparison.bestOverallScore == 82)
    }

    @Test func nextBestActionDoesNotManufactureWork() {
        let now = date(2026, 8, 27)
        var completeTask = task("done", scheduledDate: now)
        completeTask.status = .completed
        let routine = routine(tasks: [completeTask], now: now)
        let review = weeklyReview(isDue: false, scanDue: false)

        let action = NextBestActionService().action(
            routine: routine,
            nextRoutineTask: nil,
            recoveryState: .active,
            weeklyReview: review,
            scanIsDue: false,
            hasUnreviewedProgress: false
        )

        #expect(action.kind == .rest)
        #expect(action.title == "You're done for today")
    }

    @Test func recoveryScanOutranksRoutineAndWeeklyReview() {
        let now = date(2026, 8, 27)
        let next = task("next", scheduledDate: now)
        let action = NextBestActionService().action(
            routine: routine(tasks: [next], now: now),
            nextRoutineTask: next,
            recoveryState: .baselineRefresh(daysAway: 43),
            weeklyReview: weeklyReview(isDue: true, scanDue: true),
            scanIsDue: true,
            hasUnreviewedProgress: true
        )

        #expect(action.kind == .scan)
        #expect(action.reason == "return_after_inactivity")
    }

    @Test func ineffectiveRoutineNotificationsAreSuppressed() {
        let now = date(2026, 8, 27)
        let events = (0..<6).map { index in
            NotificationEffectivenessEvent(
                id: "event-\(index)",
                category: AIScendNotificationCategory.routineReminder.rawValue,
                outcome: .completedWithoutPrompt,
                occurredAt: utc.date(byAdding: .day, value: -index, to: now)!
            )
        }

        #expect(!AdaptiveNotificationService().shouldSchedule(
            category: AIScendNotificationCategory.routineReminder.rawValue,
            events: events,
            now: now,
            calendar: utc
        ))
        #expect(AdaptiveNotificationService().shouldSchedule(
            category: AIScendNotificationCategory.scanProgress.rawValue,
            events: events,
            now: now,
            calendar: utc
        ))
    }

    @Test func longStreakHandlesMoreThanOneYear() {
        let now = date(2026, 8, 27)
        let days = (0..<400).map { offset -> RoutineStreakDay in
            let day = utc.date(byAdding: .day, value: -(399 - offset), to: now)!
            return RoutineStreakDay(
                dateKey: RoutineDateKey.value(for: day, calendar: utc),
                qualification: .fullDay,
                completedMeaningfulTaskCount: 2,
                totalScheduledTaskCount: 2,
                mode: .standard,
                evaluatedAt: day
            )
        }
        let existing = RoutineStreakHistory(days: Array(days.dropLast()), currentStreak: 399, longestStreak: 399)
        let result = RoutineStreakEngine().history(
            replacing: days.last!,
            in: existing,
            now: now,
            calendar: utc
        )

        #expect(result.currentStreak == 400)
        #expect(result.longestStreak == 400)
    }

    @Test func dateKeysRespectTimezoneChangesWithoutMovingStoredDays() {
        let instant = Date(timeIntervalSince1970: 1_787_874_600)
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!

        let westKey = RoutineDateKey.value(for: instant, calendar: losAngeles)
        let eastKey = RoutineDateKey.value(for: instant, calendar: tokyo)

        #expect(westKey != eastKey)
        #expect(RoutineDateKey.value(for: instant, calendar: losAngeles) == westKey)
    }

    @Test func oneYearHistoryCompactsRecentBucketsButKeepsAllTimeTotals() {
        let now = date(2026, 8, 27)
        let days = (0..<400).map { offset -> RoutineDayState in
            let day = utc.date(byAdding: .day, value: -(399 - offset), to: now)!
            let key = RoutineDateKey.value(for: day, calendar: utc)
            return RoutineDayState(
                dateKey: key,
                completions: [],
                skippedTaskIDs: [],
                reminderDates: [:],
                mode: .standard,
                minimumTaskIDs: [],
                qualification: .fullDay,
                completedMeaningfulTaskCount: 3,
                totalScheduledTaskCount: 4,
                updatedAt: day
            )
        }
        let service = RoutineHistoryService()
        let summary = service.summary(from: days, longestStreak: 400, calendar: utc)
        let allTime = service.statistics(for: .allTime, summary: summary, now: now, calendar: utc)

        #expect(summary.recentDays.count == 370)
        #expect(summary.activeDays == 400)
        #expect(summary.meaningfulActions == 1_200)
        #expect(allTime.meaningfulActions == 1_200)
        #expect(allTime.adherence == 0.75)
    }

    private func task(_ id: String, scheduledDate: Date) -> RoutineTask {
        RoutineTask(
            id: id,
            sourceTaskID: id,
            title: id.capitalized,
            description: "Do \(id)",
            category: "general",
            reason: "Useful now.",
            estimatedDuration: 60,
            scheduledDate: scheduledDate,
            timeWindow: .today,
            priority: .medium,
            status: .available,
            completionTimestamp: nil,
            source: .manual,
            goalID: nil,
            optionalDeepLink: nil,
            xpValue: 5,
            isMinimumRoutineEligible: true,
            dependencyIDs: [],
            goalRelevance: 1,
            isCurrentlyAppropriate: true
        )
    }

    private func routine(tasks: [RoutineTask], now: Date) -> Routine {
        Routine(
            id: "routine",
            userID: "user",
            journeyDay: 365,
            scheduledDate: now,
            goals: [],
            schedule: .standard,
            mode: .standard,
            tasks: tasks
        )
    }

    private func completionRecord(taskID: String, date: Date, skipped: Bool) -> RoutineCompletionRecord {
        RoutineCompletionRecord(
            routineItemId: taskID,
            title: "Late task",
            category: .recovery,
            completedAt: skipped ? nil : date,
            scheduledTime: utc.date(bySettingHour: 7, minute: 0, second: 0, of: date),
            difficulty: .standard,
            estimatedDuration: 5,
            wasSkipped: skipped,
            date: RoutineDateKey.value(for: date, calendar: utc)
        )
    }

    private func scan(id: String, date: Date, overall: Double, skin: Double) -> PersistedScanRecord {
        PersistedScanRecord(
            payload: ScanPayload(scores: ScanScores(overall: overall, potential: overall + 8, skin: skin)),
            meta: ScanResultMeta(type: "premium", scanId: id, source: "scan-flow"),
            savedAt: date
        )
    }

    private func weeklyReview(isDue: Bool, scanDue: Bool) -> WeeklyRoutineReview {
        WeeklyRoutineReview(
            weekNumber: 8,
            adherence: 0.86,
            meaningfulActions: 23,
            currentStreak: 19,
            strongestArea: "Skincare",
            areaNeedingAttention: "Sleep",
            isDue: isDue,
            scanIsDue: scanDue
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}
