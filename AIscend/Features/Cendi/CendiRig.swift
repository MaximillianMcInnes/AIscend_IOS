//
//  CendiRig.swift
//  AIscend
//
//  Cendi's facial rig. The mood-based AIscendMascot can only swap whole
//  expressions, moves both eyes as one, has no lids, brows or smile amount,
//  and can only "turn" by rotating the whole drawing. This rig drives every
//  part on its own:
//
//  - the head is a lit sphere; eyes, brows, cheeks and mouth are projected onto
//    it, so a head turn slides the features across the surface and foreshortens
//    them while the light stays put;
//  - the eyes look first (`gazeX/Y`), the head follows on its own a beat later
//    and the eyes recentre in the head as it catches up;
//  - each side has its own upper lid, lower lid (the cheek push of a smile) and
//    brow, so expressions can be uneven;
//  - the mouth is a continuous smile with skew and opening;
//  - both of Cendi's existing hands (CendiArm) have their own shoulder angle,
//    reach and wrist.
//
//  A performance is a set of keyframed channels that starts from wherever Cendi
//  is and ends on a resting expression, so moods blend instead of cutting.
//

import SwiftUI

/// Every animatable channel of the rig. Rest values are a calm, attentive face.
struct CendiRigPose: Equatable {
    // Body. `hop` and `bodyX` are fractions of Cendi's size; `lean` is degrees at the base.
    var bodyX: CGFloat = 0
    var hop: CGFloat = 0
    var lean: CGFloat = 0
    var squash: CGFloat = 1
    /// Where the eyes look in the world, -1...1. Negative x is screen-left, negative y is up.
    var gazeX: CGFloat = 0
    var gazeY: CGFloat = 0
    /// How far the head turns after the eyes (0 = eyes only, 1 = head points right at the gaze).
    var headFollow: CGFloat = 0.6
    /// Extra head turn on top of following, -1...1. Positive pitch is chin down.
    var headYaw: CGFloat = 0
    var headPitch: CGFloat = 0
    /// Head tilt in degrees. Positive tilts toward the right shoulder.
    var headRoll: CGFloat = 0
    // Face. L/R are screen-left/right.
    var lidL: CGFloat = 0
    var lidR: CGFloat = 0
    var squintL: CGFloat = 0
    var squintR: CGFloat = 0
    var browL: CGFloat = 0
    var browR: CGFloat = 0
    /// Inner brow ends up: empathy, "it's okay". Negative knits them for focus.
    var browWorry: CGFloat = 0
    var eyeWide: CGFloat = 0
    var smile: CGFloat = 0.3
    var mouthOpen: CGFloat = 0
    var mouthWidth: CGFloat = 1
    /// Positive lifts the right corner more than the left.
    var mouthSkew: CGFloat = 0
    var cheek: CGFloat = 0.2
    // Hands. Angle is degrees from straight up, mirrored per side; ~162 rests low at the side.
    var armLAngle: CGFloat = CendiRigPose.armRest
    var armRAngle: CGFloat = CendiRigPose.armRest
    var armLReach: CGFloat = CendiRigPose.reachRest
    var armRReach: CGFloat = CendiRigPose.reachRest
    /// Wrist turn in degrees, for the flick of a wave.
    var handL: CGFloat = 0
    var handR: CGFloat = 0
    var sparkle: CGFloat = 0
    /// 0 = left hand at the side, 1 = mitten resting under the chin (drawn in front of the face).
    var chinHand: CGFloat = 0
    /// The right mitten in front of the body: 0 = at the side, 1 = arrived at `faceHandLift`.
    var faceHandR: CGFloat = 0
    /// Where the front right mitten goes: 0 = chest, 1 = beside the right temple (placing glasses).
    var faceHandLift: CGFloat = 0
    /// 1 = the outfit's glasses are in the right hand, 0 = on the face.
    var glassesOff: CGFloat = 0
    /// A prop's own move: bottle toast, bowl tipped, notebook open, mic turned to you.
    var propTurn: CGFloat = 0
    /// Floating Zzzs.
    var zzz: CGFloat = 0
    /// Sends the front right mitten (`faceHandR`) to the middle of the face instead:
    /// over the eyes for a facepalm, at the bridge of the nose to push glasses up.
    var faceHandCover: CGFloat = 0
    /// Square reading glasses for a nerdy beat when the outfit has none; fades in with the value.
    var specs: CGFloat = 0
    /// Glasses sliding down the nose (0 = in place, 1 = slipped), pushed back up by a mitten.
    var glassesSlip: CGFloat = 0
    /// A bead of sweat at the right temple: effort (fitness) or an awkward moment (sheepish, facepalm).
    var sweat: CGFloat = 0

    static let armRest: CGFloat = 158
    static let reachRest: CGFloat = 0.66

    static let channels: [WritableKeyPath<CendiRigPose, CGFloat>] = [
        \.bodyX, \.hop, \.lean, \.squash, \.gazeX, \.gazeY, \.headFollow, \.headYaw, \.headPitch, \.headRoll,
        \.lidL, \.lidR, \.squintL, \.squintR, \.browL, \.browR, \.browWorry, \.eyeWide,
        \.smile, \.mouthOpen, \.mouthWidth, \.mouthSkew, \.cheek,
        \.armLAngle, \.armRAngle, \.armLReach, \.armRReach, \.handL, \.handR, \.sparkle, \.chinHand,
        \.faceHandR, \.faceHandLift, \.glassesOff, \.propTurn, \.zzz,
        \.faceHandCover, \.specs, \.glassesSlip, \.sweat
    ]
}

/// The resting moods a performance can settle into. Each is a little uneven on purpose.
enum CendiExpression: Equatable, CaseIterable {
    case attention
    case curiosity
    case reassurance
    case thoughtfulness
    case happiness
    /// Leaning in, head tilted, brows up, eyes on you: while the user types or talks.
    case listening
    /// Heavy lids, chin down, soft smile and drifting Zzzs: sleep coach and wind-down.
    case sleepy
    case asleep
    case confused
    /// Chin up, smiling eyes, a settled lopsided smile: you did the thing.
    case proud
    /// Knitted brows, lids a touch low, a set half-smile: "let's do this".
    case determined
    /// Eyes wide, brows up, a small open mouth. Not scared: "oh!".
    case surprised
    /// Deadpan, for playful moments only: half lids, flat mouth pulled to one side. Never at the user's result.
    case unimpressed
    /// Square reading glasses on, one brow up, eyes down at the notes, a pleased little smirk.
    case nerdy
    /// Eyes squeezed shut into smiles, head back, mouth open. Chuckles while idle.
    case laughing
    /// Worried brows, eyes down and away, blushing with a crooked smile and a bead of sweat: "oops".
    case sheepish
    /// Wide eyes, big open grin, brows high, bouncing on the spot.
    case excited

