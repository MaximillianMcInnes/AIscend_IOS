import SwiftUI

struct ExerciseAnimationView: View {
    let animation: ExerciseAnimation
    let progress: Double
    var rhythm: FacialRepRhythm?
    /// A stopped clock keeps the last pose. With no clock the guide presents a reference pose.
    var clock: FacialSessionClock?
    var parallax: CGFloat = 0
    var playsPreview = false
    var showsGuidance = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aiscendIsScrolling) private var isScrolling
    @Environment(\.scenePhase) private var scenePhase
    @State private var previewClock = FacialSessionClock()

    private var resolvedRhythm: FacialRepRhythm {
        rhythm ?? .rhythm(for: animation.pattern, durationSeconds: 60)
    }

    private var guideClock: FacialSessionClock? {
        clock ?? (playsPreview ? previewClock : nil)
    }

    var body: some View {
        TimelineView(.animation(
            minimumInterval: reduceMotion ? 0.25 : 1.0 / 30.0,
            paused: isScrolling || guideClock?.isRunning != true
        )) { timeline in
            let snapshot = makeSnapshot(at: timeline.date)

            VStack(alignment: .leading, spacing: 0) {
                illustration(snapshot)
                    .frame(height: 192)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                if showsGuidance {
                    guidance(snapshot)
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 24)
                    .fill(
                        LinearGradient(
                            colors: [animation.accent.tint.opacity(0.13), AIscendTheme.Colors.surfaceGlass],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(animation.accent.tint.opacity(0.20))
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .offset(x: reduceMotion ? 0 : parallax * 0.04)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(animation.primaryMuscleLabel) form guide")
            .accessibilityValue("\(snapshot.cue). \(animation.tempoDescription)")
        }
        .onAppear {
            previewClock.reset(running: playsPreview && scenePhase == .active)
        }
        .onChange(of: scenePhase) { _, _ in updatePreviewClock() }
        .onChange(of: playsPreview) { _, _ in updatePreviewClock() }
        .onDisappear { previewClock.pause() }
    }

    private func updatePreviewClock() {
        if !playsPreview {
            previewClock.reset(running: false)
        } else if scenePhase == .active {
            previewClock.run()
        } else {
            previewClock.pause()
        }
    }

    private func makeSnapshot(at date: Date) -> FacialGuideSnapshot {
        let rhythm = resolvedRhythm
        let motionClock = guideClock
        let seconds = motionClock?.seconds(at: date) ?? 0
        let end = Double(rhythm.durationSeconds).nextDown
        let sample = playsPreview && clock == nil
            ? seconds.truncatingRemainder(dividingBy: Double(rhythm.durationSeconds))
            : min(seconds, end)
        let isReference = motionClock == nil || reduceMotion
        let side = rhythm.side(at: sample)
        let cyclePhase = rhythm.phase(at: sample)
        let pose = isReference ? 1 : rhythm.pose(at: sample)
        let zone = Int(sample / rhythm.cycleSeconds) % 4
        return FacialGuideSnapshot(
            pose: pose,
            side: side,
            cyclePhase: cyclePhase,
            releaseZone: zone,
            isReference: isReference,
            cue: animation.pattern.guideCue(
                rhythm: rhythm,
                sample: sample,
                side: side,
                zone: zone,
                isReference: motionClock == nil
            )
        )
    }

    @ViewBuilder
    private func illustration(_ snapshot: FacialGuideSnapshot) -> some View {
        if animation.pattern == .tonguePosture {
            MewingTongueAnimationView(
                accent: animation.accent.tint,
                showsCaption: false,
                heldPose: snapshot.pose
            )
            .frame(maxWidth: 214)
        } else {
            Canvas { context, size in
                let scale = min(size.width / 284, size.height / 192)
                var drawing = context
                drawing.translateBy(x: size.width * 0.5, y: size.height * 0.5)
                drawing.scaleBy(x: scale, y: scale)
                FacialGuideIllustration(
                    context: drawing,
                    pattern: animation.pattern,
                    accent: animation.accent.tint,
                    snapshot: snapshot
                )
                .draw()
            }
        }
    }

    private func guidance(_ snapshot: FacialGuideSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(snapshot.cue)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(animation.tempoDescription)
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if clock != nil {
                GeometryReader { geometry in
                    Rectangle()
                        .fill(animation.accent.tint)
                        .frame(width: geometry.size.width * min(max(progress, 0), 1))
                }
                .frame(height: 2)
                .accessibilityHidden(true)
            }
        }
        .background(Color.black.opacity(0.20))
    }
}

private struct FacialGuideSnapshot {
    let pose: Double
    let side: Int
    let cyclePhase: Double
    let releaseZone: Int
    let isReference: Bool
    let cue: String
}

private extension FacialMovementPattern {
    func guideCue(rhythm: FacialRepRhythm, sample: Double, side: Int, zone: Int, isReference: Bool) -> String {
        let direction = side < 0 ? "left" : "right"
        if isReference {
            switch self {
            case .sideNeckRaise: return "Bring ear toward shoulder"
            case .scmBrace: return "Turn slightly and brace"
            case .chewingProtocol: return "Alternate chewing sides"
            case .breathingReset: return "Inhale for 4 · exhale for 6"
            case .facialRelaxation: return "Soften forehead, eyes, jaw and tongue"
            case .lymphaticMassage: return "Sweep from chin to ear, then down"
            default: break
            }
        }

        switch self {
        case .neckCurl: return "Curl the chin toward the chest"
        case .neckExtension: return "Return to neutral with control"
        case .sideNeckRaise: return side < 0 ? "Tilt toward your left shoulder" : "Tilt toward your right shoulder"
        case .deepNeckFlexor: return "Hold a small nod"
        case .scmBrace: return side < 0 ? "Brace gently on your left" : "Brace gently on your right"
        case .chinTuck: return "Glide the chin straight back"
        case .tonguePosture: return "Rest the tongue against the palate"
        case .hyoidEngagement: return "Lift gently below the chin"
        case .jawResistance: return "Open gently against two fingers"
        case .chewingProtocol: return "Chew on your \(direction) side"
        case .wallPosture: return "Lengthen through the crown"
        case .scapularRetraction: return "Draw shoulder blades back and down"
        case .thoracicExtension: return "Open gently through the upper back"
        case .breathingReset: return rhythm.isInhaling(at: sample) ? "Inhale through the nose" : "Exhale slowly"
        case .facialRelaxation: return ["Soften the forehead", "Relax around the eyes", "Let the jaw hang loose", "Release the tongue"][zone]
        case .lymphaticMassage: return side < 0 ? "Sweep along your left jaw" : "Sweep along your right jaw"
        }
    }
}

private struct FacialGuideIllustration {
    let context: GraphicsContext
    let pattern: FacialMovementPattern
    let accent: Color
    let snapshot: FacialGuideSnapshot

    private var p: CGFloat { snapshot.pose }
    // A face-on figure mirrors the viewer.
    private var side: CGFloat { snapshot.side > 0 ? -1 : 1 }
    private var ink: Color { AIscendTheme.Colors.textPrimary.opacity(0.82) }
    private var fineInk: Color { AIscendTheme.Colors.textSecondary.opacity(0.74) }
    private var relief: Color { accent.opacity(0.20 + 0.22 * snapshot.pose) }

    func draw() {
        plate()
        switch pattern {
        case .neckCurl, .neckExtension, .deepNeckFlexor, .chinTuck, .hyoidEngagement, .wallPosture, .thoracicExtension:
            profile()
        case .scapularRetraction:
            back()
        default:
            front()
        }
    }

    private func plate() {
        let circle = Path(ellipseIn: CGRect(x: -84, y: -84, width: 168, height: 168))
        context.fill(circle, with: .radialGradient(
            Gradient(colors: [accent.opacity(0.12), accent.opacity(0.02)]),
            center: point(0, -26),
            startRadius: 0,
            endRadius: 96
        ))
        stroke(circle, accent.opacity(0.15), width: 0.8)
        stroke(line([point(-112, 0), point(112, 0)]), accent.opacity(0.19), width: 0.8, dash: [1, 5])
        stroke(line([point(0, -85), point(0, 85)]), accent.opacity(0.19), width: 0.8, dash: [1, 5])
    }

    private func profile() {
        var body = context
        if pattern == .neckCurl {
            stroke(line([point(-42, 42), point(112, 42)]), fineInk, width: 2)
            stroke(line([point(80, 42), point(80, 62)]), fineInk, width: 2)
            body.translateBy(x: -10, y: 6)
            body.rotate(by: .degrees(-90))
        }

        var torso = Path()
        let upperBack = pattern == .thoracicExtension ? 13 * p : 0
        torso.move(to: point(-20 - upperBack, -21))
        torso.addCurve(to: point(-13 - upperBack, 28), control1: point(-22 - upperBack, -3), control2: point(-14 - upperBack, 9))
        torso.addCurve(to: point(-36, 77), control1: point(-47, 44), control2: point(-42, 59))
        torso.addQuadCurve(to: point(36, 76), control: point(-2, 94))
        torso.addCurve(to: point(18 - upperBack, 38), control1: point(38, 59), control2: point(30, 51))
        torso.addQuadCurve(to: point(22 - upperBack, 13), control: point(15 - upperBack, 23))
        torso.closeSubpath()
        profileSupport(in: body)
        fillFigure(torso, in: body)

        let outset = profileMovement(at: 0)
        let position = profileMovement(at: p)
        if snapshot.isReference && (outset.x != position.x || outset.y != position.y || outset.angle != position.angle) {
            let start = profileHead(in: body, x: outset.x, y: outset.y, angle: outset.angle)
            stroke(profileOutline, ink.opacity(0.30), in: start, width: 1.25, dash: [3, 4])
        }

        let portrait = profileHead(in: body, x: position.x, y: position.y, angle: position.angle)
        fillFigure(profileOutline, in: portrait)

        var ear = Path()
        ear.move(to: point(-10, -25))
        ear.addCurve(to: point(-17, -10), control1: point(-24, -35), control2: point(-26, -18))
        ear.addQuadCurve(to: point(-12, -15), control: point(-11, -10))
        stroke(ear, fineInk, in: portrait)

        var eye = Path()
        eye.move(to: point(12, -39))
        eye.addQuadCurve(to: point(26, -37), control: point(20, -43))
        stroke(eye, ink, in: portrait)
        dot(point(23, -34), radius: 1.4, color: ink, in: portrait)
        stroke(line([point(28, -10), point(35, -9)]), fineInk, in: portrait)

        var jaw = Path()
        jaw.move(to: point(-9, -10))
        jaw.addQuadCurve(to: point(-1, 10), control: point(-8, 6))
        jaw.addQuadCurve(to: point(20, 18), control: point(6, 15))
        stroke(jaw, fineInk, in: portrait)
        profileCue(in: body)
    }

    private var profileOutline: Path {
        var head = Path()
        head.move(to: point(-28, 12))
        head.addCurve(to: point(-48, -43), control1: point(-32, -7), control2: point(-48, -16))
        head.addCurve(to: point(3, -77), control1: point(-45, -68), control2: point(-22, -78))
        head.addCurve(to: point(31, -46), control1: point(24, -76), control2: point(36, -58))
        head.addQuadCurve(to: point(40, -24), control: point(32, -34))
        head.addQuadCurve(to: point(33, -20), control: point(44, -19))
        head.addQuadCurve(to: point(36, -12), control: point(34, -16))
        head.addQuadCurve(to: point(34, 3), control: point(29, -9))
        head.addQuadCurve(to: point(15, 17), control: point(39, 14))
        head.addQuadCurve(to: point(-28, 12), control: point(-7, 19))
        head.closeSubpath()
        return head
    }

    private func profileMovement(at pose: CGFloat) -> (x: CGFloat, y: CGFloat, angle: Double) {
        switch pattern {
        case .neckCurl: (7 * pose, 5 * pose, 24 * pose)
        case .neckExtension: (4 * (1 - pose), 5 * (1 - pose), 15 * (1 - pose))
        case .deepNeckFlexor: (-3 * pose, 2 * pose, 8 * pose)
        case .chinTuck: (-14 * pose, 0, 0)
        case .wallPosture: (9 * (1 - pose), 4 * (1 - pose), 4 * (1 - pose))
        case .thoracicExtension: (-13 * pose, -6 * pose, -8 * pose)
        default: (0, 0, 0)
        }
    }

    private func profileHead(in body: GraphicsContext, x: CGFloat, y: CGFloat, angle: Double) -> GraphicsContext {
        var portrait = body
        portrait.translateBy(x: x, y: y + 12)
        portrait.rotate(by: .degrees(angle))
        portrait.translateBy(x: 0, y: -12)
        return portrait
    }

    private func profileSupport(in body: GraphicsContext) {
        guard pattern == .wallPosture else { return }
        stroke(line([point(-61, -76), point(-61, 78)]), fineInk, width: 2)
        for y in stride(from: -70, through: 76, by: 12) {
            stroke(line([point(-66, CGFloat(y)), point(-61, CGFloat(y - 5))]), fineInk.opacity(0.65), width: 1)
        }
    }

    private func profileCue(in body: GraphicsContext) {
        switch pattern {
        case .neckCurl:
            arrow([point(49, -20), point(51, 1), point(43, 18)], in: body)
        case .neckExtension:
            arrow([point(-48, 4), point(-59, -14), point(-60, -38)], in: body)
        case .deepNeckFlexor:
            arrow([point(47, -37), point(47, -29), point(43, -20)], in: body)
        case .chinTuck:
            arrow([point(69, -4), point(44, -4)], in: body)
        case .hyoidEngagement:
            focus(point(17, 33 - 9 * p), radius: 6, in: body)
            arrow([point(44, 39), point(44, 20)], in: body)
        case .wallPosture:
            arrow([point(58, -48), point(58, -71)], in: body)
        case .thoracicExtension:
            stroke(line([point(-26, -30), point(-48, -42), point(-56, -33)]), fineInk, in: body, width: 4)
            arrow([point(-43, 60), point(-53, 46), point(-58, 27)], in: body)
        default:
            break
        }
    }

    private func front() {
        let shoulder = Path { path in
            path.move(to: point(-75, 76))
            path.addCurve(to: point(-18, 24), control1: point(-73, 43), control2: point(-28, 46))
            path.addLine(to: point(18, 24))
            path.addCurve(to: point(75, 76), control1: point(29, 46), control2: point(73, 43))
            path.addQuadCurve(to: point(-75, 76), control: point(0, 104))
            path.closeSubpath()
        }
        fillFigure(shoulder, in: context)
        let collar = Path { path in
            path.move(to: point(-53, 57))
            path.addQuadCurve(to: point(0, 63), control: point(-22, 56))
            path.addQuadCurve(to: point(53, 57), control: point(22, 56))
        }
        stroke(collar, fineInk, width: 1.2)

        let tilt = pattern == .sideNeckRaise ? side * 15 * p : 0
        let turn = pattern == .scmBrace ? side * 11 * p : 0
        let drop: CGFloat = switch pattern {
        case .jawResistance: 9 * p
        case .chewingProtocol: 5 * p
        case .facialRelaxation: snapshot.releaseZone == 2 || snapshot.isReference ? 3 : 0
        default: 0
        }
        if snapshot.isReference && tilt != 0 {
            stroke(frontOutline(turn: 0, drop: 0), ink.opacity(0.30), width: 1.25, dash: [3, 4])
        }

        var portrait = context
        portrait.translateBy(x: 0, y: 20)
        portrait.rotate(by: .degrees(tilt))
        portrait.translateBy(x: 0, y: -20)
        fillFigure(frontOutline(turn: turn, drop: drop), in: portrait)

        for half in [-1.0, 1.0] {
            let x = half * 16 + turn
            let brow = Path { path in
                path.move(to: point(x - 8, -43))
                path.addQuadCurve(to: point(x + 8, -43), control: point(x, -47))
            }
            let eye = Path { path in
                path.move(to: point(x - 6, -36))
                path.addQuadCurve(to: point(x + 6, -36), control: point(x, -32))
            }
            stroke(brow, fineInk, in: portrait)
            stroke(eye, ink, in: portrait)
            let ear = Path { path in
                path.move(to: point(36 * half, -33))
                path.addCurve(to: point(35 * half, -12), control1: point(48 * half, -35), control2: point(44 * half, -13))
            }
            stroke(ear, fineInk, in: portrait)
        }

        let nose = Path { path in
            path.move(to: point(turn + 1, -32))
            path.addQuadCurve(to: point(turn - 4, -17), control: point(turn + 2, -21))
            path.addQuadCurve(to: point(turn + 5, -17), control: point(turn + 2, -13))
        }
        stroke(nose, fineInk, in: portrait)

        let mouth = Path { path in
            path.move(to: point(turn - 12, -4))
            path.addQuadCurve(to: point(turn + 12, -4), control: point(turn, -7))
            path.addQuadCurve(to: point(turn - 12, -4), control: point(turn, -2 + 1.5 * drop))
        }
        portrait.fill(mouth, with: .color(Color.black.opacity(0.58)))
        stroke(mouth, fineInk, in: portrait)
        faceCue(in: portrait, jawDrop: drop)
    }

    private func frontOutline(turn: CGFloat, drop: CGFloat) -> Path {
        Path { path in
            path.move(to: point(-36, -25))
            path.addCurve(to: point(0, -77), control1: point(-43, -59), control2: point(-26, -77))
            path.addCurve(to: point(36, -25), control1: point(26, -77), control2: point(43, -59))
            path.addCurve(to: point(turn, 25 + drop), control1: point(35, 0), control2: point(23 + turn, 22 + drop))
            path.addCurve(to: point(-36, -25), control1: point(-25 + turn, 22 + drop), control2: point(-35, 0))
            path.closeSubpath()
        }
    }

    private func faceCue(in portrait: GraphicsContext, jawDrop: CGFloat) {
        switch pattern {
        case .sideNeckRaise:
            arrow([point(side * 57, -55), point(side * 63, -30), point(side * 61, -10)])
            focus(point(side * 23, 34), radius: 6, in: context)
        case .scmBrace:
            fingers(at: point(side * 26, 16), tilt: -side * 38, in: portrait)
            arrow([point(side * 60, -42), point(side * 44, -41)])
        case .jawResistance:
            fingers(at: point(0, 28 + jawDrop), tilt: 0, in: context)
            arrow([point(54, 2), point(54, 25)])
        case .chewingProtocol:
            focus(point(side * 26, -2 + jawDrop), radius: 7, in: portrait)
            arrow([point(side * 49, -17), point(side * 49, 4)])
        case .breathingReset:
            let span = 22 + 12 * p
            let breath = Path(ellipseIn: CGRect(x: -span, y: 46 - 4 * p, width: 2 * span, height: 24 + 8 * p))
            context.fill(breath, with: .color(relief))
            stroke(breath, accent, width: 1.3)
            let contracting = !snapshot.isReference && snapshot.cyclePhase >= 0.4
            let near: CGFloat = contracting ? 65 : 42
            let far: CGFloat = contracting ? 42 : 65
            arrow([point(-near, 57), point(-far, 57)])
            arrow([point(near, 57), point(far, 57)])
        case .facialRelaxation:
            relaxationCue(in: portrait)
        case .lymphaticMassage:
            massageCue(in: portrait)
        default:
            break
        }
    }

    private func relaxationCue(in portrait: GraphicsContext) {
        let opacity = snapshot.isReference ? 0.68 : 0.95 - snapshot.cyclePhase * 0.55
        let marks = [
            (point(0, -56), point(46, -59)),
            (point(21, -36), point(53, -37)),
            (point(14, 14), point(53, 18)),
            (point(-10, 0), point(-51, -1))
        ]
        for (index, mark) in marks.enumerated() where snapshot.isReference || snapshot.releaseZone == index {
            dot(mark.0, radius: 4, color: accent.opacity(opacity), in: portrait)
            stroke(line([mark.0, mark.1]), accent.opacity(opacity * 0.72), in: portrait, width: 1.25, dash: [2, 3])
        }
    }

    private func massageCue(in portrait: GraphicsContext) {
        let route = Path { path in
            path.move(to: point(side * 5, 15))
            path.addQuadCurve(to: point(side * 40, -14), control: point(side * 34, 9))
            path.addQuadCurve(to: point(side * 34, 57), control: point(side * 43, 11))
        }
        stroke(route, accent.opacity(0.65), in: portrait, width: 1.8, dash: [2, 4])

        let travel = snapshot.isReference ? 1 : min(1, snapshot.cyclePhase / 0.88)
        let strokePath = route.trimmedPath(from: 0, to: travel)
        stroke(strokePath, accent, in: portrait, width: 2)
        if let tip = strokePath.currentPoint {
            dot(tip, radius: 3.4, color: ink, in: portrait)
        }
        if snapshot.isReference {
            arrow([point(side * 36, 48), point(side * 34, 57)], in: portrait)
        }
    }

    private func back() {
        let spread = 12 * p
        let torso = Path { path in
            path.move(to: point(-16, -8))
            path.addCurve(to: point(-82 + spread, 46), control1: point(-19, 24), control2: point(-75 + spread, 28))
            path.addQuadCurve(to: point(-58, 76), control: point(-80, 66))
            path.addQuadCurve(to: point(58, 76), control: point(0, 91))
            path.addQuadCurve(to: point(82 - spread, 46), control: point(80, 66))
            path.addCurve(to: point(16, -8), control1: point(75 - spread, 28), control2: point(19, 24))
            path.closeSubpath()
        }
        fillFigure(torso, in: context)
        fillFigure(frontOutline(turn: 0, drop: 0), in: context)
        stroke(line([point(0, 30), point(0, 73)]), fineInk, width: 1.25, dash: [2, 4])

        for direction in [-1.0, 1.0] {
            let x = direction * (42 - spread)
            let y = 46 + 7 * p
            let blade = Path { path in
                path.move(to: point(x - direction * 12, y - 8))
                path.addQuadCurve(to: point(x + direction * 14, y + 1), control: point(x + direction * 8, y - 8))
                path.addQuadCurve(to: point(x - direction * 8, y + 17), control: point(x + direction * 4, y + 18))
                path.closeSubpath()
            }
            context.fill(blade, with: .color(relief))
            stroke(blade, accent.opacity(0.77), width: 1.25)
            arrow([point(direction * 73, 26), point(direction * 49, 37)])
        }
    }

    private func fingers(at origin: CGPoint, tilt: Double, in portrait: GraphicsContext) {
        var hand = portrait
        hand.translateBy(x: origin.x, y: origin.y)
        hand.rotate(by: .degrees(tilt))
        for x in [-5.0, 5.0] {
            stroke(line([point(x, 21), point(x, 5)]), accent, in: hand, width: 3)
            dot(point(x, 0), radius: 2, color: ink, in: hand)
        }
    }

    private func focus(_ center: CGPoint, radius: CGFloat, in drawing: GraphicsContext) {
        dot(center, radius: radius, color: relief, in: drawing)
        dot(center, radius: 2, color: accent, in: drawing)
    }

    private func fillFigure(_ path: Path, in drawing: GraphicsContext) {
        drawing.fill(path, with: .linearGradient(
            Gradient(colors: [
                AIscendTheme.Colors.textPrimary.opacity(0.21),
                AIscendTheme.Colors.surfaceGlass.opacity(0.96)
            ]),
            startPoint: point(-49, -75),
            endPoint: point(44, 70)
        ))
        stroke(path, ink, in: drawing, width: 1.45)
    }

    private func dot(_ center: CGPoint, radius: CGFloat, color: Color, in drawing: GraphicsContext) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        drawing.fill(Path(ellipseIn: rect), with: .color(color))
    }

    private func arrow(_ points: [CGPoint], in target: GraphicsContext? = nil) {
        guard let end = points.last, let previous = points.dropLast().last else { return }
        let angle = atan2(end.y - previous.y, end.x - previous.x)
        let drawing = target ?? context
        stroke(line(points), accent, in: drawing, width: 1.8)
        let tips = [-2.54, 2.54].map { wing in
            point(end.x + 7 * cos(angle + wing), end.y + 7 * sin(angle + wing))
        }
        stroke(line([tips[0], end, tips[1]]), accent, in: drawing, width: 1.8)
    }

    private func stroke(
        _ path: Path,
        _ color: Color,
        in target: GraphicsContext? = nil,
        width: CGFloat = 1.4,
        dash: [CGFloat] = []
    ) {
        let drawing = target ?? context
        drawing.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    private func line(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let start = points.first else { return }
            path.move(to: start)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
    }
}

struct FacialMovementAnimationView: View {
    let animation: ExerciseAnimation
    let progress: Double

    var body: some View {
        ExerciseAnimationView(animation: animation, progress: progress)
    }
}

#if DEBUG
struct FacialTrainingGuideGallery: View {
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(FacialTrainingExerciseLibrary.all) { exercise in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(exercise.name)
                            .font(.headline)
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        ExerciseAnimationView(
                            animation: exercise.animation,
                            progress: 0,
                            rhythm: .rhythm(for: exercise.animation.pattern, durationSeconds: exercise.baseDurationSeconds),
                            playsPreview: true
                        )
                    }
                }
            }
            .padding()
        }
        .aiscendPausesAnimationsWhileScrolling()
        .background(AIscendBackdrop())
    }
}

#Preview("Facial form guides") {
    FacialTrainingGuideGallery()
}
#endif
