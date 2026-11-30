//
//  CendiPerformances.swift
//  AIscend
//
//  Cendi's acted beats for the rig. Rules every beat follows:
//  - the eyes move first (fast, `.out`); the head follows on its own a beat later;
//  - face parts don't all move at once: brows lead, the smile grows from one
//    corner, cheeks and lower lids follow the smile;
//  - every gesture has a still moment before and after it;
//  - nothing loops. Idle glances and blinks take over once a beat settles.
//

import SwiftUI

/// What a screen asks Cendi to do. Equatable so views can react to changes.
enum CendiAct: Equatable {
    /// Settle into a mood without a gesture.
    case settle(CendiExpression)
    /// The five-beat rig check: look left, right, back, blink + tilt, smile, wave.
    case rigDemo
    /// Opening screen: looking away, notices you, turns, smiles, waves.
    case entrance
    /// A small wave with the whole face.
    case wave
    /// Open palm toward something on screen (in gaze units), then back to you.
    case introduce(toward: CGPoint)
    /// Eyes, then head, check something on screen, a brow lifts, then back to you. No hands.
    case lookToward(CGPoint)
    /// A nod and a smile for progress. Never about what the answer was.
    case acknowledge
    /// Looks up while working something out, then lights up.
    case thinkThenHappy
    /// Soft tilt, worried brows, open palm low, slow blink: "that's okay".
    case reassure
    /// Unimpressed by something on screen: eyes drop, brows knit, mouth goes flat,
    /// a little sigh and a slow head shake. Settles thoughtful.
    case disappointed
    /// Shows how to hold your face for a scan: face front, turn left, right, centre.
    case demonstrateScan
    /// Restrained celebration: both hands up, a small lift, smiling eyes.
    case celebrate
    /// "I'm Cendi": the right hand comes in to the chest for a moment, with a small nod.
    case handToChest
    /// Puts on a role's outfit while looking at the choice, then its one signature gesture.
    case role(CendiOutfit)
    /// Lands already in the role's signature pose (prop up, glasses on), squashed and
    /// sparkling, then plays out the rest. For fast swaps where the outfit changes off-camera.
    case strike(CendiOutfit)
    /// Acts authored in CendiJourneyActs.swift (chapter breaks, post-sign-in tour).
    case journey(CendiJourneyAct)
    // Everyday gestures, authored in CendiExpressiveActs.swift.
    /// Mitten over the eyes, head drops into it, sheepish peek. Settles `.sheepish`.
    case facepalm
    /// Palms out, shoulders up, one brow raised: "who knows?".
    case shrug
    /// Right fist pumps twice with a wink: the mitten thumbs-up. Settles `.proud`.
    case mittenPump
    /// Two eager nods. Settles `.happiness`.
    case nodYes
    /// A playful eyes-shut head shake. Never about the user's result.
    case shakeNo
    /// Eyes and mouth pop open, a startled lift, hands up.
    case gasp
    /// Head back, eyes squeezed, hand on belly, bouncing. Settles `.happiness`.
    case laugh
    /// Double-biceps flex with a strain tremble (fitness). Settles `.proud`.
    case flex
    /// Glasses slide down, a mitten pushes them up, a glint. Settles `.nerdy`.
    case pushGlasses
    /// Stretch, big yawn, little shake awake.
    case yawn
    /// Leans in from the right edge, notices you, hops into place.
    case peekIn
    /// Crouch, jump with arms up, squashy landing, sparkles: the biggest celebration.
    case jumpCelebrate
    /// Short slump, then chin up and a bounce: for misses and resets. Settles `.determined`.
    case bounceBack
    /// First-open glow-up: glum, watches a scan beam sweep down, chin lifts, happy. Pair with `CendiGlowUp.look(at:)`.
    case glowUp
    case wake

    var performance: CendiPerformance {
        switch self {
        case .settle(let expression): CendiPerformance(name: "settle", duration: 0.7, settle: expression, blend: 0.7)
        case .rigDemo: .rigDemo
        case .entrance: .entrance
        case .wave: .wave(start: 0)
        case .introduce(let target): .introduce(toward: target)
        case .lookToward(let target): .lookToward(target)
        case .acknowledge: .acknowledge
        case .thinkThenHappy: .thinkThenHappy
        case .reassure: .reassure
        case .disappointed: .disappointed
        case .demonstrateScan: .demonstrateScan
        case .celebrate: .celebrate
        case .handToChest: .handToChest
        case .role(let outfit): .role(outfit)
        case .strike(let outfit): .strike(outfit)
        case .journey(let act): act.performance
        case .facepalm: .facepalm
        case .shrug: .shrug
        case .mittenPump: .mittenPump
        case .nodYes: .nodYes
        case .shakeNo: .shakeNo
        case .gasp: .gasp
        case .laugh: .laugh
        case .flex: .flex
        case .pushGlasses: .pushGlasses
        case .yawn: .yawn
        case .peekIn: .peekIn
        case .jumpCelebrate: .jumpCelebrate
        case .bounceBack: .bounceBack
        case .glowUp: .glowUp
        case .wake: .wake
        }
    }
}

/// A request to act. A new id replays the same act.
struct CendiCue: Equatable {
    let id: String
    let act: CendiAct
    /// Mood to settle into afterwards, instead of the act's own.
    var then: CendiExpression?
    /// Screen reactions share the tap priority gate. Unmarked cues are explicit script direction.
    private(set) var reaction: CendiReaction?

    init(_ act: CendiAct, then: CendiExpression? = nil, id: String = UUID().uuidString) {
        self.act = act
        self.then = then
        self.id = id
    }

    init(reaction: CendiReaction, then expression: CendiExpression, id: String = UUID().uuidString) {
        self.init(reaction.rigAct, then: expression, id: id)
        self.reaction = reaction
    }

    var performance: CendiPerformance {
        var perf = act.performance
        if let then { perf.settle = then }
        return perf
    }
}

extension CendiPerformance {
    static let wake = CendiPerformance(
        name: "wake", duration: 1.45, settle: .attention, from: CendiExpression.asleep.pose,
        tracks: [
            CendiTrack(\.lidL, k(0.18, 1), k(0.48, 0.38), k(0.92, 0.08)),
            CendiTrack(\.lidR, k(0.34, 1), k(0.68, 0.4), k(1.00, 0.06)),
            CendiTrack(\.headPitch, k(0.38, 0.18), k(0.9, -0.03), k(1.18, 0)),
            CendiTrack(\.headRoll, k(0.36, 7), k(1.08, 1)),
            CendiTrack(\.zzz, k(0.14, 1), k(0.4, 0))
        ]
    )

    /// Right-hand wave from `start`: up with a small overshoot, three wrist flicks
    /// that slow down, a beat held up, then down. ~2s.
    fileprivate static func waveTracks(start s: Double, lean: CGFloat = -3) -> [CendiTrack] {
        [
            CendiTrack(\.armRAngle, k(s, armRest), k(s + 0.32, 28, .back), k(s + 0.52, 40), k(s + 0.72, 26), k(s + 0.94, 38), k(s + 1.2, 30), k(s + 1.5, 32), k(s + 1.95, armRest)),
            CendiTrack(\.armRReach, k(s, reachRest), k(s + 0.3, 1, .back), k(s + 1.5, 1), k(s + 1.95, reachRest)),
            CendiTrack(\.handR, k(s + 0.3, 0), k(s + 0.5, -15), k(s + 0.7, 14), k(s + 0.92, -11), k(s + 1.18, 7), k(s + 1.45, 0)),
            CendiTrack(\.lean, k(s, 0), k(s + 0.35, lean), k(s + 1.3, lean * 0.6), k(s + 1.9, 0)),
            CendiTrack(\.hop, k(s, 0), k(s + 0.25, -0.02), k(s + 0.6, 0))
        ]
    }

