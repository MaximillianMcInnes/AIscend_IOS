//
//  AIscendMascot.swift
//  AIscend
//
//  The AIscend face: two tall eyes and a smile inside a soft glowing halo.
//  It blinks and glances around on its own, sweeps a scan line while working,
//  and squints into a grin when celebrating. Drawn with Canvas on a
//  TimelineView so it keeps moving inside sheets and page transitions.
//

import SwiftUI

struct AIscendMascot: View, Animatable {
    enum Mood: Equatable {
        /// Idle: blinks, glances, gentle float.
        case happy
        /// A scan line sweeps the face and landmark dots light up.
        case scanning
        /// Eyes drift up while it works something out.
        case thinking
        /// Eyes close into ^ ^ arcs with a wider grin and a bounce.
        case celebrating
        /// Sitting calmly at a checkpoint, looking down the path. Patient, never sad.
        case waiting
        /// The "before" shot: eyes down, wobbly mouth. Only for glow-up stories.
        case uneasy
        /// The "after" shot: low lids, one brow up, smirk. Mogging.
        case mogging
        /// A tap or a sudden event: round wide eyes and a small "o".
        case surprised
        /// Attentive: one eye a touch wider, eyes up and to the side, small smile.
        case curious
        /// Composed and pleased: smiling eyes, chin up, a settled smile.
        case proud
        /// A moment after an overexcited celebration: eyes wobble, mouth wavers.
        case dizzy
    }

