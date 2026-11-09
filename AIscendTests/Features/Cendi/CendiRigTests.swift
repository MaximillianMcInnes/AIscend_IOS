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

    @Test func cueCanOverrideTheMoodItSettlesInto() {
        #expect(CendiCue(.acknowledge, then: .happiness).performance.settle == .happiness)
        #expect(CendiCue(.acknowledge).performance.settle == .attention)
    }
}