    var pose: CendiRigPose {
        var p = CendiRigPose()
        switch self {
        case .attention:
            p.smile = 0.38
            p.browL = 0.08
            p.browR = 0.14
            p.mouthSkew = 0.08
            p.cheek = 0.25
        case .curiosity:
            p.smile = 0.22
            p.browL = 0.12
            p.browR = 0.5
            p.eyeWide = 0.12
            p.mouthSkew = 0.25
            p.headRoll = 6
            p.gazeY = -0.1
        case .reassurance:
            p.smile = 0.5
            p.browWorry = 0.3
            p.browL = 0.12
            p.browR = 0.08
            p.squintL = 0.22
            p.squintR = 0.18
            p.lidL = 0.12
            p.lidR = 0.15
            p.cheek = 0.4
            p.headRoll = -5
            p.mouthSkew = -0.1
        case .thoughtfulness:
            p.chinHand = 1
            p.smile = 0.08
            p.mouthSkew = -0.4
            p.browL = 0.42
            p.browR = 0.02
            p.gazeX = 0.5
            p.gazeY = -0.6
            p.headFollow = 0.4
            p.headRoll = -4
            p.lidL = 0.08
            p.lidR = 0.12
        case .happiness:
            p.smile = 0.82
            p.mouthOpen = 0.08
            p.mouthSkew = 0.1
            p.squintL = 0.4
            p.squintR = 0.46
            p.cheek = 0.72
            p.browL = 0.24
            p.browR = 0.3
            p.headPitch = -0.08
        case .listening:
            p.lean = 3
            p.headRoll = 7
            p.headPitch = 0.05
            p.gazeX = -0.08
            p.headFollow = 0.3
            p.eyeWide = 0.14
            p.browL = 0.22
            p.browR = 0.3
            p.smile = 0.34
            p.mouthSkew = 0.12
            p.cheek = 0.3
        case .sleepy:
            p.lidL = 0.58
            p.lidR = 0.64
            p.browL = -0.08
            p.browR = -0.04
            p.browWorry = 0.12
            p.headRoll = 9
            p.headPitch = 0.16
            p.gazeY = 0.25
            p.smile = 0.24
            p.mouthSkew = -0.08
            p.cheek = 0.18
            p.squash = 0.985
            p.zzz = 1
        case .asleep:
            p.lidL = 1
            p.lidR = 1
            p.headRoll = 7
            p.headPitch = 0.18
            p.squash = 0.98
            p.smile = 0.18
            p.zzz = 1
        case .confused:
            p.headRoll = -6
            p.browL = 0.40
            p.browR = -0.04
            p.browWorry = 0.15
            p.smile = 0.12
            p.mouthSkew = -0.20
        case .proud:
            p.headPitch = -0.14
            p.lean = -2
            p.squash = 1.02
            p.lidL = 0.16
            p.lidR = 0.2
            p.squintL = 0.34
            p.squintR = 0.4
            p.browL = 0.18
            p.browR = 0.3
            p.smile = 0.72
            p.mouthSkew = 0.26
            p.cheek = 0.62
        case .determined:
            p.browL = -0.2
            p.browR = -0.14
            p.browWorry = -0.75
            p.lidL = 0.2
            p.lidR = 0.16
            p.squintL = 0.12
            p.squintR = 0.1
            p.headPitch = 0.08
            p.smile = 0.2
            p.mouthSkew = 0.3
            p.cheek = 0.2
            p.squash = 1.01
        case .surprised:
            p.eyeWide = 0.6
            p.browL = 0.58
            p.browR = 0.66
            p.smile = 0.04
            p.mouthOpen = 0.5
            p.headPitch = -0.06
            p.squash = 1.03
            p.lean = -2
        case .unimpressed:
            p.lidL = 0.46
            p.lidR = 0.4
            p.browL = -0.06
            p.browR = 0.22
            p.smile = 0.02
            p.mouthSkew = -0.34
            p.gazeX = 0.22
            p.headFollow = 0.2
            p.headRoll = -3
            p.cheek = 0.12
        case .nerdy:
            p.specs = 1
            p.browL = 0.34
            p.browR = 0.06
            p.browWorry = -0.14
            p.gazeY = 0.18
            p.headFollow = 0.3
            p.headPitch = 0.06
            p.lidL = 0.1
            p.lidR = 0.12
            p.smile = 0.32
            p.mouthSkew = 0.24
            p.cheek = 0.28
        case .laughing:
            p.squintL = 0.88
            p.squintR = 0.92
            p.lidL = 0.42
            p.lidR = 0.46
            p.browL = 0.3
            p.browR = 0.34
            p.browWorry = 0.2
            p.smile = 1
            p.mouthOpen = 0.36
            p.cheek = 0.95
            p.headPitch = -0.16
            p.headRoll = 5
        case .sheepish:
            p.browWorry = 0.42
            p.browL = 0.16
            p.browR = 0.08
            p.gazeX = -0.42
            p.gazeY = 0.34
            p.headFollow = 0.35
            p.headRoll = -7
            p.lidL = 0.12
            p.lidR = 0.16
            p.squintL = 0.2
            p.squintR = 0.16
            p.smile = 0.3
            p.mouthSkew = -0.32
            p.cheek = 0.85
            p.sweat = 1
        case .excited:
            p.eyeWide = 0.36
            p.browL = 0.42
            p.browR = 0.48
            p.smile = 0.92
            p.mouthOpen = 0.22
            p.mouthSkew = 0.06
            p.squintL = 0.18
            p.squintR = 0.22
            p.cheek = 0.82
            p.headPitch = -0.08
            p.squash = 1.02
        }
        return p
    }
}

// MARK: - Keyframes

enum CendiEase {
    /// Slow in, slow out: most body and face moves.
    case smooth
    /// Fast start, soft landing: eye saccades and snaps of attention.
    case out
    /// Slow start: anticipation.
    case `in`
    /// A small overshoot: arms popping up, a happy lift.
    case back

    func apply(_ u: Double) -> Double {
        let u = min(max(u, 0), 1)
        switch self {
        case .smooth: return u * u * (3 - 2 * u)
        case .out: return 1 - pow(1 - u, 3)
        case .in: return u * u * u
        case .back:
            let s = 1.6
            let v = u - 1
            return 1 + v * v * ((s + 1) * v + s)
        }
    }
}

struct CendiKey {
    let t: Double
    let v: CGFloat
    var ease: CendiEase = .smooth
}

/// Shorthand for authoring: `k(0.4, 0.8, .out)`.
func k(_ t: Double, _ v: CGFloat, _ ease: CendiEase = .smooth) -> CendiKey {
    CendiKey(t: t, v: v, ease: ease)
}

struct CendiTrack {
    let path: WritableKeyPath<CendiRigPose, CGFloat>
    let keys: [CendiKey]

    init(_ path: WritableKeyPath<CendiRigPose, CGFloat>, _ keys: CendiKey...) {
        self.path = path
        self.keys = keys
    }
}

/// One acted beat. Channels start from wherever Cendi is, follow their keys,
/// then ease into the `settle` expression. Untracked channels blend straight there.
struct CendiPerformance {
    let name: String
    let duration: Double
    var settle: CendiExpression = .attention
    /// Overrides the start pose, e.g. "looking away" before an entrance.
    var from: CendiRigPose?
    var tracks: [CendiTrack] = []
    /// How long untracked channels take to reach the settle pose.
    var blend: Double = 0.55
    /// Captions for prototypes: (start time, label).
    var beats: [(Double, String)] = []

    /// When the last channel lands on the settle pose; idle motion takes over from here.
    var settledAt: Double {
        tracks.map { ($0.keys.last?.t ?? 0) + Self.tail }.max().map { max($0, duration) } ?? duration
    }

