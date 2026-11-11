//
//  CendiJourneyActs.swift
//  AIscend
//
//  Rig acts for the onboarding chapter breaks and the post-sign-in tour.
//  Played through `CendiAct.journey(_:)`, so they blend, settle and respect
//  Reduce Motion exactly like the built-in acts. Same rules: eyes lead, head
//  follows, body last; squash stays within 0.84–1.1.
//

import CoreGraphics

enum CendiJourneyAct: String, Equatable, CaseIterable {
    /// Hearing your name: a delighted double-take, hand to chest, warm tilt.
    case heardName
    /// Taking your goals in: looks up to think, hand at chin, two quick nods, "got it" hand.
    case takingNotes
    /// Reading your face: narrowed eyes scan left and right, then an impressed brow pop.
    case studyFace
    /// The chapter ring fills: a squash-and-hop with a one-arm pump.
    case chapterCheer
    /// Shows the side-profile pose: turns to the side, left hand "like this", chin level, back to you.
    case sideTurn

    var performance: CendiPerformance {
        switch self {
        case .heardName: .heardName
        case .takingNotes: .takingNotes
        case .studyFace: .studyFace
        case .chapterCheer: .chapterCheer
        case .sideTurn: .sideTurn
        }
    }
}

extension CendiPerformance {
    private static let armRest = CendiRigPose.armRest
    private static let reachRest = CendiRigPose.reachRest

