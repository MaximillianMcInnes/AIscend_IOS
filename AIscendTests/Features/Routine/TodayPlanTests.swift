import Foundation
import Testing

@testable import AIscend

/// The unified Today plan: summary maths, the short version, per-day state,
/// undo, sync-failure surfacing and the weekly proposal rules.
struct TodayPlanTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    // MARK: Summary

    @Test func skipsNeverCountAsDone() {
        let summary = TodayPlanSummary.make(
            items: [
                step("a", status: .done),
                step("b", status: .skipped),
                step("c", status: .open)
            ],
            shortVersion: false,
            now: date(2026, 10, 21, 9),
            calendar: utcCalendar
        )

        #expect(summary.doneCount == 1)
        #expect(summary.skippedCount == 1)
        #expect(summary.openCount == 1)
        #expect(abs(summary.progress - 1.0 / 3.0) < 0.0001)
        #expect(!summary.isClosed)
    }

    @Test func allSkippedDayIsClosedButNotComplete() {
        let summary = TodayPlanSummary.make(
            items: [step("a", status: .skipped), step("b", status: .skipped)],
            shortVersion: false,
            now: date(2026, 10, 21, 9),
            calendar: utcCalendar
        )

        #expect(summary.isClosed)
        #expect(!summary.isComplete)
        #expect(summary.progress == 0)
    }

    @Test func cendiGainLineCountsTimeAndAreasNotResults() {
        func summary(_ items: [TodayStep]) -> TodayPlanSummary {
            TodayPlanSummary.make(items: items, shortVersion: false, now: date(2026, 10, 21, 9), calendar: utcCalendar)
        }
        var skin = step("skin", seconds: 60)
        skin.section = .skinCare

        #expect(summary([]).gainLine == "Nothing planned yet. Let's set up your day.")
        #expect(summary([step("a", seconds: 300), skin, step("b", status: .done)]).gainLine
            == "About 6 min for your skin and habits today.")
        #expect(summary([step("a", status: .done)]).gainLine == "That's today done: 1 step for your habits.")
        #expect(summary([step("a", status: .skipped)]).gainLine == "A day off. Tomorrow's plan starts fresh.")

        let row = skin.rowModel
        #expect(row.symbol == TodayPlanSection.skinCare.symbol)
        #expect(row.durationLabel == "1 min")
        #expect(row.status == .open)
    }

    @Test func nextItemStartsWithTheCurrentPeriodThenWrapsToEarlierOnes() {
        let items = [
            step("morning-open", period: .morning),
            step("evening-done", period: .evening, status: .done),
            step("evening-open", period: .evening)
        ]
        let evening = TodayPlanSummary.make(items: items, shortVersion: false, now: date(2026, 10, 21, 20), calendar: utcCalendar)
        #expect(evening.nextItem?.id == "evening-open")
        #expect(evening.displayPeriods == [.evening, .morning])

        let onlyMorningLeft = TodayPlanSummary.make(
            items: [step("morning-open", period: .morning), step("evening-done", period: .evening, status: .done)],
            shortVersion: false,
            now: date(2026, 10, 21, 20),
            calendar: utcCalendar
        )
        #expect(onlyMorningLeft.nextItem?.id == "morning-open")
    }

    @Test func nextOpenNeverReturnsTheSameStep() {
        let summary = TodayPlanSummary.make(
            items: [step("one"), step("two"), step("three", status: .done)],
            shortVersion: false,
            now: date(2026, 10, 21, 9),
            calendar: utcCalendar
        )

        #expect(summary.nextOpen(after: "one")?.id == "two")
        #expect(summary.nextOpen(after: "two")?.id == "one")
        #expect(summary.nextOpen(after: nil)?.id == "one")
    }

    @Test func remainingTimeIgnoresClosedStepsAndScheduleAnchors() {
        var anchor = step("lunch", seconds: 3_600)
        anchor.isScheduleAnchor = true
        let summary = TodayPlanSummary.make(
            items: [step("open", seconds: 120), step("done", seconds: 600, status: .done), anchor],
            shortVersion: false,
            now: date(2026, 10, 21, 9),
            calendar: utcCalendar
        )

        #expect(summary.remainingSeconds == 120)
    }

    @Test func shortVersionKeepsEssentialsTreatmentsAndFinishedSteps() {
        var optionalSerum = step("serum")
        optionalSerum.isOptional = true
        optionalSerum.isEssential = false
        var treatment = step("retinoid")
        treatment.isTreatment = true
        treatment.isOptional = false
        treatment.isEssential = false
        var longOne = step("long")
        longOne.isEssential = false
        var finishedLongOne = step("finished-long", status: .done)
        finishedLongOne.isEssential = false

        let summary = TodayPlanSummary.make(
            items: [step("cleanse"), optionalSerum, treatment, longOne, finishedLongOne],
            shortVersion: true,
            now: date(2026, 10, 21, 20),
            calendar: utcCalendar
        )

        #expect(Set(summary.items.map(\.id)) == ["cleanse", "retinoid", "finished-long"])
        #expect(Set(summary.setAside.map(\.id)) == ["serum", "long"])
        // Set-aside steps are neither done nor skipped.
        #expect(summary.skippedCount == 0)
    }

    // MARK: Store

    @Test @MainActor func skipsAndShortVersionBelongToOneLocalDay() {
        let defaults = cleanDefaults()
        let store = TodayPlanStore(defaults: defaults, userID: "plan-user")

        store.skip("skin:morning:spf", on: "2026-10-21")
        store.setShortVersion(true, on: "2026-10-21")

        #expect(store.isSkipped("skin:morning:spf", on: "2026-10-21"))
        #expect(!store.isSkipped("skin:morning:spf", on: "2026-10-22"))
        #expect(store.isShortVersion(on: "2026-10-21"))
        #expect(!store.isShortVersion(on: "2026-10-22"))

        store.unskip("skin:morning:spf", on: "2026-10-21")
        #expect(!store.isSkipped("skin:morning:spf", on: "2026-10-21"))
    }

    @Test @MainActor func onceADayMarkersFireOncePerDate() {
        let store = TodayPlanStore(defaults: cleanDefaults(), userID: "plan-user")

        #expect(store.claimRoutineStarted(on: "2026-10-21"))
        #expect(!store.claimRoutineStarted(on: "2026-10-21"))
        #expect(store.claimRoutineStarted(on: "2026-10-22"))
        #expect(store.claimPlanCompleted(on: "2026-10-21"))
        #expect(!store.claimPlanCompleted(on: "2026-10-21"))
    }

    @Test @MainActor func stateSurvivesRelaunchAndStaysPerAccount() {
        let defaults = cleanDefaults()
        let first = TodayPlanStore(defaults: defaults, userID: "account-a")
        first.skip("routine:app|wind-down", on: "2026-10-21")
        first.setOwnedProducts([.cleanser, .sunscreen])

        let relaunched = TodayPlanStore(defaults: defaults, userID: "account-a")
        let otherAccount = TodayPlanStore(defaults: defaults, userID: "account-b")

        #expect(relaunched.isSkipped("routine:app|wind-down", on: "2026-10-21"))
        #expect(relaunched.ownedProducts == [.cleanser, .sunscreen])
        #expect(!otherAccount.isSkipped("routine:app|wind-down", on: "2026-10-21"))
        #expect(otherAccount.ownedProducts == nil)
    }

    @Test @MainActor func missingProductOnlyClaimedAfterTheUserAnswers() {
        let store = TodayPlanStore(defaults: cleanDefaults(), userID: "products")
        #expect(!store.isMissing(.sunscreen))

        store.markNotOwned(.sunscreen)
        #expect(store.isMissing(.sunscreen))
        #expect(!store.isMissing(.cleanser))
        #expect(!store.isMissing(nil))
    }

    @Test @MainActor func feedbackIsDedupedPerStepDayAndReason() {
        let store = TodayPlanStore(defaults: cleanDefaults(), userID: "feedback")
        let record = TodayStepFeedbackRecord(itemID: "glow:x", title: "X", reason: .tooLong, dateKey: "2026-10-21")
        store.recordFeedback(record)
        store.recordFeedback(record)
        store.recordFeedback(TodayStepFeedbackRecord(itemID: "glow:x", title: "X", reason: .unclear, dateKey: "2026-10-21"))

        #expect(store.feedback(on: ["2026-10-21"]).count == 2)
        #expect(store.feedback(on: ["2026-10-20"]).isEmpty)
    }

    @Test func persistedStateDecodesLenientlyFromOlderOrNewerData() throws {
        let json = #"{"skippedByDate":{"2026-10-21":["a"]},"someFutureField":42}"#
        let state = try JSONDecoder().decode(TodayPlanPersistedState.self, from: Data(json.utf8))

        #expect(state.skippedByDate["2026-10-21"] == ["a"])
        #expect(state.ownedProducts == nil)
        #expect(state.feedback.isEmpty)
    }

    // MARK: Lifestyle store undo and sync

    @Test @MainActor func reopenUndoesBothCompletionAndSkip() throws {
        let now = date(2026, 10, 21, 9)
        let routine = makeRoutine(tasks: [task("a", now: now), task("b", now: now)], now: now)
        let store = TodayRoutineStore(defaults: cleanDefaults(), cloudSyncer: ToggleSyncer(fails: false))

        _ = try #require(store.complete(taskID: "a", in: routine, now: now, calendar: utcCalendar))
        _ = store.complete(taskID: "a", in: routine, now: now, calendar: utcCalendar)
        store.skip(taskID: "b", in: routine, now: now, calendar: utcCalendar)
        #expect(store.state.daysByKey["2026-10-21"]?.completions.count == 1)

        store.reopen(taskID: "a", in: routine, now: now, calendar: utcCalendar)
        store.reopen(taskID: "b", in: routine, now: now, calendar: utcCalendar)
        let resolved = store.resolvedRoutine(from: routine, now: now, calendar: utcCalendar)

        #expect(resolved.tasks.allSatisfy { $0.status == .available })
        #expect(store.state.daysByKey["2026-10-21"]?.completedMeaningfulTaskCount == 0)
    }

    @Test @MainActor func exitingTheShortVersionRestoresTheFullDay() {
        let now = date(2026, 10, 21, 9)
        let routine = makeRoutine(
            tasks: [task("quick-1", now: now), task("quick-2", category: "other", now: now), task("long", duration: 1_800, minimumEligible: false, now: now)],
            now: now
        )
        let store = TodayRoutineStore(defaults: cleanDefaults(), cloudSyncer: ToggleSyncer(fails: false))

        _ = store.startMinimumRoutine(in: routine, now: now, calendar: utcCalendar)
        #expect(store.resolvedRoutine(from: routine, now: now, calendar: utcCalendar).mode == .minimum)

        store.exitMinimumRoutine(in: routine, now: now, calendar: utcCalendar)
        let resolved = store.resolvedRoutine(from: routine, now: now, calendar: utcCalendar)
        #expect(resolved.mode == .standard)
        #expect(resolved.activeTasks.count == 3)
    }

    @Test @MainActor func failedSyncIsSurfacedAndClearsAfterARetrySucceeds() async throws {
        let now = Date()
        let routine = makeRoutine(tasks: [task("synced", now: now)], now: now)
        let syncer = ToggleSyncer(fails: true)
        let store = TodayRoutineStore(defaults: cleanDefaults(), userID: "sync-user", cloudSyncer: syncer)

        _ = store.complete(taskID: "synced", in: routine, now: now)
        try await waitUntil { store.hasSyncProblem }
        #expect(store.hasSyncProblem)
        // Local progress is kept regardless of the failed sync.
        #expect(store.resolvedRoutine(from: routine, now: now).tasks.first?.status == .completed)

        await syncer.setFails(false)
        store.retrySync()
        try await waitUntil { !store.hasSyncProblem }
        #expect(!store.hasSyncProblem)
        #expect(store.state.pendingSyncDateKeys.isEmpty)
    }

    // MARK: Rationale

    @Test func lifestyleReasonsComeFromScheduleAnswersOnly() {
        var lifestyle = RoutineLifestyleProfile()
        #expect(LifestyleRoutineRationale.why(stepID: "wind-down", lifestyle: lifestyle).basis == .general)

        lifestyle.wakeUpHour = 7
        lifestyle.wakeUpMinute = 0
        lifestyle.bedTimeHour = 23
        lifestyle.bedTimeMinute = 0
        lifestyle.workSchoolStartHour = 9
        lifestyle.workSchoolStartMinute = 0
        lifestyle.workSchoolEndHour = 17
        lifestyle.workSchoolEndMinute = 0

        let windDown = LifestyleRoutineRationale.why(stepID: "wind-down", lifestyle: lifestyle)
        #expect(windDown.basis == .schedule)
        #expect(windDown.text.contains(lifestyle.bedLabel))
        // Older or unknown steps get honest general wording, never a scan claim.
        let unknown = LifestyleRoutineRationale.why(stepID: "legacy-step", lifestyle: lifestyle)
        #expect(unknown.basis == .general)
        #expect(unknown.text.contains("isn't based on your scan"))
    }

    @Test func productInferenceMatchesClearWordingOnly() {
        #expect(TodayProductKind.inferred(from: "SPF 30+ broad spectrum") == .sunscreen)
        #expect(TodayProductKind.inferred(from: "Gentle cleanse") == .cleanser)
        #expect(TodayProductKind.inferred(from: "Retinol night") == .treatment)
        #expect(TodayProductKind.inferred(from: "Wind-down routine") == nil)
    }

    // MARK: Weekly review

    @Test func easierSwapNeedsRepeatedSkipsAndARealAlternative() {
        var input = proposalInput()
        input.skipped = [WeeklyPlanActivity.Skipped(id: "glowAction:brows.trim", title: "Trim brows", count: 3)]
        #expect(WeeklyPlanProposalEngine.proposal(for: input) == nil)

        input.easierActionIDs = ["brows.trim"]
        #expect(WeeklyPlanProposalEngine.proposal(for: input)?.kind == .easierOption(actionID: "brows.trim"))

        input.skipped = [WeeklyPlanActivity.Skipped(id: "glowAction:brows.trim", title: "Trim brows", count: 2)]
        #expect(WeeklyPlanProposalEngine.proposal(for: input) == nil)
    }

    @Test func discomfortNeverProducesASwap() {
        var input = proposalInput()
        input.difficulty = .discomfort
        input.feedbackReasons = [.discomfort]

        #expect(WeeklyPlanProposalEngine.proposal(for: input) == nil)
        #expect(WeeklyPlanProposalEngine.mentionsDiscomfort(input))
    }

    @Test func timeAndCostProposalsOnlyWhenTheyChangeSomething() {
        var input = proposalInput()
        input.difficulty = .time
        #expect(WeeklyPlanProposalEngine.proposal(for: input)?.kind == .lowerDailyMinutes(to: 5))

        input.dailyMinutes = 5
        #expect(WeeklyPlanProposalEngine.proposal(for: input) == nil)

        input.difficulty = .cost
        input.budget = nil
        #expect(WeeklyPlanProposalEngine.proposal(for: input) == nil)
        input.budget = .low
        #expect(WeeklyPlanProposalEngine.proposal(for: input)?.kind == .freeStepsOnly)
    }

    @Test func remindersProposedOnlyWhenOff() {
        var input = proposalInput()
        input.difficulty = .remembering
        #expect(WeeklyPlanProposalEngine.proposal(for: input)?.kind == .enableReminders)
        input.remindersOn = true
        #expect(WeeklyPlanProposalEngine.proposal(for: input) == nil)
    }

    @Test func reportedAnswersAreGroupedByTopic() {
        let now = Date()
        let records = [
            CendiCheckInRecord(dayKey: "a", questionID: "skin", answerID: "dry", tweakDone: false, answeredAt: now),
            CendiCheckInRecord(dayKey: "b", questionID: "skin", answerID: "dry", tweakDone: false, answeredAt: now),
            CendiCheckInRecord(dayKey: "c", questionID: "sleep", answerID: "great", tweakDone: false, answeredAt: now),
            CendiCheckInRecord(dayKey: "d", questionID: "unknown", answerID: "x", tweakDone: false, answeredAt: now)
        ]
        let topics = WeeklyReportedChanges.topics(from: records)

        #expect(topics.map(\.id) == ["sleep", "skin"])
        #expect(topics.last?.answers.first == WeeklyReportedTopic.Answer(label: "Dry", count: 2))
    }

    // MARK: Coach

    @Test func adjustPlanPromptLeavesOutHealthAnswers() {
        var preferences = GlowPlanPreferences()
        preferences.exclusions = [.jawPain, .exerciseRestriction]
        preferences.ageBand = .age18to24
        preferences.dailyMinutes = 15
        let summary = TodayPlanSummary.make(items: [step("a")], shortVersion: false)

        let prompt = TodayCoachPrompt.adjustPlan(summary: summary, preferences: preferences, oftenSkipped: ["SPF"], difficulty: .time)

        #expect(prompt.contains("15 min"))
        #expect(prompt.contains("SPF"))
        #expect(!prompt.lowercased().contains("jaw"))
        #expect(!prompt.contains("18–24"))
    }

    // MARK: Helpers

    private func step(
        _ id: String,
        period: TodayPlanPeriod = .morning,
        seconds: Int = 60,
        status: TodayStepStatus = .open
    ) -> TodayStep {
        TodayStep(
            id: id,
            kind: .routine,
            sourceID: id,
            title: id,
            summary: "",
            instructions: [],
            why: TodayPlanWhy(basis: .general, text: "General."),
            period: period,
            order: 0,
            estimatedSeconds: seconds,
            timerSeconds: nil,
            status: status,
            analyticsCategory: "test"
        )
    }

    private func proposalInput() -> WeeklyPlanProposalEngine.Input {
        WeeklyPlanProposalEngine.Input(
            skipped: [],
            easierActionIDs: [],
            difficulty: nil,
            feedbackReasons: [],
            hasGlowPlan: true,
            dailyMinutes: 10,
            budget: nil,
            remindersOn: false
        )
    }

    private func task(
        _ id: String,
        category: String = "general",
        duration: Int = 60,
        minimumEligible: Bool = true,
        now: Date
    ) -> RoutineTask {
        RoutineTask(
            id: id,
            sourceTaskID: id,
            title: id,
            description: "Do \(id)",
            category: category,
            reason: "",
            estimatedDuration: duration,
            scheduledDate: utcCalendar.startOfDay(for: now),
            timeWindow: .today,
            priority: .medium,
            status: .available,
            completionTimestamp: nil,
            source: .manual,
            goalID: nil,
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
            journeyDay: 1,
            scheduledDate: utcCalendar.startOfDay(for: now),
            goals: [],
            schedule: .standard,
            mode: .standard,
            tasks: tasks
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func cleanDefaults() -> UserDefaults {
        let suite = "TodayPlanTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @MainActor
    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

private actor ToggleSyncer: RoutineDaySyncing {
    private var fails: Bool

    init(fails: Bool) {
        self.fails = fails
    }

    func setFails(_ value: Bool) {
        fails = value
    }

    func sync(day: RoutineDayState, userID: String) async throws {
        if fails { throw URLError(.notConnectedToInternet) }
    }
}
