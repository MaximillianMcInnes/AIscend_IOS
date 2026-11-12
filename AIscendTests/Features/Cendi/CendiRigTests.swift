import CoreGraphics
import Testing

@testable import AIscend

struct CendiRigTests {
    @Test func performanceStartsWhereCendiIsAndSettlesOnItsMood() {
        var start = CendiExpression.thoughtfulness.pose
        start.armRAngle = 40
        let perf = CendiPerformance.acknowledge

        #expect(perf.pose(at: 0, start: start) == start)
        let end = perf.pose(at: perf.settledAt + 0.01, start: start)
        #expect(end == CendiExpression.attention.pose)
    }

    @Test func eyesLeadAndTheHeadCatchesUp() {
        let playback = CendiRigPlayback(performance: .rigDemo, startTime: 0, start: CendiExpression.attention.pose)
        // Just after the eyes jump left (0.55s) the head has barely moved.
        let early = playback.frame(at: 0.6, animated: true)
        #expect(early.pose.gazeX < -0.8)
        #expect(early.eyeX < -0.5)
        #expect(early.pose.headYaw > -0.35)
        // A second later the head has turned and the eyes recentred in it.
        let late = playback.frame(at: 1.7, animated: true)
        #expect(late.pose.headYaw < -0.55)
        #expect(abs(late.eyeX) < abs(early.eyeX))
    }

    @Test func idleOnlyStartsAfterThePerformanceLands() {
        let playback = CendiRigPlayback(performance: .wave(start: 0), startTime: 10, start: CendiExpression.attention.pose)
        #expect(playback.idleWeight(at: 10.5) == 0)
        #expect(playback.idleWeight(at: 10 + playback.performance.settledAt + 2) == 1)
    }

    @Test(arguments: CendiOutfit.allCases)
    func strikeLandsInTheRolesSignaturePoseThenSettles(_ outfit: CendiOutfit) {
        let full = CendiPerformance.role(outfit)
        let strike = CendiPerformance.strike(outfit)
        let peak = full.pose(at: CendiPerformance.strikeAt(outfit), start: CendiExpression.happiness.pose)
        // Playback starts from `from` when a performance sets one (CendiCharacter does `perf.from ?? current`).
        let start = strike.from ?? CendiExpression.attention.pose
        let first = strike.pose(at: 0, start: start)
        // Whatever Cendi was doing, frame one is the role's peak (arms and props already up).
        #expect(first.armRAngle == peak.armRAngle)
        #expect(first.armLAngle == peak.armLAngle)
        #expect(first.squash < 1)
        // Every track still moves, and the whole thing lands on the role's mood.
        #expect(strike.tracks.allSatisfy { !$0.keys.isEmpty && $0.keys[0].t > 0 })
        #expect(strike.pose(at: strike.settledAt + 0.01, start: start) == full.settle.pose)
    }

    @Test func disappointedFrownsMidActThenSettlesThoughtful() {
        let perf = CendiPerformance.disappointed
        let start = CendiExpression.attention.pose
        let peak = perf.pose(at: 1.2, start: start)
        #expect(peak.smile < 0)
        #expect(peak.browWorry > 0.5)
        #expect(perf.pose(at: perf.settledAt + 0.01, start: start) == CendiExpression.thoughtfulness.pose)
    }

    @Test func cueCanOverrideTheMoodItSettlesInto() {
        #expect(CendiCue(.acknowledge, then: .happiness).performance.settle == .happiness)
        #expect(CendiCue(.acknowledge).performance.settle == .attention)
    }
}
