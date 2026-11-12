//
//  CendiExpressiveActs.swift
//  AIscend
//
//  Cendi's everyday gestures on the rig: facepalm, shrug, mitten pump, nods,
//  gasp, laugh, flex, glasses push, yawn, peek-in, jump and bounce-back.
//  Played through `CendiAct`, so they blend from wherever Cendi is, settle into
//  a resting expression and show only that expression under Reduce Motion.
//  Same rules as the other acts: eyes lead, head follows, body last; a still
//  moment before and after; squash stays within 0.84–1.1.
//

import CoreGraphics

extension CendiPerformance {
    private static let armRest = CendiRigPose.armRest
    private static let reachRest = CendiRigPose.reachRest

    /// Keys from `start`, one every `step` seconds: for laughs and trembles.
    private static func pulses(_ start: Double, step: Double, _ values: [CGFloat]) -> [CendiKey] {
        values.enumerated().map { k(start + step * Double($0.offset), $0.element) }
    }

    /// "Oh no": the front mitten comes up over the eyes, the head drops into it,
    /// a bead of sweat, then one eye peeks out with a sheepish grin.
    static let facepalm = CendiPerformance(
        name: "facepalm",
        duration: 2.6,
        settle: .sheepish,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out), k(0.25, -0.2, .out), k(1.7, -0.2), k(1.85, 0.1, .out)),
            CendiTrack(\.gazeY, k(0.05, 0.3, .out), k(1.7, 0.35), k(1.85, 0.1, .out)),
            // Eyes shut as the hand lands; the right one peeks out first.
            CendiTrack(\.lidL, k(0.3, 0), k(0.5, 1), k(1.85, 1), k(2.05, 0.2)),
            CendiTrack(\.lidR, k(0.32, 0), k(0.52, 1), k(1.55, 1), k(1.7, 0.1, .out)),
            CendiTrack(\.faceHandCover, k(0, 1), k(1.95, 1)),
            CendiTrack(\.faceHandR, k(0.15, 0), k(0.5, 1, .out), k(1.5, 1), k(1.95, 0)),
            CendiTrack(\.armRAngle, k(0.1, armRest)),
            CendiTrack(\.armRReach, k(0.1, reachRest)),
            // The head drops into the hand with a small bump.
            CendiTrack(\.headPitch, k(0.35, 0), k(0.55, 0.26, .out), k(0.62, 0.22), k(1.5, 0.24), k(1.9, 0.08)),
            CendiTrack(\.headRoll, k(0.35, 0), k(0.6, -4), k(1.6, -6)),
            CendiTrack(\.squash, k(0.45, 1), k(0.55, 0.95), k(0.75, 1)),
            CendiTrack(\.browWorry, k(0.3, 0), k(0.6, 0.45)),
            CendiTrack(\.smile, k(0.3, 0.38), k(0.6, 0.05), k(1.6, 0.08), k(2.0, 0.32)),
            CendiTrack(\.mouthSkew, k(0.3, 0.08), k(0.6, -0.34)),
            CendiTrack(\.sweat, k(0.7, 0), k(1.0, 1)),
            CendiTrack(\.cheek, k(1.6, 0.2), k(2.0, 0.8))
        ]
    )

    /// "Who knows?": brows up (one higher), shoulders up, both palms out, mouth pulled to one side.
    static let shrug = CendiPerformance(
        name: "shrug",
        duration: 1.9,
        settle: .attention,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.browL, k(0.1, 0.08), k(0.3, 0.5, .out), k(1.2, 0.44), k(1.6, 0.12)),
            CendiTrack(\.browR, k(0.1, 0.14), k(0.32, 0.12), k(1.6, 0.14)),
            CendiTrack(\.browWorry, k(0.1, 0), k(0.32, 0.25), k(1.4, 0.2)),
            CendiTrack(\.armLAngle, k(0.12, armRest), k(0.45, 112, .back), k(1.2, 116), k(1.6, armRest)),
            CendiTrack(\.armRAngle, k(0.14, armRest), k(0.47, 112, .back), k(1.2, 116), k(1.62, armRest)),
            CendiTrack(\.armLReach, k(0.12, reachRest), k(0.45, 0.82, .back), k(1.2, 0.8), k(1.6, reachRest)),
            CendiTrack(\.armRReach, k(0.14, reachRest), k(0.47, 0.82, .back), k(1.2, 0.8), k(1.62, reachRest)),
            CendiTrack(\.handL, k(0.2, 0), k(0.5, 16), k(1.2, 12), k(1.5, 0)),
            CendiTrack(\.handR, k(0.22, 0), k(0.52, 16), k(1.2, 12), k(1.52, 0)),
            // Shoulders up: a little taller, a little lift.
            CendiTrack(\.squash, k(0.1, 1), k(0.3, 1.05), k(1.1, 1.04), k(1.4, 1)),
            CendiTrack(\.hop, k(0.1, 0), k(0.3, -0.012), k(1.1, -0.01), k(1.4, 0)),
            CendiTrack(\.headRoll, k(0.15, 0), k(0.45, 9), k(1.2, 7), k(1.6, 0)),
            CendiTrack(\.smile, k(0.15, 0.38), k(0.4, 0.22), k(1.2, 0.24)),
            CendiTrack(\.mouthSkew, k(0.15, 0.08), k(0.4, -0.38), k(1.2, -0.3)),
            CendiTrack(\.lidL, k(0.4, 0), k(0.5, 0.18), k(1.2, 0.15))
        ]
    )

    /// The thumbs-up of a mitten: right fist pumps twice with a wink and a hop.
    static let mittenPump = CendiPerformance(
        name: "mittenPump",
        duration: 1.7,
        settle: .proud,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.armRAngle, k(0.1, armRest), k(0.4, 48, .back), k(0.6, 62), k(0.72, 40, .back), k(0.9, 58), k(1.02, 42, .back), k(1.3, 44), k(1.7, armRest)),
            CendiTrack(\.armRReach, k(0.1, reachRest), k(0.4, 0.92, .back), k(1.3, 0.9), k(1.7, reachRest)),
            CendiTrack(\.handR, k(0.35, 0), k(0.5, -14), k(1.3, -12), k(1.6, 0)),
            CendiTrack(\.hop, k(0.55, 0), k(0.68, -0.02, .out), k(0.85, 0), k(0.95, -0.02, .out), k(1.12, 0)),
            CendiTrack(\.squash, k(0.5, 1), k(0.6, 0.95), k(0.72, 1.03), k(0.9, 0.96), k(1.02, 1.03), k(1.2, 1)),
            // The wink lands on the first pump.
            CendiTrack(\.lidL, k(0.45, 0), k(0.55, 1, .out), k(0.95, 1), k(1.08, 0.16)),
            CendiTrack(\.squintL, k(0.45, 0), k(0.55, 0.5), k(1.1, 0.34)),
            CendiTrack(\.squintR, k(0.45, 0), k(0.6, 0.38)),
            CendiTrack(\.browR, k(0.35, 0.14), k(0.5, 0.4)),
            CendiTrack(\.smile, k(0.3, 0.4), k(0.55, 0.8)),
            CendiTrack(\.mouthSkew, k(0.3, 0.08), k(0.55, 0.3)),
            CendiTrack(\.cheek, k(0.4, 0.25), k(0.7, 0.7)),
            CendiTrack(\.sparkle, k(0.6, 0), k(0.75, 0.4), k(1.4, 0))
        ]
    )

    /// An eager "yes!": two quick nods with brows up and a growing smile.
    static let nodYes = CendiPerformance(
        name: "nodYes",
        duration: 1.3,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.browL, k(0.05, 0.08), k(0.18, 0.34, .out), k(1.0, 0.22)),
            CendiTrack(\.browR, k(0.06, 0.14), k(0.2, 0.4, .out), k(1.0, 0.28)),
            CendiTrack(\.headPitch, k(0.12, 0), k(0.3, 0.24), k(0.46, -0.06), k(0.64, 0.22), k(0.82, -0.04), k(1.0, 0)),
            CendiTrack(\.hop, k(0.12, 0), k(0.3, 0.012), k(0.46, -0.008), k(0.64, 0.012), k(0.82, 0)),
            CendiTrack(\.smile, k(0.1, 0.4), k(0.4, 0.8)),
            CendiTrack(\.mouthOpen, k(0.3, 0), k(0.5, 0.1)),
            CendiTrack(\.squintL, k(0.2, 0), k(0.5, 0.4)),
            CendiTrack(\.squintR, k(0.2, 0), k(0.5, 0.46)),
            CendiTrack(\.cheek, k(0.2, 0.25), k(0.5, 0.72))
        ]
    )

    /// A playful "nuh-uh": eyes shut, head shakes side to side and slows, a crooked smile.
    static let shakeNo = CendiPerformance(
        name: "shakeNo",
        duration: 1.4,
        settle: .attention,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.lidL, k(0.1, 0), k(0.22, 0.72), k(0.95, 0.7), k(1.1, 0)),
            CendiTrack(\.lidR, k(0.1, 0), k(0.24, 0.76), k(0.95, 0.74), k(1.12, 0)),
            CendiTrack(\.squintL, k(0.1, 0), k(0.25, 0.4), k(1.1, 0.1)),
            CendiTrack(\.squintR, k(0.1, 0), k(0.25, 0.42), k(1.1, 0.1)),
            CendiTrack(\.headYaw, k(0.15, 0), k(0.3, -0.34), k(0.48, 0.32), k(0.66, -0.26), k(0.84, 0.18), k(1.0, 0)),
            CendiTrack(\.headRoll, k(0.15, 0), k(0.3, -3), k(0.48, 3), k(0.66, -2), k(0.84, 1), k(1.0, 0)),
            CendiTrack(\.smile, k(0.1, 0.38), k(0.3, 0.5)),
            CendiTrack(\.mouthSkew, k(0.1, 0.08), k(0.3, -0.25), k(1.0, -0.1)),
            CendiTrack(\.browWorry, k(0.1, 0), k(0.3, 0.22), k(1.1, 0.05))
        ]
    )

    /// A happy gasp: eyes and brows snap up, mouth falls open, a startled lift with both hands up.
    static let gasp = CendiPerformance(
        name: "gasp",
        duration: 1.8,
        settle: .attention,
        tracks: [
            CendiTrack(\.gazeX, k(0.02, 0, .out)),
            CendiTrack(\.gazeY, k(0.02, -0.05, .out)),
            CendiTrack(\.eyeWide, k(0.04, 0), k(0.14, 0.7, .out), k(1.0, 0.55), k(1.5, 0.1)),
            CendiTrack(\.browL, k(0.02, 0.08), k(0.12, 0.62, .out), k(1.1, 0.5), k(1.5, 0.14)),
            CendiTrack(\.browR, k(0.02, 0.14), k(0.12, 0.7, .out), k(1.1, 0.56), k(1.5, 0.18)),
            CendiTrack(\.mouthOpen, k(0.08, 0), k(0.2, 0.8, .out), k(1.0, 0.62), k(1.4, 0.04)),
            CendiTrack(\.smile, k(0.06, 0.38), k(0.18, 0), k(1.1, 0.04), k(1.5, 0.36)),
            CendiTrack(\.squash, k(0, 1), k(0.06, 0.94, .in), k(0.18, 1.08, .back), k(0.5, 1.02), k(0.9, 1)),
            CendiTrack(\.hop, k(0.06, 0), k(0.18, -0.03, .out), k(0.5, 0)),
            CendiTrack(\.lean, k(0.06, 0), k(0.2, -4), k(1.0, -3), k(1.4, 0)),
            CendiTrack(\.armLAngle, k(0.08, armRest), k(0.28, 24, .back), k(1.0, 28), k(1.45, armRest)),
            CendiTrack(\.armRAngle, k(0.08, armRest), k(0.28, 24, .back), k(1.0, 28), k(1.45, armRest)),
            CendiTrack(\.armLReach, k(0.08, reachRest), k(0.28, 0.72, .back), k(1.0, 0.72), k(1.45, reachRest)),
            CendiTrack(\.armRReach, k(0.08, reachRest), k(0.28, 0.72, .back), k(1.0, 0.72), k(1.45, reachRest)),
            CendiTrack(\.handL, k(0.2, 0), k(0.32, 12), k(1.0, 8), k(1.4, 0)),
            CendiTrack(\.handR, k(0.2, 0), k(0.32, 12), k(1.0, 8), k(1.4, 0)),
            CendiTrack(\.cheek, k(0.1, 0.25), k(0.3, 0.1))
        ]
    )

    /// A real laugh: head back, eyes squeezed shut, a hand on the belly, the jaw and body
    /// bouncing in bursts that slow down.
    static let laugh = CendiPerformance(
        name: "laugh",
        duration: 2.4,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, -0.15, .out)),
            CendiTrack(\.squintL, k(0.1, 0), k(0.3, 0.9)),
            CendiTrack(\.squintR, k(0.08, 0), k(0.28, 0.94)),
            CendiTrack(\.lidL, k(0.1, 0), k(0.3, 0.45), k(1.9, 0.4)),
            CendiTrack(\.lidR, k(0.1, 0), k(0.3, 0.5), k(1.9, 0.44)),
            CendiTrack(\.smile, k(0.05, 0.4), k(0.25, 1)),
            CendiTrack(\.cheek, k(0.1, 0.25), k(0.35, 1)),
            CendiTrack(\.browL, k(0.1, 0.08), k(0.3, 0.34)),
            CendiTrack(\.browR, k(0.1, 0.14), k(0.3, 0.38)),
            CendiTrack(\.browWorry, k(0.1, 0), k(0.3, 0.22), k(1.9, 0.15)),
            CendiTrack(\.headPitch, k(0.1, 0), k(0.35, -0.2), k(1.9, -0.14)),
            CendiTrack(\.mouthOpen, keys: [k(0.15, 0)] + pulses(0.3, step: 0.14, [0.48, 0.22, 0.5, 0.24, 0.46, 0.22, 0.42, 0.2, 0.36, 0.18, 0.3]) + [k(1.9, 0.14)]),
            CendiTrack(\.squash, keys: [k(0.1, 1)] + pulses(0.3, step: 0.14, [0.95, 1.02, 0.95, 1.02, 0.96, 1.02, 0.97, 1.01]) + [k(1.5, 1)]),
            CendiTrack(\.headRoll, k(0.2, 0), k(0.5, 5), k(0.9, -3), k(1.3, 4), k(1.8, 2)),
            CendiTrack(\.faceHandLift, k(0, 0)),
            CendiTrack(\.faceHandR, k(0.2, 0), k(0.55, 1), k(1.7, 1), k(2.1, 0)),
            CendiTrack(\.armRAngle, k(0.15, armRest)),
            CendiTrack(\.armRReach, k(0.15, reachRest)),
            CendiTrack(\.sparkle, k(0.4, 0), k(0.6, 0.3), k(1.5, 0))
        ]
    )

    /// Fitness: crouch, both arms snap up into a double-biceps flex, a strained tremble
    /// with knitted brows, then a proud grin.
    static let flex = CendiPerformance(
        name: "flex",
        duration: 2.6,
        settle: .proud,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            CendiTrack(\.squash, k(0, 1), k(0.25, 0.92, .in), k(0.55, 1.06, .back), k(1.6, 1.04), k(2.0, 1)),
            CendiTrack(\.hop, k(0.25, 0), k(0.5, -0.02, .out), k(1.6, -0.01), k(2.0, 0)),
            CendiTrack(\.armLAngle, k(0.15, armRest), k(0.55, 64, .back), k(1.7, 62), k(2.1, armRest)),
            CendiTrack(\.armRAngle, k(0.15, armRest), k(0.55, 64, .back), k(1.7, 62), k(2.1, armRest)),
            CendiTrack(\.armLReach, k(0.15, reachRest), k(0.55, 0.8, .back), k(1.7, 0.8), k(2.1, reachRest)),
            CendiTrack(\.armRReach, k(0.15, reachRest), k(0.55, 0.8, .back), k(1.7, 0.8), k(2.1, reachRest)),
            // Fists curl in toward the head: the biceps read.
            CendiTrack(\.handL, k(0.45, 0), k(0.7, -30, .back), k(1.7, -28), k(2.0, 0)),
            CendiTrack(\.handR, k(0.45, 0), k(0.7, -30, .back), k(1.7, -28), k(2.0, 0)),
            CendiTrack(\.bodyX, keys: [k(0.7, 0)] + pulses(0.76, step: 0.06, [0.006, -0.006, 0.006, -0.006, 0.005, -0.005, 0.004, -0.004, 0.003, -0.003]) + [k(1.4, 0)]),
            CendiTrack(\.browL, k(0.1, 0.08), k(0.4, -0.12), k(1.4, -0.1), k(1.7, 0.24)),
            CendiTrack(\.browR, k(0.1, 0.14), k(0.4, -0.06), k(1.4, -0.04), k(1.7, 0.34)),
            CendiTrack(\.browWorry, k(0.1, 0), k(0.4, -0.45), k(1.4, -0.4), k(1.7, 0)),
            CendiTrack(\.lidL, k(0.3, 0), k(0.5, 0.22), k(1.4, 0.2), k(1.6, 0.1)),
            CendiTrack(\.lidR, k(0.3, 0), k(0.5, 0.18), k(1.4, 0.16), k(1.6, 0.12)),
            CendiTrack(\.smile, k(0.2, 0.38), k(0.5, 0.22), k(1.4, 0.26), k(1.7, 0.8)),
            CendiTrack(\.mouthSkew, k(0.2, 0.08), k(0.5, 0.34), k(1.4, 0.3), k(1.7, 0.2)),
            CendiTrack(\.cheek, k(0.4, 0.3), k(0.8, 0.55), k(1.7, 0.7)),
            CendiTrack(\.sparkle, k(0.5, 0), k(0.7, 0.7), k(1.6, 0)),
            CendiTrack(\.sweat, k(0.8, 0), k(1.1, 0.9), k(1.8, 0.9)),
            CendiTrack(\.headPitch, k(0.4, 0), k(0.6, 0.06), k(1.5, 0.04), k(1.75, -0.12))
        ]
    )

    /// The nerd move: reading glasses fade on, slide down the nose while Cendi looks
    /// over them at you, a mitten pushes them back up with a glint.
    static let pushGlasses = CendiPerformance(
        name: "pushGlasses",
        duration: 2.3,
        settle: .nerdy,
        tracks: [
            CendiTrack(\.specs, k(0.3, 1)),
            CendiTrack(\.glassesSlip, k(0.3, 0), k(0.75, 1), k(1.05, 1), k(1.2, 0, .out)),
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.3, 0), k(0.45, -0.18, .out), k(1.1, -0.18), k(1.25, 0.12, .out)),
            CendiTrack(\.headPitch, k(0.35, 0), k(0.7, 0.14), k(1.1, 0.12), k(1.3, -0.04), k(1.6, 0.04)),
            CendiTrack(\.browL, k(0.4, 0.08), k(0.65, 0.42), k(1.2, 0.3)),
            CendiTrack(\.browR, k(0.4, 0.14), k(0.65, 0.3), k(1.2, 0.08)),
            CendiTrack(\.faceHandCover, k(0, 1), k(1.6, 1)),
            CendiTrack(\.faceHandR, k(0.7, 0), k(1.0, 1, .out), k(1.2, 1), k(1.6, 0)),
            CendiTrack(\.armRAngle, k(0.6, armRest)),
            CendiTrack(\.armRReach, k(0.6, reachRest)),
            CendiTrack(\.sparkle, k(1.15, 0), k(1.3, 0.5), k(1.8, 0)),
            CendiTrack(\.smile, k(1.1, 0.3), k(1.4, 0.5)),
            CendiTrack(\.mouthSkew, k(1.1, 0.08), k(1.4, 0.3)),
            CendiTrack(\.squash, k(1.15, 1), k(1.22, 0.97), k(1.4, 1))
        ]
    )

    /// A big tired yawn: arms stretch up, head back, mouth wide, lids heavy, then a
    /// little shake to wake up.
    static let yawn = CendiPerformance(
        name: "yawn",
        duration: 2.8,
        settle: .attention,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.1, 0), k(0.3, -0.3), k(1.6, -0.3), k(1.8, 0, .out)),
            CendiTrack(\.armLAngle, k(0.2, armRest), k(0.7, 18), k(1.5, 14), k(2.0, armRest)),
            CendiTrack(\.armRAngle, k(0.25, armRest), k(0.75, 20), k(1.5, 16), k(2.05, armRest)),
            CendiTrack(\.armLReach, k(0.2, reachRest), k(0.7, 1), k(1.5, 1), k(2.0, reachRest)),
            CendiTrack(\.armRReach, k(0.25, reachRest), k(0.75, 1), k(1.5, 1), k(2.05, reachRest)),
            CendiTrack(\.squash, k(0.2, 1), k(0.8, 1.07), k(1.5, 1.06), k(1.85, 0.95), k(2.2, 1)),
            CendiTrack(\.headPitch, k(0.2, 0), k(0.7, -0.22), k(1.5, -0.18), k(1.9, 0.06), k(2.3, 0)),
            CendiTrack(\.mouthOpen, k(0.3, 0), k(0.8, 0.56), k(1.4, 0.5), k(1.65, 0.04)),
            CendiTrack(\.smile, k(0.3, 0.38), k(0.7, -0.12), k(1.45, -0.1), k(1.8, 0.3)),
            CendiTrack(\.lidL, k(0.3, 0), k(0.7, 0.85), k(1.5, 0.9), k(1.75, 0.3), k(1.95, 0.95, .out), k(2.1, 0.1)),
            CendiTrack(\.lidR, k(0.32, 0), k(0.72, 0.88), k(1.5, 0.92), k(1.77, 0.34), k(1.97, 0.95, .out), k(2.12, 0.12)),
            CendiTrack(\.browWorry, k(0.3, 0), k(0.7, 0.35), k(1.6, 0.1)),
            CendiTrack(\.browL, k(0.3, 0.08), k(0.7, 0.3)),
            CendiTrack(\.browR, k(0.3, 0.14), k(0.7, 0.36)),
            CendiTrack(\.headRoll, k(1.6, 0), k(1.85, -4), k(2.05, 3), k(2.3, 0))
        ]
    )

    /// Leaning in from the right edge, eyes find you, a blink, then a hop into place and a smile.
    static let peekIn = CendiPerformance(
        name: "peekIn",
        duration: 2.8,
        settle: .happiness,
        from: {
            var p = CendiExpression.attention.pose
            p.bodyX = 0.75
            p.lean = -12
            p.headRoll = -10
            p.gazeX = -0.5
            p.headFollow = 0.4
            p.eyeWide = 0.1
            p.smile = 0.2
            return p
        }(),
        tracks: [
            CendiTrack(\.bodyX, k(0.3, 0.75), k(0.7, 0.5, .out), k(1.5, 0.5), k(1.95, 0, .back)),
            CendiTrack(\.lean, k(0.3, -12), k(0.7, -14), k(1.5, -14), k(1.95, 3), k(2.3, 0)),
            CendiTrack(\.headRoll, k(0.6, -10), k(1.0, -14), k(1.5, -12), k(1.95, 0)),
            CendiTrack(\.gazeX, k(0.7, -0.5), k(0.82, -0.05, .out)),
            CendiTrack(\.gazeY, k(0.7, 0), k(0.82, 0.02, .out)),
            CendiTrack(\.headFollow, k(0.8, 0.4), k(1.6, 0.6)),
            CendiTrack(\.lidL, k(1.0, 0), k(1.08, 1, .out), k(1.2, 0)),
            CendiTrack(\.lidR, k(1.02, 0), k(1.1, 1, .out), k(1.22, 0)),
            CendiTrack(\.eyeWide, k(0.8, 0.1), k(0.92, 0.36, .out), k(1.5, 0.2), k(2.1, 0)),
            CendiTrack(\.browL, k(0.8, 0.08), k(0.95, 0.44, .out), k(1.8, 0.24)),
            CendiTrack(\.browR, k(0.8, 0.14), k(0.95, 0.5, .out), k(1.8, 0.3)),
            CendiTrack(\.smile, k(0.9, 0.2), k(1.3, 0.5), k(2.0, 0.84)),
            CendiTrack(\.mouthSkew, k(0.9, 0), k(1.3, 0.3), k(2.0, 0.1)),
            CendiTrack(\.hop, k(1.5, 0), k(1.75, -0.06, .out), k(1.95, 0, .in)),
            CendiTrack(\.squash, k(1.45, 1), k(1.55, 0.92, .in), k(1.75, 1.05), k(1.95, 0.9), k(2.15, 1.02), k(2.4, 1)),
            CendiTrack(\.cheek, k(1.3, 0.2), k(2.0, 0.72)),
            CendiTrack(\.squintL, k(1.9, 0), k(2.2, 0.4)),
            CendiTrack(\.squintR, k(1.9, 0), k(2.2, 0.46))
        ]
    )

    /// The big one: a deep crouch, a jump with both arms up and a wiggle in the air,
    /// a squashy landing, sparkles everywhere.
    static let jumpCelebrate = CendiPerformance(
        name: "jumpCelebrate",
        duration: 2.4,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, -0.2, .out), k(1.3, -0.2), k(1.5, 0)),
            CendiTrack(\.squash, k(0, 1), k(0.28, 0.85, .in), k(0.42, 1.09, .out), k(0.75, 1.02), k(0.92, 0.86, .in), k(1.08, 1.05, .back), k(1.35, 1)),
            CendiTrack(\.hop, k(0.28, 0), k(0.62, -0.2, .out), k(0.92, 0, .in), k(1.08, -0.02), k(1.25, 0)),
            CendiTrack(\.lean, k(0.3, 0), k(0.55, -6), k(0.8, 6), k(1.05, -2), k(1.3, 0)),
            CendiTrack(\.armLAngle, k(0.25, armRest), k(0.5, 22, .back), k(1.1, 30), k(1.5, armRest)),
            CendiTrack(\.armRAngle, k(0.25, armRest), k(0.5, 22, .back), k(1.1, 30), k(1.5, armRest)),
            CendiTrack(\.armLReach, k(0.25, reachRest), k(0.5, 1, .back), k(1.1, 0.96), k(1.5, reachRest)),
            CendiTrack(\.armRReach, k(0.25, reachRest), k(0.5, 1, .back), k(1.1, 0.96), k(1.5, reachRest)),
            CendiTrack(\.handL, k(0.55, 0), k(0.7, 14), k(0.85, -12), k(1.0, 8), k(1.15, 0)),
            CendiTrack(\.handR, k(0.55, 0), k(0.7, -14), k(0.85, 12), k(1.0, -8), k(1.15, 0)),
            CendiTrack(\.squintL, k(0.3, 0), k(0.5, 0.8), k(1.4, 0.5)),
            CendiTrack(\.squintR, k(0.3, 0), k(0.48, 0.86), k(1.4, 0.55)),
            CendiTrack(\.smile, k(0.2, 0.4), k(0.45, 1)),
            CendiTrack(\.mouthOpen, k(0.3, 0), k(0.5, 0.42), k(1.3, 0.16)),
            CendiTrack(\.cheek, k(0.3, 0.25), k(0.55, 0.95), k(1.5, 0.75)),
            CendiTrack(\.browL, k(0.3, 0.08), k(0.5, 0.44)),
            CendiTrack(\.browR, k(0.3, 0.14), k(0.5, 0.5)),
            CendiTrack(\.sparkle, k(0.4, 0), k(0.6, 1), k(1.6, 0)),
            CendiTrack(\.headPitch, k(0.3, 0), k(0.55, -0.16), k(1.4, -0.08))
        ]
    )

    /// For a missed day or a reset: a short slump (eyes down, worried brows, arms
    /// hanging, a sigh), then a breath in, chin up and a bounce into "let's go".
    /// Never stays sad: it always lands on `.determined`.
    static let bounceBack = CendiPerformance(
        name: "bounceBack",
        duration: 3.2,
        settle: .determined,
        tracks: [
            CendiTrack(\.gazeX, k(0.1, 0), k(0.4, -0.25), k(1.3, -0.2), k(1.45, 0, .out)),
            CendiTrack(\.gazeY, k(0.1, 0), k(0.4, 0.55), k(1.3, 0.5), k(1.45, -0.15, .out), k(2.0, 0)),
            CendiTrack(\.squash, k(0.1, 1), k(0.6, 0.9), k(1.35, 0.9), k(1.7, 1.06, .back), k(2.0, 0.94), k(2.3, 1.03), k(2.6, 1)),
            CendiTrack(\.hop, k(0.1, 0), k(0.6, 0.02), k(1.35, 0.02), k(1.95, -0.06, .out), k(2.2, 0, .in)),
            CendiTrack(\.headPitch, k(0.1, 0), k(0.6, 0.28), k(1.35, 0.26), k(1.6, -0.12), k(2.2, 0.04)),
            CendiTrack(\.headRoll, k(0.3, 0), k(0.7, -6), k(1.35, -5), k(1.7, 2), k(2.2, 0)),
            CendiTrack(\.lidL, k(0.2, 0), k(0.6, 0.36), k(1.3, 0.4), k(1.45, 0)),
            CendiTrack(\.lidR, k(0.2, 0), k(0.6, 0.4), k(1.3, 0.44), k(1.45, 0)),
            CendiTrack(\.browWorry, k(0.1, 0), k(0.5, 0.5), k(1.35, 0.46), k(1.6, -0.35)),
            CendiTrack(\.browL, k(0.1, 0.08), k(0.5, 0.1), k(1.4, 0.1), k(1.6, -0.08)),
            CendiTrack(\.browR, k(0.1, 0.14), k(0.5, 0.12), k(1.4, 0.12), k(1.6, -0.02)),
            CendiTrack(\.smile, k(0.1, 0.38), k(0.6, -0.08), k(1.35, -0.06), k(1.7, 0.5), k(2.2, 0.4)),
            CendiTrack(\.mouthSkew, k(0.4, 0.08), k(0.8, -0.15), k(1.6, 0.3)),
            CendiTrack(\.mouthOpen, k(0.6, 0), k(0.8, 0.08), k(1.1, 0)),
            CendiTrack(\.armLAngle, k(0.1, armRest), k(0.6, 170), k(1.35, 170), k(1.65, armRest)),
            CendiTrack(\.armRAngle, k(0.1, armRest), k(0.6, 170), k(1.35, 170), k(1.65, armRest)),
            CendiTrack(\.armLReach, k(0.1, reachRest), k(0.6, 0.6), k(1.35, 0.6), k(1.65, reachRest)),
            CendiTrack(\.armRReach, k(0.1, reachRest), k(0.6, 0.6), k(1.35, 0.6), k(1.65, reachRest)),
            CendiTrack(\.sparkle, k(1.6, 0), k(1.9, 0.45), k(2.5, 0)),
            CendiTrack(\.cheek, k(1.5, 0.2), k(1.9, 0.4))
        ]
    )
}
