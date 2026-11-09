import CoreGraphics
import Testing

@testable import AIscend

struct CendiRigHandAndStillTests {
    @Test func thinkingRaisesTheHandToTheChinThenDropsIt() {
        let perf = CendiPerformance.thinkThenHappy
        let start = CendiExpression.attention.pose
        #expect(perf.pose(at: 0.2, start: start).chinHand == 0)
        #expect(perf.pose(at: 1.2, start: start).chinHand == 1)
        #expect(perf.pose(at: perf.settledAt + 0.01, start: start).chinHand == 0)
        #expect(CendiRigPose.channels.contains(\.chinHand))
    }

    @Test func stillFramesTurnTheHeadTowardTheGaze() {
        // Reduce Motion: the thinking glance up-right still turns the head, eyes do the rest.
        let frame = CendiRigPlayback.resting(.thoughtfulness, at: 0).frame(at: 0, animated: false)
        let pose = CendiExpression.thoughtfulness.pose
        #expect(frame.pose.headYaw > 0.1)
        #expect(abs(frame.pose.headYaw + frame.eyeX - pose.gazeX) < 0.001)
    }
}