    private static let armRest = CendiRigPose.armRest
    private static let reachRest = CendiRigPose.reachRest

    static let rigDemo: CendiPerformance = {
        var tracks: [CendiTrack] = [
            // 1. Left, then right: the eyes jump, the head follows on its own.
            CendiTrack(\.gazeX, k(0.4, 0), k(0.55, -0.9, .out), k(1.9, -0.9), k(2.05, 0.9, .out), k(3.5, 0.9),
                       // 2. Back to you.
                       k(3.64, 0, .out)),
            CendiTrack(\.gazeY, k(0.4, 0), k(0.55, 0.08, .out), k(1.9, 0.08), k(2.05, -0.12, .out), k(3.5, -0.12), k(3.64, 0, .out)),
            CendiTrack(\.headFollow, k(0.4, 0.6), k(0.6, 0.72), k(3.6, 0.72), k(4, 0.6)),
            // A blink rides the big right-ward eye jump, like people do.
            CendiTrack(\.lidL, k(1.92, 0), k(2.0, 0.9, .out), k(2.14, 0), k(4.55, 0), k(4.62, 1, .out), k(4.76, 0),
                       k(5.9, 0.04)),
            CendiTrack(\.lidR, k(1.94, 0), k(2.02, 0.9, .out), k(2.16, 0), k(4.57, 0), k(4.645, 1, .out), k(4.8, 0),
                       k(5.9, 0.06)),
            // Recognising you: eyes open a little, brows up, uneven.
            CendiTrack(\.eyeWide, k(3.6, 0), k(3.75, 0.28, .out), k(4.4, 0.04)),
            CendiTrack(\.browL, k(0.5, 0.08), k(0.7, 0.22), k(1.9, 0.22), k(2.1, 0.05), k(3.6, 0.05), k(3.75, 0.36, .out), k(4.4, 0.12),
                       // 3. Tilt: one brow lifts with it.
                       k(5.0, 0.1), k(5.5, 0.14), k(6.4, 0.22), k(7.2, 0.26)),
            CendiTrack(\.browR, k(0.5, 0.14), k(0.7, 0.05), k(1.9, 0.05), k(2.1, 0.3), k(3.6, 0.3), k(3.75, 0.42, .out), k(4.4, 0.16),
                       k(5.0, 0.16), k(5.5, 0.44), k(6.4, 0.34), k(7.2, 0.3)),
            CendiTrack(\.headRoll, k(4.85, 0), k(5.5, 8), k(6.3, 7), k(7.4, 3)),
            // 4. The smile starts at the right corner, then evens out; cheeks and lower lids follow.
            CendiTrack(\.smile, k(3.7, 0.38), k(4.1, 0.44), k(5.8, 0.42), k(6.3, 0.56), k(7.1, 0.86)),
            CendiTrack(\.mouthSkew, k(5.8, 0.08), k(6.25, 0.32), k(7.1, 0.08)),
            CendiTrack(\.mouthOpen, k(6.6, 0), k(7.2, 0.1)),
            CendiTrack(\.cheek, k(5.95, 0.25), k(6.5, 0.4), k(7.3, 0.72)),
            CendiTrack(\.squintL, k(6.1, 0), k(7.3, 0.38)),
            CendiTrack(\.squintR, k(6.0, 0), k(7.2, 0.44)),
            CendiTrack(\.headPitch, k(6.4, 0), k(7.2, -0.08)),
            // 5. Wave: eyes widen as the hand comes up, the grin opens, brows lift.
            CendiTrack(\.eyeWide, k(7.55, 0), k(7.8, 0.12), k(9.2, 0.02)),
            CendiTrack(\.sparkle, k(7.9, 0), k(8.2, 0.25), k(9.0, 0))
        ]
        // `eyeWide` and `browL/R` appear twice above; merge so each channel has one track.
        tracks = merge(tracks)
        tracks.append(contentsOf: waveTracks(start: 7.6))
        tracks.append(CendiTrack(\.squash, k(7.45, 1), k(7.6, 0.96), k(7.9, 1.02), k(8.3, 1)))
        return CendiPerformance(
            name: "rigDemo",
            duration: 9.8,
            settle: .happiness,
            tracks: tracks,
            beats: [(0, "1 · Look left, then right"), (3.6, "2 · Back to you"), (4.5, "3 · Blink and tilt"), (5.8, "4 · A smile grows"), (7.5, "5 · Small wave"), (9.6, "Settled · idle")]
        )
    }()

    static let entrance = CendiPerformance(
        name: "entrance",
        duration: 3.6,
        settle: .happiness,
        from: {
            // Busy looking down and away before noticing you.
            var p = CendiExpression.attention.pose
            p.gazeX = -0.75
            p.gazeY = 0.3
            p.headFollow = 0.75
            p.smile = 0.18
            p.lidL = 0.2
            p.lidR = 0.24
            p.browL = 0
            p.browR = 0
            return p
        }(),
        tracks: [
            CendiTrack(\.gazeX, k(0.75, -0.75), k(0.88, 0, .out)),
            CendiTrack(\.gazeY, k(0.75, 0.3), k(0.88, 0, .out)),
            CendiTrack(\.headFollow, k(0.75, 0.75), k(1.4, 0.6)),
            CendiTrack(\.lidL, k(0.35, 0.2), k(0.45, 1, .out), k(0.6, 0.2), k(0.86, 0, .out)),
            CendiTrack(\.lidR, k(0.37, 0.24), k(0.47, 1, .out), k(0.62, 0.24), k(0.88, 0, .out)),
            CendiTrack(\.eyeWide, k(0.86, 0), k(0.98, 0.34, .out), k(1.6, 0.08), k(2.4, 0)),
            CendiTrack(\.browL, k(0.86, 0), k(1.0, 0.4, .out), k(1.8, 0.24)),
            CendiTrack(\.browR, k(0.88, 0), k(1.02, 0.52, .out), k(1.8, 0.3)),
            CendiTrack(\.headPitch, k(0.9, 0), k(1.2, -0.12), k(1.8, -0.06)),
            CendiTrack(\.smile, k(1.05, 0.18), k(1.35, 0.42), k(1.9, 0.84)),
            CendiTrack(\.mouthSkew, k(1.05, 0), k(1.35, 0.3), k(1.9, 0.1)),
            CendiTrack(\.mouthOpen, k(1.5, 0), k(2.0, 0.14), k(3.2, 0.08)),
            CendiTrack(\.cheek, k(1.2, 0.2), k(2.0, 0.74)),
            CendiTrack(\.squintL, k(1.3, 0), k(2.0, 0.36)),
            CendiTrack(\.squintR, k(1.25, 0), k(1.95, 0.42)),
            CendiTrack(\.squash, k(0.86, 1), k(0.96, 0.95), k(1.15, 1.03), k(1.45, 1))
        ] + waveTracks(start: 1.6)
    )

