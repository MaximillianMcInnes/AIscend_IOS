import CoreGraphics
import Foundation
import Testing

@testable import AIscend

/// The wider range added on 2026-11-11: new expressions, everyday acts, idle beats,
/// Fitness Cendi and the matching mascot reactions.
struct CendiExpressiveRangeTests {
    static let newActs: [CendiAct] = [
        .facepalm, .shrug, .mittenPump, .nodYes, .shakeNo, .gasp, .laugh, .flex,
        .pushGlasses, .yawn, .peekIn, .jumpCelebrate, .bounceBack
    ]

    @Test func everyExpressionIsADistinctPoseInsideTheSquashLimits() {
        let all = CendiExpression.allCases
        for (i, a) in all.enumerated() {
            #expect((0.84...1.1).contains(a.pose.squash), "\(a) squash")
            for b in all[(i + 1)...] {
                #expect(a.pose != b.pose, "\(a) and \(b) share a pose")
            }
        }
    }

    @Test func newExpressionsReadAsThemselves() {
        #expect(CendiExpression.nerdy.pose.specs == 1)
        #expect(CendiExpression.sheepish.pose.sweat == 1 && CendiExpression.sheepish.pose.browWorry > 0)
        #expect(CendiExpression.determined.pose.browWorry < 0)
        #expect(CendiExpression.laughing.pose.squintL > 0.8 && CendiExpression.laughing.pose.mouthOpen > 0.3)
        #expect(CendiExpression.surprised.pose.eyeWide > 0.5)
        #expect(CendiExpression.proud.pose.headPitch < 0)
        // Only the nerdy face wears reading glasses; only effort or awkwardness sweats.
        for mood in CendiExpression.allCases where mood != .nerdy {
            #expect(mood.pose.specs == 0, "\(mood) specs")
        }
    }

    @Test(arguments: newActs)
    func actsStartWhereCendiIsAndLandOnTheirMood(_ act: CendiAct) {
        let perf = act.performance
        let start = perf.from ?? CendiExpression.listening.pose
        #expect(perf.pose(at: 0, start: start) == start)
        #expect(perf.pose(at: perf.settledAt + 0.01, start: start) == perf.settle.pose)
        // Keys run forward in time and squash stays in the character's range.
        for track in perf.tracks {
            #expect(zip(track.keys, track.keys.dropFirst()).allSatisfy { $0.t <= $1.t }, "\(perf.name) \(track.path)")
        }
        for t in stride(from: 0, through: perf.settledAt, by: 0.05) {
            let pose = perf.pose(at: t, start: start)
            #expect((0.84...1.1).contains(pose.squash), "\(perf.name) squash at \(t)")
        }
    }

    @Test func bounceBackNeverStaysSadAndFacepalmPeeksOut() {
        let bounce = CendiPerformance.bounceBack
        let slump = bounce.pose(at: 1.0, start: CendiExpression.attention.pose)
        #expect(slump.smile < 0.1 && slump.browWorry > 0.3)
        #expect(bounce.settle == .determined)

        let palm = CendiPerformance.facepalm
        let covered = palm.pose(at: 1.0, start: CendiExpression.attention.pose)
        #expect(covered.faceHandR == 1 && covered.faceHandCover == 1 && covered.lidL == 1)
        let peek = palm.pose(at: 1.8, start: CendiExpression.attention.pose)
        #expect(peek.lidR < 0.3 && peek.lidL > 0.8)
    }

    @Test func pushGlassesSlipsThenPushesBackUp() {
        let perf = CendiPerformance.pushGlasses
        let start = CendiExpression.attention.pose
        #expect(perf.pose(at: 0.9, start: start).glassesSlip == 1)
        let pushed = perf.pose(at: 1.25, start: start)
        #expect(pushed.glassesSlip < 0.05 && pushed.faceHandR > 0.9 && pushed.specs == 1)
    }

    @Test func fitnessCendiHoldsADumbbellAndFlexesForHisStrike() {
        let outfit = CendiOutfit.fitness
        #expect(outfit.rightProp == .dumbbell)
        #expect(outfit.tone == .trainer)
        let role = CendiPerformance.role(outfit)
        #expect(role.settle == .proud)
        // The strike lands on the double-biceps flex: both arms up, fists curled in.
        let peak = role.pose(at: CendiPerformance.strikeAt(outfit), start: CendiExpression.happiness.pose)
        #expect(peak.armLAngle < 80 && peak.armRAngle < 80)
        #expect(peak.handL < -20 && peak.handR < -20)
    }

