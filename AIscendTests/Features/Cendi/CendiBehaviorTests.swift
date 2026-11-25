import CoreGraphics
import Testing

@testable import AIscend

struct CendiBehaviorTests {
    @Test func replacementProcessingRejectsOldCompletion() {
        var actor = CendiBehavior()
        let old = actor.begin(.processing, base: .happiness, at: 0)
        let retry = actor.begin(.processing, base: .happiness, at: 1)
        let stale = actor.finishActivity(old, into: .failure, base: .happiness, at: 2)
        #expect(!stale)
        #expect(actor.activity == .processing)
        let accepted = actor.finishActivity(retry, into: .completion, base: .happiness, at: 3)
        #expect(accepted)
        #expect(actor.still(base: .happiness) == .proud)
    }

    @Test func oneGateProtectsMilestonesAndRejectsStaleGestureFinish() throws {
        var actor = CendiBehavior()
        let tap = CendiCue(reaction: .tap, then: .listening)
        actor.request(tap, base: .listening, at: 1, reduced: false)
        let tapToken = try #require(actor.gesture?.token)
        actor.request(CendiCue(reaction: .routineComplete, then: .listening), base: .listening, at: 1.1, reduced: false)
        let milestone = try #require(actor.gesture?.token)
        let dropped = actor.request(tap, base: .listening, at: 1.2, reduced: false)
        #expect(!dropped)
        actor.finishGesture(tapToken)
        #expect(actor.gesture?.token == milestone)
        #expect(actor.playback?.performance.name == CendiAct.jumpCelebrate.performance.name)
    }

    @Test func reducedReactionHasDistinctStillThenLatestRestingMood() throws {
        var actor = CendiBehavior()
        actor.request(CendiCue(reaction: .smallSuccess, then: .attention), base: .attention, at: 10, reduced: true)
        let active = try #require(actor.gesture)
        #expect(active.deadline == 10 + CendiReaction.smallSuccess.reducedMotionHold)
        actor.updateBase(.listening, at: 10.1)
        #expect(actor.still(base: .attention) == .proud)
        actor.finishGesture(active.token)
        #expect(actor.still(base: .attention) == .listening)
    }

    @Test func gazeMovesEyesFirstAndLeavesAuthoredGazeAlone() {
        let rest = CendiRigPlayback.resting(.attention, at: 0)
        let target = CendiGazeTarget(previous: nil, point: CGPoint(x: 1, y: 0), changedAt: 10)
        let early = rest.frame(at: 10.04, animated: true, gaze: target)
        let untreated = rest.frame(at: 10.04, animated: true)
        #expect(early.eyeX > untreated.eyeX)
        #expect(early.pose.headYaw == untreated.pose.headYaw)
        let later = rest.frame(at: 10.6, animated: true, gaze: target)
        #expect(later.pose.headYaw > rest.frame(at: 10.6, animated: true).pose.headYaw)
        let act = CendiRigPlayback(performance: .acknowledge, startTime: 10, start: CendiExpression.attention.pose)
        #expect(act.frame(at: 10.2, animated: true, gaze: target).eyeX == act.frame(at: 10.2, animated: true).eyeX)
    }

    @Test func asleepIsQuietAndWakeSettlesAttentive() throws {
        let pose = CendiExpression.asleep.pose
        #expect(pose.lidL == 1 && pose.lidR == 1)
        #expect(CendiRigPlayback.resting(.asleep, at: 0).basePose(at: 90) == pose)
        #expect(CendiExpression.confused.pose.browL > CendiExpression.confused.pose.browR)
        var actor = CendiBehavior()
        actor.begin(.waking, base: .asleep, at: 1)
        let peek = CendiPerformance.wake.pose(at: 0.4, start: pose)
        #expect(peek.lidL < peek.lidR)
        #expect(actor.still(base: .asleep) == .attention)
        let token = try #require(actor.gesture?.token)
        actor.finishGesture(token)
        #expect(actor.activity == .attentive)
    }

    @Test func interruptedPresentationDropsRequestsAndReducedCelebrationLandsProud() throws {
        var actor = CendiBehavior()
        let tap = CendiCue(reaction: .tap, then: .happiness)
        actor.begin(.interrupted, base: .listening, at: 0)
        let interruptedTap = actor.request(tap, base: .listening, at: 1, reduced: true)
        #expect(!interruptedTap)
        actor.begin(.celebrating, base: .listening, at: 2, reduced: true)
        #expect(actor.still(base: .listening) == .excited)
        let token = try #require(actor.gesture?.token)
        let celebrationTap = actor.request(tap, base: .listening, at: 2.2, reduced: true)
        #expect(!celebrationTap)
        actor.finishGesture(token)
        #expect(actor.activity == .completion)
        #expect(actor.still(base: .listening) == .proud)
    }

    @Test func closedMouthReleasesTheJawWithoutRemovingTheSmile() {
        var pose = CendiExpression.happiness.pose
        CendiSpeakingMouthShape.rounded.apply(to: &pose)
        #expect(pose.mouthWidth < 1 && pose.mouthOpen > 0.2)
        CendiSpeakingMouthShape.closed.apply(to: &pose)
        #expect(pose.mouthOpen == 0 && pose.mouthWidth == 1)
        #expect(pose.smile == CendiExpression.happiness.pose.smile)
    }
}