    static func wave(start: Double) -> CendiPerformance {
        CendiPerformance(
            name: "wave",
            duration: start + 2.1,
            settle: .happiness,
            tracks: [
                CendiTrack(\.gazeX, k(start, 0)),
                CendiTrack(\.gazeY, k(start, 0)),
                CendiTrack(\.eyeWide, k(start + 0.05, 0), k(start + 0.25, 0.14, .out), k(start + 1.4, 0)),
                CendiTrack(\.browL, k(start, 0.1), k(start + 0.2, 0.3), k(start + 1.6, 0.22)),
                CendiTrack(\.browR, k(start, 0.14), k(start + 0.22, 0.4), k(start + 1.6, 0.28)),
                CendiTrack(\.smile, k(start, 0.4), k(start + 0.3, 0.86)),
                CendiTrack(\.mouthSkew, k(start, 0.08), k(start + 0.25, 0.22), k(start + 1.2, 0.1)),
                CendiTrack(\.mouthOpen, k(start + 0.1, 0), k(start + 0.4, 0.16), k(start + 1.6, 0.08)),
                CendiTrack(\.cheek, k(start + 0.1, 0.25), k(start + 0.5, 0.74)),
                CendiTrack(\.squintR, k(start + 0.1, 0), k(start + 0.5, 0.46)),
                CendiTrack(\.squintL, k(start + 0.15, 0), k(start + 0.55, 0.4))
            ] + waveTracks(start: start)
        )
    }

    /// The right hand opens toward `target` (gaze units) while the eyes check it,
    /// then the eyes come back to you with a small nod.
    static func introduce(toward target: CGPoint) -> CendiPerformance {
        // Shoulder angle that points the hand roughly at the target, clamped to a natural range.
        let angle = CGFloat(min(max(atan2(Double(target.x), Double(-target.y)) * 180 / .pi, 25), 110))
        return CendiPerformance(
            name: "introduce",
            duration: 2.3,
            settle: .attention,
            tracks: [
                CendiTrack(\.gazeX, k(0.12, 0), k(0.26, target.x, .out), k(0.95, target.x), k(1.08, 0, .out)),
                CendiTrack(\.gazeY, k(0.12, 0), k(0.26, target.y, .out), k(0.95, target.y), k(1.08, 0, .out)),
                CendiTrack(\.browR, k(0.1, 0.14), k(0.3, 0.38), k(1.2, 0.2)),
                CendiTrack(\.browL, k(0.14, 0.08), k(0.34, 0.24), k(1.2, 0.1)),
                CendiTrack(\.armRAngle, k(0.22, armRest), k(0.62, angle, .back), k(1.25, angle + 6), k(1.75, armRest)),
                CendiTrack(\.armRReach, k(0.22, reachRest), k(0.6, 0.96, .back), k(1.25, 0.94), k(1.75, reachRest)),
                // Palm turns out a little as it presents.
                CendiTrack(\.handR, k(0.3, 0), k(0.65, -12), k(1.25, -8), k(1.6, 0)),
                CendiTrack(\.lean, k(0.25, 0), k(0.6, 2.5), k(1.4, 1.5), k(1.9, 0)),
                CendiTrack(\.smile, k(0.2, 0.38), k(1.1, 0.42), k(1.35, 0.56)),
                CendiTrack(\.mouthSkew, k(1.05, 0.08), k(1.3, 0.22), k(1.9, 0.08)),
                CendiTrack(\.cheek, k(1.15, 0.25), k(1.45, 0.42)),
                CendiTrack(\.headPitch, k(1.1, 0), k(1.3, 0.16), k(1.55, -0.02), k(1.8, 0))
            ]
        )
    }

    static func lookToward(_ target: CGPoint) -> CendiPerformance {
        CendiPerformance(
            name: "lookToward",
            duration: 2.0,
            settle: .attention,
            tracks: [
                CendiTrack(\.gazeX, k(0.1, 0), k(0.24, target.x, .out), k(1.1, target.x * 0.92), k(1.24, 0, .out)),
                CendiTrack(\.gazeY, k(0.1, 0), k(0.24, target.y, .out), k(1.1, target.y * 0.92), k(1.24, 0, .out)),
                CendiTrack(\.headFollow, k(0.1, 0.6), k(0.4, 0.72), k(1.2, 0.72), k(1.6, 0.6)),
                CendiTrack(\.browR, k(0.12, 0.14), k(0.3, 0.46, .out), k(1.1, 0.36), k(1.5, 0.16)),
                CendiTrack(\.browL, k(0.16, 0.08), k(0.34, 0.2), k(1.5, 0.1)),
                CendiTrack(\.eyeWide, k(0.2, 0), k(0.34, 0.12, .out), k(1.0, 0.04)),
                CendiTrack(\.mouthSkew, k(0.2, 0.08), k(0.5, 0.3), k(1.2, 0.26), k(1.6, 0.1)),
                CendiTrack(\.smile, k(0.2, 0.38), k(0.5, 0.28), k(1.25, 0.3), k(1.6, 0.46)),
                CendiTrack(\.headRoll, k(0.3, 0), k(0.8, 4), k(1.3, 3))
            ]
        )
    }

