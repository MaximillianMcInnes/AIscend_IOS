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
        /// Bedtime: heavy lids that drift shut now and then, slow breathing, the odd yawn.
        case sleepy
        /// Glow-up story face: one continuous expression driven by `confidence`
        /// (0 unsure, worried brows, slight frown → 1 settled, confident smile) and
        /// `jawline`, so the story morphs one face instead of swapping two.
        case growing
        /// Eyes squeezed into > < with a big open laugh, chuckling up and down.
        case laughing
        /// Lids low and level, brows angled in, a set mouth: "let's do this".
        case determined
        /// Smiling eyes looking down and away under worried brows, a crooked smile, a sweat drop.
        case sheepish
        /// Deadpan: half lids and a flat mouth. Playful moments only, never at the user's result.
        case unimpressed
        /// Big sparkly eyes and an open grin, bouncing.
        case excited
    }

    /// What Cendi wears for an area of the app. Drawn on the face so it follows
    /// every breath, hop and tilt. Add a case and a `drawOutfit` branch for more.
    enum Outfit: String, CaseIterable, Equatable {
        case none
        /// Night cap with a pom-pom; floating Z's while sleepy.
        case sleep
        /// Soft spa headband with a bow.
        case skincare
        /// Striped sweatband and the odd bead of effort.
        case training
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
    var outfit: Outfit = .none
    /// 0...1, only read by `.growing`: unsure → confident.
    var confidence: CGFloat = 1
    /// 0...1 subtle jaw definition: the lower face tapers a little and picks up a contour shadow.
    var jawline: CGFloat = 0

    /// Canvas size relative to `size`, so glow and sparkles have room to fade out.
    private static let bleed: CGFloat = 1.5

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(acne, glowUp), AnimatablePair(confidence, jawline)) }
        set {
            acne = newValue.first.first
            glowUp = newValue.first.second
            confidence = newValue.second.first
            jawline = newValue.second.second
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
        // The halo glow reaches ~0.64 × size from the centre, past a size × size canvas,
        // where it was cut off into a visible square. Draw into a larger canvas that
        // overflows the same layout box, and keep taps to that box.
        .frame(width: size * Self.bleed, height: size * Self.bleed)
        .allowsHitTesting(false)
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(outfitAccessibilityText.map { "\(accessibilityText), \($0)" } ?? accessibilityText)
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
        case .sleepy: "AIscend face, sleepy"
        case .growing: confidence < 0.5 ? "AIscend face, unsure" : "AIscend face, confident"
        case .laughing: "AIscend face, laughing"
        case .determined: "AIscend face, determined"
        case .sheepish: "AIscend face, sheepish"
        case .unimpressed: "AIscend face, unimpressed"
        case .excited: "AIscend face, excited"
        }
    }

    private var outfitAccessibilityText: String? {
        switch outfit {
        case .none: nil
        case .sleep: "wearing a night cap"
        case .skincare: "wearing a spa headband"
        case .training: "wearing a sweatband"
        }
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size canvasSize: CGSize, time: Double) {
        let side = min(canvasSize.width, canvasSize.height) / Self.bleed
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let bob: CGFloat = switch mood {
        case .celebrating: -CGFloat(abs(sin(time * 5.2))) * side * 0.035
        case .waiting: CGFloat(sin(time * 0.8)) * side * 0.006
        // Chuckles come in bursts; excitement bounces.
        case .laughing: -CGFloat(abs(sin(time * 8.5)) * max(0, sin(time * 2 * .pi / 2.6))) * side * 0.016
        case .excited: -CGFloat(abs(sin(time * 6.5))) * side * 0.022
        case .happy, .proud, .curious, .sleepy, .growing, .determined, .sheepish, .unimpressed: 0
        default: CGFloat(sin(time * 1.6)) * side * 0.012
        }
        let faceCenter = CGPoint(x: center.x, y: center.y + bob)
        let radius = side * 0.44

        if Self.breathes(mood) {
            // Calm idle: slow breathing (a squash anchored at the base, not a bounce)
            // and now and then a small weight shift that holds for a while.
            let breath = CGFloat(sin(time * 2 * .pi / (mood == .sleepy ? 5.4 : 3.8)))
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
            if mood == .growing {
                // Unsure: slightly smaller, rounder eyes under worried brows. Confident:
                // full eyes with the lower lid lifted into a settled smile.
                let c = Self.smooth(confidence)
                let height = eyeHeight * (0.88 + 0.06 * c) * CGFloat(1 - 0.88 * blink)
                let eyeRect = CGRect(x: eyeCenter.x - eyeWidth / 2, y: eyeCenter.y - height / 2, width: eyeWidth, height: max(height, eyeWidth * 0.3))
                drawSmilingEye(in: &context, center: eyeCenter, width: eyeWidth, height: height, side: side, lift: 0.22 * c)
                drawGrowingBrow(in: &context, eyeTop: CGPoint(x: eyeCenter.x, y: eyeRect.minY), direction: direction, side: side, confidence: c)
            } else if mood == .surprised {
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
            } else if mood == .sleepy {
                // Heavy lids: a squat eye low in the socket under a soft lid line.
                let droop = max(sleepyDroop(at: time), blink)
                let lidded = eyeHeight * 0.4 * CGFloat(1 - 0.9 * droop)
                let lowered = CGPoint(x: eyeCenter.x, y: eyeCenter.y + eyeHeight * 0.22)
                drawEye(in: &context, center: lowered, width: eyeWidth * 1.08, height: lidded, side: side)
                drawLid(in: &context, center: CGPoint(x: lowered.x, y: lowered.y - lidded / 2), width: eyeWidth * 1.3, side: side)
            } else if mood == .celebrating {
                drawHappyEye(in: &context, center: eyeCenter, width: eyeWidth * 1.5, side: side)
            } else if mood == .laughing {
                drawSqueezedEye(in: &context, center: eyeCenter, width: eyeWidth * 1.3, direction: direction, side: side)
            } else if mood == .excited {
                let wide = CGPoint(x: eyeCenter.x, y: eyeCenter.y - eyeHeight * 0.03)
                drawEye(in: &context, center: wide, width: eyeWidth * 1.16, height: eyeHeight * 1.08 * CGFloat(1 - 0.88 * blink), side: side)
                drawEyeStar(in: &context, center: CGPoint(x: wide.x - eyeWidth * 0.12, y: wide.y - eyeHeight * 0.2), size: eyeWidth * 0.32, time: time)
            } else if mood == .determined {
                let lidded = eyeHeight * 0.62 * CGFloat(1 - 0.85 * blink)
                let lowered = CGPoint(x: eyeCenter.x, y: eyeCenter.y + eyeHeight * 0.16)
                drawEye(in: &context, center: lowered, width: eyeWidth * 1.06, height: lidded, side: side)
                drawSlantBrow(in: &context, eyeTop: CGPoint(x: lowered.x, y: lowered.y - lidded / 2), direction: direction, side: side, innerDrop: 0.028)
            } else if mood == .sheepish {
                drawSmilingEye(in: &context, center: eyeCenter, width: eyeWidth, height: eyeHeight * 0.82 * CGFloat(1 - 0.85 * blink), side: side, lift: 0.3)
                drawGrowingBrow(in: &context, eyeTop: CGPoint(x: eyeCenter.x, y: eyeCenter.y - eyeHeight * 0.41), direction: direction, side: side, confidence: 0)
            } else if mood == .unimpressed {
                // Half lids with a dead-level lid line.
                let lidded = eyeHeight * 0.46 * CGFloat(1 - 0.8 * blink)
                let lowered = CGPoint(x: eyeCenter.x, y: eyeCenter.y + eyeHeight * 0.24)
                drawEye(in: &context, center: lowered, width: eyeWidth * 1.08, height: lidded, side: side)
                var lid = Path()
                lid.move(to: CGPoint(x: lowered.x - eyeWidth * 0.75, y: lowered.y - lidded / 2))
                lid.addLine(to: CGPoint(x: lowered.x + eyeWidth * 0.75, y: lowered.y - lidded / 2))
                context.stroke(lid, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: side * 0.022, lineCap: .round))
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
        if mood == .sheepish, outfit != .training {
            drawSweatDrop(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }
        if outfit != .none {
            drawOutfit(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }

        if mood == .scanning {
            drawScan(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }
        if glowUp > 0.001 {
            drawSparkles(in: &context, center: faceCenter, radius: radius, side: side, time: time)
        }
    }

    // MARK: - Glow-up story

    /// Spot positions in face-radius units, plus a relative size.
    /// Ordered top to bottom: spots pop in array order, so a downward scan clears them as it passes.
    private static let acneSpots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (-0.18, -0.68, 0.8), (0.30, -0.62, 0.65), (-0.66, -0.04, 0.6),
        (0.70, 0.02, 0.55), (-0.55, 0.22, 1.0), (0.58, 0.28, 0.85),
        (0.20, 0.66, 0.75)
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
        let face = facePath(center: center, radius: radius)
        // Volume: a key light up and to the left falls off into a core shadow on the
        // lower right, like a lit sphere, instead of a flat diagonal fill.
        context.fill(face, with: .radialGradient(
            Gradient(stops: [
                .init(color: Color(red: 0.58, green: 0.38, blue: 1.0), location: 0),
                .init(color: AIscendTheme.Colors.accentPrimary, location: 0.42),
                .init(color: AIscendTheme.Colors.accentDeep, location: 1)
            ]),
            center: CGPoint(x: center.x - radius * 0.35, y: center.y - radius * 0.4),
            startRadius: 0,
            endRadius: radius * 1.75
        ))
        // Reflected light along the lower rim separates the face from the halo.
        context.drawLayer { rim in
            rim.clip(to: face)
            rim.addFilter(.blur(radius: radius * 0.08))
            rim.stroke(
                Path(ellipseIn: faceRect.insetBy(dx: radius * 0.04, dy: radius * 0.04).offsetBy(dx: radius * 0.05, dy: radius * 0.06)),
                with: .linearGradient(
                    Gradient(colors: [.clear, tint.opacity(0.55)]),
                    startPoint: CGPoint(x: center.x, y: center.y),
                    endPoint: CGPoint(x: center.x + radius * 0.4, y: center.y + radius)
                ),
                lineWidth: radius * 0.1
            )
        }
        if jawline > 0.001 {
            drawJawContour(in: &context, center: center, radius: radius, face: face)
        }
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

    /// Soft contour shadow under the cheeks that reads as a defined jaw, plus a thin
    /// highlight on the jaw edge.
    private func drawJawContour(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, face: Path) {
        let j = Double(Self.smooth(jawline))
        context.drawLayer { layer in
            layer.clip(to: face)
            layer.addFilter(.blur(radius: radius * 0.07))
            for direction in [-1.0, 1.0] {
                var contour = Path()
                contour.move(to: CGPoint(x: center.x + CGFloat(direction) * radius * 0.92, y: center.y + radius * 0.12))
                contour.addQuadCurve(
                    to: CGPoint(x: center.x + CGFloat(direction) * radius * 0.18, y: center.y + radius * 0.92),
                    control: CGPoint(x: center.x + CGFloat(direction) * radius * 0.78, y: center.y + radius * 0.8)
                )
                layer.stroke(contour, with: .color(Color(red: 0.04, green: 0.02, blue: 0.1).opacity(0.42 * j)), lineWidth: radius * 0.13)
            }
        }
        var edge = Path()
        edge.addArc(center: center, radius: radius * 0.985, startAngle: .degrees(32), endAngle: .degrees(148), clockwise: false)
        context.stroke(edge, with: .color(Color.white.opacity(0.16 * j)), style: StrokeStyle(lineWidth: radius * 0.018, lineCap: .round))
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
        case .growing: 0.14 + 0.32 * Double(Self.smooth(confidence))
        case .laughing, .excited: 0.62
        case .sheepish: 0.75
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
        case .growing:
            drawGrowingMouth(in: &context, center: center, side: side, time: time, look: look)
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
        case .sleepy:
            let yawn = yawnAmount(at: time)
            if yawn > 0.05 {
                let x = center.x + look.x * side * 0.015
                let y = center.y + side * 0.15
                let rect = CGRect(x: x - side * 0.045, y: y - side * 0.06 * yawn, width: side * 0.09, height: side * 0.12 * yawn)
                context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.9)))
                return
            }
            width = side * 0.13
            depth = side * 0.03
        case .curious:
            width = side * 0.17
            depth = side * 0.05
        case .proud:
            width = side * 0.27
            depth = side * 0.1
        case .happy, .scanning:
            width = side * 0.28
            depth = side * CGFloat(0.105 + 0.014 * sin(time * 1.3))
        case .laughing:
            width = side * 0.3
            depth = side * CGFloat(0.15 + 0.03 * abs(sin(time * 8.5)))
        case .excited:
            width = side * 0.3
            depth = side * 0.15
        case .determined:
            // A set line, the right corner tucked up a touch.
            drawMouthLine(in: &context, from: CGPoint(x: -0.1, y: 0.13), to: CGPoint(x: 0.1, y: 0.115), sag: 0.02, center: center, side: side, look: look)
            return
        case .sheepish:
            drawMouthLine(in: &context, from: CGPoint(x: -0.08, y: 0.12), to: CGPoint(x: 0.07, y: 0.135), sag: 0.035, center: center, side: side, look: look)
            return
        case .unimpressed:
            drawMouthLine(in: &context, from: CGPoint(x: -0.09, y: 0.145), to: CGPoint(x: 0.05, y: 0.14), sag: 0, center: center, side: side, look: look)
            return
        }

        let y = center.y + side * 0.12
        let x = center.x + look.x * side * 0.015
        var smile = Path()
        smile.move(to: CGPoint(x: x - width / 2, y: y))
        smile.addQuadCurve(to: CGPoint(x: x + width / 2, y: y), control: CGPoint(x: x, y: y + depth * 2))
        if mood == .celebrating || mood == .laughing || mood == .excited {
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

    /// Worried (inner ends up) at 0, level with a slight lift on one side at 1.
    private func drawGrowingBrow(in context: inout GraphicsContext, eyeTop: CGPoint, direction: Double, side: CGFloat, confidence c: CGFloat) {
        let doubt = 1 - c
        let halfWidth = side * 0.06
        let y = eyeTop.y - side * 0.045
        // Inner end sits toward the nose: -direction.
        let inner = CGPoint(x: eyeTop.x - CGFloat(direction) * halfWidth, y: y - side * 0.032 * doubt)
        let outer = CGPoint(x: eyeTop.x + CGFloat(direction) * halfWidth, y: y + side * 0.012 * doubt - side * (direction > 0 ? 0.012 : 0) * c)
        var brow = Path()
        brow.move(to: outer)
        brow.addQuadCurve(to: inner, control: CGPoint(x: eyeTop.x, y: y - side * (0.006 + 0.012 * c)))
        context.stroke(brow, with: .color(Color.white.opacity(0.55 + 0.25 * doubt)), style: StrokeStyle(lineWidth: side * 0.026, lineCap: .round))
    }

    /// One mouth curve from a small wavering frown to a wide, slightly lopsided smile.
    private func drawGrowingMouth(in context: inout GraphicsContext, center: CGPoint, side: CGFloat, time: Double, look: CGPoint) {
        let c = Self.smooth(confidence)
        let doubt = 1 - c
        let width = side * (0.15 + 0.12 * c)
        let wobble = side * 0.006 * doubt * CGFloat(sin(time * 2.4))
        let depth = side * (-0.03 + 0.135 * c) + wobble
        let y = center.y + side * (0.14 - 0.02 * c)
        let x = center.x + look.x * side * 0.015
        // The confident end lifts the right corner a touch: assured, not smug.
        let rightLift = side * 0.018 * c
        var mouth = Path()
        mouth.move(to: CGPoint(x: x - width / 2, y: y))
        mouth.addQuadCurve(to: CGPoint(x: x + width / 2, y: y - rightLift), control: CGPoint(x: x, y: y + depth))
        var glow = context
        glow.addFilter(.blur(radius: side * 0.02))
        glow.stroke(mouth, with: .color(Color.white.opacity(0.5 * Double(c))), style: StrokeStyle(lineWidth: side * 0.06, lineCap: .round))
        context.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: side * (0.045 + 0.01 * c), lineCap: .round))
    }

    /// The head outline. A circle until `jawline` > 0, then the lower half tapers
    /// slightly toward a soft chin. Kept subtle: about 6% of the radius at most.
    private func facePath(center: CGPoint, radius: CGFloat) -> Path {
        let j = Self.smooth(jawline)
        guard j > 0.001 else {
            return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        let k: CGFloat = 0.5523 // cubic circle constant
        let taper = radius * 0.07 * j
        let chin = radius * 0.025 * j
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addCurve(to: CGPoint(x: center.x + radius, y: center.y),
                      control1: CGPoint(x: center.x + radius * k, y: center.y - radius),
                      control2: CGPoint(x: center.x + radius, y: center.y - radius * k))
        path.addCurve(to: CGPoint(x: center.x, y: center.y + radius + chin),
                      control1: CGPoint(x: center.x + radius - taper * 0.4, y: center.y + radius * k),
                      control2: CGPoint(x: center.x + radius * k - taper, y: center.y + radius + chin))
        path.addCurve(to: CGPoint(x: center.x - radius, y: center.y),
                      control1: CGPoint(x: center.x - radius * k + taper, y: center.y + radius + chin),
                      control2: CGPoint(x: center.x - radius + taper * 0.4, y: center.y + radius * k))
        path.addCurve(to: CGPoint(x: center.x, y: center.y - radius),
                      control1: CGPoint(x: center.x - radius, y: center.y - radius * k),
                      control2: CGPoint(x: center.x - radius * k, y: center.y - radius))
        path.closeSubpath()
        return path
    }

    /// An open eye with an upward-curved lower lid: the "smiling eyes" of a pleased, composed face.
    private func drawSmilingEye(in context: inout GraphicsContext, center: CGPoint, width: CGFloat, height: CGFloat, side: CGFloat, lift: CGFloat = 0.24) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: max(height, width * 0.3))
        var lid = Path(CGRect(x: rect.minX - width, y: rect.minY - width, width: width * 3, height: rect.height + width * 2))
        lid.addEllipse(in: CGRect(x: rect.minX - width * 0.3, y: rect.maxY - height * lift, width: width * 1.6, height: height * 0.7))
        context.drawLayer { layer in
            layer.clip(to: lid, style: FillStyle(eoFill: true))
            drawEye(in: &layer, center: center, width: width, height: height, side: side)
        }
    }

    /// A short mouth stroke between two points (in `side` units from the face centre), bowed down by `sag`.
    private func drawMouthLine(in context: inout GraphicsContext, from a: CGPoint, to b: CGPoint, sag: CGFloat, center: CGPoint, side: CGFloat, look: CGPoint) {
        let x = center.x + look.x * side * 0.015
        let start = CGPoint(x: x + a.x * side, y: center.y + a.y * side)
        let end = CGPoint(x: x + b.x * side, y: center.y + b.y * side)
        var mouth = Path()
        mouth.move(to: start)
        mouth.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2 + sag * side))
        var glow = context
        glow.addFilter(.blur(radius: side * 0.02))
        glow.stroke(mouth, with: .color(Color.white.opacity(0.5)), style: StrokeStyle(lineWidth: side * 0.055, lineCap: .round))
        context.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.05, lineCap: .round))
    }

    /// A laughing eye squeezed shut: a chevron pointing toward the nose, > on the left and < on the right.
    private func drawSqueezedEye(in context: inout GraphicsContext, center: CGPoint, width: CGFloat, direction: Double, side: CGFloat) {
        let half = width / 2
        let inward = -CGFloat(direction)
        var chevron = Path()
        chevron.move(to: CGPoint(x: center.x - inward * half, y: center.y - half * 0.75))
        chevron.addLine(to: CGPoint(x: center.x + inward * half * 0.7, y: center.y))
        chevron.addLine(to: CGPoint(x: center.x - inward * half, y: center.y + half * 0.75))
        context.stroke(chevron, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.048, lineCap: .round, lineJoin: .round))
    }

    /// A twinkling four-point star inside an excited eye.
    private func drawEyeStar(in context: inout GraphicsContext, center: CGPoint, size: CGFloat, time: Double) {
        let length = size * CGFloat(0.8 + 0.2 * sin(time * 4))
        let waist = length * 0.25
        var star = Path()
        star.move(to: CGPoint(x: center.x, y: center.y - length))
        star.addQuadCurve(to: CGPoint(x: center.x + length, y: center.y), control: CGPoint(x: center.x + waist, y: center.y - waist))
        star.addQuadCurve(to: CGPoint(x: center.x, y: center.y + length), control: CGPoint(x: center.x + waist, y: center.y + waist))
        star.addQuadCurve(to: CGPoint(x: center.x - length, y: center.y), control: CGPoint(x: center.x - waist, y: center.y + waist))
        star.addQuadCurve(to: CGPoint(x: center.x, y: center.y - length), control: CGPoint(x: center.x - waist, y: center.y - waist))
        context.fill(star, with: .color(AIscendTheme.Colors.accentPrimary.opacity(0.75)))
    }

    /// A straight brow whose inner end drops toward the nose by `innerDrop` × side: focus.
    private func drawSlantBrow(in context: inout GraphicsContext, eyeTop: CGPoint, direction: Double, side: CGFloat, innerDrop: CGFloat) {
        let half = side * 0.06
        let y = eyeTop.y - side * 0.05
        var brow = Path()
        brow.move(to: CGPoint(x: eyeTop.x + CGFloat(direction) * half, y: y - side * innerDrop * 0.4))
        brow.addLine(to: CGPoint(x: eyeTop.x - CGFloat(direction) * half, y: y + side * innerDrop * 0.6))
        context.stroke(brow, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.032, lineCap: .round))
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

    private func drawLid(in context: inout GraphicsContext, center: CGPoint, width: CGFloat, side: CGFloat) {
        var lid = Path()
        lid.move(to: CGPoint(x: center.x - width / 2, y: center.y + side * 0.004))
        lid.addQuadCurve(to: CGPoint(x: center.x + width / 2, y: center.y + side * 0.004), control: CGPoint(x: center.x, y: center.y - side * 0.03))
        context.stroke(lid, with: .color(Color.white.opacity(0.75)), style: StrokeStyle(lineWidth: side * 0.022, lineCap: .round))
    }

    // MARK: - Outfits

    /// True when the face is drawn as a single still frame (Reduce Motion, share renders).
    private var isStill: Bool { !animated || reduceMotion }

    private func drawOutfit(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat, time: Double) {
        switch outfit {
        case .none:
            return
        case .sleep:
            drawNightCap(in: &context, center: center, radius: radius, side: side)
            if mood == .sleepy {
                drawFloatingZs(in: &context, center: center, radius: radius, side: side, time: time)
            }
        case .skincare:
            drawHeadband(in: &context, center: center, radius: radius, colors: [Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0xE8 / 255), Color(red: 0xFF / 255, green: 0xB3 / 255, blue: 0xD1 / 255)], stripe: nil)
            drawBow(in: &context, center: CGPoint(x: center.x + radius * 0.5, y: center.y - radius * 0.78), radius: radius)
        case .training:
            drawHeadband(in: &context, center: center, radius: radius, colors: [Color(red: 0xFF / 255, green: 0x5A / 255, blue: 0x6E / 255), Color(red: 0xE0 / 255, green: 0x31 / 255, blue: 0x4B / 255)], stripe: .white)
            drawSweatDrop(in: &context, center: center, radius: radius, side: side, time: time)
        }
    }

    /// A floppy night cap that sits over the top of the head and droops to the right.
    private func drawNightCap(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat) {
        let top = center.y - radius
        var cone = Path()
        cone.move(to: CGPoint(x: center.x - radius * 0.78, y: top + radius * 0.34))
        cone.addCurve(
            to: CGPoint(x: center.x + radius * 0.98, y: top + radius * 0.42),
            // Kept low so the peak stays inside the canvas, which clips.
            control1: CGPoint(x: center.x - radius * 0.5, y: top - radius * 0.1),
            control2: CGPoint(x: center.x + radius * 0.82, y: top - radius * 0.08)
        )
        cone.addCurve(
            to: CGPoint(x: center.x + radius * 0.74, y: top + radius * 0.3),
            control1: CGPoint(x: center.x + radius * 0.94, y: top + radius * 0.2),
            control2: CGPoint(x: center.x + radius * 0.84, y: top + radius * 0.18)
        )
        cone.closeSubpath()
        context.fill(cone, with: .linearGradient(
            Gradient(colors: [Color(red: 0x6F / 255, green: 0x7C / 255, blue: 0xFF / 255), Color(red: 0x3A / 255, green: 0x3F / 255, blue: 0xA8 / 255)]),
            startPoint: CGPoint(x: center.x - radius, y: top - radius * 0.2),
            endPoint: CGPoint(x: center.x + radius, y: top + radius * 0.4)
        ))
        // Little stars on the fabric.
        for (dx, dy) in [(-0.35, 0.12), (0.3, 0.09), (0.62, 0.22)] {
            let p = CGPoint(x: center.x + radius * dx, y: top + radius * dy)
            let r = radius * 0.035
            context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(0.7)))
        }
        // Soft band where the cap meets the head.
        var band = Path()
        band.move(to: CGPoint(x: center.x - radius * 0.84, y: top + radius * 0.36))
        band.addQuadCurve(to: CGPoint(x: center.x + radius * 0.8, y: top + radius * 0.34), control: CGPoint(x: center.x, y: top + radius * 0.04))
        context.stroke(band, with: .color(Color(red: 0xF1 / 255, green: 0xEC / 255, blue: 0xFF / 255)), style: StrokeStyle(lineWidth: radius * 0.16, lineCap: .round))
        let pom = CGPoint(x: center.x + radius * 0.98, y: top + radius * 0.44)
        let pr = radius * 0.13
        context.fill(Path(ellipseIn: CGRect(x: pom.x - pr, y: pom.y - pr, width: pr * 2, height: pr * 2)), with: .color(Color(red: 0xF1 / 255, green: 0xEC / 255, blue: 0xFF / 255)))
    }

    /// Z's that rise and fade beside the head for a few seconds, then pause.
    private func drawFloatingZs(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat, time: Double) {
        let origin = CGPoint(x: center.x - radius * 0.62, y: center.y - radius * 0.62)
        for index in 0..<3 {
            let progress: Double
            if isStill {
                // A still frame shows two settled Z's.
                guard index < 2 else { continue }
                progress = 0.35 + Double(index) * 0.3
            } else {
                let local = (time - Double(index) * 0.8).truncatingRemainder(dividingBy: 7)
                guard local >= 0, local < 2.4 else { continue }
                progress = local / 2.4
            }
            let fade = progress < 0.2 ? progress / 0.2 : max(0, 1 - (progress - 0.6) / 0.4)
            let point = CGPoint(
                x: origin.x - radius * 0.22 * CGFloat(progress) + radius * 0.06 * CGFloat(sin(progress * 6)),
                y: origin.y - radius * 0.55 * CGFloat(progress)
            )
            let letter = Text("z")
                .font(.system(size: side * (0.09 + 0.05 * CGFloat(progress)), weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.85 * min(fade, 1)))
            context.draw(context.resolve(letter), at: point)
        }
    }

    /// A band across the forehead, clipped to the head so it wraps the curve.
    private func drawHeadband(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, colors: [Color], stripe: Color?) {
        let head = Path(ellipseIn: CGRect(x: center.x - radius * 1.02, y: center.y - radius * 1.02, width: radius * 2.04, height: radius * 2.04))
        let bandTop = center.y - radius * 0.86
        let bandHeight = radius * 0.24
        var band = Path()
        band.move(to: CGPoint(x: center.x - radius * 1.1, y: bandTop + radius * 0.08))
        band.addQuadCurve(to: CGPoint(x: center.x + radius * 1.1, y: bandTop + radius * 0.08), control: CGPoint(x: center.x, y: bandTop - radius * 0.12))
        band.addLine(to: CGPoint(x: center.x + radius * 1.1, y: bandTop + bandHeight + radius * 0.08))
        band.addQuadCurve(to: CGPoint(x: center.x - radius * 1.1, y: bandTop + bandHeight + radius * 0.08), control: CGPoint(x: center.x, y: bandTop + bandHeight - radius * 0.12))
        band.closeSubpath()
        context.drawLayer { layer in
            layer.clip(to: head)
            layer.fill(band, with: .linearGradient(
                Gradient(colors: colors),
                startPoint: CGPoint(x: center.x, y: bandTop),
                endPoint: CGPoint(x: center.x, y: bandTop + bandHeight)
            ))
            if let stripe {
                for offset in [0.3, 0.7] {
                    var line = Path()
                    let y = bandTop + bandHeight * offset
                    line.move(to: CGPoint(x: center.x - radius * 1.1, y: y + radius * 0.08))
                    line.addQuadCurve(to: CGPoint(x: center.x + radius * 1.1, y: y + radius * 0.08), control: CGPoint(x: center.x, y: y - radius * 0.12))
                    layer.stroke(line, with: .color(stripe.opacity(0.9)), lineWidth: radius * 0.035)
                }
            }
        }
    }

    private func drawBow(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        let lobe = radius * 0.2
        let color = Color(red: 0xFF / 255, green: 0xB3 / 255, blue: 0xD1 / 255)
        for direction in [-1.0, 1.0] {
            var ear = Path(ellipseIn: CGRect(x: -lobe * 0.55, y: -lobe, width: lobe * 1.1, height: lobe * 2))
            ear = ear.applying(CGAffineTransform(rotationAngle: CGFloat(direction) * 0.6))
                .applying(CGAffineTransform(translationX: center.x + CGFloat(direction) * lobe * 0.55, y: center.y - lobe * 0.5))
            context.fill(ear, with: .color(color))
            context.stroke(ear, with: .color(Color.white.opacity(0.5)), lineWidth: radius * 0.02)
        }
        let knot = radius * 0.07
        context.fill(Path(ellipseIn: CGRect(x: center.x - knot, y: center.y - knot - lobe * 0.3, width: knot * 2, height: knot * 2)), with: .color(Color(red: 0xFF / 255, green: 0x8F / 255, blue: 0xBE / 255)))
    }

    /// A bead of effort that slides down beside the band every few seconds.
    private func drawSweatDrop(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, side: CGFloat, time: Double) {
        let progress: Double
        if isStill {
            progress = 0.3
        } else {
            let local = time.truncatingRemainder(dividingBy: 5.5)
            guard local < 1.4 else { return }
            progress = local / 1.4
        }
        let fade = 1 - max(0, (progress - 0.6) / 0.4)
        let tip = CGPoint(x: center.x + radius * 0.8, y: center.y - radius * 0.5 + radius * 0.3 * CGFloat(progress))
        let w = radius * 0.07
        var drop = Path()
        drop.move(to: tip)
        drop.addQuadCurve(to: CGPoint(x: tip.x, y: tip.y + w * 2.6), control: CGPoint(x: tip.x + w * 1.6, y: tip.y + w * 2.4))
        drop.addQuadCurve(to: tip, control: CGPoint(x: tip.x - w * 1.6, y: tip.y + w * 2.4))
        context.fill(drop, with: .color(Color(red: 0x9E / 255, green: 0xE7 / 255, blue: 0xFF / 255).opacity(0.9 * fade)))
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
        switch mood {
        case .happy, .proud, .curious, .sleepy, .growing, .determined, .sheepish, .unimpressed: true
        default: false
        }
    }

    /// Smoothstep, so expression parameters ease in and out even under linear animations.
    static func smooth(_ value: CGFloat) -> CGFloat {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// 0 = heavy-lidded, 1 = drifted shut. Every ~8s the eyes slowly close for a beat, then reopen.
    private func sleepyDroop(at time: Double) -> Double {
        let phase = time.truncatingRemainder(dividingBy: 8.3)
        guard phase > 6.2 else { return 0 }
        return sin((phase - 6.2) / 2.1 * .pi)
    }

    /// 0...1 mouth opening for the occasional slow yawn (~1.6s every ~13s).
    private func yawnAmount(at time: Double) -> CGFloat {
        let phase = time.truncatingRemainder(dividingBy: 13.1)
        guard phase > 2, phase < 3.6 else { return 0 }
        return CGFloat(sin((phase - 2) / 1.6 * .pi))
    }

    /// Stable pseudo-random 0..<1 per integer step.
    static func noise(_ index: Int, seed: Int) -> Double {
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
    static func irregularHold(time: Double, unit: Double, seed: Int, restChance: Double) -> CGFloat {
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
        case .sleepy:
            // Drowsy: eyes resting low, drifting slowly.
            return CGPoint(x: 0.25 * sin(time * 0.35), y: 0.35)
        case .uneasy:
            // Avoiding eye contact, glancing down and side to side.
            return CGPoint(x: 0.5 * sin(time * 0.9), y: 0.8)
        case .growing:
            // Eyes lift from the floor to you as confidence builds; the side-to-side
            // avoidance fades out with it.
            let doubt = 1 - Self.smooth(confidence)
            return CGPoint(x: 0.45 * doubt * sin(time * 0.9), y: 0.75 * doubt - 0.15 * (1 - doubt))
        case .mogging:
            // Locked on, just off-centre.
            return CGPoint(x: 0.2, y: 0)
        case .waiting:
            // Looking along the path toward where the user will come back.
            return CGPoint(x: 0.75 + 0.05 * sin(time * 0.5), y: 0.25)
        case .laughing:
            return CGPoint(x: 0, y: -0.3)
        case .excited:
            return CGPoint(x: 0.15 * sin(time * 2), y: -0.15)
        case .determined:
            // Locked on you.
            return .zero
        case .sheepish:
            // Can't quite look at you.
            return CGPoint(x: -0.5 + 0.08 * sin(time * 0.6), y: 0.55)
        case .unimpressed:
            return CGPoint(x: 0.35, y: 0.05)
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