    static let heardName = CendiPerformance(
        name: "journey.heardName",
        duration: 2.1,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, 0, .out)),
            // The double-take: eyes pop, brows jump (right one higher), chin lifts.
            CendiTrack(\.eyeWide, k(0.1, 0), k(0.24, 0.38, .out), k(0.9, 0.08), k(1.6, 0)),
            CendiTrack(\.browL, k(0.08, 0.1), k(0.26, 0.48, .out), k(1.4, 0.26)),
            CendiTrack(\.browR, k(0.06, 0.14), k(0.24, 0.56, .out), k(1.4, 0.3)),
            CendiTrack(\.headPitch, k(0.1, 0), k(0.28, -0.14, .out), k(0.62, 0.05), k(0.92, 0)),
            CendiTrack(\.squash, k(0.0, 1), k(0.12, 0.94, .in), k(0.32, 1.05, .back), k(0.62, 1)),
            CendiTrack(\.hop, k(0.12, 0), k(0.32, -0.035, .out), k(0.62, 0)),
            CendiTrack(\.sparkle, k(0.25, 0), k(0.5, 0.35), k(1.3, 0)),
            // Then it lands: hand to chest, head tilts, a slow happy blink.
            CendiTrack(\.faceHandLift, k(0, 0)),
            CendiTrack(\.faceHandR, k(0.55, 0), k(0.95, 1), k(1.55, 1), k(1.95, 0)),
            CendiTrack(\.armRAngle, k(0.5, armRest)),
            CendiTrack(\.armRReach, k(0.5, reachRest)),
            CendiTrack(\.headRoll, k(0.6, 0), k(1.1, -6), k(1.9, -4)),
            CendiTrack(\.lidL, k(1.1, 0), k(1.24, 0.82), k(1.46, 0.08)),
            CendiTrack(\.lidR, k(1.12, 0), k(1.26, 0.85), k(1.5, 0.1)),
            CendiTrack(\.smile, k(0.1, 0.38), k(0.35, 0.64), k(1.0, 0.9)),
            CendiTrack(\.mouthOpen, k(0.12, 0), k(0.3, 0.2, .out), k(1.0, 0.08)),
            CendiTrack(\.mouthSkew, k(0.3, 0.08), k(0.7, 0.24), k(1.5, 0.1)),
            CendiTrack(\.cheek, k(0.3, 0.25), k(1.0, 0.8)),
            CendiTrack(\.squintL, k(0.5, 0), k(1.05, 0.48)),
            CendiTrack(\.squintR, k(0.45, 0), k(1.0, 0.54))
        ]
    )

    static let takingNotes = CendiPerformance(
        name: "journey.takingNotes",
        duration: 2.4,
        settle: .happiness,
        tracks: [
            // Eyes go up and left to think; the head follows less than the eyes.
            CendiTrack(\.gazeX, k(0.1, 0), k(0.26, -0.5, .out), k(1.0, -0.56), k(1.14, 0, .out)),
            CendiTrack(\.gazeY, k(0.1, 0), k(0.26, -0.55, .out), k(1.0, -0.5), k(1.14, 0, .out)),
            CendiTrack(\.headFollow, k(0.1, 0.6), k(0.4, 0.44), k(1.0, 0.44), k(1.3, 0.6)),
            CendiTrack(\.chinHand, k(0.22, 0), k(0.6, 1), k(1.05, 1), k(1.45, 0)),
            CendiTrack(\.headRoll, k(0.25, 0), k(0.7, -4), k(1.1, -3), k(1.5, 1)),
            CendiTrack(\.browL, k(0.12, 0.08), k(0.4, 0.4), k(1.1, 0.36), k(1.25, 0.42, .out), k(2.0, 0.26)),
            CendiTrack(\.browR, k(0.12, 0.14), k(0.4, 0.04), k(1.1, 0.04), k(1.24, 0.46, .out), k(2.0, 0.3)),
            CendiTrack(\.mouthSkew, k(0.15, 0.08), k(0.45, -0.32), k(1.05, -0.3), k(1.35, 0.22), k(2.0, 0.1)),
            CendiTrack(\.smile, k(0.15, 0.38), k(0.45, 0.2), k(1.1, 0.22), k(1.4, 0.7), k(2.0, 0.86)),
            // "Got it": eyes widen as the idea lands, two quick nods.
            CendiTrack(\.eyeWide, k(1.12, 0), k(1.22, 0.22, .out), k(1.8, 0.04)),
            CendiTrack(\.headPitch, k(1.15, 0), k(1.3, 0.2), k(1.45, -0.02), k(1.6, 0.15), k(1.78, 0)),
            CendiTrack(\.squash, k(1.15, 1), k(1.3, 0.97), k(1.45, 1.01), k(1.6, 0.98), k(1.8, 1)),
            // The right mitten comes up, wrist flicks once: noted.
            CendiTrack(\.armRAngle, k(1.35, armRest), k(1.7, 66, .back), k(1.95, 70), k(2.3, armRest)),
            CendiTrack(\.armRReach, k(1.35, reachRest), k(1.7, 0.9, .back), k(2.3, reachRest)),
            CendiTrack(\.handR, k(1.6, 0), k(1.78, -12), k(1.95, 6), k(2.15, 0)),
            CendiTrack(\.cheek, k(1.35, 0.22), k(1.9, 0.7)),
            CendiTrack(\.squintL, k(1.45, 0), k(1.95, 0.4)),
            CendiTrack(\.squintR, k(1.4, 0), k(1.9, 0.46))
        ]
    )

    static let studyFace = CendiPerformance(
        name: "journey.studyFace",
        duration: 2.5,
        settle: .happiness,
        tracks: [
            // Peering: chin down a touch, lids narrowed, one brow up.
            CendiTrack(\.headPitch, k(0.1, 0), k(0.4, 0.12), k(1.2, 0.1), k(1.4, -0.1, .out), k(1.9, -0.04)),
            CendiTrack(\.lidL, k(0.1, 0), k(0.4, 0.3), k(1.2, 0.28), k(1.32, 0, .out)),
            CendiTrack(\.lidR, k(0.1, 0), k(0.4, 0.26), k(1.2, 0.26), k(1.32, 0, .out)),
            CendiTrack(\.browL, k(0.1, 0.08), k(0.4, 0.02), k(1.2, 0.04), k(1.36, 0.46, .out), k(2.1, 0.26)),
            CendiTrack(\.browR, k(0.1, 0.14), k(0.4, 0.32), k(1.2, 0.3), k(1.34, 0.52, .out), k(2.1, 0.3)),
            // The eyes do the scanning, the head barely follows.
            CendiTrack(\.headFollow, k(0.1, 0.6), k(0.35, 0.3), k(1.2, 0.3), k(1.5, 0.6)),
            CendiTrack(\.gazeX, k(0.2, 0), k(0.45, -0.45, .out), k(0.7, -0.45), k(0.95, 0.45, .out), k(1.15, 0.45), k(1.3, 0, .out)),
            CendiTrack(\.gazeY, k(0.2, 0), k(0.45, 0.14, .out), k(1.15, 0.14), k(1.3, 0, .out)),
            CendiTrack(\.smile, k(0.1, 0.38), k(0.4, 0.26), k(1.25, 0.28), k(1.55, 0.7), k(2.1, 0.88)),
            CendiTrack(\.mouthSkew, k(0.1, 0.08), k(0.4, 0.26), k(1.25, 0.24), k(1.6, 0.1)),
            // Impressed: an "ooh", a little hop, a sparkle.
            CendiTrack(\.eyeWide, k(1.3, 0), k(1.42, 0.32, .out), k(2.1, 0.06)),
            CendiTrack(\.mouthOpen, k(1.3, 0), k(1.45, 0.2, .out), k(2.0, 0.08)),
            CendiTrack(\.squash, k(1.3, 1), k(1.4, 0.95, .in), k(1.6, 1.04, .back), k(1.9, 1)),
            CendiTrack(\.hop, k(1.4, 0), k(1.6, -0.03, .out), k(1.9, 0)),
            CendiTrack(\.sparkle, k(1.4, 0), k(1.6, 0.5), k(2.3, 0)),
            CendiTrack(\.cheek, k(1.45, 0.22), k(2.0, 0.76)),
            CendiTrack(\.squintL, k(1.5, 0), k(2.0, 0.42)),
            CendiTrack(\.squintR, k(1.45, 0), k(1.95, 0.48))
        ]
    )

    static let chapterCheer = CendiPerformance(
        name: "journey.chapterCheer",
        duration: 1.6,
        settle: .happiness,
        tracks: [
            CendiTrack(\.gazeX, k(0.05, 0, .out)),
            CendiTrack(\.gazeY, k(0.05, -0.1, .out), k(1.2, 0)),
            CendiTrack(\.squash, k(0.0, 1), k(0.1, 0.93, .in), k(0.28, 1.05, .back), k(0.55, 1)),
            CendiTrack(\.hop, k(0.1, 0), k(0.3, -0.04, .out), k(0.6, 0)),
            CendiTrack(\.lean, k(0.1, 0), k(0.3, -3), k(1.2, 0)),
            CendiTrack(\.armRAngle, k(0.08, armRest), k(0.3, 40, .back), k(0.5, 52), k(0.7, 40), k(1.3, armRest)),
            CendiTrack(\.armRReach, k(0.08, reachRest), k(0.3, 0.95, .back), k(0.9, 0.95), k(1.3, reachRest)),
            CendiTrack(\.handR, k(0.3, 0), k(0.48, -10), k(0.66, 8), k(0.85, 0)),
            CendiTrack(\.smile, k(0.05, 0.5), k(0.3, 0.95)),
            CendiTrack(\.mouthOpen, k(0.1, 0), k(0.3, 0.26), k(1.1, 0.12)),
            CendiTrack(\.squintL, k(0.1, 0.2), k(0.35, 0.6), k(1.3, 0.44)),
            CendiTrack(\.squintR, k(0.08, 0.24), k(0.32, 0.66), k(1.3, 0.48)),
            CendiTrack(\.cheek, k(0.15, 0.4), k(0.4, 0.86), k(1.3, 0.74)),
            CendiTrack(\.browL, k(0.1, 0.2), k(0.3, 0.38)),
            CendiTrack(\.browR, k(0.08, 0.24), k(0.28, 0.44)),
            CendiTrack(\.sparkle, k(0.2, 0), k(0.4, 0.55), k(1.2, 0))
        ]
    )

    static let sideTurn = CendiPerformance(
        name: "journey.sideTurn",
        duration: 2.7,
        settle: .attention,
        tracks: [
            // Turn to the side and hold it, chin level. Past ±0.8 the projected yaw breaks, so 0.72.
            CendiTrack(\.headFollow, k(0.1, 0.6), k(0.45, 0.95), k(1.9, 0.95), k(2.3, 0.6)),
            CendiTrack(\.gazeX, k(0.25, 0), k(0.75, 0.72), k(1.9, 0.72), k(2.15, 0, .out)),
            CendiTrack(\.gazeY, k(0.1, 0, .out)),
            CendiTrack(\.headRoll, k(0.1, 0), k(0.4, 0)),
            CendiTrack(\.headPitch, k(0.1, 0), k(0.4, 0), k(2.2, 0), k(2.38, 0.14), k(2.6, 0)),
            // Left mitten opens toward the turn: "like this".
            CendiTrack(\.armLAngle, k(0.3, armRest), k(0.75, 102, .back), k(1.85, 104), k(2.3, armRest)),
            CendiTrack(\.armLReach, k(0.3, reachRest), k(0.75, 0.9, .back), k(1.85, 0.88), k(2.3, reachRest)),
            CendiTrack(\.handL, k(0.4, 0), k(0.8, 14), k(1.85, 8), k(2.3, 0)),
            CendiTrack(\.browL, k(0.1, 0.08), k(0.5, 0.2), k(2.2, 0.24)),
            CendiTrack(\.browR, k(0.1, 0.14), k(0.5, 0.24), k(2.2, 0.3)),
            CendiTrack(\.smile, k(0.1, 0.38), k(0.6, 0.42), k(2.15, 0.46), k(2.45, 0.66)),
            CendiTrack(\.mouthSkew, k(2.15, 0.08), k(2.4, 0.22), k(2.7, 0.1)),
            CendiTrack(\.cheek, k(2.15, 0.22), k(2.5, 0.46))
        ]
    )
}