    static let tail = 0.55

    func value(_ path: WritableKeyPath<CendiRigPose, CGFloat>, at t: Double, start: CendiRigPose) -> CGFloat {
        let target = settle.pose[keyPath: path]
        let origin = start[keyPath: path]
        guard let track = tracks.first(where: { $0.path == path }) else {
            return Self.interpolate([k(0, origin), k(min(blend, duration), target)], at: t)
        }
        var keys = [k(0, origin)] + track.keys
        if let last = track.keys.last {
            keys.append(k(last.t + Self.tail, target))
        }
        return Self.interpolate(keys, at: t)
    }

    func pose(at t: Double, start: CendiRigPose) -> CendiRigPose {
        var pose = start
        for path in CendiRigPose.channels {
            pose[keyPath: path] = value(path, at: t, start: start)
        }
        return pose
    }

    private static func interpolate(_ keys: [CendiKey], at t: Double) -> CGFloat {
        guard let first = keys.first else { return 0 }
        guard t > first.t else { return first.v }
        for index in 1..<keys.count {
            let a = keys[index - 1]
            let b = keys[index]
            guard t < b.t else { continue }
            let span = max(b.t - a.t, 0.0001)
            let u = b.ease.apply((t - a.t) / span)
            return a.v + (b.v - a.v) * CGFloat(u)
        }
        return keys.last?.v ?? first.v
    }
}

// MARK: - Resolving a frame

/// Everything the renderer needs for one frame, after head-follow, idle and blinks.
struct CendiRigFrame {
    var pose: CendiRigPose
    /// Eyes relative to the head, -1...1. Leads the head, then recentres.
    var eyeX: CGFloat
    var eyeY: CGFloat
    var breath: CGFloat
    var blink: CGFloat
    /// Degrees a floppy hat tip trails the head tilt, so it settles a beat after the head.
    var hatSwing: CGFloat = 0
    /// Skin and jaw, set by the view (not an acted channel), so acts and settles never reset it.
    var look = CendiLook()
}

/// Appearance for the first-open glow-up: acne, a soft double chin and a defined jaw.
/// Each is 0…1; `acne` clears its spots top to bottom as it falls, so a scan beam can lead it.
struct CendiLook: Equatable {
    var acne: CGFloat = 0
    var doubleChin: CGFloat = 0
    var jawline: CGFloat = 0
    /// The person's chosen focus areas, marked on Cendi's own face (rings round the eyes,
    /// a midline for symmetry…) so their goals show up on him, not only as chips.
    var focus: [CendiFocusMark] = []
    /// Tired, puffy under-eyes (the "Here's how you do it" demo), 0…1.
    var eyeBags: CGFloat = 0

    /// Spots as (longitude, latitude, size) on the head sphere.
    static let acneSpots: [(lon: Double, lat: Double, size: CGFloat)] = [
        (-0.18, -0.62, 0.9), (0.24, -0.58, 0.75), (0.05, -0.5, 0.6),
        (-0.62, 0.02, 1), (0.6, 0.05, 0.85), (-0.5, 0.12, 0.7),
        (0.7, 0.16, 0.65), (-0.68, 0.22, 0.8), (0.48, 0.24, 0.95),
        (-0.24, 0.44, 0.7), (0.3, 0.46, 0.6)
    ]

    /// How far down the head (0 = top, 1 = bottom) a spot at `lat` sits.
    static func depth(ofLatitude lat: Double) -> CGFloat {
        CGFloat((sin(lat) + 1) / 2)
    }

    /// 1 = spot there, 0 = cleared. `1 - acne` is how far down the head the clearing has
    /// swept, so a beam drawn at that depth wipes each spot as it passes.
    static func spotVisibility(lat: Double, acne: CGFloat) -> CGFloat {
        let swept = 1 - acne
        return 1 - min(max((swept - depth(ofLatitude: lat)) / 0.08, 0), 1)
    }
}

/// Where a focus area sits on Cendi's face. Mirrors `AnalysisGoal`.
enum CendiFocusMark: Hashable, CaseIterable {
    case eyes, symmetry, jaw, skin, hair, overall

    init(_ goal: AnalysisGoal) {
        switch goal {
        case .eyes: self = .eyes
        case .symmetry: self = .symmetry
        case .jawline: self = .jaw
        case .skin: self = .skin
        case .hair: self = .hair
        case .overallAttractiveness: self = .overall
        }
    }

    /// Marks for goal names as the screens show them ("Eyes", "Overall attractiveness"…),
    /// in their order. Anything that isn't a focus area (e.g. "30 min a day") is ignored.
    static func marks(forTitles titles: [String]) -> [CendiFocusMark] {
        var marks: [CendiFocusMark] = []
        for title in titles {
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let goal = AnalysisGoal.allCases.first(where: {
                $0.title.caseInsensitiveCompare(name) == .orderedSame || $0.shortTitle.caseInsensitiveCompare(name) == .orderedSame
            }) else { continue }
            let mark = CendiFocusMark(goal)
            if !marks.contains(mark) { marks.append(mark) }
        }
        return marks
    }
}

/// A playing performance plus where it started. Pure, so frames can be sampled
/// at any time (live, frozen contact sheets, tests).
struct CendiRigPlayback {
    var performance: CendiPerformance
    var startTime: Double
    var start: CendiRigPose

    static func resting(_ expression: CendiExpression, at time: Double) -> CendiRigPlayback {
        CendiRigPlayback(
            performance: CendiPerformance(name: "rest", duration: 0, settle: expression),
            startTime: time,
            start: expression.pose
        )
    }

    /// Idle motion fades in once the performance has landed, and is 0 while it acts.
    func idleWeight(at time: Double) -> CGFloat {
        let local = time - startTime - performance.settledAt
        guard local > 0 else { return 0 }
        return CGFloat(CendiEase.smooth.apply(local / 0.9))
    }

    /// The acted pose plus idle glances, without breathing or blinks.
    func basePose(at time: Double, gaze: CendiGazeTarget? = nil) -> CendiRigPose {
        var pose = performance.pose(at: time - startTime, start: start)
        let weight = idleWeight(at: time)
        if weight > 0, performance.settle != .asleep {
            // Calmer glances while thinking or focused, so the gaze stays where it is.
            let range: CGFloat = switch performance.settle {
            case .thoughtfulness: 0.35
            case .determined, .nerdy, .unimpressed: 0.4
            default: 1
            }
            pose.gazeX += weight * range * AIscendMascot.irregularHold(time: time, unit: 2.4, seed: 23, restChance: 0.55) * 0.5
            pose.gazeY += weight * range * AIscendMascot.irregularHold(time: time, unit: 2.4, seed: 31, restChance: 0.65) * 0.22
            pose.headRoll += weight * AIscendMascot.irregularHold(time: time, unit: 3.3, seed: 41, restChance: 0.6) * 2.4
            pose.smile += weight * AIscendMascot.irregularHold(time: time, unit: 4.1, seed: 47, restChance: 0.6) * 0.05
            Self.addMoodIdle(&pose, settle: performance.settle, time: time, weight: weight)
            Self.addIdleBeat(&pose, settle: performance.settle, time: time, weight: weight)
            gaze?.apply(to: &pose, at: time, weight: weight)
        }
        return pose
    }

