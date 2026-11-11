import Foundation
import Testing

@testable import AIscend

struct KnowledgePlanPickerTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private static let day0 = Date(timeIntervalSince1970: 1_790_000_000)

    private static func days(_ count: Int) -> [Date] {
        (0..<count).map { day0.addingTimeInterval(Double($0) * 86_400) }
    }

    private static func picks(_ input: KnowledgePlanInput, on date: Date = day0) -> [KnowledgePlanPick] {
        KnowledgePlanPicker.picks(for: input, on: date, calendar: calendar)
    }

    @Test func weakestPillarDrivesThePicks() {
        let input = KnowledgePlanInput(
            pillarScores: [.harmony: 85, .symmetry: 90, .dimorphism: 80, .angularity: 30],
            seed: "user"
        )
        for date in Self.days(7) {
            let picks = Self.picks(input, on: date)
            #expect((3...KnowledgePlanPicker.maxPicks).contains(picks.count))
            #expect(picks.allSatisfy { $0.task.pillars.contains(.angularity) })
            #expect(picks.allSatisfy { $0.reason.contains("angularity") && $0.basis == .scan })
        }
    }

    @Test func lowestReadingIsNamedInTheReason() {
        let input = KnowledgePlanInput(
            pillarScores: [.harmony: 70, .symmetry: 70, .dimorphism: 70, .angularity: 70],
            metricScores: ["eyebrowThickness": 15, "fwhr": 95],
            seed: "user"
        )
        let picks = Self.picks(input)
        #expect(picks.contains { $0.task.metricKeys.contains("eyebrow_thickness") && $0.reason.contains("eyebrow thickness") })
        #expect(!picks.contains { $0.reason.contains("width-to-height") })
    }

    @Test func missingScoresFallBackToGoalsOrNothing() {
        #expect(Self.picks(KnowledgePlanInput()).isEmpty)

        let goalsOnly = Self.picks(KnowledgePlanInput(goals: [.sleep], seed: "user"))
        #expect(!goalsOnly.isEmpty)
        #expect(goalsOnly.allSatisfy { $0.basis == .goal && $0.task.goals.contains(.sleep) })
        #expect(!goalsOnly.contains { $0.reason.lowercased().contains("scan") })
    }

    @Test func underEighteensNeverGetBodyFatTasks() {
        let adult = KnowledgePlanInput(pillarScores: [.angularity: 20], goals: [.leanerFace], seed: "user")
        var minor = adult
        minor.isUnder18 = true

        let adultIDs = Set(Self.days(30).flatMap { Self.picks(adult, on: $0).map(\.task.id) })
        let minorIDs = Set(Self.days(30).flatMap { Self.picks(minor, on: $0).map(\.task.id) })
        #expect(!adultIDs.isDisjoint(with: KnowledgePlanPicker.bodyFatFocused))
        #expect(minorIDs.isDisjoint(with: KnowledgePlanPicker.bodyFatFocused))
        #expect(!minorIDs.isEmpty)
    }

    @Test func sameUserAndDayGivesTheSamePlan() {
        let input = KnowledgePlanInput(
            pillarScores: [.harmony: 60, .symmetry: 75, .dimorphism: 55, .angularity: 70, .miscellaneous: 65],
            metricScores: ["jaw_frontal_angle": 30],
            goals: [.clearSkin, .sharperJaw],
            seed: "user"
        )
        let days = Self.days(10)
        for date in days {
            #expect(Self.picks(input, on: date) == Self.picks(input, on: date))
        }
        // Daily habits stay put; only weekly, one-off and safety picks rotate.
        let dailySets = days.map { date in Set(Self.picks(input, on: date).filter { $0.task.cadence == .daily && !$0.task.isSafety }.map(\.task.id)) }
        #expect(Set(dailySets).count == 1)
    }

    @Test func safetyTaskShowsWhenTriggered() {
        let triggered = KnowledgePlanInput(goals: [.teeth], seed: "user")
        for date in Self.days(5) {
            #expect(Self.picks(triggered, on: date).filter(\.task.isSafety).count == 1)
            #expect(Self.picks(triggered, on: date).first { $0.task.isSafety }?.reason.hasPrefix("Safety step") == true)
        }
        let lowAcne = KnowledgePlanInput(metricScores: ["acne": 10], seed: "user")
        #expect(Self.days(5).contains { Self.picks(lowAcne, on: $0).contains { $0.task.id == "skin.see-dermatologist" } })

        let notTriggered = KnowledgePlanInput(goals: [.posture], seed: "user")
        #expect(Self.picks(notTriggered).allSatisfy { !$0.task.isSafety })
    }

    @Test func neverPicksFixedExcludedOrCoveredTasks() {
        let template = KnowledgeCatalogue.all[0]
        func copy(_ id: String, _ changeability: KnowledgeChangeability) -> KnowledgeTask {
            KnowledgeTask(
                id: id, group: template.group, title: "Test", cendiLine: "Test", steps: ["Test"], minutes: 1,
                cadence: .daily, slot: .anytime, pillars: [.angularity], metricKeys: ["gonial_angle"], goals: [.sharperJaw],
                changeability: changeability, evidence: .established, isSafety: false, source: "topics/x.md", reviewIDs: [], caution: nil
            )
        }
        let catalogue = [copy("fixed.bone", .fixed), copy("ok.habit", .trainable), copy("hair.cut-for-thirds", .presentation), copy("fitness.picked", .trainable)]
        let input = KnowledgePlanInput(
            pillarScores: [.angularity: 10], metricScores: ["gonial_angle": 5], goals: [.sharperJaw],
            excludedTaskIDs: ["fitness.picked"], seed: "user"
        )
        let ids = Self.days(7).flatMap { KnowledgePlanPicker.picks(for: input, on: $0, calendar: Self.calendar, catalogue: catalogue).map(\.task.id) }
        #expect(Set(ids) == ["ok.habit"])

        let real = Self.days(14).flatMap { Self.picks(KnowledgePlanInput(pillarScores: [.harmony: 10, .miscellaneous: 10], goals: Set(KnowledgeGoal.allCases), seed: "u"), on: $0) }
        #expect(real.allSatisfy { $0.task.changeability != .fixed && !KnowledgePlanPicker.coveredElsewhere.contains($0.task.id) })
    }

    // MARK: Today glue

    @MainActor @Test func picksBecomeKnowledgeStepsWithDayKeyedCompletions() throws {
        let suite = "knowledge-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = KnowledgeTaskStore(defaults: defaults, userID: "user")
        let oneOff = try #require(KnowledgeCatalogue.task("teeth.dental-cleaning"))
        let daily = try #require(KnowledgeCatalogue.task("sleep.slow-breathing"))
        let picks = [
            KnowledgePlanPick(task: oneOff, reason: "Safety step, always free. You chose teeth as a goal.", basis: .goal),
            KnowledgePlanPick(task: daily, reason: "You chose better sleep as a goal.", basis: .goal)
        ]

        store.complete(oneOff.id, on: "2026-11-11")
        store.skip(daily.id, on: "2026-11-11")
        let steps = KnowledgeTodaySteps.steps(picks: picks, store: store, dateKey: "2026-11-11")
        #expect(steps.map(\.id) == ["knowledge:teeth.dental-cleaning", "knowledge:sleep.slow-breathing"])
        #expect(steps.allSatisfy { $0.kind == .knowledge && !$0.kind.opensOwnSession })
        #expect(steps.map(\.status) == [.done, .skipped])
        #expect(steps[0].why.basis == .preference && steps[0].instructions == oneOff.steps)

        let tomorrow = KnowledgeTodaySteps.steps(picks: [picks[1]], store: store, dateKey: "2026-11-12")
        #expect(tomorrow.map(\.status) == [.open])
        #expect(store.oneOffsFinished(before: "2026-11-11").isEmpty)
        #expect(store.oneOffsFinished(before: "2026-11-12") == [oneOff.id])

        // A new scan mid-day can change the picks; what was ticked today stays on the list.
        #expect(KnowledgeTodaySteps.steps(picks: [], store: store, dateKey: "2026-11-11").count == 2)
    }

    @Test func onboardingGoalsMapOnlyWhereTheyClearlyMatch() {
        #expect(KnowledgeTodaySteps.goals(from: [.jawline, .skin, .symmetry, .overallAttractiveness]) == [.sharperJaw, .clearSkin])
    }
}

struct FitnessPicksTodayTests {
    private let calendar = Calendar(identifier: .gregorian)
    private func day(_ d: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: d))! } // 9 Nov 2026 = Monday

    @Test func cadenceDecidesWhichFitnessGoalsShowToday() {
        let ids = ["body.daily-steps", "body.strength-session", "sleep.bedtime-alarm", "not.a.task"]
        let monday = KnowledgeTodaySteps.fitnessPicks(ids: ids, finished: [], on: day(9), calendar: calendar).map(\.task.id)
        #expect(monday == ["body.daily-steps", "body.strength-session", "sleep.bedtime-alarm"])
        let tuesday = KnowledgeTodaySteps.fitnessPicks(ids: ids, finished: ["sleep.bedtime-alarm"], on: day(10), calendar: calendar).map(\.task.id)
        #expect(tuesday == ["body.daily-steps"])
    }
}
