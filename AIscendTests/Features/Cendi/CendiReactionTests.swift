import Foundation
import Testing

@testable import AIscend

struct CendiReactionArbiterTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test func rapidRequestsOfTheSameReactionDoNotStack() {
        var arbiter = CendiReactionArbiter()
        let first = arbiter.request(.tap, at: start)
        let second = arbiter.request(.tap, at: start.addingTimeInterval(0.05))
        let third = arbiter.request(.tap, at: start.addingTimeInterval(0.1))

        #expect(first != nil)
        #expect(second == nil)
        #expect(third == nil)
        #expect(arbiter.active?.token == first?.token)
    }

    @Test func strongerReactionReplacesWeakerAndWeakerIsDropped() {
        var arbiter = CendiReactionArbiter()
        arbiter.request(.smallSuccess, at: start)
        let celebration = arbiter.request(.routineComplete, at: start.addingTimeInterval(0.1))
        let lateSmall = arbiter.request(.smallSuccess, at: start.addingTimeInterval(0.2))
        let tap = arbiter.request(.tap, at: start.addingTimeInterval(0.3))

        #expect(celebration?.reaction == .routineComplete)
        #expect(lateSmall == nil)
        #expect(tap == nil)
        #expect(arbiter.active?.reaction == .routineComplete)
    }

    @Test func finishedReactionAllowsTheNextOneAndOldTokensCannotClearNewOnes() throws {
        var arbiter = CendiReactionArbiter()
        let tapRequest = arbiter.request(.tap, at: start)
        let tap = try #require(tapRequest)
        let afterTap = start.addingTimeInterval(CendiReaction.tap.duration + 0.01)
        let successRequest = arbiter.request(.smallSuccess, at: afterTap)
        let success = try #require(successRequest)

        arbiter.finish(token: tap.token)
        #expect(arbiter.active?.token == success.token)

        arbiter.finish(token: success.token)
        #expect(arbiter.active == nil)
    }

    @Test func variantsRotate() throws {
        var arbiter = CendiReactionArbiter()
        var variants: [Int] = []
        var now = start
        for _ in 0..<4 {
            let request = arbiter.request(.tap, at: now)
            variants.append(try #require(request).variant)
            now = now.addingTimeInterval(1)
        }
        #expect(variants == [0, 1, 2, 0])
    }

    @Test func timingsSitInsideTheTuningTargets() {
        #expect((0.2...0.4).contains(CendiReaction.tap.duration))
        #expect((0.4...0.7).contains(CendiReaction.smallSuccess.duration))
        #expect((0.9...1.4).contains(CendiReaction.routineComplete.duration))
        for variant in 0..<3 {
            #expect((0.2...0.4).contains(CendiReaction.tap.timeline(variant: variant).duration))
            #expect((0.4...0.7).contains(CendiReaction.smallSuccess.timeline(variant: variant).duration))
        }
    }

    @Test func everyReactionSettlesBackToRest() {
        for reaction in CendiReaction.allCases {
            for variant in 0..<reaction.variantCount {
                let timeline = reaction.timeline(variant: variant)
                let end = timeline.value(time: timeline.duration)
                #expect(abs(end.squash - 1) < 0.02, "\(reaction) squash")
                #expect(abs(end.hop) < 0.01, "\(reaction) hop")
                #expect(abs(end.tilt) < 0.5, "\(reaction) tilt")
                #expect(abs(end.shift) < 0.01, "\(reaction) shift")
                #expect(end.gazeWeight < 0.02, "\(reaction) gaze")
                #expect(end.sparkle < 0.02, "\(reaction) sparkle")
                #expect(end.armOpacity < 0.02, "\(reaction) arm")
            }
        }
    }

    @Test func routineCelebrationGoesWobblyThenProud() {
        let reaction = CendiReaction.routineComplete
        #expect(reaction.face(at: 0.4, base: .happy) == .celebrating)
        #expect(reaction.face(at: 0.75, base: .happy) == .dizzy)
        #expect(reaction.face(at: reaction.duration, base: .happy) == .proud)
    }

    @Test func tapEndsOnTheRestingFace() {
        #expect(CendiReaction.tap.face(at: 0.05, base: .curious) == .surprised)
        #expect(CendiReaction.tap.face(at: CendiReaction.tap.duration, base: .curious) == .curious)
    }

    @Test func reducedMotionHoldsStillBlockStacking() {
        var arbiter = CendiReactionArbiter()
        arbiter.request(.smallSuccess, at: start, reduceMotion: true)
        let duringHold = arbiter.request(.smallSuccess, at: start.addingTimeInterval(0.7), reduceMotion: true)
        let afterHold = arbiter.request(.smallSuccess, at: start.addingTimeInterval(0.81), reduceMotion: true)
        #expect(duringHold == nil)
        #expect(afterHold != nil)
    }
}