    func frame(at time: Double, animated: Bool, gaze: CendiGazeTarget? = nil) -> CendiRigFrame {
        let pose = basePose(at: time, gaze: gaze)
        guard animated else {
            // Settled state of the head-follow below: head turned toward the gaze, eyes the rest of the way.
            var still = pose
            still.headYaw = min(max(pose.headYaw + pose.gazeX * pose.headFollow, -1), 1)
            still.headPitch = min(max(pose.headPitch + pose.gazeY * pose.headFollow * 0.6, -1), 1)
            return CendiRigFrame(pose: still, eyeX: pose.gazeX * (1 - pose.headFollow), eyeY: pose.gazeY * (1 - pose.headFollow * 0.6), breath: 0, blink: 0)
        }
        // The head follows the eyes: a short moving average of where they looked,
        // a little in the past, so it starts late and moves more slowly.
        var yaw: CGFloat = 0
        var pitch: CGFloat = 0
        let samples = 6
        for index in 1...samples {
            let past = basePose(at: time - 0.05 * Double(index), gaze: gaze)
            yaw += past.gazeX * past.headFollow
            pitch += past.gazeY * past.headFollow * 0.6
        }
        yaw /= CGFloat(samples)
        pitch /= CGFloat(samples)

        // A hat tip lags the head tilt and lean by ~0.3s, then catches up.
        var lagged: CGFloat = 0
        for index in 1...5 {
            let past = basePose(at: time - 0.11 * Double(index))
            lagged += past.headRoll + past.lean
        }
        let hatSwing = lagged / 5 - (pose.headRoll + pose.lean)

        var resolved = pose
        resolved.headYaw = min(max(pose.headYaw + yaw, -1), 1)
        resolved.headPitch = min(max(pose.headPitch + pitch, -1), 1)
        return CendiRigFrame(
            pose: resolved,
            eyeX: min(max(pose.gazeX - yaw, -1), 1),
            eyeY: min(max(pose.gazeY - pitch, -1), 1),
            breath: CGFloat(sin(time * 2 * .pi / 3.9)),
            blink: CGFloat(Self.blink(at: time)),
            hatSwing: hatSwing
        )
    }

    /// A resting mood's own small loop: a laugh keeps chuckling, excitement bounces on the spot.
    static func addMoodIdle(_ pose: inout CendiRigPose, settle: CendiExpression, time t: Double, weight w: CGFloat) {
        switch settle {
        case .laughing:
            // Chuckles come in bursts with quiet gaps between them.
            let burst = max(0, sin(t * 2 * .pi / 3.1))
            let shake = CGFloat(abs(sin(t * 2 * .pi * 2.6)) * burst)
            pose.mouthOpen += w * 0.12 * shake
            pose.squash -= w * 0.015 * shake
            pose.headPitch -= w * 0.03 * shake
        case .excited:
            pose.hop -= w * 0.012 * CGFloat(max(0, sin(t * 2 * .pi / 0.85)))
        case .sheepish:
            // Shifts weight from side to side.
            pose.lean += w * 2.2 * CGFloat(sin(t * 2 * .pi / 3.4))
        default:
            break
        }
    }

    /// One small unscripted beat every so often while idle: a look around, a content
    /// sigh, a fidget or a "hm!" brow flick. Picked per 7 s slot from stable noise, so it
    /// needs no timers, never overlaps another beat and looks the same in every frame sample.
    enum IdleBeat: CaseIterable { case lookAround, sigh, fidget, browFlick }

    static let idleBeatSlot = 7.0
    static let idleBeatLength = 2.2

    /// The beat playing at `time` and how far into it (0...1), or nil between beats.
    static func idleBeat(at time: Double, settle: CendiExpression) -> (beat: IdleBeat, progress: Double)? {
        // A sleeping or chin-on-hand Cendi stays put; the sleep coach only ever sighs.
        if settle == .thoughtfulness { return nil }
        let index = Int(floor(time / idleBeatSlot))
        guard AIscendMascot.noise(index, seed: 61) < 0.5 else { return nil }
        let start = 2 + 2.4 * AIscendMascot.noise(index, seed: 63)
        let progress = (time - Double(index) * idleBeatSlot - start) / idleBeatLength
        guard progress > 0, progress < 1 else { return nil }
        if settle == .sleepy { return (.sigh, progress) }
        let pick = Int(AIscendMascot.noise(index, seed: 67) * Double(IdleBeat.allCases.count))
        return (IdleBeat.allCases[min(pick, IdleBeat.allCases.count - 1)], progress)
    }

    static func addIdleBeat(_ pose: inout CendiRigPose, settle: CendiExpression, time: Double, weight w: CGFloat) {
        guard let hit = idleBeat(at: time, settle: settle) else { return }
        let u = hit.progress
        /// 0 → 1 → 0 across `a...d`, ramping over `a...b` and `c...d`.
        func hold(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> CGFloat {
            if u <= a || u >= d { return 0 }
            if u < b { return CGFloat(CendiEase.out.apply((u - a) / (b - a))) }
            if u <= c { return 1 }
            return CGFloat(1 - CendiEase.smooth.apply((u - c) / (d - c)))
        }
        switch hit.beat {
        case .lookAround:
            // Eyes dart left, hold, dart right, hold, back to you; the head follows on its own.
            pose.gazeX += w * (-0.7 * hold(0, 0.06, 0.4, 0.46) + 0.7 * hold(0.46, 0.52, 0.86, 0.92))
            pose.gazeY += w * -0.12 * hold(0, 0.06, 0.86, 0.92)
            pose.browR += w * 0.14 * hold(0.05, 0.15, 0.8, 0.95)
        case .sigh:
            // A content breath: in (taller), out (softer, lids drop a little), never sad.
            let inhale = hold(0, 0.3, 0.34, 0.6)
            let exhale = hold(0.36, 0.62, 0.7, 1)
            pose.squash += w * (0.03 * inhale - 0.03 * exhale)
            pose.headPitch += w * (-0.05 * inhale + 0.07 * exhale)
            pose.lidL += w * 0.26 * exhale
            pose.lidR += w * 0.28 * exhale
            pose.mouthOpen += w * 0.07 * hold(0.38, 0.5, 0.62, 0.8)
            pose.browWorry += w * 0.1 * exhale
        case .fidget:
            // A little wrist wiggle and a weight shift.
            let on = hold(0, 0.15, 0.8, 1)
            pose.handR += w * 9 * CGFloat(sin(u * 2 * .pi * 3)) * on
            pose.armRAngle -= w * 10 * on
            pose.lean += w * 2.5 * CGFloat(sin(u * .pi))
            pose.bodyX += w * 0.008 * CGFloat(sin(u * .pi))
        case .browFlick:
            // "Hm!": brows pop twice, a small grin, a tiny hop.
            let flicks = CGFloat(max(0, sin(u * 2 * .pi * 2))) * hold(0, 0.05, 0.55, 0.6)
            pose.browL += w * 0.22 * flicks
            pose.browR += w * 0.26 * flicks
            pose.smile += w * 0.12 * hold(0.1, 0.25, 0.7, 0.95)
            pose.hop -= w * 0.008 * flicks
        }
    }

    /// Uneven blinks every ~2.5–6s, sometimes doubled.
    static func blink(at time: Double) -> Double {
        let unit = 1.35
        let index = Int(floor(time / unit))
        let phase = time - Double(index) * unit
        guard AIscendMascot.noise(index, seed: 3) < 0.34 else { return 0 }
        func pulse(_ start: Double) -> Double {
            let t = (phase - start) / 0.17
            guard t > 0, t < 1 else { return 0 }
            return sin(t * .pi)
        }
        let isDouble = AIscendMascot.noise(index, seed: 5) < 0.16
        return max(pulse(0.9), isDouble ? pulse(0.6) : 0)
    }
}

// MARK: - Drawing

enum CendiRigRenderer {
    // A deeper purple than the flat mascot, lit from the upper left, with a lilac
    // rim so the silhouette holds against the #100822 canvas.
    // Brief palette: rich purple body, soft violet highlights, plum contours.
    static let bodyLight = Color(hex: "A17ADD")
    static let bodyMid = Color(hex: "6435A5")
    static let bodyDark = Color(hex: "38204F")
    static let contour = Color(hex: "2A1640")
    static let rim = Color(hex: "D2BEFF")
    static let blush = Color(red: 1.0, green: 0.5, blue: 0.78)

