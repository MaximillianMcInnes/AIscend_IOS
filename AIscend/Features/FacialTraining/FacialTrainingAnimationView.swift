//
//  FacialTrainingAnimationView.swift
//  AIscend
//
//  Created by Codex on 5/10/26.
//
//  Form guides for every movement pattern. Neck, posture and hyoid work is drawn
//  side-on (face to the right) so forward/back motion reads; jaw, side-to-side and
//  massage work is drawn face-on. Poses come from `FacialRepRhythm` driven by the
//  session clock, so the drawing and the rep counter always agree and both stop when
//  the session pauses. Reduce Motion shows one still: the start position faint and
//  the end position solid.
//

import SwiftUI

struct ExerciseAnimationView: View {
    let animation: ExerciseAnimation
    /// How far through the exercise, for the rail along the bottom.
    let progress: Double
    var rhythm: FacialRepRhythm?
    /// nil shows the guide resting in its start position (rest intervals, previews).
    var clock: FacialSessionClock?
    var parallax: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aiscendIsScrolling) private var isScrolling

    private var resolvedRhythm: FacialRepRhythm {
        rhythm ?? .rhythm(for: animation.pattern, durationSeconds: 60)
    }

    var body: some View {
        if animation.pattern == .tonguePosture {
            mewingBody
        } else {
            guideBody
        }
    }

    private var mewingBody: some View {
        MewingTongueAnimationView(accent: animation.accent.tint, isPaused: clock?.isRunning == false)
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .padding(.vertical, AIscendTheme.Spacing.small)
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.48))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .stroke(animation.accent.tint.opacity(0.24), lineWidth: 1)
            )
    }

    private var isStill: Bool { reduceMotion || clock?.isRunning != true }

    private var guideBody: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isStill || isScrolling)) { timeline in
            let seconds = clock?.seconds(at: timeline.date) ?? 0
            let rhythm = resolvedRhythm

            ZStack(alignment: .bottomLeading) {
                Canvas { context, size in
                    drawAmbient(in: &context, size: size)
                    if reduceMotion {
                        // A still pair: where the movement starts, faint; where it ends, solid.
                        var ghost = context
                        ghost.opacity = 0.32
                        drawFigure(in: &ghost, size: size, pose: 0, seconds: 0, side: rhythm.side(at: seconds), rhythm: rhythm)
                        drawFigure(in: &context, size: size, pose: 1, seconds: seconds, side: rhythm.side(at: seconds), rhythm: rhythm, endFrame: true)
                    } else {
                        let pose = clock == nil ? 0 : rhythm.pose(at: seconds)
                        drawFigure(in: &context, size: size, pose: pose, seconds: seconds, side: rhythm.side(at: seconds), rhythm: rhythm)
                    }
                    drawProgressRail(in: &context, size: size)
                }
                .background(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(0.28),
                                    AIscendTheme.Colors.surfaceGlass.opacity(0.48),
                                    Color.black.opacity(0.16)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(animation.accent.tint.opacity(0.24), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(animation.primaryMuscleLabel)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    Text(reduceMotion ? "\(animation.tempoDescription) · faint = start" : animation.tempoDescription)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                .padding(AIscendTheme.Spacing.medium)
                .padding(.bottom, 14) // clear of the progress rail
            }
            .offset(x: reduceMotion ? 0 : parallax * 0.06, y: reduceMotion ? 0 : -abs(parallax) * 0.025)
        }
        .frame(height: 260)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(animation.primaryMuscleLabel) form guide, \(animation.tempoDescription)")
    }

    // MARK: - Figure

    private var isProfile: Bool {
        switch animation.pattern {
        case .neckCurl, .neckExtension, .deepNeckFlexor, .chinTuck, .hyoidEngagement, .thoracicExtension, .wallPosture, .tonguePosture:
            true
        default:
            false
        }
    }

    private func drawFigure(
        in context: inout GraphicsContext,
        size: CGSize,
        pose: Double,
        seconds: Double,
        side: Int,
        rhythm: FacialRepRhythm,
        endFrame: Bool = false
    ) {
        let p = CGFloat(pose)
        let s = CGFloat(side == 0 ? 1 : side)
        let accent = animation.accent.tint
        let centerX = size.width * 0.5
        let neckTop = CGPoint(x: centerX, y: size.height * 0.50)
        let shoulderY = size.height * 0.80
        let ink = AIscendTheme.Colors.textSecondary

        // Body: side-on gets a spine curve and one shoulder; face-on gets both shoulders.
        if isProfile {
            let lean: CGFloat = animation.pattern == .thoracicExtension ? -10 * p : 0
            var spine = Path()
            spine.move(to: CGPoint(x: centerX - 6, y: size.height + 10))
            spine.addCurve(
                to: neckTop,
                control1: CGPoint(x: centerX - 26 + lean, y: size.height * 0.78),
                control2: CGPoint(x: centerX + 10 + lean * 0.5, y: size.height * 0.60)
            )
            context.stroke(spine, with: .color(AIscendTheme.Colors.borderStrong.opacity(0.92)), lineWidth: 8)
            context.stroke(spine, with: .color(accent.opacity(0.38)), lineWidth: 2)
            var shoulder = Path()
            shoulder.move(to: CGPoint(x: centerX - 46, y: shoulderY + 14))
            shoulder.addQuadCurve(to: CGPoint(x: centerX + 30, y: shoulderY + 16), control: CGPoint(x: centerX - 6, y: shoulderY - 18))
            context.stroke(shoulder, with: .color(ink.opacity(0.42)), lineWidth: 10)
            if animation.pattern == .wallPosture {
                var wall = Path()
                wall.move(to: CGPoint(x: centerX - 62, y: 12))
                wall.addLine(to: CGPoint(x: centerX - 62, y: size.height - 12))
                context.stroke(wall, with: .color(AIscendTheme.Colors.borderStrong.opacity(0.7)), style: StrokeStyle(lineWidth: 3, dash: [2, 5]))
            }
        } else {
            let squeeze: CGFloat = animation.pattern == .scapularRetraction ? 10 * p : 0
            var shoulders = Path()
            shoulders.move(to: CGPoint(x: centerX - 118 + squeeze, y: shoulderY + 10))
            shoulders.addCurve(
                to: CGPoint(x: centerX + 118 - squeeze, y: shoulderY + 10),
                control1: CGPoint(x: centerX - 54, y: shoulderY - 28),
                control2: CGPoint(x: centerX + 54, y: shoulderY - 28)
            )
            context.stroke(shoulders, with: .color(ink.opacity(0.42)), lineWidth: 10)
        }

        let offset = headOffset(pose: p, side: s)
        let headCenter = CGPoint(x: neckTop.x + offset.x, y: neckTop.y - 58 + offset.y)
        let headRect = CGRect(x: headCenter.x - 39, y: headCenter.y - 48, width: 78, height: 96)
        let jawDrop = jawDrop(pose: p)

        drawHighlights(in: &context, size: size, headRect: headRect, neckTop: neckTop, pose: p, side: s, seconds: seconds, rhythm: rhythm, endFrame: endFrame)

        var neck = Path()
        if isProfile {
            neck.move(to: CGPoint(x: neckTop.x - 14, y: neckTop.y + 40))
            neck.addLine(to: CGPoint(x: headCenter.x - 18, y: headCenter.y + 36))
            neck.move(to: CGPoint(x: neckTop.x + 16, y: neckTop.y + 40))
            neck.addLine(to: CGPoint(x: headCenter.x + 14, y: headCenter.y + 42))
        } else {
            neck.move(to: CGPoint(x: neckTop.x - 18, y: neckTop.y + 48))
            neck.addLine(to: CGPoint(x: headCenter.x - 20, y: headCenter.y + 40))
            neck.move(to: CGPoint(x: neckTop.x + 18, y: neckTop.y + 48))
            neck.addLine(to: CGPoint(x: headCenter.x + 20, y: headCenter.y + 40))
        }
        context.stroke(neck, with: .color(ink.opacity(0.62)), lineWidth: 4)

        // Nods and tilts turn the head about the top of the neck.
        var head = context
        let pivot = CGPoint(x: headRect.midX, y: headRect.maxY - 8)
        head.translateBy(x: pivot.x, y: pivot.y)
        head.rotate(by: headAngle(pose: p, side: s))
        head.translateBy(x: -pivot.x, y: -pivot.y)

        let headFill = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [AIscendTheme.Colors.surfaceHighlight.opacity(0.92), AIscendTheme.Colors.surfaceMuted.opacity(0.78)]),
            startPoint: CGPoint(x: headRect.minX, y: headRect.minY),
            endPoint: CGPoint(x: headRect.maxX, y: headRect.maxY)
        )
        head.fill(Path(ellipseIn: headRect), with: headFill)
        head.stroke(Path(ellipseIn: headRect), with: .color(AIscendTheme.Colors.borderStrong.opacity(0.8)), lineWidth: 1.5)

        if isProfile {
            // Side-on, facing right: nose and eye at the front, ear behind, jaw angle to chin.
            var nose = Path()
            nose.move(to: CGPoint(x: headRect.maxX - 4, y: headRect.midY - 16))
            nose.addQuadCurve(to: CGPoint(x: headRect.maxX - 3, y: headRect.midY + 4), control: CGPoint(x: headRect.maxX + 16, y: headRect.midY - 2))
            head.fill(nose, with: headFill)
            head.stroke(nose, with: .color(AIscendTheme.Colors.borderStrong.opacity(0.8)), lineWidth: 1.5)
            head.fill(Path(ellipseIn: CGRect(x: headRect.maxX - 22, y: headRect.midY - 18, width: 7, height: 5)), with: .color(ink.opacity(0.75)))
            var ear = Path()
            ear.addArc(center: CGPoint(x: headRect.midX - 10, y: headRect.midY - 2), radius: 8, startAngle: .degrees(-80), endAngle: .degrees(80), clockwise: true)
            head.stroke(ear, with: .color(ink.opacity(0.6)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            var jaw = Path()
            jaw.move(to: CGPoint(x: headRect.midX - 10, y: headRect.midY + 12))
            jaw.addLine(to: CGPoint(x: headRect.midX - 2, y: headRect.maxY - 12 + jawDrop))
            jaw.addQuadCurve(to: CGPoint(x: headRect.maxX - 8, y: headRect.maxY - 22 + jawDrop), control: CGPoint(x: headRect.midX + 22, y: headRect.maxY - 4 + jawDrop))
            head.stroke(jaw, with: .color(AIscendTheme.Colors.textPrimary.opacity(0.72)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            var mouth = Path()
            mouth.move(to: CGPoint(x: headRect.maxX - 16, y: headRect.midY + 17))
            mouth.addLine(to: CGPoint(x: headRect.maxX - 5, y: headRect.midY + 15))
            head.stroke(mouth, with: .color(ink.opacity(0.6)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        } else {
            for dx in [-14.0, 14.0] {
                let eye = CGRect(x: headRect.midX + dx - 4, y: headRect.midY - 12, width: 8, height: 5)
                head.fill(Path(ellipseIn: eye), with: .color(ink.opacity(0.7)))
            }
            var jaw = Path()
            jaw.move(to: CGPoint(x: headRect.minX + 18, y: headRect.midY + 24))
            jaw.addQuadCurve(
                to: CGPoint(x: headRect.maxX - 18, y: headRect.midY + 24),
                control: CGPoint(x: headRect.midX, y: headRect.maxY + 14 + jawDrop)
            )
            head.stroke(jaw, with: .color(AIscendTheme.Colors.textPrimary.opacity(0.72)), lineWidth: 3)
            head.stroke(jaw, with: .color(accent.opacity(0.36)), lineWidth: 1)
        }

        drawCues(in: &context, size: size, headRect: headRect, pose: p, side: s, seconds: seconds, rhythm: rhythm)
    }

    /// Head travel per pattern; side-on figures face right, so -x is "back".
    private func headOffset(pose p: CGFloat, side s: CGFloat) -> CGPoint {
        switch animation.pattern {
        case .neckCurl: CGPoint(x: 6 * p, y: 8 * p)                     // chin toward chest (with the nod)
        case .neckExtension: CGPoint(x: 4 * (1 - p), y: 7 * (1 - p))    // from chin-down back to neutral
        case .deepNeckFlexor: CGPoint(x: -4 * p, y: 3 * p)              // small nod
        case .chinTuck: CGPoint(x: -14 * p, y: 1 * p)                   // straight back, not down
        case .thoracicExtension: CGPoint(x: -8 * p, y: -8 * p)
        case .wallPosture: CGPoint(x: 12 * (1 - p), y: 2 * (1 - p))     // forward head settles over the shoulders
        case .sideNeckRaise: CGPoint(x: 8 * p * s, y: 3 * p)
        case .scmBrace: CGPoint(x: 8 * p * s, y: 0)
        default: .zero
        }
    }

    /// Clockwise is a nod for a right-facing head and a right tilt face-on.
    private func headAngle(pose p: CGFloat, side s: CGFloat) -> Angle {
        switch animation.pattern {
        case .neckCurl: .degrees(18 * p)
        case .neckExtension: .degrees(16 * (1 - p))
        case .deepNeckFlexor: .degrees(6 * p)
        case .thoracicExtension: .degrees(-10 * p)
        case .sideNeckRaise: .degrees(16 * p * s)
        default: .zero
        }
    }

    private func jawDrop(pose p: CGFloat) -> CGFloat {
        switch animation.pattern {
        case .jawResistance: 10 * p
        case .chewingProtocol: 7 * p
        default: 0
        }
    }

    private func drawHighlights(
        in context: inout GraphicsContext,
        size: CGSize,
        headRect: CGRect,
        neckTop: CGPoint,
        pose p: CGFloat,
        side s: CGFloat,
        seconds: Double,
        rhythm: FacialRepRhythm,
        endFrame: Bool
    ) {
        let accent = animation.accent.tint
        let effort = Double(0.26 + p * 0.30)
        switch animation.pattern {
        case .neckCurl, .deepNeckFlexor, .chinTuck:
            // Front of the neck.
            let rect = CGRect(x: headRect.midX + 2, y: headRect.maxY - 10, width: 30, height: 66)
            context.fill(Path(roundedRect: rect, cornerRadius: 14), with: .color(accent.opacity(effort)))
        case .neckExtension:
            // Back of the neck.
            let rect = CGRect(x: headRect.midX - 34, y: headRect.maxY - 18, width: 30, height: 72)
            context.fill(Path(roundedRect: rect, cornerRadius: 14), with: .color(accent.opacity(effort)))
        case .sideNeckRaise, .scmBrace:
            let x = s > 0 ? headRect.maxX - 24 : headRect.minX - 2
            let rect = CGRect(x: x, y: headRect.maxY - 6, width: 26, height: 80)
            context.fill(Path(roundedRect: rect, cornerRadius: 13), with: .color(accent.opacity(effort)))
        case .hyoidEngagement:
            let hyoid = CGRect(x: headRect.midX + 2, y: headRect.maxY + 10 - 10 * p, width: 34, height: 12)
            context.fill(Path(roundedRect: hyoid, cornerRadius: 6), with: .color(accent.opacity(effort + 0.1)))
        case .tonguePosture:
            break
        case .jawResistance:
            // Under-chin muscles open the jaw against the fist.
            let rect = CGRect(x: headRect.midX - 22, y: headRect.maxY - 12 + 6 * p, width: 44, height: 22)
            context.fill(Path(roundedRect: rect, cornerRadius: 10), with: .color(accent.opacity(effort)))
        case .chewingProtocol:
            let x = s > 0 ? headRect.maxX - 24 : headRect.minX + 6
            let masseter = CGRect(x: x, y: headRect.midY + 2, width: 18, height: 36)
            context.fill(Path(roundedRect: masseter, cornerRadius: 8), with: .color(accent.opacity(effort + 0.12)))
        case .wallPosture, .thoracicExtension:
            let stack = CGRect(x: size.width * 0.5 - 18, y: size.height * 0.52, width: 10, height: size.height * 0.42)
            context.fill(Path(roundedRect: stack, cornerRadius: 5), with: .color(accent.opacity(effort)))
        case .scapularRetraction:
            let travel = 26 * p
            let left = CGRect(x: size.width * 0.5 - 92 + travel, y: size.height * 0.74, width: 50, height: 24)
            let right = CGRect(x: size.width * 0.5 + 42 - travel, y: size.height * 0.74, width: 50, height: 24)
            context.fill(Path(roundedRect: left, cornerRadius: 12), with: .color(accent.opacity(effort)))
            context.fill(Path(roundedRect: right, cornerRadius: 12), with: .color(accent.opacity(effort)))
        case .breathingReset:
            let grow = 22 * p
            let ribs = CGRect(x: size.width * 0.5 - 54 - grow, y: size.height * 0.80 - 12 - grow * 0.4, width: 108 + grow * 2, height: 40 + grow * 0.8)
            context.stroke(Path(ellipseIn: ribs), with: .color(accent.opacity(0.30 + Double(p) * 0.35)), lineWidth: 3)
        case .facialRelaxation:
            // Forehead, eyes, jaw, tongue in turn; each zone fades as it lets go.
            let zones = [
                CGRect(x: headRect.minX + 14, y: headRect.minY + 10, width: 50, height: 18),
                CGRect(x: headRect.minX + 10, y: headRect.midY - 20, width: 58, height: 18),
                CGRect(x: headRect.minX + 12, y: headRect.midY + 14, width: 54, height: 26),
                CGRect(x: headRect.midX - 12, y: headRect.midY + 20, width: 24, height: 10)
            ]
            let zone = endFrame ? 2 : Int(max(seconds, 0) / rhythm.cycleSeconds) % zones.count
            let release = endFrame ? 0.5 : 1 - rhythm.phase(at: seconds)
            context.fill(Path(ellipseIn: zones[zone]), with: .color(accent.opacity(0.18 + release * 0.4)))
        case .lymphaticMassage:
            break
        }
    }

    /// Hands, arrows, words and paths drawn over the figure.
    private func drawCues(
        in context: inout GraphicsContext,
        size: CGSize,
        headRect: CGRect,
        pose p: CGFloat,
        side s: CGFloat,
        seconds: Double,
        rhythm: FacialRepRhythm
    ) {
        let accent = animation.accent.tint
        switch animation.pattern {
        case .chinTuck:
            arrow(in: &context, from: CGPoint(x: headRect.maxX + 30, y: headRect.midY + 6), to: CGPoint(x: headRect.maxX + 6, y: headRect.midY + 6), opacity: 0.35 + Double(p) * 0.5)
        case .neckCurl:
            arrow(in: &context, from: CGPoint(x: headRect.maxX + 22, y: headRect.minY + 18), to: CGPoint(x: headRect.maxX + 28, y: headRect.maxY - 4), opacity: 0.3 + Double(p) * 0.4)
        case .neckExtension, .thoracicExtension:
            arrow(in: &context, from: CGPoint(x: headRect.minX - 12, y: headRect.maxY - 6), to: CGPoint(x: headRect.minX - 16, y: headRect.minY + 22), opacity: 0.3 + Double(p) * 0.4)
        case .scmBrace:
            // Two fingertips at the jaw angle on the working side.
            let x = s > 0 ? headRect.maxX - 6 : headRect.minX - 10
            for dy in [0.0, 12.0] {
                let finger = CGRect(x: x, y: headRect.midY + 18 + dy, width: 16, height: 10)
                context.fill(Path(roundedRect: finger, cornerRadius: 5), with: .color(AIscendTheme.Colors.textPrimary.opacity(0.7)))
            }
        case .jawResistance:
            // A loose fist under the chin, moving with the jaw.
            let fist = CGRect(x: headRect.midX - 18, y: headRect.maxY + 6 + 10 * p, width: 36, height: 22)
            context.fill(Path(roundedRect: fist, cornerRadius: 9), with: .color(AIscendTheme.Colors.textPrimary.opacity(0.55)))
        case .scapularRetraction:
            let y = size.height * 0.70
            arrow(in: &context, from: CGPoint(x: size.width * 0.5 - 104, y: y), to: CGPoint(x: size.width * 0.5 - 70, y: y), opacity: 0.3 + Double(p) * 0.5)
            arrow(in: &context, from: CGPoint(x: size.width * 0.5 + 104, y: y), to: CGPoint(x: size.width * 0.5 + 70, y: y), opacity: 0.3 + Double(p) * 0.5)
        case .breathingReset:
            let word = rhythm.isInhaling(at: seconds) ? "Breathe in" : "Breathe out"
            context.draw(
                Text(word).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(accent),
                at: CGPoint(x: size.width * 0.5, y: size.height * 0.10)
            )
        case .chewingProtocol:
            let word = s < 0 ? "Left side" : "Right side"
            context.draw(
                Text(word).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(accent),
                at: CGPoint(x: s < 0 ? headRect.minX - 34 : headRect.maxX + 38, y: headRect.midY + 20)
            )
        case .lymphaticMassage:
            drawSweep(in: &context, headRect: headRect, side: s, seconds: seconds, rhythm: rhythm)
        default:
            break
        }
    }

    /// Chin → toward the ear → down the side of the neck, one side per sweep.
    private func drawSweep(in context: inout GraphicsContext, headRect: CGRect, side s: CGFloat, seconds: Double, rhythm: FacialRepRhythm) {
        let accent = animation.accent.tint
        let mx = headRect.midX
        func pt(_ dx: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: mx + dx * s, y: y) }
        var path = Path()
        path.move(to: pt(4, headRect.maxY - 6))
        path.addCurve(to: pt(46, headRect.midY + 12), control1: pt(26, headRect.maxY + 2), control2: pt(44, headRect.midY + 34))
        path.addCurve(to: pt(36, headRect.maxY + 74), control1: pt(54, headRect.midY + 50), control2: pt(46, headRect.maxY + 44))
        context.stroke(path, with: .color(accent.opacity(0.22)), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [3, 7]))

        let u = clock == nil ? 0 : rhythm.phase(at: seconds)
        let travel = reduceMotion ? 1 : min(u / 0.8, 1)
        let fade = reduceMotion ? 1 : (u < 0.8 ? 1 : 1 - (u - 0.8) / 0.2)
        let done = path.trimmedPath(from: 0, to: travel)
        context.stroke(done, with: .color(accent.opacity(0.75 * fade)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        if let tip = done.currentPoint {
            context.fill(Path(ellipseIn: CGRect(x: tip.x - 7, y: tip.y - 7, width: 14, height: 14)), with: .color(AIscendTheme.Colors.textPrimary.opacity(0.75 * fade)))
        }
    }

    private func arrow(in context: inout GraphicsContext, from: CGPoint, to: CGPoint, opacity: Double) {
        let color = animation.accent.tint.opacity(opacity)
        var line = Path()
        line.move(to: from)
        line.addLine(to: to)
        let angle = atan2(to.y - from.y, to.x - from.x)
        for wing in [CGFloat.pi * 0.8, -CGFloat.pi * 0.8] {
            line.move(to: to)
            line.addLine(to: CGPoint(x: to.x + 8 * cos(angle + wing), y: to.y + 8 * sin(angle + wing)))
        }
        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
    }

    private func drawAmbient(in context: inout GraphicsContext, size: CGSize) {
        let accent = animation.accent.tint
        let step = max(size.width / 8, 38)
        for index in 0...8 {
            let x = CGFloat(index) * step
            var line = Path()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x - size.width * 0.18, y: size.height))
            context.stroke(line, with: .color(AIscendTheme.Colors.borderSubtle.opacity(0.25)), lineWidth: 0.75)
        }
        context.fill(
            Path(ellipseIn: CGRect(x: size.width * 0.14, y: size.height * 0.08, width: size.width * 0.72, height: size.height * 0.62)),
            with: .radialGradient(
                Gradient(colors: [accent.opacity(0.20), accent.opacity(0.04), .clear]),
                center: CGPoint(x: size.width * 0.56, y: size.height * 0.30),
                startRadius: 8,
                endRadius: size.width * 0.44
            )
        )
    }

    private func drawProgressRail(in context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(x: 18, y: size.height - 22, width: size.width - 36, height: 4)
        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(AIscendTheme.Colors.borderSubtle))
        let progressRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width * min(max(progress, 0), 1), height: rect.height)
        context.fill(Path(roundedRect: progressRect, cornerRadius: 2), with: .color(animation.accent.tint.opacity(0.82)))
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
/// Every form guide, running on its own clock, for checking in previews and the simulator.
struct FacialTrainingGuideGallery: View {
    @State private var start = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(FacialTrainingExerciseLibrary.all) { exercise in
                    let rhythm = FacialRepRhythm.rhythm(for: exercise.animation.pattern, durationSeconds: exercise.baseDurationSeconds)
                    VStack(alignment: .leading, spacing: 6) {
                        TimelineView(.periodic(from: start, by: 0.5)) { timeline in
                            Text("\(exercise.name) · \(rhythm.counterLabel(at: timeline.date.timeIntervalSince(start).truncatingRemainder(dividingBy: Double(rhythm.durationSeconds))))")
                                .font(.headline)
                                .foregroundStyle(.white)
                        }
                        ExerciseAnimationView(
                            animation: exercise.animation,
                            progress: 0.5,
                            rhythm: rhythm,
                            clock: FacialSessionClock(banked: 0, runningSince: start)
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