    static let acknowledge = CendiPerformance(
        name: "acknowledge",
        duration: 1.3,
        settle: .attention,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.browL, k(0.05, 0.08), k(0.18, 0.3, .out), k(0.8, 0.12)),
            CendiTrack(\.browR, k(0.07, 0.14), k(0.2, 0.36, .out), k(0.8, 0.16)),
            CendiTrack(\.headPitch, k(0.15, 0), k(0.36, 0.24), k(0.58, -0.04), k(0.8, 0)),
            CendiTrack(\.lidL, k(0.2, 0), k(0.36, 0.14), k(0.6, 0)),
            CendiTrack(\.lidR, k(0.22, 0), k(0.38, 0.16), k(0.62, 0)),
            CendiTrack(\.smile, k(0.1, 0.38), k(0.42, 0.62), k(0.9, 0.48)),
            CendiTrack(\.mouthSkew, k(0.1, 0.08), k(0.35, 0.22), k(0.9, 0.08)),
            CendiTrack(\.cheek, k(0.2, 0.25), k(0.5, 0.48), k(1.0, 0.3)),
            CendiTrack(\.squintR, k(0.2, 0), k(0.48, 0.28), k(1.0, 0.06)),
            CendiTrack(\.squintL, k(0.24, 0), k(0.52, 0.22), k(1.0, 0.04))
        ]
    )

    static let thinkThenHappy = CendiPerformance(
        name: "thinkThenHappy",
        duration: 2.9,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.15, 0), k(0.3, 0.5, .out), k(1.45, 0.58), k(1.6, 0, .out)),
            CendiTrack(\.gazeY, k(0.15, 0), k(0.3, -0.62, .out), k(1.45, -0.55), k(1.6, 0, .out)),
            // Hand comes up after the eyes, rests at the chin, drops as the idea lands.
            CendiTrack(\.chinHand, k(0.3, 0), k(0.85, 1), k(1.55, 1), k(2.05, 0)),
            CendiTrack(\.headFollow, k(0.2, 0.6), k(0.5, 0.42), k(1.5, 0.42), k(1.9, 0.6)),
            CendiTrack(\.headRoll, k(0.3, 0), k(0.9, -4), k(1.5, -4), k(2.1, 2)),
            CendiTrack(\.browL, k(0.2, 0.08), k(0.5, 0.42), k(1.5, 0.4), k(1.68, 0.36, .out), k(2.3, 0.24)),
            CendiTrack(\.browR, k(0.2, 0.14), k(0.5, 0.02), k(1.5, 0.02), k(1.66, 0.42, .out), k(2.3, 0.3)),
            CendiTrack(\.smile, k(0.2, 0.38), k(0.6, 0.08), k(1.55, 0.1), k(1.8, 0.42), k(2.3, 0.84)),
            CendiTrack(\.mouthSkew, k(0.2, 0.08), k(0.6, -0.4), k(1.55, -0.38), k(1.85, 0.26), k(2.3, 0.1)),
            CendiTrack(\.eyeWide, k(1.58, 0), k(1.72, 0.26, .out), k(2.3, 0.04)),
            CendiTrack(\.cheek, k(1.8, 0.2), k(2.4, 0.72)),
            CendiTrack(\.squintR, k(1.85, 0), k(2.4, 0.46)),
            CendiTrack(\.squintL, k(1.9, 0), k(2.45, 0.4)),
            CendiTrack(\.squash, k(1.6, 1), k(1.7, 0.96), k(1.95, 1.02), k(2.3, 1))
        ]
    )

    static let reassure = CendiPerformance(
        name: "reassure",
        duration: 2.4,
        settle: .reassurance,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0.06, .out)),
            CendiTrack(\.headRoll, k(0.1, 0), k(0.7, -7), k(1.8, -5)),
            CendiTrack(\.browWorry, k(0.05, 0), k(0.4, 0.5), k(1.9, 0.3)),
            // A slow, soft blink: "it's fine".
            CendiTrack(\.lidL, k(0.85, 0), k(1.05, 0.88), k(1.35, 0.12)),
            CendiTrack(\.lidR, k(0.88, 0), k(1.08, 0.9), k(1.4, 0.15)),
            CendiTrack(\.smile, k(0.25, 0.38), k(0.8, 0.44), k(1.4, 0.52)),
            CendiTrack(\.mouthSkew, k(0.3, 0.08), k(0.9, -0.16)),
            CendiTrack(\.headPitch, k(1.2, 0), k(1.45, 0.12), k(1.75, 0)),
            // Left palm comes up low and open, then settles back.
            CendiTrack(\.armLAngle, k(0.3, armRest), k(0.75, 108), k(1.6, 112), k(2.1, armRest)),
            CendiTrack(\.armLReach, k(0.3, reachRest), k(0.75, 0.88), k(1.6, 0.86), k(2.1, reachRest)),
            CendiTrack(\.handL, k(0.4, 0), k(0.8, 14), k(1.7, 6), k(2.1, 0))
        ]
    )

    static let disappointed = CendiPerformance(
        name: "disappointed",
        duration: 2.4,
        settle: .thoughtfulness,
        tracks: [
            // Eyes drop to the result first; the head follows on its own.
            CendiTrack(\.gazeX, k(0.05, 0), k(0.2, -0.2, .out), k(1.5, -0.15), k(1.75, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0), k(0.2, 0.42, .out), k(1.5, 0.36), k(1.75, 0, .out)),
            CendiTrack(\.browWorry, k(0.15, 0), k(0.5, 0.75), k(1.9, 0.6), k(2.3, 0.2)),
            CendiTrack(\.lidL, k(0.3, 0), k(0.65, 0.38), k(1.9, 0.34), k(2.3, 0.1)),
            CendiTrack(\.lidR, k(0.32, 0), k(0.68, 0.42), k(1.9, 0.36), k(2.3, 0.12)),
            // The smile goes from one corner, then flattens into a small frown.
            CendiTrack(\.mouthSkew, k(0.2, 0.08), k(0.55, -0.4), k(1.9, -0.3), k(2.3, 0)),
            CendiTrack(\.smile, k(0.25, 0.38), k(0.7, -0.25), k(1.9, -0.2), k(2.35, 0.08)),
            CendiTrack(\.cheek, k(0.3, 0.25), k(0.7, 0)),
            CendiTrack(\.headPitch, k(0.4, 0), k(0.75, 0.18), k(1.9, 0.14), k(2.3, 0)),
            // A slow "nah" shake.
            CendiTrack(\.headYaw, k(0.85, 0), k(1.1, -0.22), k(1.38, 0.2), k(1.62, -0.12), k(1.85, 0)),
            // The sigh: a small sink at the base, then back up.
            CendiTrack(\.squash, k(0.55, 1), k(0.85, 0.94), k(1.3, 1.01), k(1.6, 1))
        ]
    )

    static let demonstrateScan = CendiPerformance(
        name: "demonstrateScan",
        duration: 4.6,
        settle: .attention,
        tracks: [
            // Head follows fully here: Cendi is showing the head move, eyes stay level.
            CendiTrack(\.headFollow, k(0.2, 0.6), k(0.5, 0.9), k(3.8, 0.9), k(4.2, 0.6)),
            CendiTrack(\.headRoll, k(0.1, 0), k(0.5, 0)),
            CendiTrack(\.gazeX, k(0.4, 0), k(1.3, -0.62), k(1.8, -0.62), k(2.8, 0.62), k(3.3, 0.62), k(3.9, 0)),
            CendiTrack(\.gazeY, k(0.1, 0, .out)),
            CendiTrack(\.smile, k(0.2, 0.38), k(0.5, 0.26), k(3.9, 0.3), k(4.3, 0.5)),
            CendiTrack(\.browL, k(0.2, 0.08), k(0.5, 0.16)),
            CendiTrack(\.browR, k(0.2, 0.14), k(0.5, 0.16)),
            CendiTrack(\.headPitch, k(3.9, 0), k(4.1, 0.16), k(4.35, 0)),
            CendiTrack(\.cheek, k(3.9, 0.22), k(4.3, 0.4))
        ]
    )

    static let glowUp: CendiPerformance = {
        let g = CendiGlowUp.self
        return CendiPerformance(
            name: "glowUp",
            duration: g.duration,
            settle: .happiness,
            from: g.glumPose,
            tracks: [
                // Glum: eyes down and away; they flick up to the beam first, then ride it down.
                CendiTrack(\.gazeX, k(1.0, -0.26), k(1.4, -0.3), k(g.scanStart - 0.1, -0.08, .out), k(g.scanEnd, 0.02), k(g.scanEnd + 0.4, 0)),
                CendiTrack(\.gazeY, k(1.4, 0.42), k(g.scanStart - 0.3, 0.38), k(g.scanStart, -0.72, .out), k(g.scanEnd, 0.62), k(g.scanEnd + 0.35, -0.12, .back)),
                CendiTrack(\.headFollow, k(g.scanStart, 0.3), k(g.scanStart + 0.4, 0.55), k(g.scanEnd + 0.4, 0.3)),
                CendiTrack(\.browWorry, k(1.2, 0.85), k(g.scanStart - 0.2, 0.8), k(g.scanStart + 0.2, 0.35), k(g.scanEnd, 0.2), k(g.jawEnd, 0)),
                CendiTrack(\.browL, k(g.scanStart - 0.2, 0), k(g.scanStart + 0.15, 0.3, .out), k(g.scanEnd, 0.16), k(g.scanEnd + 0.3, 0.5, .back), k(g.cheerAt + 0.4, 0.36)),
                CendiTrack(\.browR, k(g.scanStart - 0.16, 0.04), k(g.scanStart + 0.2, 0.36, .out), k(g.scanEnd, 0.2), k(g.scanEnd + 0.32, 0.56, .back), k(g.cheerAt + 0.4, 0.42)),
                CendiTrack(\.lidL, k(1.2, 0.36), k(g.scanStart - 0.1, 0.32), k(g.scanStart + 0.1, 0.02, .out)),
                CendiTrack(\.lidR, k(1.25, 0.42), k(g.scanStart - 0.08, 0.38), k(g.scanStart + 0.12, 0.04, .out)),
                CendiTrack(\.eyeWide, k(g.scanStart, 0), k(g.scanStart + 0.2, 0.22, .out), k(g.scanEnd, 0.1), k(g.scanEnd + 0.25, 0.5, .back), k(g.cheerAt, 0.1)),
                // The sigh, then a straighter back once the beam lands.
                CendiTrack(\.squash, k(0.9, 0.96), k(1.3, 0.93), k(1.9, 0.96), k(g.scanEnd, 0.99), k(g.cheerAt, 0.92, .in), k(g.cheerAt + 0.24, 1.05, .back), k(g.cheerAt + 0.6, 1)),
                CendiTrack(\.hop, k(g.cheerAt, 0), k(g.cheerAt + 0.26, -0.06, .out), k(g.cheerAt + 0.6, 0)),
                CendiTrack(\.headPitch, k(1.3, 0.2), k(g.scanStart - 0.2, 0.16), k(g.scanEnd, 0.08), k(g.scanEnd + 0.4, -0.16, .out), k(g.jawEnd + 0.4, -0.08)),
                CendiTrack(\.headRoll, k(1.3, -6), k(g.scanStart, -3), k(g.scanEnd + 0.4, 0), k(g.cheerAt + 0.3, 4), k(g.cheerAt + 1, 2)),
                CendiTrack(\.lean, k(1.3, 2), k(g.scanEnd, 0), k(g.cheerAt + 0.3, -2), k(g.cheerAt + 1, 0)),
                // Frown → "oh" as the jaw sets → the big smile.
                CendiTrack(\.smile, k(1.3, -0.3), k(g.scanStart, -0.22), k(g.scanEnd, 0.02), k(g.jawEnd - 0.2, 0.3), k(g.cheerAt + 0.3, 1)),
                CendiTrack(\.mouthOpen, k(g.scanEnd, 0), k(g.scanEnd + 0.25, 0.3, .out), k(g.jawEnd - 0.2, 0.06), k(g.cheerAt + 0.3, 0.34), k(g.cheerAt + 1.2, 0.16)),
                CendiTrack(\.mouthSkew, k(1.3, -0.3), k(g.scanEnd, 0), k(g.cheerAt + 0.4, 0.14)),
                CendiTrack(\.squintL, k(g.cheerAt, 0), k(g.cheerAt + 0.32, 0.66), k(g.cheerAt + 1.4, 0.46)),
                CendiTrack(\.squintR, k(g.cheerAt - 0.02, 0), k(g.cheerAt + 0.3, 0.72), k(g.cheerAt + 1.4, 0.5)),
                CendiTrack(\.cheek, k(g.scanEnd, 0.05), k(g.cheerAt + 0.4, 0.9), k(g.cheerAt + 1.4, 0.74)),
                CendiTrack(\.armLAngle, k(g.cheerAt, armRest), k(g.cheerAt + 0.3, 36, .back), k(g.cheerAt + 0.65, 44), k(g.cheerAt + 1.0, 38), k(g.cheerAt + 1.5, armRest)),
                CendiTrack(\.armRAngle, k(g.cheerAt + 0.02, armRest), k(g.cheerAt + 0.32, 34, .back), k(g.cheerAt + 0.68, 42), k(g.cheerAt + 1.02, 36), k(g.cheerAt + 1.52, armRest)),
                CendiTrack(\.armLReach, k(g.cheerAt, reachRest), k(g.cheerAt + 0.3, 0.95, .back), k(g.cheerAt + 1.1, 0.95), k(g.cheerAt + 1.5, reachRest)),
                CendiTrack(\.armRReach, k(g.cheerAt + 0.02, reachRest), k(g.cheerAt + 0.32, 0.95, .back), k(g.cheerAt + 1.12, 0.95), k(g.cheerAt + 1.52, reachRest)),
                CendiTrack(\.sparkle, k(g.jawStart, 0), k(g.jawEnd, 0.5), k(g.cheerAt + 0.4, 0.8), k(g.cheerAt + 1.6, 0))
            ],
            beats: [(0, "glum"), (g.scanStart, "scan"), (g.jawStart, "jaw"), (g.cheerAt, "happy")]
        )
    }()

    static let celebrate = CendiPerformance(
        name: "celebrate",
        duration: 2.4,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, -0.1, .out)),
            CendiTrack(\.squash, k(0.0, 1), k(0.14, 0.93, .in), k(0.36, 1.04, .back), k(0.7, 1)),
            CendiTrack(\.hop, k(0.14, 0), k(0.38, -0.045, .out), k(0.7, 0)),
            CendiTrack(\.armLAngle, k(0.12, armRest), k(0.42, 36, .back), k(0.75, 44), k(1.05, 38), k(1.55, 40), k(2.0, armRest)),
            CendiTrack(\.armRAngle, k(0.14, armRest), k(0.44, 34, .back), k(0.78, 42), k(1.08, 36), k(1.55, 38), k(2.02, armRest)),
            CendiTrack(\.armLReach, k(0.12, reachRest), k(0.4, 0.95, .back), k(1.6, 0.95), k(2.0, reachRest)),
            CendiTrack(\.armRReach, k(0.14, reachRest), k(0.42, 0.95, .back), k(1.6, 0.95), k(2.02, reachRest)),
            CendiTrack(\.handL, k(0.45, 0), k(0.7, 10), k(0.95, -6), k(1.2, 0)),
            CendiTrack(\.handR, k(0.47, 0), k(0.72, -10), k(0.97, 6), k(1.22, 0)),
            CendiTrack(\.smile, k(0.1, 0.4), k(0.4, 0.95)),
            CendiTrack(\.mouthOpen, k(0.15, 0), k(0.42, 0.32), k(1.4, 0.18)),
            CendiTrack(\.mouthSkew, k(0.15, 0.08), k(0.4, 0.18), k(1.3, 0.1)),
            CendiTrack(\.squintL, k(0.15, 0), k(0.45, 0.66), k(1.6, 0.46)),
            CendiTrack(\.squintR, k(0.13, 0), k(0.42, 0.72), k(1.6, 0.5)),
            CendiTrack(\.cheek, k(0.2, 0.25), k(0.5, 0.9), k(1.6, 0.74)),
            CendiTrack(\.browL, k(0.15, 0.08), k(0.42, 0.36)),
            CendiTrack(\.browR, k(0.13, 0.14), k(0.4, 0.42)),
            CendiTrack(\.headPitch, k(0.2, 0), k(0.45, -0.14), k(1.5, -0.08)),
            CendiTrack(\.sparkle, k(0.3, 0), k(0.55, 0.6), k(1.6, 0))
        ]
    )

    static let handToChest = CendiPerformance(
        name: "handToChest",
        duration: 1.7,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.faceHandLift, k(0, 0)),
            CendiTrack(\.faceHandR, k(0.05, 0), k(0.45, 1), k(1.0, 1), k(1.45, 0)),
            CendiTrack(\.armRAngle, k(0.2, armRest)),
            CendiTrack(\.armRReach, k(0.2, reachRest)),
            CendiTrack(\.headPitch, k(0.35, 0), k(0.55, 0.14), k(0.85, 0)),
            CendiTrack(\.headRoll, k(0.3, 0), k(0.7, -4), k(1.4, -2)),
            CendiTrack(\.smile, k(0.1, 0.6), k(0.6, 0.72)),
            CendiTrack(\.squintL, k(0.3, 0.3), k(0.7, 0.42)),
            CendiTrack(\.squintR, k(0.3, 0.34), k(0.7, 0.46)),
            CendiTrack(\.cheek, k(0.3, 0.6), k(0.7, 0.74))
        ]
    )

    /// How long into each role's performance Cendi starts his line.
    static func roleSpeakAt(_ outfit: CendiOutfit) -> Double {
        switch outfit {
        case .water: 1.7
        case .nutrition: 1.5
        case .skin: 2.7
        case .sleep: 3.85
        case .chat: 1.2
        case .peptide: 1.8
        case .style: 2.3
        case .voice: 1.8
        case .fitness: 2.4
        case .feedback: 1.0
        case .doctor: 1.7
        case .none: 0.6
        }
    }

    static func role(_ outfit: CendiOutfit) -> CendiPerformance {
        // Every role opens the same way: eyes drop to the card you picked, a quick
        // squash and sparkle as the outfit changes, face staying where it is.
        let opener: [CendiTrack] = [
            CendiTrack(\.squash, k(0.06, 1), k(0.16, 0.94, .in), k(0.34, 1.03, .back), k(0.55, 1)),
            CendiTrack(\.sparkle, k(0.08, 0), k(0.22, 0.45), k(0.7, 0)),
            CendiTrack(\.eyeWide, k(0.12, 0), k(0.24, 0.16, .out), k(0.8, 0.02))
        ]
        let down = CGPoint(x: 0.08, y: 0.6)
        var settle: CendiExpression = .attention
        var duration = 3.2
        var tracks: [CendiTrack]
        switch outfit {
        case .none:
            tracks = [CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.6, 0, .out)), CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.6, 0, .out))]
        case .water:
            // Looks at the bottle, lifts it in a small toast, back to you.
            settle = .happiness
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.5, down.x), k(0.6, 0.62, .out), k(0.9, 0.6), k(1.2, 0.7), k(1.55, 0.7), k(1.68, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.5, down.y), k(0.6, 0.42, .out), k(0.9, 0.2), k(1.2, -0.22), k(1.55, -0.22), k(1.68, 0, .out)),
                CendiTrack(\.armRAngle, k(0.75, armRest), k(1.2, 68, .back), k(2.6, 74), k(3.1, armRest)),
                CendiTrack(\.armRReach, k(0.75, reachRest), k(1.2, 0.92, .back), k(2.6, 0.9), k(3.1, reachRest)),
                CendiTrack(\.propTurn, k(1.3, 0), k(1.45, 1, .out), k(1.75, 0.2), k(2.0, 0)),
                CendiTrack(\.handR, k(1.3, 0), k(1.45, -10, .out), k(1.75, 0)),
                CendiTrack(\.hop, k(1.3, 0), k(1.42, -0.015), k(1.65, 0)),
                CendiTrack(\.smile, k(1.3, 0.4), k(1.6, 0.8)),
                CendiTrack(\.browR, k(1.3, 0.14), k(1.5, 0.4), k(2.2, 0.3))
            ]
        case .nutrition:
            // Brings the bowl up and tips it so you can see inside.
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.5, down.x), k(0.6, -0.62, .out), k(1.4, -0.66), k(1.55, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.5, down.y), k(0.6, 0.38, .out), k(1.4, 0.2), k(1.55, 0, .out)),
                CendiTrack(\.armLAngle, k(0.7, armRest), k(1.15, 104, .back), k(3.0, 108), k(3.5, armRest)),
                CendiTrack(\.armLReach, k(0.7, reachRest), k(1.15, 0.88, .back), k(3.0, 0.86), k(3.5, reachRest)),
                CendiTrack(\.propTurn, k(1.15, 0), k(1.6, 1), k(3.0, 1), k(3.4, 0)),
                CendiTrack(\.handL, k(1.15, 0), k(1.6, 12), k(3.0, 10), k(3.4, 0)),
                CendiTrack(\.headRoll, k(1.0, 0), k(1.5, -5), k(2.6, -3)),
                CendiTrack(\.browL, k(1.5, 0.08), k(1.7, 0.36), k(2.6, 0.2)),
                CendiTrack(\.smile, k(1.5, 0.38), k(1.8, 0.6))
            ]
        case .skin:
            // Signature move: puts the round glasses on himself, blinks once behind
            // them, turns his head (the glasses go with it), then looks back at you.
            settle = .curiosity
            tracks = [
                CendiTrack(\.glassesOff, k(0, 1), k(1.26, 1), k(1.3, 0)),
                // Held at the temple for the whole put-on; a lone key would blend back to 0.
                CendiTrack(\.faceHandLift, k(0, 1), k(1.95, 1)),
                CendiTrack(\.faceHandR, k(0.5, 0), k(1.25, 1), k(1.4, 1), k(1.9, 0)),
                CendiTrack(\.armRAngle, k(0.3, armRest)),
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.4, down.x), k(0.5, 0.42, .out), k(0.95, 0.2), k(1.1, 0, .out), k(2.05, 0), k(2.18, 0.6, .out), k(2.5, 0.6), k(2.62, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.4, down.y), k(0.5, 0.5, .out), k(0.95, 0.15), k(1.1, 0, .out), k(2.05, 0), k(2.18, -0.08, .out), k(2.5, -0.08), k(2.62, 0, .out)),
                CendiTrack(\.headFollow, k(0.9, 0.6), k(1.0, 0.2), k(1.6, 0.2), k(1.95, 0.75), k(2.6, 0.75), k(2.9, 0.6)),
                CendiTrack(\.headPitch, k(1.15, 0), k(1.32, 0.12), k(1.55, 0)),
                CendiTrack(\.lidL, k(1.72, 0), k(1.8, 1, .out), k(1.94, 0)),
                CendiTrack(\.lidR, k(1.73, 0), k(1.81, 1, .out), k(1.96, 0)),
                CendiTrack(\.browL, k(1.95, 0.1), k(2.15, 0.3), k(2.7, 0.14)),
                CendiTrack(\.browR, k(1.95, 0.14), k(2.15, 0.46), k(2.7, 0.5)),
                CendiTrack(\.smile, k(1.4, 0.3), k(1.7, 0.5), k(2.6, 0.32)),
                // Then lifts the serum in the other mitten, a small show-and-tell.
                CendiTrack(\.armLAngle, k(1.85, armRest), k(2.2, 66, .back), k(2.85, 68), k(3.2, armRest)),
                CendiTrack(\.armLReach, k(1.85, reachRest), k(2.2, 0.86, .back), k(2.85, 0.86), k(3.2, reachRest)),
                CendiTrack(\.handL, k(2.1, 0), k(2.3, 10, .out), k(2.85, 8), k(3.2, 0))
            ]
        case .sleep:
            // Signature move: hugs the pillow up, rests a cheek on it and dozes (the hat
            // tip lands a beat after the head), Zzzs drift up, then one eye opens to talk.
            settle = .reassurance
            duration = 5.9
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.42, down.x), k(0.52, -0.62, .out), k(1.0, -0.4), k(1.3, -0.3), k(3.7, -0.3), k(3.8, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.42, down.y), k(0.52, 0.32, .out), k(1.0, 0.1), k(1.3, 0.15), k(3.7, 0.15), k(3.8, 0, .out)),
                // Short reach so the pillow lands against the left cheek, not out at arm's length.
                CendiTrack(\.armLAngle, k(0.6, armRest), k(1.3, 62), k(4.9, 64), k(5.5, armRest)),
                CendiTrack(\.armLReach, k(0.6, reachRest), k(1.3, 0.55), k(4.9, 0.56), k(5.5, reachRest)),
                CendiTrack(\.headRoll, k(1.0, 0), k(1.6, -16), k(4.4, -16), k(5.4, -7)),
                CendiTrack(\.lean, k(1.0, 0), k(1.6, -5), k(4.6, -5), k(5.4, 0)),
                CendiTrack(\.lidL, k(1.2, 0), k(1.6, 1), k(4.3, 1), k(4.7, 0.12)),
                CendiTrack(\.lidR, k(1.25, 0), k(1.65, 1), k(3.65, 1), k(3.85, 0.22, .out), k(4.7, 0.15)),
                CendiTrack(\.browR, k(3.65, 0.08), k(3.85, 0.4, .out), k(4.6, 0.2)),
                CendiTrack(\.smile, k(1.2, 0.38), k(1.7, 0.46), k(3.7, 0.42), k(4.0, 0.5)),
                CendiTrack(\.cheek, k(1.2, 0.2), k(1.7, 0.55), k(4.4, 0.4)),
                CendiTrack(\.zzz, k(1.8, 0), k(2.1, 1), k(3.55, 1), k(3.85, 0)),
                CendiTrack(\.squash, k(1.6, 1), k(2.6, 0.985), k(3.6, 1))
            ]
        case .chat:
            // The mentor: leans in to listen, hand to chin, weighing your question.
            settle = .thoughtfulness
            duration = 3.0
            tracks = [
                CendiTrack(\.chinHand, k(0.7, 0), k(1.2, 1, .out), k(2.5, 1), k(2.95, 0)),
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.5, down.x), k(0.6, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.5, down.y), k(0.6, 0.04, .out)),
                CendiTrack(\.headPitch, k(0.6, 0), k(1.0, 0.16), k(1.9, 0.12), k(2.1, 0.22), k(2.4, 0.08)),
                CendiTrack(\.headRoll, k(0.6, 0), k(1.1, 7), k(2.4, 6)),
                CendiTrack(\.hop, k(0.6, 0), k(1.0, 0.02), k(2.4, 0.015)),
                CendiTrack(\.armLAngle, k(0.6, armRest), k(1.1, 148)),
                CendiTrack(\.armRAngle, k(0.6, armRest), k(1.1, 146)),
                CendiTrack(\.browR, k(0.7, 0.14), k(1.0, 0.42), k(2.2, 0.3)),
                CendiTrack(\.browWorry, k(0.7, 0), k(1.0, 0.15), k(2.2, 0.05)),
                CendiTrack(\.smile, k(0.7, 0.38), k(1.1, 0.5))
            ]
        case .peptide:
            // Opens the notebook, checks it, turns it toward you.
            duration = 4.2
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.45, down.x), k(0.55, 0.6, .out), k(1.5, 0.5), k(1.62, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.45, down.y), k(0.55, 0.42, .out), k(1.5, 0.3), k(1.62, 0, .out)),
                CendiTrack(\.armRAngle, k(0.6, armRest), k(1.05, 112, .back), k(1.7, 100), k(3.6, 102), k(4.1, armRest)),
                CendiTrack(\.armRReach, k(0.6, reachRest), k(1.05, 0.9, .back), k(3.6, 0.9), k(4.1, reachRest)),
                CendiTrack(\.propTurn, k(1.05, 0), k(1.45, 1), k(3.5, 1), k(3.9, 0)),
                CendiTrack(\.handR, k(1.4, 0), k(1.75, -10), k(3.5, -8), k(3.9, 0)),
                CendiTrack(\.browL, k(0.9, 0.08), k(1.1, 0.3), k(1.7, 0.36), k(2.6, 0.18)),
                CendiTrack(\.browR, k(0.9, 0.14), k(1.1, 0.06), k(1.7, 0.4), k(2.6, 0.2)),
                CendiTrack(\.smile, k(1.6, 0.38), k(1.9, 0.56))
            ]
        case .style:
            // Holds two swatches by his jacket, eyes going from one to the other.
            settle = .curiosity
            duration = 4.2
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.5, down.x), k(1.0, down.x), k(1.1, -0.7, .out), k(1.55, -0.7), k(1.65, 0.7, .out), k(2.1, 0.7), k(2.22, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.5, down.y), k(1.0, down.y), k(1.1, 0.34, .out), k(2.1, 0.34), k(2.22, 0, .out)),
                CendiTrack(\.armLAngle, k(0.5, armRest), k(0.95, 122, .back), k(1.15, 108), k(1.5, 122), k(3.6, 122), k(4.1, armRest)),
                CendiTrack(\.armRAngle, k(0.55, armRest), k(1.0, 122, .back), k(1.7, 108), k(2.05, 122), k(3.6, 122), k(4.1, armRest)),
                CendiTrack(\.armLReach, k(0.5, reachRest), k(0.95, 0.86), k(3.6, 0.86), k(4.1, reachRest)),
                CendiTrack(\.armRReach, k(0.55, reachRest), k(1.0, 0.86), k(3.6, 0.86), k(4.1, reachRest)),
                CendiTrack(\.headRoll, k(1.1, 0), k(1.4, -4), k(1.7, 4), k(2.3, 2)),
                CendiTrack(\.mouthSkew, k(1.1, 0.08), k(1.4, -0.25), k(1.75, 0.28), k(2.3, 0.15)),
                CendiTrack(\.browL, k(2.2, 0.1), k(2.35, 0.34), k(3.0, 0.2)),
                CendiTrack(\.browR, k(2.2, 0.14), k(2.35, 0.48), k(3.0, 0.4))
            ]
        case .fitness:
            // Signature move: grabs the dumbbell, two quick curls, then a double-biceps
            // flex with a sparkle and a proud grin. Effort shows: knitted brows, a bead of sweat.
            settle = .proud
            duration = 4.2
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.42, down.x), k(0.52, 0.55, .out), k(1.85, 0.5), k(1.97, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.42, down.y), k(0.52, 0.2, .out), k(1.85, 0.1), k(1.97, 0, .out)),
                CendiTrack(\.armRAngle, k(0.5, armRest), k(0.85, 128, .out), k(1.1, 58, .back), k(1.35, 120), k(1.6, 58, .back), k(1.85, 110), k(2.2, 64, .back), k(3.3, 62), k(3.8, armRest)),
                CendiTrack(\.armRReach, k(0.5, reachRest), k(0.85, 0.82), k(1.1, 0.7), k(1.35, 0.82), k(1.6, 0.7), k(1.85, 0.8), k(3.3, 0.8), k(3.8, reachRest)),
                CendiTrack(\.propTurn, k(0.85, 0), k(1.1, 1), k(1.35, 0), k(1.6, 1), k(1.85, 0)),
                CendiTrack(\.armLAngle, k(1.8, armRest), k(2.2, 64, .back), k(3.3, 62), k(3.8, armRest)),
                CendiTrack(\.armLReach, k(1.8, reachRest), k(2.2, 0.8, .back), k(3.3, 0.8), k(3.8, reachRest)),
                CendiTrack(\.handL, k(2.0, 0), k(2.3, -30, .back), k(3.3, -28), k(3.7, 0)),
                CendiTrack(\.handR, k(2.0, 0), k(2.3, -30, .back), k(3.3, -28), k(3.7, 0)),
                CendiTrack(\.squash, k(1.05, 1), k(1.15, 0.95), k(1.3, 1), k(1.55, 1), k(1.65, 0.95), k(1.8, 1), k(1.95, 0.92, .in), k(2.25, 1.06, .back), k(3.2, 1.04), k(3.6, 1)),
                CendiTrack(\.hop, k(1.95, 0), k(2.2, -0.03, .out), k(3.2, -0.01), k(3.6, 0)),
                CendiTrack(\.browL, k(0.9, 0.08), k(1.1, -0.1), k(1.9, -0.1), k(2.3, 0.24)),
                CendiTrack(\.browR, k(0.9, 0.14), k(1.1, -0.06), k(1.9, -0.06), k(2.3, 0.34)),
                CendiTrack(\.browWorry, k(0.9, 0), k(1.1, -0.4), k(1.9, -0.4), k(2.3, 0)),
                CendiTrack(\.squintL, k(1.0, 0.1), k(1.1, 0.4), k(1.9, 0.4), k(2.3, 0.36)),
                CendiTrack(\.squintR, k(1.0, 0.1), k(1.1, 0.42), k(1.9, 0.42), k(2.3, 0.42)),
                CendiTrack(\.smile, k(1.0, 0.4), k(1.9, 0.4), k(2.3, 0.9)),
                CendiTrack(\.mouthSkew, k(1.0, 0.08), k(1.1, 0.34), k(2.3, 0.2)),
                CendiTrack(\.sparkle, k(2.1, 0), k(2.35, 0.7), k(3.2, 0)),
                CendiTrack(\.sweat, k(1.2, 0), k(1.5, 0.9), k(2.8, 0.9))
            ]
        case .voice:
            // Raises the mic, then turns it toward you. Only a prop: no recording here.
            duration = 4.2
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.42, down.x), k(0.52, 0.55, .out), k(1.0, 0.4), k(1.4, 0.4), k(1.52, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.42, down.y), k(0.52, 0.45, .out), k(1.0, -0.12), k(1.4, -0.12), k(1.52, 0, .out)),
                CendiTrack(\.armRAngle, k(0.55, armRest), k(1.0, 42, .back), k(1.3, 44), k(1.75, 96), k(3.6, 98), k(4.1, armRest)),
                CendiTrack(\.armRReach, k(0.55, reachRest), k(1.0, 0.82), k(1.3, 0.82), k(1.75, 1.0), k(3.6, 0.98), k(4.1, reachRest)),
                CendiTrack(\.propTurn, k(1.3, 0), k(1.75, 1), k(3.6, 1), k(4.0, 0)),
                CendiTrack(\.lean, k(1.3, 0), k(1.75, 3), k(3.0, 2), k(3.6, 0)),
                CendiTrack(\.browL, k(1.45, 0.08), k(1.65, 0.34), k(2.6, 0.2)),
                CendiTrack(\.browR, k(1.45, 0.14), k(1.65, 0.4), k(2.6, 0.26)),
                CendiTrack(\.smile, k(1.5, 0.38), k(1.8, 0.62))
            ]
        case .doctor:
            // Checks the clipboard, looks up at you, then a slow reassuring nod.
            settle = .reassurance
            duration = 3.8
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.45, down.x), k(0.55, 0.55, .out), k(1.4, 0.5), k(1.52, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.45, down.y), k(0.55, 0.45, .out), k(1.4, 0.4), k(1.52, 0, .out)),
                CendiTrack(\.armRAngle, k(0.6, armRest), k(1.0, 108, .back), k(1.6, 100), k(3.2, 100), k(3.7, armRest)),
                CendiTrack(\.armRReach, k(0.6, reachRest), k(1.0, 0.88, .back), k(3.2, 0.88), k(3.7, reachRest)),
                CendiTrack(\.propTurn, k(1.0, 0), k(1.4, 1), k(3.1, 1), k(3.5, 0)),
                CendiTrack(\.headPitch, k(1.6, 0), k(1.9, 0.12, .out), k(2.2, 0.02), k(2.5, 0.1, .out), k(2.8, 0)),
                CendiTrack(\.browWorry, k(1.5, 0), k(1.8, 0.2), k(2.8, 0.12)),
                CendiTrack(\.smile, k(1.5, 0.36), k(1.9, 0.56))
            ]
        case .feedback:
            // Looks down like he's taking something in, nods slowly twice, settles to listen.
            settle = .listening
            duration = 2.6
            tracks = [
                CendiTrack(\.gazeX, k(0.05, down.x, .out), k(0.5, down.x), k(0.6, 0, .out)),
                CendiTrack(\.gazeY, k(0.05, down.y, .out), k(0.5, down.y), k(0.6, 0.18, .out), k(2.2, 0.12)),
                CendiTrack(\.headPitch, k(0.6, 0), k(0.95, 0.14, .out), k(1.25, 0.02), k(1.6, 0.14, .out), k(1.9, 0.04)),
                CendiTrack(\.browL, k(0.7, 0.08), k(1.0, 0.2), k(2.2, 0.12)),
                CendiTrack(\.smile, k(0.7, 0.2), k(1.2, 0.3))
            ]
        }
        return CendiPerformance(name: "role.\(outfit.rawValue)", duration: duration, settle: settle, tracks: merge(opener + tracks))
    }

    /// Where each role's signature pose peaks: the moment `strike` starts from.
    static func strikeAt(_ outfit: CendiOutfit) -> Double {
        switch outfit {
        case .water: 1.45
        case .nutrition: 1.6
        case .skin: 1.5
        case .sleep: 2.15
        case .chat: 1.3
        case .peptide: 1.6
        case .style: 1.2
        case .voice: 1.75
        case .fitness: 2.35
        case .feedback: 1.6
        case .doctor: 1.6
        case .none: 0
        }
    }

    static func strike(_ outfit: CendiOutfit) -> CendiPerformance {
        let full = role(outfit)
        let t0 = strikeAt(outfit)
        var from = full.pose(at: t0, start: CendiExpression.happiness.pose)
        // Untracked after the cut, so these ease back to rest: a landing squash and a sparkle.
        from.squash = 0.9
        from.sparkle = 0.6
        let tracks = full.tracks.compactMap { track -> CendiTrack? in
            let keys = track.keys.filter { $0.t > t0 }.map { CendiKey(t: $0.t - t0, v: $0.v, ease: $0.ease) }
            // A track with no keys left would hold its start value forever; untracked, it blends to the settle pose.
            return keys.isEmpty ? nil : CendiTrack(track.path, keys: keys)
        }
        return CendiPerformance(name: "strike.\(outfit.rawValue)", duration: max(full.duration - t0, 0.6), settle: full.settle, from: from, tracks: tracks)
    }

    /// Joins tracks for the same channel (authored in separate passes) into one, in time order.
    private static func merge(_ tracks: [CendiTrack]) -> [CendiTrack] {
        var order: [WritableKeyPath<CendiRigPose, CGFloat>] = []
        var keys: [WritableKeyPath<CendiRigPose, CGFloat>: [CendiKey]] = [:]
        for track in tracks {
            if keys[track.path] == nil { order.append(track.path) }
            keys[track.path, default: []].append(contentsOf: track.keys)
        }
        return order.map { path in
            CendiTrack(path, keys: keys[path, default: []].sorted { $0.t < $1.t })
        }
    }
}