    static func draw(_ frame: CendiRigFrame, in context: inout GraphicsContext, canvas: CGSize, size: CGFloat, showsHalo: Bool, time: Double, outfit: CendiOutfit = .none) {
        let p = frame.pose
        let radius = size * 0.44
        let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let base = CGPoint(x: center.x, y: center.y + radius)

        // Breathing and squash, anchored at the base so it never reads as a bounce.
        var body = context
        body.translateBy(x: base.x, y: base.y)
        let squashX = (1 + (1 - p.squash) * 0.8) * (1 - 0.006 * frame.breath)
        body.scaleBy(x: squashX, y: p.squash * (1 + 0.012 * frame.breath))
        body.translateBy(x: -base.x, y: -base.y)

        if showsHalo {
            drawHalo(in: &body, center: center, radius: radius, time: time, boost: p.sparkle)
        }
        drawHead(in: &body, center: center, radius: radius, yaw: p.headYaw)
        if frame.look != CendiLook() {
            drawLook(frame, in: &body, center: center, radius: radius, size: size, time: time)
        }
        if outfit != .none {
            drawGarment(outfit, frame, in: &body, center: center, radius: radius, size: size)
        }
        drawFace(frame, in: &body, center: center, radius: radius, size: size)
        if !frame.look.focus.isEmpty {
            drawFocus(frame, in: &body, center: center, radius: radius, size: size, time: time)
        }
        if p.specs > 0.01, outfit.glasses == nil {
            // Reading glasses for a nerdy beat, faded in so they never pop.
            var specs = body
            specs.opacity = Double(min(p.specs, 1))
            specs.translateBy(x: center.x, y: center.y)
            specs.rotate(by: .degrees(Double(p.headRoll)))
            specs.translateBy(x: -center.x, y: -center.y)
            let project = Projector(center: center, radius: radius, yaw: Double(p.headYaw) * 0.8, pitch: Double(p.headPitch) * 0.42)
            drawGlasses(.square, in: &specs, project: project, size: size, slip: p.glassesSlip)
        }
        if p.sweat > 0.01 {
            drawSweat(frame, in: &body, center: center, radius: radius, size: size, time: time)
        }
        if outfit != .none {
            drawHeadwear(outfit, frame, in: &body, center: center, radius: radius, size: size, time: time)
        }
        if p.sparkle > 0.01 {
            drawSparkles(in: &body, center: center, radius: radius, size: size, amount: p.sparkle, time: time)
        }
    }

