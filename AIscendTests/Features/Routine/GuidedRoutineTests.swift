import Foundation
import Testing

@testable import AIscend

@MainActor
struct GuidedRoutineTests {
    private func freshDefaults() -> UserDefaults {
        let name = "guided-routine-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Jump detection

    /// 50 Hz samples: quiet, then a landing spike that rings for a few samples.
    private func landing(at start: Double) -> [(Double, Double)] {
        let shape = [0.1, 0.2, 1.6, 2.1, 1.4, 1.3, 0.9, 0.2, 0.1, 0.1]
        return shape.enumerated().map { (start + Double($0.offset) / 50, $0.element) }
    }

    @Test func oneLandingCountsOnceDespiteRinging() {
        var detector = JumpDetector()
        for (t, g) in landing(at: 0) { detector.process(time: t, magnitude: g) }
        #expect(detector.landings == 1)
    }

    @Test func fifteenJumpsCountFifteen() {
        var detector = JumpDetector()
        for jump in 0..<15 {
            for (t, g) in landing(at: Double(jump) * 0.6) { detector.process(time: t, magnitude: g) }
        }
        #expect(detector.landings == 15)
        #expect(JumpDetector.reps(landings: detector.landings, task: .jumps) == 15)
    }

    @Test func jumpingJacksNeedTwoLandingsEach() {
        #expect(JumpDetector.reps(landings: 30, task: .jumpingJacks) == 15)
        #expect(JumpDetector.reps(landings: 29, task: .jumpingJacks) == 14)
    }

    @Test func spikesTooCloseTogetherCountOnce() {
        var detector = JumpDetector()
        // Drops below re-arm but comes back within minInterval: one landing, not two.
        let samples: [(Double, Double)] = [(0, 0.1), (0.02, 1.8), (0.04, 0.2), (0.08, 1.9), (0.5, 0.1)]
        for (t, g) in samples { detector.process(time: t, magnitude: g) }
        #expect(detector.landings == 1)
    }

    @Test func walkingSizedMovementDoesNotCount() {
        var detector = JumpDetector()
        for i in 0..<200 { detector.process(time: Double(i) / 50, magnitude: 0.3 + 0.4 * abs(sin(Double(i) / 8))) }
        #expect(detector.landings == 0)
    }

    // MARK: Care store

    @Test func completionIsRecordedOnceAndSurvivesReload() {
        let defaults = freshDefaults()
        let store = CareRoutineStore(defaults: defaults, userID: "u1")
        #expect(store.complete("oral.brush@am", on: "2026-11-03"))
        #expect(!store.complete("oral.brush@am", on: "2026-11-03"))
        #expect(store.state.doneByDate["2026-11-03"] == ["oral.brush@am"])

        let reloaded = CareRoutineStore(defaults: defaults, userID: "u1")
        #expect(reloaded.isDone("oral.brush@am", on: "2026-11-03"))
        #expect(!CareRoutineStore(defaults: defaults, userID: "u2").isDone("oral.brush@am", on: "2026-11-03"))
    }

    @Test func skipIsNotDoneAndCompletingClearsIt() {
        let store = CareRoutineStore(defaults: freshDefaults(), userID: "u1")
        store.skip("oral.floss", on: "2026-11-03")
        #expect(store.isSkipped("oral.floss", on: "2026-11-03"))
        #expect(!store.isDone("oral.floss", on: "2026-11-03"))
        store.complete("oral.floss", on: "2026-11-03")
        #expect(!store.isSkipped("oral.floss", on: "2026-11-03"))
        store.reopen("oral.floss", on: "2026-11-03")
        #expect(!store.isDone("oral.floss", on: "2026-11-03"))
    }

    @Test func interruptedSessionResumesAndCompletionClearsProgress() {
        let defaults = freshDefaults()
        let store = CareRoutineStore(defaults: defaults, userID: "u1")
        store.setStepsFinished(3, for: "neck.mobility", on: "2026-11-03")
        #expect(CareRoutineStore(defaults: defaults, userID: "u1").stepsFinished("neck.mobility", on: "2026-11-03") == 3)
        store.complete("neck.mobility", on: "2026-11-03")
        #expect(store.stepsFinished("neck.mobility", on: "2026-11-03") == 0)
    }

    @Test func onlySelectedActivitiesAreScheduled() {
        let store = CareRoutineStore(defaults: freshDefaults(), userID: "u1")
        let wednesday = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 9))!
        #expect(store.occurrences(on: wednesday, wakeUpScheduled: false).isEmpty)

