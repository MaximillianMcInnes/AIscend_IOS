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

    static let armRest: CGFloat = 158
    static let reachRest: CGFloat = 0.66

    static let channels: [WritableKeyPath<CendiRigPose, CGFloat>] = [
        \.bodyX, \.hop, \.lean, \.squash, \.gazeX, \.gazeY, \.headFollow, \.headYaw, \.headPitch, \.headRoll,
        \.lidL, \.lidR, \.squintL, \.squintR, \.browL, \.browR, \.browWorry, \.eyeWide,
        \.smile, \.mouthOpen, \.mouthSkew, \.cheek,
        \.armLAngle, \.armRAngle, \.armLReach, \.armRReach, \.handL, \.handR, \.sparkle, \.chinHand,
        \.faceHandR, \.faceHandLift, \.glassesOff, \.propTurn, \.zzz
    ]
}

/// The resting moods a performance can settle into. Each is a little uneven on purpose.
enum CendiExpression: Equatable {
    case attention
    case curiosity
    case reassurance
    case thoughtfulness
    case happiness
    /// Leaning in, head tilted, brows up, eyes on you: while the user types or talks.
    case listening
    /// Heavy lids, chin down, soft smile and drifting Zzzs: sleep coach and wind-down.
    case sleepy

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
    func basePose(at time: Double) -> CendiRigPose {
        var pose = performance.pose(at: time - startTime, start: start)
        let weight = idleWeight(at: time)
        if weight > 0 {
            // Calmer glances while thinking, so the gaze stays up and away.
            let range: CGFloat = performance.settle == .thoughtfulness ? 0.35 : 1
            pose.gazeX += weight * range * AIscendMascot.irregularHold(time: time, unit: 2.4, seed: 23, restChance: 0.55) * 0.5
            pose.gazeY += weight * range * AIscendMascot.irregularHold(time: time, unit: 2.4, seed: 31, restChance: 0.65) * 0.22
            pose.headRoll += weight * AIscendMascot.irregularHold(time: time, unit: 3.3, seed: 41, restChance: 0.6) * 2.4
            pose.smile += weight * AIscendMascot.irregularHold(time: time, unit: 4.1, seed: 47, restChance: 0.6) * 0.05
        }
        return pose
    }

    func frame(at time: Double, animated: Bool) -> CendiRigFrame {
        let pose = basePose(at: time)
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
            let past = basePose(at: time - 0.05 * Double(index))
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
        if outfit != .none {
            drawGarment(outfit, frame, in: &body, center: center, radius: radius, size: size)
        }
        drawFace(frame, in: &body, center: center, radius: radius, size: size)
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
        let half = size * (0.072 + 0.072 * positive) * spot.fx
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
