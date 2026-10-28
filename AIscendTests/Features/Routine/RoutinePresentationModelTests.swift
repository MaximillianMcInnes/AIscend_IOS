import Foundation
import Testing

@testable import AIscend

@Suite("Routine habit-first presentation")
struct RoutinePresentationModelTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test func limitsTodayAndKeepsEveryAdditionalTaskAvailable() {
        let now = date(hour: 13)
        let routine = makeRoutine((0..<8).map { task("task-\($0)", now: now) }, now: now)

        let snapshot = RoutineTodayPresentationBuilder.make(
            routine: routine,
            nextTaskID: "task-7",
            now: now,
            calendar: calendar
        )

        #expect(snapshot.visibleTasks.count == 5)
        #expect(snapshot.hiddenTaskCount == 3)
        #expect(snapshot.visibleTasks.first?.id == "task-7")
        #expect(Set(snapshot.visibleTasks.map(\.id) + snapshot.hiddenTasks.map(\.id)).count == 8)
    }

    @Test func removesDuplicateIDsWithoutLosingStableOrdering() {
        let now = date(hour: 13)
        let duplicate = task("same", now: now)
        let routine = makeRoutine([duplicate, duplicate, task("other", now: now)], now: now)

        let snapshot = RoutineTodayPresentationBuilder.make(
            routine: routine,
            nextTaskID: nil,
            now: now,
            calendar: calendar
        )

        #expect(snapshot.visibleTasks.map(\.id) == ["other", "same"])
    }

    @Test func separatesCompletedAndFutureTasks() {
        let now = date(hour: 9)
        var completed = task("complete", now: now)
        completed.status = .completed
        completed.completionTimestamp = now
        let evening = task("evening", window: .evening, now: now)
        let morning = task("morning", window: .morning, now: now)

        let snapshot = RoutineTodayPresentationBuilder.make(
            routine: makeRoutine([evening, completed, morning], now: now),
            nextTaskID: "morning",
            now: now,
            calendar: calendar
        )

        #expect(snapshot.visibleTasks.map(\.id) == ["morning"])
        #expect(snapshot.completedTasks.map(\.id) == ["complete"])
        #expect(snapshot.futureTasks.map(\.id) == ["evening"])
    }

    @Test @MainActor func cacheRefreshesWhenRoutineChanges() {
        let now = date(hour: 13)
        let presentation = RoutinePresentationModel()
        let firstRoutine = makeRoutine([task("first", now: now)], now: now)
        let first = presentation.todaySnapshot(
            routine: firstRoutine,
            nextTaskID: "first",
            now: now,
            calendar: calendar
        )
        let secondRoutine = makeRoutine([task("second", now: now)], now: now)
        let second = presentation.todaySnapshot(
            routine: secondRoutine,
            nextTaskID: "second",
            now: now,
            calendar: calendar
        )

        #expect(first.visibleTasks.first?.id == "first")
        #expect(second.visibleTasks.first?.id == "second")
    }

    private func task(
        _ id: String,
        window: RoutineTaskTimeWindow = .today,
        now: Date
    ) -> RoutineTask {
        RoutineTask(
            id: id,
            sourceTaskID: id,
            title: id.capitalized,
            description: "Do \(id)",
            category: "general",
            reason: "Supports the plan.",
            estimatedDuration: 60,
            scheduledDate: calendar.startOfDay(for: now),
            timeWindow: window,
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

    private func makeRoutine(_ tasks: [RoutineTask], now: Date) -> Routine {
        Routine(
            id: "routine",
            userID: "user",
            journeyDay: 3,
            scheduledDate: calendar.startOfDay(for: now),
            goals: [],
            schedule: .standard,
            mode: .standard,
            tasks: tasks
        )
    }

    private func date(hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: 9, hour: hour))!
    }
}