    var mood: Mood = .happy
    var size: CGFloat = 120
    /// Draws the round halo the face sits in. Off for inline/compact uses.
    var showsHalo: Bool = true
    var tint: Color = AIscendTheme.Colors.accentGlow
    /// Off for still renders (share cards via ImageRenderer).
    var animated: Bool = true
    /// 0...1 breakouts on the face. Spots pop off one by one as it animates to 0.
    var acne: CGFloat = 0
    /// 0...1 glow-up: brighter halo and twinkling sparkles.
    var glowUp: CGFloat = 0
    /// Redraw rate for the idle motion. 30 is plenty for small inline faces; hero uses go higher.
    var frameRate: Double = 30
    /// Where a reaction wants the eyes (-1...1), blended over the idle glance by `gazeWeight`.
    /// This is how Cendi's eyes lead its movements.
    var gaze: CGPoint = .zero
    var gazeWeight: CGFloat = 0
    /// 1 is normal; above 1 the eyes widen.
    var eyeOpen: CGFloat = 1
    /// Stops the idle redraw, e.g. while scrolled offscreen. Holds the current frame.
    var isPaused = false

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(acne, glowUp) }
        set {
            acne = newValue.first
            glowUp = newValue.second
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aiscendIsScrolling) private var isScrolling
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if animated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / frameRate, paused: isScrolling || isPaused || scenePhase != .active)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, canvasSize in
                        draw(in: &context, size: canvasSize, time: time)
                    }
                }
            } else {
                Canvas { context, canvasSize in
                    draw(in: &context, size: canvasSize, time: 0.4)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch mood {
        case .happy: "AIscend face, smiling"
        case .scanning: "AIscend face, scanning"
        case .thinking: "AIscend face, thinking"
        case .celebrating: "AIscend face, celebrating"
        case .waiting: "AIscend face, waiting at a checkpoint"
        case .uneasy: "AIscend face, unsure"
        case .mogging: "AIscend face, confident"
        case .surprised: "AIscend face, surprised"
        case .curious: "AIscend face, curious"
        case .proud: "AIscend face, proud"
        case .dizzy: "AIscend face, a little dizzy"
        }
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size canvasSize: CGSize, time: Double) {
        let side = min(canvasSize.width, canvasSize.height)
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let bob: CGFloat = switch mood {
        case .celebrating: -CGFloat(abs(sin(time * 5.2))) * side * 0.035
        case .waiting: CGFloat(sin(time * 0.8)) * side * 0.006
        case .happy, .proud, .curious: 0
        default: CGFloat(sin(time * 1.6)) * side * 0.012
        }
        let faceCenter = CGPoint(x: center.x, y: center.y + bob)
        let radius = side * 0.44

        if Self.breathes(mood) {
            // Calm idle: slow breathing (a squash anchored at the base, not a bounce)
            // and now and then a small weight shift that holds for a while.
            let breath = CGFloat(sin(time * 2 * .pi / 3.8))
            let shift = Self.irregularHold(time: time, unit: 1.9, seed: 11, restChance: 0.55)
            let base = CGPoint(x: faceCenter.x, y: faceCenter.y + radius)
            context.translateBy(x: base.x + shift * side * 0.014, y: base.y)
            context.rotate(by: .degrees(Double(shift) * 2.2))
            context.scaleBy(x: 1 - 0.006 * breath, y: 1 + 0.014 * breath)
            context.translateBy(x: -base.x, y: -base.y)
        }

        if showsHalo {
            drawHalo(in: &context, center: faceCenter, radius: radius, time: time)
        }

        let idleLook = glance(at: time)
        let weight = min(max(gazeWeight, 0), 1)
        let look = CGPoint(
            x: idleLook.x + (gaze.x - idleLook.x) * weight,
            y: idleLook.y + (gaze.y - idleLook.y) * weight
        )
        let eyeHeight = side * 0.235 * eyeOpen
        let eyeWidth = side * 0.108 * (1 + (eyeOpen - 1) * 0.6)
        let eyeSpacing = side * 0.16
        let eyeY = faceCenter.y - side * 0.07 + look.y * side * 0.025
        let blink = blinkAmount(at: time)

        for direction in [-1.0, 1.0] {
            let eyeCenter = CGPoint(
                x: faceCenter.x + CGFloat(direction) * eyeSpacing + look.x * side * 0.03,
                y: eyeY
            )
            if mood == .surprised {
                drawEye(in: &context, center: eyeCenter, width: eyeWidth * 1.2, height: eyeHeight * 1.04, side: side)
            } else if mood == .curious {
                // The eye nearer the gaze opens a little wider, like a raised brow.
                let scale: CGFloat = direction > 0 ? 1.07 : 0.9
                drawEye(in: &context, center: eyeCenter, width: eyeWidth, height: eyeHeight * scale * CGFloat(1 - 0.88 * blink), side: side)
            } else if mood == .proud {
                drawSmilingEye(in: &context, center: eyeCenter, width: eyeWidth * 1.05, height: eyeHeight * 0.82 * CGFloat(1 - 0.85 * blink), side: side)
            } else if mood == .dizzy {
                // Each eye wobbles on its own little orbit, out of step with the other.
                let phase = time * 11 + (direction > 0 ? .pi * 0.7 : 0)
                let wobble = CGPoint(
                    x: eyeCenter.x + CGFloat(cos(phase)) * side * 0.014,
                    y: eyeCenter.y + CGFloat(sin(phase)) * side * 0.012
                )
                drawEye(in: &context, center: wobble, width: eyeWidth * 0.92, height: eyeHeight * 0.8, side: side)
            } else if mood == .celebrating {
                drawHappyEye(in: &context, center: eyeCenter, width: eyeWidth * 1.5, side: side)
            } else if mood == .mogging {
                // Low lids: a squat eye sitting where the bottom of the full eye was.
                let lidded = eyeHeight * 0.5 * CGFloat(1 - 0.8 * blink)
                let lowered = CGPoint(x: eyeCenter.x, y: eyeCenter.y + eyeHeight * 0.2)
                drawEye(in: &context, center: lowered, width: eyeWidth * 1.08, height: lidded, side: side)
                drawBrow(in: &context, eyeCenter: lowered, direction: direction, side: side)
            } else {
                drawEye(in: &context, center: eyeCenter, width: eyeWidth, height: eyeHeight * CGFloat(1 - 0.88 * blink), side: side)
            }
        }

        if showsHalo {
            drawCheeks(in: &context, center: faceCenter, side: side, look: look)
        }
        if acne > 0.001 {
            drawAcne(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }
        drawSmile(in: &context, center: faceCenter, side: side, time: time, look: look)

        if mood == .scanning {
            drawScan(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }
        if glowUp > 0.001 {
            drawSparkles(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }
    }

    // MARK: - Glow-up story

    /// Spot positions in face-radius units, plus a relative size.
    private static let acneSpots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (-0.55, 0.22, 1.0), (0.58, 0.28, 0.85), (-0.18, -0.68, 0.8),
        (0.30, -0.62, 0.65), (-0.66, -0.04, 0.6), (0.20, 0.66, 0.75),
        (0.70, 0.02, 0.55)
    ]

    private func drawAcne(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat, time: Double) {
        let red = Color(red: 0.98, green: 0.32, blue: 0.40)

        // General irritation on both cheeks fades with the spots.
        var irritation = context
        irritation.addFilter(.blur(radius: side * 0.04))
        for direction in [-1.0, 1.0] {
            let rect = CGRect(
                x: center.x + CGFloat(direction) * radius * 0.56 - side * 0.11,
                y: center.y + radius * 0.2 - side * 0.07,
                width: side * 0.22,
                height: side * 0.14
            )
            irritation.fill(Path(ellipseIn: rect), with: .color(red.opacity(0.3 * Double(acne))))
        }

        let count = Self.acneSpots.count
        // Each spot owns a short slice of the 1 → 0 range, so they pop in a staggered
        // order instead of all fading together.
        let window: CGFloat = 0.24
        for (index, spot) in Self.acneSpots.enumerated() {
            let start = CGFloat(count - 1 - index) / CGFloat(count - 1) * (1 - window)
            let amount = min(max((acne - start) / window, 0), 1)
            guard amount > 0 else { continue }

            // 0 = sitting on the face, 1 = gone. Swells for a beat, then bursts.
            let pop = 1 - amount
            let swell = min(pop / 0.35, 1)
            let shrink = max((pop - 0.35) / 0.65, 0)
            let point = CGPoint(x: center.x + spot.x * radius, y: center.y + spot.y * radius)
            let base = side * 0.03 * spot.size
            let r = base * (1 + 0.35 * swell) * (1 - shrink)

            if r > 0.2 {
                let rect = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
                let opacity = Double(1 - shrink)
                var halo = context
                halo.addFilter(.blur(radius: r * 0.8))
                halo.fill(Path(ellipseIn: rect.insetBy(dx: -r * 0.7, dy: -r * 0.7)), with: .color(red.opacity(0.55 * opacity)))
                context.fill(Path(ellipseIn: rect), with: .color(red.opacity(opacity)))
                context.fill(
                    Path(ellipseIn: CGRect(x: point.x - r * 0.45, y: point.y - r * 0.55, width: r * 0.6, height: r * 0.6)),
                    with: .color(Color.white.opacity(0.75 * opacity))
                )

                if mood == .scanning {
                    // "Detected" target ring that flares as the scan line passes the spot.
                    let flare = 0.5 + 0.5 * sin(time * 6 + Double(index) * 1.3)
                    let ring = rect.insetBy(dx: -r * 1.1, dy: -r * 1.1)
                    context.stroke(
                        Path(ellipseIn: ring),
                        with: .color(AIscendTheme.Colors.accentMint.opacity((0.45 + 0.5 * flare) * opacity)),
                        lineWidth: max(1, side * 0.008)
                    )
                }
            }

            if pop > 0.3 {
                // Clean-skin shockwave plus four sparks flying off.
                let burst = (pop - 0.3) / 0.7
                let fade = Double(1 - burst)
                let ringRadius = base * (1.2 + 2.6 * burst)
                context.stroke(
                    Path(ellipseIn: CGRect(x: point.x - ringRadius, y: point.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2)),
                    with: .color(AIscendTheme.Colors.accentMint.opacity(0.9 * fade)),
                    lineWidth: max(1, side * 0.012 * (1 - burst))
                )
                let sparkSize = base * 0.32 * (1 - burst)
                for k in 0..<4 {
                    let angle = Double(k) * .pi / 2 + Double(index) * 0.7
                    let distance = base * (1.1 + 3.2 * burst)
                    let spark = CGPoint(x: point.x + CGFloat(cos(angle)) * distance, y: point.y + CGFloat(sin(angle)) * distance)
                    context.fill(
                        Path(ellipseIn: CGRect(x: spark.x - sparkSize, y: spark.y - sparkSize, width: sparkSize * 2, height: sparkSize * 2)),
                        with: .color(Color.white.opacity(fade))
                    )
                }
            }
        }
    }

    private func drawBrow(in context: inout GraphicsContext, eyeCenter: CGPoint, direction: Double, side: CGFloat) {
        // Left brow sits low and flat, right brow is cocked up: the smug look.
        let isRaised = direction > 0
        let y = eyeCenter.y - side * (isRaised ? 0.15 : 0.1)
        let halfWidth = side * 0.065
        let tilt = side * (isRaised ? -0.025 : 0.012)
        var brow = Path()
        brow.move(to: CGPoint(x: eyeCenter.x - halfWidth, y: y + (isRaised ? -tilt : tilt)))
        brow.addQuadCurve(
            to: CGPoint(x: eyeCenter.x + halfWidth, y: y + (isRaised ? tilt : -tilt)),
            control: CGPoint(x: eyeCenter.x, y: y - side * (isRaised ? 0.03 : 0.012))
        )
        context.stroke(brow, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.035, lineCap: .round))
    }

    private func drawSparkles(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat, time: Double) {
        let sparkles: [(angle: Double, distance: CGFloat, size: CGFloat)] = [
            (-2.35, 1.22, 1.0), (-0.7, 1.28, 0.75), (0.35, 1.18, 0.6),
            (2.5, 1.2, 0.8), (1.3, 1.32, 0.5)
        ]
        context.blendMode = .plusLighter
        for (index, sparkle) in sparkles.enumerated() {
            let twinkle = 0.55 + 0.45 * sin(time * 3.2 + Double(index) * 1.7)
            let length = side * 0.075 * sparkle.size * glowUp * CGFloat(twinkle)
            guard length > 0.5 else { continue }
            let point = CGPoint(
                x: center.x + CGFloat(cos(sparkle.angle)) * radius * sparkle.distance,
                y: center.y + CGFloat(sin(sparkle.angle)) * radius * sparkle.distance
            )
            let waist = length * 0.22
            var star = Path()
            star.move(to: CGPoint(x: point.x, y: point.y - length))
            star.addQuadCurve(to: CGPoint(x: point.x + length, y: point.y), control: CGPoint(x: point.x + waist, y: point.y - waist))
            star.addQuadCurve(to: CGPoint(x: point.x, y: point.y + length), control: CGPoint(x: point.x + waist, y: point.y + waist))
            star.addQuadCurve(to: CGPoint(x: point.x - length, y: point.y), control: CGPoint(x: point.x - waist, y: point.y + waist))
            star.addQuadCurve(to: CGPoint(x: point.x, y: point.y - length), control: CGPoint(x: point.x - waist, y: point.y - waist))

            var glow = context
            glow.addFilter(.blur(radius: length * 0.35))
            glow.fill(star, with: .color(tint.opacity(0.9)))
            context.fill(star, with: .color(Color.white.opacity(0.95)))
        }
        context.blendMode = .normal
    }

    private func drawHalo(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, time: Double) {
        let pulse = 0.5 + 0.5 * sin(time * 2.1)
        let boost = Double(glowUp)
        let glowScale = 1.25 + 0.2 * glowUp
        let glowRect = CGRect(x: center.x - radius * glowScale, y: center.y - radius * glowScale, width: radius * glowScale * 2, height: radius * glowScale * 2)
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [tint.opacity(0.38 + 0.14 * pulse + 0.3 * boost), tint.opacity(0.08 + 0.12 * boost), .clear]),
                center: center,
                startRadius: radius * 0.4,
                endRadius: radius * glowScale
            )
        )

        let faceRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let face = Path(ellipseIn: faceRect)
        context.fill(face, with: .linearGradient(
            Gradient(colors: [AIscendTheme.Colors.accentPrimary.opacity(0.95), AIscendTheme.Colors.accentDeep.opacity(0.95)]),
            startPoint: CGPoint(x: faceRect.minX, y: faceRect.minY),
            endPoint: CGPoint(x: faceRect.maxX, y: faceRect.maxY)
        ))
        // Glassy top highlight.
        let highlight = Path(ellipseIn: CGRect(
            x: center.x - radius * 0.7, y: center.y - radius * 0.92,
            width: radius * 1.4, height: radius * 0.8
        ))
        context.fill(highlight, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.22), .clear]),
            startPoint: CGPoint(x: center.x, y: center.y - radius),
            endPoint: CGPoint(x: center.x, y: center.y - radius * 0.1)
        ))
        context.stroke(face, with: .color(Color.white.opacity(0.24)), lineWidth: max(1, radius * 0.025))

        // Slowly orbiting ring segment, the "ascend" spark.
        let angle = Angle.radians(time * 0.9)
        var ring = Path()
        ring.addArc(center: center, radius: radius * 1.12, startAngle: angle, endAngle: angle + .degrees(70), clockwise: false)
        var glow = context
        glow.addFilter(.blur(radius: radius * 0.05))
        glow.stroke(ring, with: .color(tint.opacity(0.9)), style: StrokeStyle(lineWidth: radius * 0.05, lineCap: .round))
        context.stroke(ring, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: radius * 0.02, lineCap: .round))
    }

    private func drawEye(in context: inout GraphicsContext, center: CGPoint, width: CGFloat, height: CGFloat, side: CGFloat) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: max(height, width * 0.3))
        let eye = Path(roundedRect: rect, cornerRadius: width / 2)
        var glow = context
        glow.addFilter(.blur(radius: side * 0.025))
        glow.fill(eye, with: .color(Color.white.opacity(0.7)))
        context.fill(eye, with: .color(.white))
        // A small lilac glint gives the eyes depth once they are open enough.
        if height > width * 1.2 {
            let glint = width * 0.32
            context.fill(
                Path(ellipseIn: CGRect(x: rect.midX - glint * 0.2, y: rect.minY + width * 0.28, width: glint, height: glint * 1.3)),
                with: .color(AIscendTheme.Colors.accentPrimary.opacity(0.28))
            )
        }
    }

    private func drawCheeks(in context: inout GraphicsContext, center: CGPoint, side: CGFloat, look: CGPoint) {
        let blush = Color(red: 1.0, green: 0.48, blue: 0.78)
        let opacity = switch mood {
        case .celebrating: 0.62
        case .proud: 0.55
        default: 0.42
        }
        var cheeks = context
        cheeks.addFilter(.blur(radius: side * 0.022))
        for direction in [-1.0, 1.0] {
            let x = center.x + CGFloat(direction) * side * 0.255 + look.x * side * 0.02
            let y = center.y + side * 0.075
            let rect = CGRect(x: x - side * 0.06, y: y - side * 0.035, width: side * 0.12, height: side * 0.07)
            cheeks.fill(Path(ellipseIn: rect), with: .color(blush.opacity(opacity)))
        }
    }

    private func drawHappyEye(in context: inout GraphicsContext, center: CGPoint, width: CGFloat, side: CGFloat) {
        var arc = Path()
        arc.move(to: CGPoint(x: center.x - width / 2, y: center.y + width * 0.2))
        arc.addQuadCurve(
            to: CGPoint(x: center.x + width / 2, y: center.y + width * 0.2),
            control: CGPoint(x: center.x, y: center.y - width * 0.55)
        )
        context.stroke(arc, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.05, lineCap: .round))
    }

    private func drawSmile(in context: inout GraphicsContext, center: CGPoint, side: CGFloat, time: Double, look: CGPoint) {
        let width: CGFloat
        let depth: CGFloat
        switch mood {
        case .celebrating:
            width = side * 0.32
            depth = side * 0.16
        case .thinking:
            width = side * 0.16
            depth = side * 0.035
        case .waiting:
            width = side * 0.2
            depth = side * 0.06
        case .uneasy:
            drawWobblyMouth(in: &context, center: center, side: side, time: time, look: look)
            return
        case .mogging:
            drawSmirk(in: &context, center: center, side: side)
            return
        case .surprised:
            drawSmallO(in: &context, center: center, side: side, look: look)
            return
        case .dizzy:
            drawWobblyMouth(in: &context, center: center, side: side, time: time * 2.4, look: look)
            return
        case .curious:
            width = side * 0.17
            depth = side * 0.05
        case .proud:
            width = side * 0.27
            depth = side * 0.1
        case .happy, .scanning:
            width = side * 0.28
            depth = side * CGFloat(0.105 + 0.014 * sin(time * 1.3))
        }

        let y = center.y + side * 0.12
        let x = center.x + look.x * side * 0.015
        var smile = Path()
        smile.move(to: CGPoint(x: x - width / 2, y: y))
        smile.addQuadCurve(to: CGPoint(x: x + width / 2, y: y), control: CGPoint(x: x, y: y + depth * 2))
        if mood == .celebrating {
            // Open grin: fill the mouth so the big moments read from across the room.
            var mouth = smile
            mouth.closeSubpath()
            context.fill(mouth, with: .color(Color.white.opacity(0.92)))
        }
        var glow = context
        glow.addFilter(.blur(radius: side * 0.02))
        glow.stroke(smile, with: .color(Color.white.opacity(0.6)), style: StrokeStyle(lineWidth: side * 0.06, lineCap: .round))
        context.stroke(smile, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.055, lineCap: .round))
    }

    /// An open eye with an upward-curved lower lid: the "smiling eyes" of a pleased, composed face.
    private func drawSmilingEye(in context: inout GraphicsContext, center: CGPoint, width: CGFloat, height: CGFloat, side: CGFloat) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: max(height, width * 0.3))
        var lid = Path(CGRect(x: rect.minX - width, y: rect.minY - width, width: width * 3, height: rect.height + width * 2))
        lid.addEllipse(in: CGRect(x: rect.minX - width * 0.3, y: rect.maxY - height * 0.24, width: width * 1.6, height: height * 0.7))
        context.drawLayer { layer in
            layer.clip(to: lid, style: FillStyle(eoFill: true))
            drawEye(in: &layer, center: center, width: width, height: height, side: side)
        }
    }

    private func drawSmallO(in context: inout GraphicsContext, center: CGPoint, side: CGFloat, look: CGPoint) {
        let x = center.x + look.x * side * 0.015
        let y = center.y + side * 0.15
        let rect = CGRect(x: x - side * 0.04, y: y - side * 0.045, width: side * 0.08, height: side * 0.09)
        var glow = context
        glow.addFilter(.blur(radius: side * 0.02))
        glow.stroke(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.6)), lineWidth: side * 0.05)
        context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: side * 0.045)
    }

    private func drawWobblyMouth(in context: inout GraphicsContext, center: CGPoint, side: CGFloat, time: Double, look: CGPoint) {
        let y = center.y + side * 0.14
        let x = center.x + look.x * side * 0.015
        let half = side * 0.1
        let wave = side * CGFloat(0.022 + 0.006 * sin(time * 2.4))
        var mouth = Path()
        mouth.move(to: CGPoint(x: x - half, y: y))
        mouth.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - half / 2, y: y - wave))
        mouth.addQuadCurve(to: CGPoint(x: x + half, y: y), control: CGPoint(x: x + half / 2, y: y + wave))
        context.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.045, lineCap: .round))
    }

    private func drawSmirk(in context: inout GraphicsContext, center: CGPoint, side: CGFloat) {
        // Lopsided: flat on the left, hooked up on the right.
        let y = center.y + side * 0.13
        let width = side * 0.26
        var smirk = Path()
        smirk.move(to: CGPoint(x: center.x - width / 2, y: y + side * 0.015))
        smirk.addQuadCurve(
            to: CGPoint(x: center.x + width / 2, y: y - side * 0.035),
            control: CGPoint(x: center.x + width * 0.12, y: y + side * 0.075)
        )
        var glow = context
        glow.addFilter(.blur(radius: side * 0.02))
        glow.stroke(smirk, with: .color(Color.white.opacity(0.6)), style: StrokeStyle(lineWidth: side * 0.06, lineCap: .round))
        context.stroke(smirk, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.055, lineCap: .round))
    }

    private func drawScan(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat, time: Double) {
        let cycle = (time * 0.65).truncatingRemainder(dividingBy: 1)
        // Ease the sweep so it slows at the edges.
        let progress = CGFloat(0.5 - 0.5 * cos(cycle * 2 * .pi))
        let y = center.y - radius * 0.85 + radius * 1.7 * progress
        let halfWidth = sqrt(max(radius * radius - (y - center.y) * (y - center.y), 0))

        var line = Path()
        line.move(to: CGPoint(x: center.x - halfWidth, y: y))
        line.addLine(to: CGPoint(x: center.x + halfWidth, y: y))
        var glow = context
        glow.addFilter(.blur(radius: side * 0.03))
        glow.stroke(line, with: .color(AIscendTheme.Colors.accentMint.opacity(0.9)), lineWidth: side * 0.05)
        context.stroke(line, with: .color(Color.white.opacity(0.95)), lineWidth: side * 0.012)

        // Landmark dots light up just after the line passes them.
        let landmarks: [CGPoint] = [
            CGPoint(x: -0.42, y: -0.40), CGPoint(x: 0.42, y: -0.40),
            CGPoint(x: -0.62, y: 0.05), CGPoint(x: 0.62, y: 0.05),
            CGPoint(x: 0, y: 0.08), CGPoint(x: -0.35, y: 0.55),
            CGPoint(x: 0.35, y: 0.55), CGPoint(x: 0, y: 0.78)
        ]
        for landmark in landmarks {
            let point = CGPoint(x: center.x + landmark.x * radius, y: center.y + landmark.y * radius)
            let distance = y - point.y
            guard distance > 0 else { continue }
            let fade = max(0, 1 - Double(distance / (radius * 0.9)))
            let dotRadius = side * 0.018
            context.fill(
                Path(ellipseIn: CGRect(x: point.x - dotRadius, y: point.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2)),
                with: .color(AIscendTheme.Colors.accentMint.opacity(0.25 + 0.75 * fade))
            )
        }
    }

    // MARK: - Motion

    /// 0 = open, 1 = closed. A quick blink every few seconds, with an occasional double blink.
    private func blinkAmount(at time: Double) -> Double {
        guard mood != .scanning, mood != .surprised, mood != .dizzy else { return 0 }
        if Self.breathes(mood) {
            return irregularBlink(at: time)
        }
        let period = 3.7
        let phase = time.truncatingRemainder(dividingBy: period)
        func pulse(_ start: Double) -> Double {
            let t = (phase - start) / 0.16
            guard t > 0, t < 1 else { return 0 }
            return sin(t * .pi)
        }
        let isDouble = Int(time / period) % 3 == 0
        return max(pulse(period - 0.2), isDouble ? pulse(period - 0.45) : 0)
    }

    /// Blinks land at uneven gaps (roughly every 2.5–6s), sometimes doubled, so the idle
    /// never settles into a metronome.
    private func irregularBlink(at time: Double) -> Double {
        let unit = 1.3
        let index = Int(floor(time / unit))
        let phase = time - Double(index) * unit
        guard Self.noise(index, seed: 3) < 0.36 else { return 0 }
        func pulse(_ start: Double) -> Double {
            let t = (phase - start) / 0.16
            guard t > 0, t < 1 else { return 0 }
            return sin(t * .pi)
        }
        let isDouble = Self.noise(index, seed: 5) < 0.18
        return max(pulse(0.9), isDouble ? pulse(0.62) : 0)
    }

    /// Moods that idle with breathing and weight shifts instead of a bob.
    private static func breathes(_ mood: Mood) -> Bool {
        mood == .happy || mood == .proud || mood == .curious
    }

    /// Stable pseudo-random 0..<1 per integer step.
    private static func noise(_ index: Int, seed: Int) -> Double {
        var x = UInt64(bitPattern: Int64(index &* 7919 &+ seed &* 104_729))
        x ^= x >> 33
        x = x &* 0xff51afd7ed558ccd
        x ^= x >> 33
        x = x &* 0xc4ceb9fe1a85ec53
        x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }

    /// A value in -1...1 that holds for whole steps and eases between them. Steps
    /// often repeat (or rest at 0), which reads as natural, uneven pauses.
    private static func irregularHold(time: Double, unit: Double, seed: Int, restChance: Double) -> CGFloat {
        func value(_ index: Int) -> Double {
            let roll = noise(index, seed: seed)
            guard roll >= restChance else { return 0 }
            let magnitude = 0.6 + 0.4 * noise(index, seed: seed + 1)
            return noise(index, seed: seed + 2) < 0.5 ? -magnitude : magnitude
        }
        let index = Int(floor(time / unit))
        let local = (time - Double(index) * unit) / unit
        let t = min(max((local - 0.7) / 0.3, 0), 1)
        let eased = t * t * (3 - 2 * t)
        return CGFloat(value(index) + (value(index + 1) - value(index)) * eased)
    }

    /// Where the eyes are pointing, in -1...1.
    private func glance(at time: Double) -> CGPoint {
        switch mood {
        case .surprised, .dizzy:
            return .zero
        case .curious:
            return CGPoint(x: 0.55 + 0.1 * sin(time * 0.7), y: -0.45)
        case .proud:
            // Chin up, eyes on you.
            return CGPoint(x: 0, y: -0.35)
        case .thinking:
            return CGPoint(x: 0.6 + 0.15 * sin(time * 1.1), y: -0.9)
        case .scanning:
            return CGPoint(x: sin(time * 1.3) * 0.8, y: 0)
        case .celebrating:
            return .zero
        case .uneasy:
            // Avoiding eye contact, glancing down and side to side.
            return CGPoint(x: 0.5 * sin(time * 0.9), y: 0.8)
        case .mogging:
            // Locked on, just off-centre.
            return CGPoint(x: 0.2, y: 0)
        case .waiting:
            // Looking along the path toward where the user will come back.
            return CGPoint(x: 0.75 + 0.05 * sin(time * 0.5), y: 0.25)
        case .happy:
            // Mostly looking at you; now and then a glance away that holds for a beat.
            return CGPoint(
                x: Self.irregularHold(time: time, unit: 2.1, seed: 23, restChance: 0.5) * 0.7,
                y: Self.irregularHold(time: time, unit: 2.1, seed: 31, restChance: 0.6) * 0.35
            )
        }
    }
}