struct CendiDialogueTests {
    private func routine(
        total: Int = 5,
        remaining: Int = 3,
        evening: Bool = true,
        periodTotal: Int = 3,
        periodRemaining: Int = 2,
        next: String? = "Moisturiser",
        returning: Bool = false,
        fullDays: Int = 0,
        hour: Int = 20
    ) -> CendiDialogue.RoutineContext {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        components.hour = hour
        return .init(
            isRestDay: false,
            totalSteps: total,
            remainingSteps: remaining,
            isEvening: evening,
            periodTotal: periodTotal,
            periodRemaining: periodRemaining,
            nextStepTitle: next,
            isReturning: returning,
            fullDaysThisWeek: fullDays,
            now: Calendar.current.date(from: components)!
        )
    }

    @Test func remainingStepsUseRealCounts() {
        #expect(CendiDialogue.routineLine(routine()).text == "Two steps left tonight.")
        #expect(CendiDialogue.routineLine(routine(periodRemaining: 1)).text == "One step left tonight: Moisturiser.")
        #expect(CendiDialogue.routineLine(routine(periodRemaining: 3)).text == "Three steps tonight. Start with Moisturiser.")
    }

    @Test func doneLineOnlyCountsTheWeekWhenRecorded() {
        #expect(CendiDialogue.routineLine(routine(remaining: 0, fullDays: 0)).text == "That’s today’s routine done.")
        #expect(CendiDialogue.routineLine(routine(remaining: 0, fullDays: 1)).text == "That’s today’s routine done.")
        #expect(CendiDialogue.routineLine(routine(remaining: 0, fullDays: 4)).text
            == "That’s today’s routine done. You’ve completed it four times this week.")
    }

    @Test func missingDataFallsBackToNeutralCopy() {
        let empty = CendiDialogue.routineLine(routine(total: 0, remaining: 0, periodTotal: 0, periodRemaining: 0, next: nil))
        #expect(empty.text == "Nothing on today’s list yet.")
        let noTitle = CendiDialogue.routineLine(routine(next: nil))
        #expect(noTitle.text == "Two steps left tonight.")
    }

    @Test func returningUsersAreWelcomedWithoutGuilt() {
        let line = CendiDialogue.routineLine(routine(remaining: 5, returning: true))
        #expect(line.text == "Welcome back. Ready for one small step?")
        // Once they've started, Cendi goes back to the plan.
        #expect(CendiDialogue.routineLine(routine(remaining: 4, returning: true)).text == "Two steps left tonight.")
    }

    @Test func homeDoneLineNeedsARecordedWeek() {
        var context = CendiDialogue.HomeContext(
            firstName: "Sam",
            totalSteps: 4,
            remainingSteps: 0,
            currentStreak: 2,
            checkedInToday: true,
            nextStepTitle: nil,
            fullDaysThisWeek: nil
        )
        #expect(!CendiDialogue.homeLine(memory: CendiMemory(), context: context).text.contains("this week"))
        context.fullDaysThisWeek = 3
        #expect(CendiDialogue.homeLine(memory: CendiMemory(), context: context).text.contains("three times this week"))
    }
}

struct CendiCompanionClaimTests {
    private func cleanDefaults() -> UserDefaults {
        let suite = "CendiCompanionClaimTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test @MainActor func routineCelebrationIsClaimedOncePerDayAndSurvivesRelaunch() {
        let defaults = cleanDefaults()
        let store = CendiCompanionStore(defaults: defaults)
        store.configure(userID: "cendi-user")
        let now = Date()

        #expect(store.claimRoutineCelebration(now: now))
        #expect(!store.claimRoutineCelebration(now: now))

        let relaunched = CendiCompanionStore(defaults: defaults)
        relaunched.configure(userID: "cendi-user")
        #expect(!relaunched.claimRoutineCelebration(now: now))
        #expect(relaunched.claimRoutineCelebration(now: now.addingTimeInterval(86_400)))
    }

    @Test @MainActor func sessionReactionsPlayOncePerSession() {
        let store = CendiCompanionStore(defaults: cleanDefaults())
        #expect(store.claimSessionReaction(.welcomeBack))
        #expect(!store.claimSessionReaction(.welcomeBack))
        #expect(store.claimSessionReaction(.greeting))
    }
}