extension CendiTrack {
    init(_ path: WritableKeyPath<CendiRigPose, CGFloat>, keys: [CendiKey]) {
        self.path = path
        self.keys = keys
    }
}

/// Shared clock for the first-open glow-up, so the scan beam, the skin and Cendi's
/// eyes line up. Times are seconds from the start of `CendiAct.glowUp`.
enum CendiGlowUp {
    static let scanStart = 2.3
    static let scanEnd = 4.1
    static let jawStart = 4.2
    static let jawEnd = 5.1
    static let cheerAt = 5.3
    static let duration = 7.2

    /// Slumped, worried, a small frown, looking down and away.
    static let glumPose: CendiRigPose = {
        var p = CendiExpression.attention.pose
        p.gazeX = -0.2
        p.gazeY = 0.36
        p.headFollow = 0.3
        p.browWorry = 0.75
        p.lidL = 0.3
        p.lidR = 0.36
        p.smile = -0.26
        p.mouthSkew = -0.24
        p.cheek = 0
        p.headPitch = 0.16
        p.headRoll = -5
        p.squash = 0.96
        return p
    }()

    /// How far the beam has swept down the head, 0…1.
    static func scanProgress(at t: Double) -> CGFloat {
        CGFloat(CendiEase.smooth.apply(min(max((t - scanStart) / (scanEnd - scanStart), 0), 1)))
    }

    /// The beam clears acne at its own depth; the chin then tightens and the jaw sets.
    static func look(at t: Double) -> CendiLook {
        let jaw = CGFloat(CendiEase.smooth.apply(min(max((t - jawStart) / (jawEnd - jawStart), 0), 1)))
        return CendiLook(acne: 1 - scanProgress(at: t), doubleChin: 1 - jaw, jawline: jaw)
    }
}