/// The mascot with a speech bubble. Used wherever the app talks to the user directly
/// (home coach line, nudges, empty states) so the face reads as the app's voice.
struct AIscendMascotBubble: View {
    let message: String
    var mood: AIscendMascot.Mood = .happy
    var mascotSize: CGFloat = 64
    var tint: Color = AIscendTheme.Colors.accentGlow

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            AIscendMascot(mood: mood, size: mascotSize, tint: tint)
            Text(message)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .padding(.leading, 7)
                .background(
                    AIscendBubbleShape()
                        .fill(Color.white.opacity(0.09))
                )
                .overlay(
                    AIscendBubbleShape()
                        .stroke(tint.opacity(0.35), lineWidth: 1)
                )
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Rounded bubble with a small tail pointing left at the mascot.
private struct AIscendBubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tail: CGFloat = 7
        let body = CGRect(x: rect.minX + tail, y: rect.minY, width: rect.width - tail, height: rect.height)
        var path = Path(roundedRect: body, cornerRadius: 16, style: .continuous)
        path.move(to: CGPoint(x: body.minX, y: rect.midY - 6))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: body.minX, y: rect.midY + 6))
        path.closeSubpath()
        return path
    }
}

#Preview {
    HStack(spacing: 20) {
        AIscendMascot(mood: .happy, size: 120)
        AIscendMascot(mood: .scanning, size: 120)
    }
    .padding()
    .background(Color.black)
}