        var p = CareRoutinePreferences()
        p.brushingEnabled = true
        p.flossEnabled = true
        p.whiteningEnabled = true // no days picked: never scheduled
        store.setPreferences(p)
        let ids = store.occurrences(on: wednesday, wakeUpScheduled: true).map(\.id)
        #expect(ids == ["wake.movement", "oral.brush@am", "oral.floss", "oral.brush@pm"])
    }

    // MARK: Content

    @Test func publishedSessionsAllCiteSources() {
        let published = [CareSessionCatalogue.brushing, CareSessionCatalogue.flossing, CareSessionCatalogue.waterFlossing,
                         CareSessionCatalogue.whitening(productMinutes: nil), CareSessionCatalogue.neckMobility,
                         CareSessionCatalogue.chinTucks]
        for session in published {
            #expect(!session.sources.isEmpty, "\(session.id) has no sources")
            #expect(!session.stopConditions.isEmpty, "\(session.id) has no stop conditions")
        }
        #expect(CareSessionCatalogue.whitening(productMinutes: nil).steps.allSatisfy { $0.timerSeconds == nil })
        #expect(CareSessionCatalogue.session(id: "face.lymphatic", whiteningMinutes: nil) == nil)
        for held in ["face.massage", "face.lymphatic", "neck.strength", "neck.wall"] {
            #expect(CareSessionCatalogue.session(id: held, whiteningMinutes: nil) == nil, "\(held) should stay unpublished")
            #expect(CareSessionCatalogue.awaitingReview.contains { $0.id == held })
        }
    }

    @Test func chinTucksMatchTheNHSSheets() {
        let session = CareSessionCatalogue.session(id: "neck.posture", whiteningMinutes: nil)
        #expect(session != nil)
        let tuck = session?.steps.first { $0.id == "tuck" }
        #expect(tuck?.timerSeconds == 5 && tuck?.repetitions == 10)
        #expect(!CareSessionCatalogue.awaitingReview.contains { $0.id == "neck.posture" })
        let text = (session?.steps.flatMap { $0.instructions + [$0.purpose] } ?? []) + [session?.purpose ?? ""]
        for banned in ["jawline", "sharpen", "slim", "side profile"] {
            #expect(!text.contains { $0.lowercased().contains(banned) && !$0.contains("no source here says") }, "appearance claim: \(banned)")
        }
    }

    @Test func brushingPacesAboutTwoMinutes() {
        let timed = CareSessionCatalogue.brushing.steps.compactMap(\.timerSeconds).reduce(0, +)
        #expect(timed == 120)
    }

    // MARK: Today summary

    @Test func sectionsGroupAndSkipsNeverCountAsDone() {
        func step(_ id: String, _ section: TodayPlanSection, _ status: TodayStepStatus) -> TodayStep {
            TodayStep(id: id, kind: .care, sourceID: id, title: id, summary: "", instructions: [],
                      why: TodayPlanWhy(basis: .preference, text: ""), period: .morning, order: 0,
                      estimatedSeconds: 60, timerSeconds: nil, status: status, analyticsCategory: "x", section: section)
        }
        let summary = TodayPlanSummary.make(items: [
            step("a", .oralCare, .done),
            step("b", .movement, .skipped),
            step("c", .oralCare, .open)
        ], shortVersion: false)
        #expect(summary.sections == [.movement, .oralCare])
        #expect(summary.items(in: .oralCare).map(\.id).sorted() == ["a", "c"])
        #expect(summary.doneCount == 1)
        #expect(summary.skippedCount == 1)
        #expect(abs(summary.progress - 1.0 / 3.0) < 0.0001)
    }
}
