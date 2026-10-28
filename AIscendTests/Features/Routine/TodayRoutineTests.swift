import Foundation
import Testing

@testable import AIscend

struct TodayRoutineEngineTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test func nextTaskSelectionIsDeterministic() throws {
        let now = date(2026, 8, 27, 13)
        let tasks = [
            task("b", priority: .high, duration: 180, now: now),
            task("a", priority: .high, duration: 180, now: now)
        ]
        let routine = makeRoutine(tasks: tasks, now: now)

        let first = NextAscensionTaskEngine().nextTask(in: routine, now: now, calendar: utcCalendar)
        let second = NextAscensionTaskEngine().nextTask(in: routine, now: now, calendar: utcCalendar)

        #expect(first?.id == "a")
        #expect(first == second)
    }

    @Test func morningAndEveningPrioritisationUsesCurrentPeriod() {
        let morning = date(2026, 8, 27, 8)
        let evening = date(2026, 8, 27, 20)
        let tasks = [
            task("morning", window: .morning, priority: .medium, now: morning),
            task("evening", window: .evening, priority: .high, now: morning)
        ]
        let routine = makeRoutine(tasks: tasks, now: morning)
        let engine = NextAscensionTaskEngine()

        #expect(engine.nextTask(in: routine, now: morning, calendar: utcCalendar)?.id == "morning")
        #expect(engine.nextTask(in: routine, now: evening, calendar: utcCalendar)?.id == "evening")
    }

    @Test func completedTasksNeverReappear() {
        let now = date(2026, 8, 27, 13)
        let tasks = [
            task("complete", priority: .high, status: .completed, now: now),
            task("remaining", priority: .medium, now: now)
        ]

        let next = NextAscensionTaskEngine().nextTask(
            in: makeRoutine(tasks: tasks, now: now),
            now: now,
            calendar: utcCalendar
        )

        #expect(next?.id == "remaining")
    }

    @Test func minimumRoutineUsesSmallMeaningfulTasksAndMaximumCount() {
        let now = date(2026, 8, 27, 13)
        let tasks = [
            task("cleanse", category: "skin", duration: 30, minimumEligible: true, now: now),
            task("moisturise", category: "skin", duration: 40, minimumEligible: true, now: now),
            task("hydrate", category: "health", duration: 20, minimumEligible: true, now: now),
            task("workout", category: "fitness", duration: 1_800, minimumEligible: false, now: now)
        ]

        let selected = MinimumRoutineEngine().tasks(
            from: makeRoutine(tasks: tasks, now: now),
            now: now,
            calendar: utcCalendar
        )

        #expect(selected.count == 2)
        #expect(selected.allSatisfy { $0.isMinimumRoutineEligible })
        #expect(!selected.contains(where: { $0.id == "workout" }))
        #expect(Set(selected.map(\.category)).contains("health"))
    }

    @Test func qualificationSupportsFullAndMinimumDays() {
        let now = date(2026, 8, 27, 13)
        var fullTasks = (0..<4).map { task("full-\($0)", now: now) }
        for index in 0..<3 {
            fullTasks[index].status = .completed
        }
        var minimumTasks = (0..<3).map {
            task("minimum-\($0)", minimumEligible: true, now: now)
        }
        minimumTasks[0].status = .completed
        minimumTasks[1].status = .completed
        var minimumRoutine = makeRoutine(tasks: minimumTasks, now: now)
        minimumRoutine.mode = .minimum
        minimumRoutine.activeMinimumTaskIDs = minimumTasks.map(\.id)

        #expect(RoutineQualificationEngine().qualification(for: makeRoutine(tasks: fullTasks, now: now)) == .fullDay)
        #expect(RoutineQualificationEngine().qualification(for: minimumRoutine) == .minimumDay)
    }

    @Test func streakHistoryBreaksOnExplicitMissedDay() {
        let engine = RoutineStreakEngine()
        let firstDate = date(2026, 8, 25, 12)
        let secondDate = date(2026, 8, 26, 12)
        let thirdDate = date(2026, 8, 27, 12)
        var history = RoutineStreakHistory.empty
        history = engine.history(
            replacing: streakDay(firstDate, qualification: .fullDay),
            in: history,
            now: firstDate,
            calendar: utcCalendar
        )
        history = engine.history(
            replacing: streakDay(secondDate, qualification: .missedDay),
            in: history,
            now: secondDate,
            calendar: utcCalendar
        )
        history = engine.history(
            replacing: streakDay(thirdDate, qualification: .minimumDay),
            in: history,
            now: thirdDate,
            calendar: utcCalendar
        )

        #expect(history.currentStreak == 1)
        #expect(history.longestStreak == 1)
    }

    @Test @MainActor func skippingRemovesTaskFromNextSelection() {
        let defaults = cleanDefaults()
        let now = date(2026, 8, 27, 13)
        let routine = makeRoutine(
            tasks: [
                task("first", priority: .high, now: now),
                task("second", priority: .medium, now: now)
            ],
            now: now
        )
        let store = TodayRoutineStore(defaults: defaults, cloudSyncer: FailingRoutineDaySyncer())

        store.skip(taskID: "first", in: routine, now: now, calendar: utcCalendar)
        let resolved = store.resolvedRoutine(from: routine, now: now, calendar: utcCalendar)

        #expect(resolved.tasks.first(where: { $0.id == "first" })?.status == .skipped)
        #expect(NextAscensionTaskEngine().nextTask(in: resolved, now: now, calendar: utcCalendar)?.id == "second")
    }

    @Test @MainActor func completionIsIdempotentAndSurvivesOfflineRestart() throws {
        let defaults = cleanDefaults()
        let now = date(2026, 8, 27, 13)
        let routine = makeRoutine(tasks: [task("persisted", now: now)], now: now)
        let syncer = FailingRoutineDaySyncer()
        let store = TodayRoutineStore(defaults: defaults, userID: "offline-user", cloudSyncer: syncer)

        let first = try #require(store.complete(taskID: "persisted", in: routine, now: now, calendar: utcCalendar))
        let duplicate = try #require(store.complete(taskID: "persisted", in: routine, now: now, calendar: utcCalendar))
        let restoredStore = TodayRoutineStore(defaults: defaults, userID: "offline-user", cloudSyncer: syncer)
        let restored = restoredStore.resolvedRoutine(from: routine, now: now, calendar: utcCalendar)

        #expect(first.didCreateCompletion)
        #expect(!duplicate.didCreateCompletion)
        #expect(duplicate.xpAwarded == 0)
        #expect(restored.tasks.first?.status == .completed)
        #expect(restoredStore.state.pendingSyncDateKeys.contains("2026-08-27"))
    }

    @Test @MainActor func completionThresholdCompletesRoutineAndExtendsStreakOnce() throws {
        let defaults = cleanDefaults()
        let now = date(2026, 8, 27, 13)
        var tasks = (0..<4).map { task("task-\($0)", now: now) }
        tasks[0].status = .completed
        tasks[1].status = .completed
        let routine = makeRoutine(tasks: tasks, now: now)
        let store = TodayRoutineStore(defaults: defaults, cloudSyncer: FailingRoutineDaySyncer())

        let outcome = try #require(store.complete(taskID: "task-2", in: routine, now: now, calendar: utcCalendar))

        #expect(outcome.didCompleteRoutine)
        #expect(outcome.didExtendStreak)
        #expect(outcome.streakDays == 1)
        #expect(store.state.daysByKey["2026-08-27"]?.qualification == .fullDay)
    }

    @Test @MainActor func completionDoesNotCrossLocalDateBoundary() throws {
        let defaults = cleanDefaults()
        let firstDay = date(2026, 8, 27, 23, 59)
        let nextDay = date(2026, 8, 28, 0, 1)
        let routine = makeRoutine(tasks: [task("boundary", now: firstDay)], now: firstDay)
        let store = TodayRoutineStore(defaults: defaults, cloudSyncer: FailingRoutineDaySyncer())

        _ = try #require(store.complete(taskID: "boundary", in: routine, now: firstDay, calendar: utcCalendar))
        let nextDayRoutine = store.resolvedRoutine(from: routine, now: nextDay, calendar: utcCalendar)

        #expect(nextDayRoutine.tasks.first?.status == .available)
        #expect(RoutineDateKey.value(for: firstDay, calendar: utcCalendar) == "2026-08-27")
        #expect(RoutineDateKey.value(for: nextDay, calendar: utcCalendar) == "2026-08-28")
    }

    @Test @MainActor func fullyCompletedDaysCountsOnlyDaysWithEveryStepDone() throws {
        let defaults = cleanDefaults()
        let now = date(2026, 8, 27, 13)
        let routine = makeRoutine(tasks: (0..<3).map { task("step-\($0)", now: now) }, now: now)
        let store = TodayRoutineStore(defaults: defaults, userID: "week-user", cloudSyncer: FailingRoutineDaySyncer())

        // 2 of 3 qualifies for the streak (70% threshold) but isn't the whole routine.
        let partial = try #require(store.complete(taskID: "step-0", in: routine, now: now, calendar: utcCalendar))
        _ = store.complete(taskID: "step-1", in: routine, now: now, calendar: utcCalendar)
        #expect(store.fullyCompletedDays(inWeekOf: now, calendar: utcCalendar) == 0)
        #expect(partial.currentProgress < 1)

        let last = try #require(store.complete(taskID: "step-2", in: routine, now: now, calendar: utcCalendar))
        #expect(last.previousProgress < 1 && last.currentProgress >= 1)
        #expect(store.fullyCompletedDays(inWeekOf: now, calendar: utcCalendar) == 1)
        #expect(TodayRoutineStore.fullyCompletedDays(userID: "week-user", defaults: defaults, inWeekOf: now, calendar: utcCalendar) == 1)
        #expect(TodayRoutineStore.fullyCompletedDays(userID: "someone-else", defaults: defaults, inWeekOf: now, calendar: utcCalendar) == 0)
    }

    private func task(
        _ id: String,
        category: String = "general",
        window: RoutineTaskTimeWindow = .today,
        priority: RoutineTaskPriority = .medium,
        duration: Int = 60,
        minimumEligible: Bool = true,
        status: RoutineTaskStatus = .available,
        now: Date
    ) -> RoutineTask {
        RoutineTask(
            id: id,
            sourceTaskID: id,
            title: id.capitalized,
            description: "Do \(id)",
            category: category,
            reason: "Supports the active goal.",
            estimatedDuration: duration,
            scheduledDate: utcCalendar.startOfDay(for: now),
            timeWindow: window,
            priority: priority,
            status: status,
            completionTimestamp: status == .completed ? now : nil,
            source: .manual,
            goalID: "goal",
            optionalDeepLink: nil,
            xpValue: 5,
            isMinimumRoutineEligible: minimumEligible,
            dependencyIDs: [],
            goalRelevance: 1,
            isCurrentlyAppropriate: true
        )
    }

    private func makeRoutine(tasks: [RoutineTask], now: Date) -> Routine {
        Routine(
            id: "routine",
            userID: "test-user",
            journeyDay: 4,
            scheduledDate: utcCalendar.startOfDay(for: now),
            goals: [],
            schedule: .standard,
            mode: .standard,
            tasks: tasks
        )
    }

    private func streakDay(
        _ date: Date,
        qualification: RoutineDayQualification
    ) -> RoutineStreakDay {
        RoutineStreakDay(
            dateKey: RoutineDateKey.value(for: date, calendar: utcCalendar),
            qualification: qualification,
            completedMeaningfulTaskCount: qualification.qualifiesForStreak ? 2 : 0,
            totalScheduledTaskCount: 3,
            mode: qualification == .minimumDay ? .minimum : .standard,
            evaluatedAt: date
        )
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int,
        _ minute: Int = 0
    ) -> Date {
        utcCalendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        ))!
    }

    private func cleanDefaults() -> UserDefaults {
        let suite = "TodayRoutineTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}

private actor FailingRoutineDaySyncer: RoutineDaySyncing {
    enum Failure: Error { case offline }

    func sync(day: RoutineDayState, userID: String) async throws {
        _ = day
        _ = userID
        throw Failure.offline
    }
}