    @Test func idleBeatsArePickedPerSlotNeverOverlapAndNeedNoTimers() {
        var beats = 0
        var last: Int?
        for step in 0..<Int(70 / 0.05) {
            let time = 1_000.0 + Double(step) * 0.05
            guard let hit = CendiRigPlayback.idleBeat(at: time, settle: .attention) else { continue }
            #expect((0...1).contains(hit.progress))
            let slot = Int(floor(time / CendiRigPlayback.idleBeatSlot))
            if slot != last { beats += 1; last = slot }
            // Deterministic: the same moment always samples the same beat.
            #expect(CendiRigPlayback.idleBeat(at: time, settle: .attention)?.beat == hit.beat)
        }
        // Ten 7 s slots: some get a beat, some stay quiet.
        #expect((1...9).contains(beats))
        // Thinking (hand at chin) never fidgets.
        #expect((0..<1_400).allSatisfy { CendiRigPlayback.idleBeat(at: Double($0) * 0.05, settle: .thoughtfulness) == nil })
    }

    @Test func idleBeatsOnlyPlayOnceTheActHasLanded() {
        let playback = CendiRigPlayback(performance: .laugh, startTime: 0, start: CendiExpression.attention.pose)
        let mid = playback.basePose(at: 1.0)
        let pure = CendiPerformance.laugh.pose(at: 1.0, start: CendiExpression.attention.pose)
        #expect(mid == pure)
    }
}

struct CendiMascotRangeTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func newReactionsSitBetweenTapAndRoutineComplete() {
        for reaction in [CendiReaction.laugh, .gasp, .nod, .headShake, .bounceBack] {
            #expect(reaction.priority == CendiReaction.greeting.priority, "\(reaction)")
        }
        #expect(CendiReaction.flex.priority == CendiReaction.smallSuccess.priority)
        #expect(CendiReaction.cheer.priority < CendiReaction.routineComplete.priority)
    }

    @Test func cheerReplacesALaughButARoutineCompletionReplacesTheCheer() {
        var arbiter = CendiReactionArbiter()
        arbiter.request(.laugh, at: start)
        #expect(arbiter.request(.cheer, at: start.addingTimeInterval(0.2))?.reaction == .cheer)
        #expect(arbiter.request(.nod, at: start.addingTimeInterval(0.3)) == nil)
        #expect(arbiter.request(.routineComplete, at: start.addingTimeInterval(0.4))?.reaction == .routineComplete)
    }

    @Test func newReactionsShowTheirFaceThenSettle() {
        #expect(CendiReaction.laugh.face(at: 0.5, base: .happy) == .laughing)
        #expect(CendiReaction.headShake.face(at: 0.4, base: .happy) == .unimpressed)
        #expect(CendiReaction.headShake.face(at: CendiReaction.headShake.duration, base: .curious) == .curious)
        // Bounce back goes sheepish → determined and ends proud, never low.
        #expect(CendiReaction.bounceBack.face(at: 0.3, base: .happy) == .sheepish)
        #expect(CendiReaction.bounceBack.face(at: 0.9, base: .happy) == .determined)
        #expect(CendiReaction.bounceBack.face(at: CendiReaction.bounceBack.duration, base: .happy) == .proud)
        #expect(CendiReaction.cheer.keyFace == .excited)
        #expect(CendiReaction.flex.keyFace == .determined)
    }

    @Test func newReactionsKeepTheirLength() {
        #expect((1.0...1.4).contains(CendiReaction.laugh.duration))
        #expect((0.6...1.0).contains(CendiReaction.gasp.duration))
        #expect((0.6...0.9).contains(CendiReaction.nod.duration))
        #expect((0.7...1.0).contains(CendiReaction.headShake.duration))
        #expect((1.2...1.5).contains(CendiReaction.flex.duration))
        #expect((1.4...1.8).contains(CendiReaction.bounceBack.duration))
        #expect((1.1...1.4).contains(CendiReaction.cheer.duration))
    }
}