    private static func drawHalo(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, time: Double, boost: CGFloat) {
        let tint = AIscendTheme.Colors.accentGlow
        let pulse = 0.5 + 0.5 * sin(time * 2.1)
        let glow = radius * (1.3 + 0.12 * boost)
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glow, y: center.y - glow, width: glow * 2, height: glow * 2)),
            with: .radialGradient(
                Gradient(colors: [tint.opacity(0.16 + 0.05 * pulse + 0.2 * Double(boost)), tint.opacity(0.04), .clear]),
                center: center, startRadius: radius * 0.6, endRadius: glow
            )
        )
        // The slowly orbiting "ascend" spark, kept from the original face.
        let angle = Angle.radians(time * 0.9)
        var ring = Path()
        ring.addArc(center: center, radius: radius * 1.12, startAngle: angle, endAngle: angle + .degrees(70), clockwise: false)
        var blur = context
        blur.addFilter(.blur(radius: radius * 0.05))
        blur.stroke(ring, with: .color(tint.opacity(0.55)), style: StrokeStyle(lineWidth: radius * 0.05, lineCap: .round))
        context.stroke(ring, with: .color(Color.white.opacity(0.6)), style: StrokeStyle(lineWidth: radius * 0.02, lineCap: .round))
    }

    private static func drawHead(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, yaw: CGFloat) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let head = Path(ellipseIn: rect)
        let light = CGPoint(x: center.x - radius * 0.34, y: center.y - radius * 0.44)
        context.fill(head, with: .radialGradient(
            Gradient(stops: [
                .init(color: bodyLight, location: 0),
                .init(color: bodyMid, location: 0.5),
                .init(color: bodyDark, location: 1)
            ]),
            center: light, startRadius: 0, endRadius: radius * 1.6
        ))

        context.drawLayer { layer in
            layer.clip(to: head)
            // The face plane: a soft lift that turns with the head while the light stays put.
            let faceX = center.x + radius * sin(yaw * 0.8) * 0.78
            var plane = layer
            plane.addFilter(.blur(radius: radius * 0.22))
            plane.fill(
                Path(ellipseIn: CGRect(x: faceX - radius * 0.62, y: center.y - radius * 0.55, width: radius * 1.24, height: radius * 1.2)),
                with: .color(Color.white.opacity(0.1))
            )
            // Bounce light along the lower right edge.
            var bounce = layer
            bounce.addFilter(.blur(radius: radius * 0.09))
            bounce.stroke(head, with: .linearGradient(
                Gradient(colors: [.clear, .clear, rim.opacity(0.75)]),
                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            ), lineWidth: radius * 0.2)
            // Matte form shadow under the face (no gloss): the underside turns away from the key light.
            var under = layer
            under.addFilter(.blur(radius: radius * 0.18))
            under.fill(
                Path(ellipseIn: CGRect(x: center.x - radius * 0.9, y: center.y + radius * 0.55, width: radius * 1.8, height: radius * 0.9)),
                with: .color(contour.opacity(0.55))
            )
        }
        // Rim: soft on the lit side, brighter on the shadow side so the silhouette reads on dark purple.
        context.stroke(head, with: .linearGradient(
            Gradient(colors: [bodyLight.opacity(0.35), rim.opacity(0.08), rim.opacity(0.7)]),
            startPoint: CGPoint(x: rect.minX, y: rect.minY),
            endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
        ), lineWidth: max(1, radius * 0.032))
    }

    /// Projects a point on the head sphere (longitude, latitude in radians; 0,0 is the
    /// middle of the face) after the head turn. Returns the point and the foreshortening.
    struct Projector {
        let center: CGPoint
        let radius: CGFloat
        let yaw: Double
        let pitch: Double

        func callAsFunction(_ lon: Double, _ lat: Double) -> (point: CGPoint, fx: CGFloat, fy: CGFloat) {
            let a = lon + yaw
            let b = lat + pitch
            return (
                CGPoint(x: center.x + radius * CGFloat(sin(a) * cos(b)), y: center.y + radius * CGFloat(sin(b))),
                CGFloat(max(cos(a), 0.08)),
                CGFloat(max(cos(b), 0.08))
            )
        }
    }

    private static func drawFace(_ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, size: CGFloat) {
        let p = frame.pose
        var face = context
        face.translateBy(x: center.x, y: center.y)
        face.rotate(by: .degrees(Double(p.headRoll)))
        face.translateBy(x: -center.x, y: -center.y)
        face.clip(to: Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)))

        let project = Projector(center: center, radius: radius, yaw: Double(p.headYaw) * 0.8, pitch: Double(p.headPitch) * 0.42)
        let eyeX = Double(frame.eyeX)
        let eyeY = Double(frame.eyeY)

        // Volume: soft plum sockets around the eyes and lighter cheek pads that rise with a smile.
        var shape = face
        shape.addFilter(.blur(radius: size * 0.03))
        for side in [-1.0, 1.0] {
            let socket = project(side * 0.37 + eyeX * 0.08, -0.2)
            let sw = size * 0.19 * socket.fx
            let sh = size * 0.27 * socket.fy
            shape.fill(Path(ellipseIn: CGRect(x: socket.point.x - sw / 2, y: socket.point.y - sh / 2, width: sw, height: sh)),
                       with: .color(contour.opacity(0.32)))
            let pad = project(side * 0.5 + eyeX * 0.03, 0.17 - Double(p.cheek) * 0.07)
            let pw = size * 0.2 * pad.fx * (1 + 0.15 * p.cheek)
            let ph = size * 0.11 * pad.fy
            shape.fill(Path(ellipseIn: CGRect(x: pad.point.x - pw / 2, y: pad.point.y - ph / 2, width: pw, height: ph)),
                       with: .color(bodyLight.opacity(Double(0.12 + 0.2 * p.cheek))))
        }

        // Cheeks first, so the lower lids can sit over them.
        var blushLayer = face
        blushLayer.addFilter(.blur(radius: size * 0.024))
        for side in [-1.0, 1.0] {
            let spot = project(side * 0.62 + eyeX * 0.03, 0.2 - Double(p.cheek) * 0.06)
            let w = size * 0.125 * spot.fx * (1 + 0.12 * p.cheek)
            let h = size * 0.072 * spot.fy
            blushLayer.fill(
                Path(ellipseIn: CGRect(x: spot.point.x - w / 2, y: spot.point.y - h / 2, width: w, height: h)),
                with: .color(blush.opacity(Double(0.24 + 0.4 * p.cheek)))
            )
        }

        for side in [-1.0, 1.0] {
            let isLeft = side < 0
            let lid = max(isLeft ? p.lidL : p.lidR, frame.blink)
            let squint = isLeft ? p.squintL : p.squintR
            let raise = isLeft ? p.browL : p.browR
            let spot = project(side * 0.37 + eyeX * 0.15, -0.16 + eyeY * 0.11)
            let w = size * 0.108 * (1 + 0.16 * p.eyeWide) * spot.fx
            let h = size * 0.235 * (1 + 0.12 * p.eyeWide) * spot.fy
            drawEye(in: &face, center: spot.point, width: w, height: h, lid: lid, squint: squint, lookX: CGFloat(eyeX), lookY: CGFloat(eyeY), size: size)

            // Brows ride with the head and a little with the eyes; lids pull them down a touch.
            let brow = project(side * 0.37 + eyeX * 0.04, -0.57 - Double(raise) * 0.1 + Double(lid) * 0.05 + eyeY * 0.03)
            let half = size * 0.052 * brow.fx
            let innerLift = size * 0.022 * p.browWorry
            var path = Path()
            path.move(to: CGPoint(x: brow.point.x + side * half, y: brow.point.y + innerLift * 0.3))
            path.addQuadCurve(
                to: CGPoint(x: brow.point.x - side * half, y: brow.point.y - innerLift),
                control: CGPoint(x: brow.point.x, y: brow.point.y - size * (0.017 + 0.006 * max(raise, 0)) * brow.fy)
            )
            face.stroke(path, with: .color(Color.white.opacity(Double(0.6 + 0.3 * max(raise, 0)))), style: StrokeStyle(lineWidth: size * 0.028, lineCap: .round))
        }

        drawMouth(p, in: &face, project: project, eyeX: eyeX, size: size)
    }

    private static func drawEye(in context: inout GraphicsContext, center: CGPoint, width w: CGFloat, height h: CGFloat, lid: CGFloat, squint: CGFloat, lookX: CGFloat, lookY: CGFloat, size: CGFloat) {
        let rect = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        let eye = Path(roundedRect: rect, cornerRadius: w / 2)

        // Upper lid comes down from the top with a slight arch; at 1 only a soft crescent stays.
        let lidY = rect.minY + h * min(max(lid, 0), 1) * 0.9
        var visible = Path()
        visible.move(to: CGPoint(x: rect.minX - w, y: lidY + w * 0.12))
        visible.addQuadCurve(to: CGPoint(x: rect.maxX + w, y: lidY + w * 0.12), control: CGPoint(x: rect.midX, y: lidY - w * 0.3))
        visible.addLine(to: CGPoint(x: rect.maxX + w, y: rect.maxY + w))
        visible.addLine(to: CGPoint(x: rect.minX - w, y: rect.maxY + w))
        visible.closeSubpath()
        if squint > 0.01 {
            // The cheek pushes the lower lid up into a curve: smiling eyes.
            let rise = h * 0.55 * min(squint, 1)
            visible.addEllipse(in: CGRect(x: rect.minX - w * 0.4, y: rect.maxY - rise, width: w * 1.8, height: h * 0.9))
        }

        context.drawLayer { layer in
            layer.clip(to: visible, style: FillStyle(eoFill: true))
            var glow = layer
            glow.addFilter(.blur(radius: size * 0.022))
            glow.fill(eye, with: .color(Color.white.opacity(0.65)))
            layer.fill(eye, with: .color(.white))
            // Lid edges, so a blink reads as a lid closing rather than the eye shrinking.
            if lid > 0.04 {
                var edge = Path()
                edge.move(to: CGPoint(x: rect.minX - w, y: lidY + w * 0.12))
                edge.addQuadCurve(to: CGPoint(x: rect.maxX + w, y: lidY + w * 0.12), control: CGPoint(x: rect.midX, y: lidY - w * 0.3))
                var lidLayer = layer
                lidLayer.clip(to: eye)
                lidLayer.stroke(edge, with: .color(contour.opacity(Double(min(lid * 3, 0.85)))), lineWidth: max(1, size * 0.012))
            }
            // A lilac glint that drifts toward where the eye is looking.
            if h > w * 1.2 {
                let glint = w * 0.34
                layer.fill(
                    Path(ellipseIn: CGRect(
                        x: rect.midX - glint / 2 + lookX * w * 0.22,
                        y: rect.minY + h * 0.2 + lookY * h * 0.1,
                        width: glint, height: glint * 1.3
                    )),
                    with: .color(AIscendTheme.Colors.accentPrimary.opacity(0.3))
                )
            }
        }
    }

    private static func drawMouth(_ p: CendiRigPose, in context: inout GraphicsContext, project: Projector, eyeX: Double, size: CGFloat) {
        let smile = max(p.smile, -0.3)
        let positive = max(smile, 0)
        let spot = project(eyeX * 0.04 + Double(p.mouthSkew) * 0.015, 0.285 - Double(positive) * 0.015)
        let half = size * (0.072 + 0.072 * positive) * spot.fx * p.mouthWidth
        let lift = size * 0.032 * smile
        let depth = size * (0.012 + 0.08 * positive) * spot.fy
        let left = CGPoint(x: spot.point.x - half, y: spot.point.y - lift * (1 - p.mouthSkew))
        let right = CGPoint(x: spot.point.x + half, y: spot.point.y - lift * (1 + p.mouthSkew))
        let bottom = spot.point.y + depth
        let control = CGPoint(x: spot.point.x + p.mouthSkew * half * 0.2, y: 2 * bottom - (left.y + right.y) / 2)

        var upper = Path()
        upper.move(to: left)
        upper.addQuadCurve(to: right, control: control)

        if p.mouthOpen > 0.02 {
            var mouth = upper
            let drop = size * 0.15 * min(p.mouthOpen, 1) * spot.fy
            mouth.addQuadCurve(to: left, control: CGPoint(x: control.x, y: control.y + drop))
            mouth.closeSubpath()
            context.fill(mouth, with: .color(Color.white.opacity(0.94)))
        }
        var glow = context
        glow.addFilter(.blur(radius: size * 0.02))
        glow.stroke(upper, with: .color(Color.white.opacity(0.55)), style: StrokeStyle(lineWidth: size * 0.06, lineCap: .round))
        context.stroke(upper, with: .color(.white), style: StrokeStyle(lineWidth: size * 0.052, lineCap: .round))
    }

    /// Double chin, jaw definition and acne, projected on the head so they turn with it.
    static let focusTint = Color(hex: "6EE7C8")

    /// Mint scan marks over the face for each chosen focus area. Projected on the head
    /// like the eyes, so they turn and tilt with him.
    private static func drawFocus(_ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, size: CGFloat, time: Double) {
        let p = frame.pose
        var face = context
        face.translateBy(x: center.x, y: center.y)
        face.rotate(by: .degrees(Double(p.headRoll)))
        face.translateBy(x: -center.x, y: -center.y)
        let project = Projector(center: center, radius: radius, yaw: Double(p.headYaw) * 0.8, pitch: Double(p.headPitch) * 0.42)
        let pulse = 0.75 + 0.25 * sin(time * 2.6)
        let line = max(1, size * 0.012)
        var glow = face
        glow.addFilter(.blur(radius: size * 0.02))

        func mark(_ path: Path, dashed: Bool = false) {
            let style = StrokeStyle(lineWidth: line, lineCap: .round, dash: dashed ? [size * 0.03, size * 0.025] : [])
            glow.stroke(path, with: .color(focusTint.opacity(0.7 * pulse)), style: StrokeStyle(lineWidth: line * 3, lineCap: .round))
            face.stroke(path, with: .color(focusTint.opacity(0.95)), style: style)
        }
        func dot(_ point: CGPoint, _ r: CGFloat) {
            glow.fill(Path(ellipseIn: CGRect(x: point.x - r * 2, y: point.y - r * 2, width: r * 4, height: r * 4)), with: .color(focusTint.opacity(0.5 * pulse)))
            face.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)), with: .color(.white))
        }
        func curve(_ lons: StrideThrough<Double>, lat: (Double) -> Double) -> Path {
            var path = Path()
            for (index, lon) in lons.enumerated() {
                let point = project(lon, lat(lon)).point
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
            return path
        }

        for focus in frame.look.focus {
            switch focus {
            case .eyes:
                for side in [-1.0, 1.0] {
                    let spot = project(side * 0.37 + Double(frame.eyeX) * 0.15, -0.16 + Double(frame.eyeY) * 0.11)
                    let w = size * 0.2 * spot.fx, h = size * 0.3 * spot.fy
                    mark(Path(ellipseIn: CGRect(x: spot.point.x - w / 2, y: spot.point.y - h / 2, width: w, height: h)))
                }
            case .symmetry:
                var midline = Path()
                midline.move(to: project(0, -0.98).point)
                midline.addLine(to: project(0, 0.98).point)
                mark(midline, dashed: true)
                for (lon, lat) in [(0.55, -0.12), (0.62, 0.36)] {
                    dot(project(-lon, lat).point, size * 0.014)
                    dot(project(lon, lat).point, size * 0.014)
                }
            case .jaw:
                mark(curve(stride(from: -1.0, through: 1.0, by: 0.1)) { lon in 0.74 - 0.2 * pow(abs(lon), 1.6) }, dashed: true)
            case .skin:
                for (lon, lat) in [(-0.6, 0.18), (0.6, 0.18), (0.0, -0.66)] {
                    let c = project(lon, lat).point
                    let r = size * 0.05 * CGFloat(pulse)
                    var star = Path()
                    star.move(to: CGPoint(x: c.x, y: c.y - r)); star.addLine(to: CGPoint(x: c.x, y: c.y + r))
                    star.move(to: CGPoint(x: c.x - r, y: c.y)); star.addLine(to: CGPoint(x: c.x + r, y: c.y))
                    mark(star)
                }
            case .hair:
                mark(Path { $0.addArc(center: center, radius: radius * 1.1, startAngle: .degrees(-155), endAngle: .degrees(-25), clockwise: false) }, dashed: true)
            case .overall:
                mark(Path(ellipseIn: CGRect(x: center.x - radius * 1.14, y: center.y - radius * 1.14, width: radius * 2.28, height: radius * 2.28)), dashed: true)
            }
        }
    }

    private static func drawLook(_ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, size: CGFloat, time: Double) {
        let p = frame.pose
        let look = frame.look
        var face = context
        face.translateBy(x: center.x, y: center.y)
        face.rotate(by: .degrees(Double(p.headRoll)))
        face.translateBy(x: -center.x, y: -center.y)
        let head = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        let project = Projector(center: center, radius: radius, yaw: Double(p.headYaw) * 0.8, pitch: Double(p.headPitch) * 0.42)

        if look.doubleChin > 0.01 {
            // A soft lower roll under the mouth: a crease arc with a lit pad beneath it.
            let c = Double(look.doubleChin)
            var crease = Path()
            for (index, lon) in stride(from: -0.62, through: 0.62, by: 0.124).enumerated() {
                let point = project(lon, 0.56 - 0.1 * lon * lon).point
                index == 0 ? crease.move(to: point) : crease.addLine(to: point)
            }
            var pad = face
            pad.clip(to: head)
            pad.addFilter(.blur(radius: size * 0.035))
            let low = project(0, 0.74).point
            pad.fill(Path(ellipseIn: CGRect(x: low.x - radius * 0.62, y: low.y - radius * 0.2, width: radius * 1.24, height: radius * 0.4)),
                     with: .color(bodyLight.opacity(0.28 * c)))
            var shade = face
            shade.addFilter(.blur(radius: size * 0.012))
            shade.stroke(crease, with: .color(contour.opacity(0.8 * c)), style: StrokeStyle(lineWidth: size * 0.022, lineCap: .round))
            face.stroke(crease, with: .color(rim.opacity(0.18 * c)), style: StrokeStyle(lineWidth: size * 0.006, lineCap: .round))
        }

        if look.eyeBags > 0.01 {
            // Soft plum crescents under each eye; drawn before the face so the eyes sit on top.
            let e = Double(look.eyeBags)
            var bags = face
            bags.clip(to: head)
            bags.addFilter(.blur(radius: size * 0.018))
            for side in [-1.0, 1.0] {
                let spot = project(side * 0.37, 0.12)
                let w = size * 0.2 * spot.fx, h = size * 0.09 * spot.fy
                bags.fill(Path(ellipseIn: CGRect(x: spot.point.x - w / 2, y: spot.point.y - h / 2, width: w, height: h)),
                          with: .color(Color(hex: "1A0B2E").opacity(0.9 * e)))
            }
        }

        if look.jawline > 0.01 {
            // Contour under the cheekbones and a lilac jawline that catches the light.
            let j = Double(look.jawline)
            var hollows = face
            hollows.clip(to: head)
            hollows.addFilter(.blur(radius: size * 0.05))
            for side in [-1.0, 1.0] {
                let hollow = project(side * 0.78, 0.42).point
                hollows.fill(Path(ellipseIn: CGRect(x: hollow.x - radius * 0.24, y: hollow.y - radius * 0.32, width: radius * 0.48, height: radius * 0.64)),
                             with: .color(contour.opacity(0.5 * j)))
            }
            var jaw = Path()
            for (index, lon) in stride(from: -1.05, through: 1.05, by: 0.105).enumerated() {
                // Squared off towards the chin: flatter in the middle, rising at the angles.
                let lat = 0.7 - 0.2 * pow(abs(lon), 1.6)
                let point = project(lon, lat).point
                index == 0 ? jaw.move(to: point) : jaw.addLine(to: point)
            }
            let shimmer = 0.85 + 0.15 * sin(time * 2.4)
            var glow = face
            glow.addFilter(.blur(radius: size * 0.025))
            glow.stroke(jaw, with: .color(rim.opacity(0.55 * j * shimmer)), style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
            face.stroke(jaw, with: .color(Color.white.opacity(0.5 * j)), style: StrokeStyle(lineWidth: size * 0.01, lineCap: .round))
        }

        if look.acne > 0.01 {
            for spot in CendiLook.acneSpots {
                let visible = CendiLook.spotVisibility(lat: spot.lat, acne: look.acne)
                guard visible > 0.01 else { continue }
                let projected = project(spot.lon, spot.lat)
                guard projected.fx > 0.25 else { continue }
                // Pops a touch larger as it clears, then shrinks away.
                let pop = 1 + 0.35 * sin(Double.pi * Double(1 - visible))
                let r = size * 0.022 * spot.size * CGFloat(pop) * min(visible * 1.6, 1)
                let w = r * 2 * projected.fx
                let h = r * 2 * projected.fy
                let rect = CGRect(x: projected.point.x - w / 2, y: projected.point.y - h / 2, width: w, height: h)
                var halo = face
                halo.addFilter(.blur(radius: r * 0.7))
                halo.fill(Path(ellipseIn: rect.insetBy(dx: -r * 0.5, dy: -r * 0.5)), with: .color(Color(red: 1, green: 0.38, blue: 0.5).opacity(0.45 * Double(visible))))
                face.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.95, green: 0.42, blue: 0.55).opacity(0.95 * Double(visible))))
                face.fill(Path(ellipseIn: CGRect(x: rect.minX + w * 0.22, y: rect.minY + h * 0.18, width: w * 0.3, height: h * 0.3)),
                          with: .color(Color.white.opacity(0.55 * Double(visible))))
            }
        }
    }

    /// A bead of sweat at the right temple that slides a little way down and fades, then repeats.
    private static func drawSweat(_ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, size: CGFloat, time: Double) {
        let p = frame.pose
        let cycle = (time / 1.8).truncatingRemainder(dividingBy: 1)
        var face = context
        face.translateBy(x: center.x, y: center.y)
        face.rotate(by: .degrees(Double(p.headRoll)))
        face.translateBy(x: -center.x, y: -center.y)
        let project = Projector(center: center, radius: radius, yaw: Double(p.headYaw) * 0.8, pitch: Double(p.headPitch) * 0.42)
        let spot = project(0.86, -0.5 + 0.24 * cycle)
        guard spot.fx > 0.2 else { return }
        let w = size * 0.034 * spot.fx
        let tip = CGPoint(x: spot.point.x, y: spot.point.y - w * 1.4)
        var drop = Path()
        drop.move(to: tip)
        drop.addQuadCurve(to: CGPoint(x: tip.x, y: tip.y + w * 2.7), control: CGPoint(x: tip.x + w * 1.7, y: tip.y + w * 2.5))
        drop.addQuadCurve(to: tip, control: CGPoint(x: tip.x - w * 1.7, y: tip.y + w * 2.5))
        let fade = Double(min(p.sweat, 1)) * min(1, (1 - cycle) / 0.3)
        face.fill(drop, with: .color(Color(hex: "9EE7FF").opacity(0.92 * fade)))
        face.fill(Path(ellipseIn: CGRect(x: tip.x - w * 0.45, y: tip.y + w * 1.2, width: w * 0.4, height: w * 0.6)), with: .color(Color.white.opacity(0.8 * fade)))
    }

    private static func drawSparkles(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, size: CGFloat, amount: CGFloat, time: Double) {
        let spots: [(angle: Double, distance: CGFloat, scale: CGFloat)] = [(-2.35, 1.24, 1), (-0.7, 1.3, 0.75), (0.4, 1.2, 0.6), (2.5, 1.22, 0.8)]
        context.blendMode = .plusLighter
        for (index, spot) in spots.enumerated() {
            let twinkle = 0.6 + 0.4 * sin(time * 3.2 + Double(index) * 1.7)
            let length = size * 0.07 * spot.scale * amount * CGFloat(twinkle)
            guard length > 0.5 else { continue }
            let point = CGPoint(x: center.x + CGFloat(cos(spot.angle)) * radius * spot.distance, y: center.y + CGFloat(sin(spot.angle)) * radius * spot.distance)
            let waist = length * 0.22
            var star = Path()
            star.move(to: CGPoint(x: point.x, y: point.y - length))
            star.addQuadCurve(to: CGPoint(x: point.x + length, y: point.y), control: CGPoint(x: point.x + waist, y: point.y - waist))
            star.addQuadCurve(to: CGPoint(x: point.x, y: point.y + length), control: CGPoint(x: point.x + waist, y: point.y + waist))
            star.addQuadCurve(to: CGPoint(x: point.x - length, y: point.y), control: CGPoint(x: point.x - waist, y: point.y + waist))
            star.addQuadCurve(to: CGPoint(x: point.x, y: point.y - length), control: CGPoint(x: point.x - waist, y: point.y - waist))
            context.fill(star, with: .color(Color.white.opacity(0.95)))
        }
        context.blendMode = .normal
    }
}
