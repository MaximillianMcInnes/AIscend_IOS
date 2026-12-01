//
//  SkinCareTechnique.swift
//  AIscend
//
//  How each skincare phase is done, shown as a small looping demo on a face outline:
//  fingertip circles, gentle presses, dot-and-smooth, a pea-sized retinoid, ring-finger
//  pats round the eyes, the sunscreen amount, water rinsing, or "read the label" when
//  only the product's directions apply. Every technique that teaches a method carries
//  the sources it was checked against (fetched 1 Dec 2026). Drawn in code; Reduce
//  Motion shows one still frame that still reads on its own.
//

import SwiftUI

extension SkinCareSources {
    static let rosaceaTips = GlowPlanSource(id: "aad_rosacea_tips", title: "American Academy of Dermatology: 7 rosacea skin care tips dermatologists recommend", url: "https://www.aad.org/public/diseases/rosacea/triggers/tips")
    static let nhsEmollients = GlowPlanSource(id: "nhs_emollients", title: "NHS: Emollients", url: "https://www.nhs.uk/conditions/emollients/")
    static let retinolHowTo = GlowPlanSource(id: "cc_retinol", title: "Cleveland Clinic: Retinol", url: "https://my.clevelandclinic.org/health/treatments/23293-retinol")
    static let eyeCream = GlowPlanSource(id: "cc_eye_cream", title: "Cleveland Clinic: How to choose the right eye cream", url: "https://health.clevelandclinic.org/hello-bright-eyes-how-to-pick-the-eye-cream-thats-right-for-you")
}

enum SkinCareTechnique: String, CaseIterable, Equatable {
    /// Smooth an even layer outward from the centre.
    case spread
    /// Fingertips in gentle circles over damp skin.
    case cleanse
    /// Gentle fingertip presses (serum, toner, essence). No scrubbing.
    case pressIn
    /// Dots on forehead, cheeks, nose and chin, then smoothed down without rubbing.
    case dotSpread
    /// A pea-sized amount, split into dots, spread thin; eye areas left clear.
    case peaSize
    /// Water splashed over the face.
    case rinse
    /// Leave it on; nothing to do but wait.
    case wait
    /// At least 1 teaspoon for the face (about two finger-lengths), then ears and neck.
    case sunscreen
    /// Follow the product's own directions.
    case label
    /// Centre out, then trace the lip line.
    case lips
    /// Ring finger, gentle pats along the bone under the eye.
    case eyes
    /// Lymphatic-style glide: chin along the jaw to the ear, then down the neck.
    case sweep

    var symbol: String {
        switch self {
        case .spread: "hand.point.up.left.fill"
        case .cleanse: "hands.and.sparkles.fill"
        case .pressIn: "hand.raised.fingers.spread.fill"
        case .dotSpread: "circle.grid.cross.fill"
        case .peaSize: "circle.circle.fill"
        case .rinse: "drop.fill"
        case .wait: "hourglass"
        case .sunscreen: "sun.max.fill"
        case .label: "list.bullet.rectangle.portrait.fill"
        case .lips: "mouth.fill"
        case .eyes: "eye.fill"
        case .sweep: "hand.draw.fill"
        }
    }

    /// One sourced line on how, shown under the demo. Nil when the demo teaches no method.
    var caption: String? {
        switch self {
        case .cleanse: "Fingertips in gentle circles, lukewarm water. Don't scrub."
        case .pressIn: "Gently with your fingertips. Don't scrub."
        case .dotSpread: "Dot it on, then smooth it down gently. Don't rub it in."
        case .peaSize: "About a pea-sized amount for the whole face, at bedtime."
        case .sunscreen: "At least 1 teaspoon for your face, about the length of two fingers. Then ears and neck."
        case .eyes: "A small amount, ring finger, gentle pats. No pulling."
        case .spread, .rinse, .wait, .label, .lips, .sweep: nil
        }
    }

    var sources: [GlowPlanSource] {
        switch self {
        case .cleanse: [SkinCareSources.rosaceaTips, SkinCareSources.faceWashing]
        case .pressIn: [SkinCareSources.faceWashing]
        case .dotSpread: [SkinCareSources.nhsEmollients]
        case .peaSize: [SkinCareSources.retinolHowTo]
        case .sunscreen: [SkinCareSources.applySunscreen]
        case .eyes: [SkinCareSources.eyeCream, SkinCareSources.productOrder]
        case .spread, .rinse, .wait, .label, .lips, .sweep: []
        }
    }

    /// Seconds per loop of the demo.
    fileprivate var period: Double {
        switch self {
        case .cleanse: 1.6
        case .rinse: 1.4
        case .wait: 4
        case .sunscreen: 5.2
        case .peaSize: 4.4
        case .dotSpread: 3.6
        case .pressIn: 2.8
        case .label: 2.8
        case .lips: 2.4
        case .eyes: 2.4
        case .spread, .sweep: 2.2
        }
    }

    /// The Reduce Motion frame: the moment that explains the technique on its own.
    fileprivate var stillPoint: Double {
        switch self {
        case .sunscreen: 0.3
        case .peaSize: 0.2
        case .dotSpread: 0.38
        case .pressIn: 0.12
        default: 0.6
        }
    }

    fileprivate static let cream = Color(hex: "FFE7A3")
    fileprivate static let dotSpots = [CGPoint(x: 0.5, y: 0.26), CGPoint(x: 0.35, y: 0.55), CGPoint(x: 0.65, y: 0.55), CGPoint(x: 0.5, y: 0.53), CGPoint(x: 0.5, y: 0.77)]

    /// Where the fingertip is at `u` (0..<1 through one loop), in unit face space.
    /// Nil when this technique has no fingertip at that moment.
    fileprivate func fingertip(at u: Double) -> CGPoint? {
        func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
        switch self {
        case .spread:
            // Two outward strokes: left cheek, then right cheek.
            let side: CGFloat = u < 0.5 ? -1 : 1
            let t = (u.truncatingRemainder(dividingBy: 0.5)) * 2
            return lerp(CGPoint(x: 0.5 + side * 0.04, y: 0.55), CGPoint(x: 0.5 + side * 0.2, y: 0.5), t)
        case .cleanse:
            // Small circles that hop between cheeks, forehead and chin.
            let spots = [CGPoint(x: 0.36, y: 0.56), CGPoint(x: 0.5, y: 0.27), CGPoint(x: 0.64, y: 0.56), CGPoint(x: 0.5, y: 0.75)]
            let spot = spots[min(Int(u * 4), 3)]
            let angle = u * 4 * 2 * .pi * 2
            return CGPoint(x: spot.x + 0.045 * cos(angle), y: spot.y + 0.035 * sin(angle))
        case .pressIn:
            // Still presses, no dragging: cheeks, forehead, chin.
            return Self.pressSpots[min(Int(u * 4), 3)]
        case .dotSpread:
            // Dots go on first, then one short downward stroke over each.
            guard u >= 0.4 else { return nil }
            let k = min(Int((u - 0.4) / 0.11), 4)
            let t = min((u - 0.4 - Double(k) * 0.11) / 0.11, 1)
            let dot = Self.dotSpots[k]
            return lerp(CGPoint(x: dot.x, y: dot.y - 0.02), CGPoint(x: dot.x, y: dot.y + 0.08), t)
        case .peaSize:
            // Outward strokes from each dot once the pea is split.
            guard u >= 0.5 else { return nil }
            let spots = [CGPoint(x: 0.5, y: 0.26), CGPoint(x: 0.36, y: 0.58), CGPoint(x: 0.64, y: 0.58), CGPoint(x: 0.5, y: 0.76)]
            let k = min(Int((u - 0.5) / 0.125), 3)
            let t = min((u - 0.5 - Double(k) * 0.125) / 0.125, 1)
            let from = spots[k]
            let to = CGPoint(x: from.x + (from.x - 0.5) * 0.9, y: from.y + (k == 0 ? -0.04 : (k == 3 ? 0.04 : 0.03)))
            return lerp(from, k == 0 ? CGPoint(x: 0.62, y: 0.24) : to, t)
        case .sweep:
            // Chin → jaw → just below the ear, then down the side of the neck.
            let chin = CGPoint(x: 0.5, y: 0.8), ear = CGPoint(x: 0.76, y: 0.55), collar = CGPoint(x: 0.68, y: 0.98)
            return u < 0.6 ? lerp(chin, ear, u / 0.6) : lerp(ear, collar, (u - 0.6) / 0.4)
        case .lips:
            // Out from the centre, then round the lip line.
            if u < 0.25 { return lerp(CGPoint(x: 0.5, y: 0.68), CGPoint(x: 0.39, y: 0.68), u / 0.25) }
            let angle = Double.pi + (u - 0.25) / 0.75 * 2 * .pi
            return CGPoint(x: 0.5 + 0.11 * cos(angle), y: 0.68 + 0.045 * sin(angle))
        case .eyes:
            // Four light pats along the bone under the left eye, inner to outer corner.
            let tap = min(Int(u * 4), 3)
            let t = Double(tap) / 3
            return CGPoint(x: 0.45 - 0.14 * t, y: 0.475 + 0.03 * sin(t * .pi))
        case .rinse, .wait, .sunscreen, .label:
            return nil
        }
    }

    fileprivate static let pressSpots = [CGPoint(x: 0.36, y: 0.57), CGPoint(x: 0.64, y: 0.57), CGPoint(x: 0.5, y: 0.27), CGPoint(x: 0.5, y: 0.76)]

    /// How far the fingertip is pressed in (0 lifted, 1 pressed) for tapping techniques.
    fileprivate func press(at u: Double) -> Double {
        switch self {
        case .pressIn: sin((u * 4).truncatingRemainder(dividingBy: 1) * .pi)
        case .eyes: sin((u * 4).truncatingRemainder(dividingBy: 1) * .pi)
        default: 0
        }
    }
}

/// A looping demo of one technique on a simple face outline.
struct SkinCareTechniqueAnimation: View {
    let technique: SkinCareTechnique
    var tint: Color = AIscendTheme.Colors.accentGlow
    var size: CGFloat = 120

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? technique.period * technique.stillPoint : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvasSize in
                draw(in: &context, size: canvasSize, time: time)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch technique {
        case .spread: "Demo: spread outward from the centre"
        case .cleanse: "Demo: fingertips in small circles over the face"
        case .pressIn: "Demo: gentle fingertip presses on cheeks, forehead and chin"
        case .dotSpread: "Demo: dots on forehead, cheeks, nose and chin, then smoothed down"
        case .peaSize: "Demo: a pea-sized amount, dotted and spread thinly, keeping clear of the eyes"
        case .rinse: "Demo: rinse with water"
        case .wait: "Demo: leave it on and wait"
        case .sunscreen: "Demo: a teaspoon of sunscreen, about two finger-lengths, spread over face, ears and neck"
        case .label: "Demo: follow the product label"
        case .lips: "Demo: centre out, then trace the lip line"
        case .eyes: "Demo: ring finger pats along the bone under the eye"
        case .sweep: "Demo: glide from chin along the jaw, then down the neck"
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let s = min(size.width, size.height)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
        func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x * s - r * s, y: c.y * s - r * s, width: r * 2 * s, height: r * 2 * s)) }
        let u = (time / technique.period).truncatingRemainder(dividingBy: 1)
        let line = GraphicsContext.Shading.color(Color.white.opacity(0.55))
        let cream = SkinCareTechnique.cream

        if technique == .label {
            drawLabel(in: &context, s: s, u: u)
            return
        }
        // The amount guide comes before the face appears.
        if technique == .sunscreen, u < 0.55 {
            drawSunscreenAmount(in: &context, s: s, u: u)
            return
        }

        // Face, neck, eyes and mouth.
        let face = Path(ellipseIn: CGRect(x: 0.22 * s, y: 0.12 * s, width: 0.56 * s, height: 0.74 * s))
        context.fill(face, with: .color(Color.white.opacity(0.05)))
        context.stroke(face, with: line, lineWidth: max(1.5, s * 0.018))
        var neck = Path()
        neck.move(to: p(0.4, 0.84)); neck.addLine(to: p(0.38, 1.0))
        neck.move(to: p(0.6, 0.84)); neck.addLine(to: p(0.62, 1.0))
        context.stroke(neck, with: line, lineWidth: max(1.5, s * 0.018))
        for x in [0.39, 0.61] as [CGFloat] {
            var eye = Path()
            eye.move(to: p(x - 0.05, 0.43))
            eye.addQuadCurve(to: p(x + 0.05, 0.43), control: p(x, 0.4))
            context.stroke(eye, with: line, style: StrokeStyle(lineWidth: max(1.5, s * 0.016), lineCap: .round))
        }
        var mouth = Path()
        mouth.move(to: p(0.44, 0.68))
        mouth.addQuadCurve(to: p(0.56, 0.68), control: p(0.5, 0.71))
        context.stroke(mouth, with: line, style: StrokeStyle(lineWidth: max(1.5, s * 0.016), lineCap: .round))

        switch technique {
        case .rinse:
            // Drops fall onto the face and splash.
            for index in 0..<5 {
                let phase = (u + Double(index) / 5).truncatingRemainder(dividingBy: 1)
                let x = 0.3 + CGFloat(index) * 0.1
                let y = -0.05 + CGFloat(phase) * 0.75
                let drop = Path(ellipseIn: CGRect(x: (x - 0.018) * s, y: y * s, width: 0.036 * s, height: 0.055 * s))
                context.fill(drop, with: .color(AIscendTheme.Colors.accentCyan.opacity(0.85 * (1 - phase * 0.6))))
            }
        case .wait:
            // A soft arc sweeping round the face, like time passing.
            var arc = Path()
            arc.addArc(center: p(0.5, 0.49), radius: 0.44 * s, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * u), clockwise: false)
            context.stroke(arc, with: .color(tint.opacity(0.8)), style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
        case .sunscreen:
            // The measured amount spreads over the face, then the ears and neck light up.
            let spread = CGFloat(min((u - 0.55) / 0.25, 1))
            var layer = context
            layer.opacity = 0.4 * Double(spread)
            layer.fill(face, with: .color(cream))
            if u > 0.78 {
                var edges = Path()
                edges.move(to: p(0.2, 0.42)); edges.addLine(to: p(0.2, 0.58))
                edges.move(to: p(0.8, 0.42)); edges.addLine(to: p(0.8, 0.58))
                edges.move(to: p(0.39, 0.9)); edges.addLine(to: p(0.61, 0.9))
                var rim = context
                rim.opacity = min((u - 0.78) / 0.1, 1)
                rim.stroke(edges, with: .color(cream), style: StrokeStyle(lineWidth: s * 0.045, lineCap: .round))
            }
        case .pressIn:
            // Each press leaves a soft patch where the product went in; a ripple shows the press.
            let current = min(Int(u * 4), 3)
            for (index, spot) in SkinCareTechnique.pressSpots.enumerated() where index <= current {
                let grown = index < current ? 1 : technique.press(at: u)
                context.fill(circle(spot, 0.08 * CGFloat(0.6 + 0.4 * grown)), with: .color(tint.opacity(0.3)))
            }
            let local = (u * 4).truncatingRemainder(dividingBy: 1)
            var ripple = context
            ripple.opacity = 1 - local
            ripple.stroke(circle(SkinCareTechnique.pressSpots[current], 0.04 + 0.08 * CGFloat(local)), with: .color(tint), lineWidth: max(1, s * 0.012))
        case .dotSpread:
            // Five dots appear, then each is smoothed downward into a thin patch.
            for (index, dot) in SkinCareTechnique.dotSpots.enumerated() where u >= Double(index) * 0.07 {
                let smoothStart = 0.4 + Double(index) * 0.11
                let t = CGFloat(min(max((u - smoothStart) / 0.11, 0), 1))
                let rect = CGRect(x: (dot.x - 0.028 - 0.05 * t) * s, y: (dot.y - 0.028) * s,
                                  width: (0.056 + 0.1 * t) * s, height: (0.056 + 0.11 * t) * s)
                context.fill(Path(ellipseIn: rect), with: .color(cream.opacity(0.92 - 0.62 * Double(t))))
            }
        case .peaSize:
            drawPea(in: &context, s: s, u: u, face: face, circle: circle)
        case .eyes:
            // A pat mark stays at each spot the ring finger touched.
            let taps = min(Int(u * 4), 3)
            for tap in 0...taps {
                let t = Double(tap) / 3
                let spot = CGPoint(x: 0.45 - 0.14 * t, y: 0.475 + 0.03 * sin(t * .pi))
                context.fill(circle(spot, 0.018), with: .color(tint.opacity(0.45)))
            }
        default:
            break
        }

        // The fingertip, with a fading trail along its path (taps leave no trail).
        guard let tip = technique.fingertip(at: u) else { return }
        let taps = technique == .pressIn || technique == .eyes
        if !taps {
            for step in stride(from: 8, through: 1, by: -1) {
                let back = u - Double(step) * 0.025
                guard back >= 0, let earlier = technique.fingertip(at: back) else { continue }
                context.fill(circle(earlier, 0.02), with: .color(tint.opacity(0.35 * (1 - Double(step) / 9))))
            }
        }
        // Presses: the fingertip lifts (bigger) and lands (smaller) instead of sliding.
        let r: CGFloat = taps ? 0.06 - 0.018 * CGFloat(technique.press(at: u)) : 0.05
        var glow = context
        glow.addFilter(.blur(radius: s * 0.03))
        glow.fill(circle(tip, r * 1.4), with: .color(tint.opacity(0.6)))
        context.fill(circle(tip, r), with: .color(tint))
        context.stroke(circle(tip, r), with: .color(.white), lineWidth: max(1, s * 0.012))
    }

    /// Pea first (product beside a real pea), then four small dots, then one thin layer
    /// that leaves the eye areas clear.
    private func drawPea(in context: inout GraphicsContext, s: CGFloat, u: Double, face: Path, circle: (CGPoint, CGFloat) -> Path) {
        let cream = SkinCareTechnique.cream
        if u < 0.3 {
            let pea = CGPoint(x: 0.42, y: 0.56), product = CGPoint(x: 0.58, y: 0.56)
            context.fill(circle(pea, 0.05), with: .color(AIscendTheme.Colors.accentMint.opacity(0.85)))
            context.stroke(circle(pea, 0.05), with: .color(.white.opacity(0.6)), lineWidth: max(1, s * 0.01))
            let grow = CGFloat(min(u / 0.18, 1))
            context.fill(circle(product, 0.05 * grow), with: .color(cream))
            context.draw(Text("= pea").font(.system(size: max(9, s * 0.09), weight: .heavy, design: .rounded)).foregroundStyle(.white),
                         at: CGPoint(x: 0.5 * s, y: 0.71 * s))
            return
        }
        let spots = [CGPoint(x: 0.5, y: 0.26), CGPoint(x: 0.36, y: 0.58), CGPoint(x: 0.64, y: 0.58), CGPoint(x: 0.5, y: 0.76)]
        if u < 0.5 {
            // The pea splits into four small dots.
            let t = CGFloat((u - 0.3) / 0.2)
            for spot in spots {
                let at = CGPoint(x: 0.5 + (spot.x - 0.5) * t, y: 0.56 + (spot.y - 0.56) * t)
                context.fill(circle(at, 0.028), with: .color(cream))
            }
            return
        }
        // One thin layer over the face; the eye areas stay clear.
        var layer = context
        layer.opacity = 0.32 * min((u - 0.5) / 0.4, 1)
        layer.fill(face, with: .color(cream))
        for x in [0.39, 0.61] as [CGFloat] {
            let zone = Path(ellipseIn: CGRect(x: (x - 0.085) * s, y: 0.37 * s, width: 0.17 * s, height: 0.13 * s))
            context.fill(zone, with: .color(Color(hex: "0B0618").opacity(0.75)))
            context.stroke(zone, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: max(1, s * 0.01), dash: [s * 0.02, s * 0.02]))
        }
    }

    /// AAD: at least 1 teaspoon for the face, about the length of the index and middle fingers.
    private func drawSunscreenAmount(in context: inout GraphicsContext, s: CGFloat, u: Double) {
        let cream = SkinCareTechnique.cream
        let caption = Font.system(size: max(9, s * 0.1), weight: .heavy, design: .rounded)
        if u < 0.32 {
            // A teaspoon fills.
            let bowl = CGRect(x: 0.2 * s, y: 0.34 * s, width: 0.4 * s, height: 0.28 * s)
            var handle = Path()
            handle.move(to: CGPoint(x: 0.58 * s, y: 0.46 * s))
            handle.addLine(to: CGPoint(x: 0.88 * s, y: 0.38 * s))
            context.stroke(handle, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: s * 0.05, lineCap: .round))
            context.fill(Path(ellipseIn: bowl), with: .color(.white.opacity(0.12)))
            context.stroke(Path(ellipseIn: bowl), with: .color(.white.opacity(0.7)), lineWidth: max(1.5, s * 0.018))
            let fill = CGFloat(min(u / 0.24, 1))
            let inner = bowl.insetBy(dx: bowl.width * 0.12 * (1 - fill) + s * 0.02, dy: bowl.height * 0.18 * (1 - fill) + s * 0.02)
            context.fill(Path(ellipseIn: inner), with: .color(cream.opacity(Double(fill))))
            context.draw(Text("1 tsp").font(caption).foregroundStyle(.white), at: CGPoint(x: 0.5 * s, y: 0.78 * s))
            return
        }
        // The same amount laid along two fingers.
        let t = CGFloat(min((u - 0.32) / 0.14, 1))
        for x in [0.38, 0.6] as [CGFloat] {
            let finger = Path(roundedRect: CGRect(x: (x - 0.08) * s, y: 0.12 * s, width: 0.16 * s, height: 0.62 * s), cornerRadius: 0.08 * s)
            context.fill(finger, with: .color(.white.opacity(0.08)))
            context.stroke(finger, with: .color(.white.opacity(0.6)), lineWidth: max(1.5, s * 0.016))
            let height = 0.54 * t
            let stripe = Path(roundedRect: CGRect(x: (x - 0.04) * s, y: (0.7 - height) * s, width: 0.08 * s, height: height * s), cornerRadius: 0.04 * s)
            context.fill(stripe, with: .color(cream))
        }
        context.draw(Text("2 fingers").font(caption).foregroundStyle(.white), at: CGPoint(x: 0.49 * s, y: 0.87 * s))
    }

    /// A product bottle whose directions get highlighted line by line.
    private func drawLabel(in context: inout GraphicsContext, s: CGFloat, u: Double) {
        let body = Path(roundedRect: CGRect(x: 0.3 * s, y: 0.26 * s, width: 0.4 * s, height: 0.66 * s), cornerRadius: 0.08 * s)
        let cap = Path(roundedRect: CGRect(x: 0.4 * s, y: 0.1 * s, width: 0.2 * s, height: 0.16 * s), cornerRadius: 0.03 * s)
        context.fill(body, with: .color(Color.white.opacity(0.08)))
        context.stroke(body, with: .color(Color.white.opacity(0.55)), lineWidth: max(1.5, s * 0.018))
        context.fill(cap, with: .color(Color.white.opacity(0.35)))
        let lines = 4
        let active = min(Int(u * Double(lines + 1)), lines - 1)
        for index in 0..<lines {
            let y = 0.46 + CGFloat(index) * 0.1
            let width: CGFloat = index == lines - 1 ? 0.18 : 0.28
            let bar = Path(roundedRect: CGRect(x: 0.36 * s, y: y * s, width: width * s, height: 0.04 * s), cornerRadius: 0.02 * s)
            context.fill(bar, with: .color(index == active ? tint : Color.white.opacity(0.3)))
        }
    }
}

/// The technique's sourced one-liner with its links, under a demo.
struct SkinCareTechniqueCaption: View {
    let technique: SkinCareTechnique

    var body: some View {
        if let caption = technique.caption {
            VStack(spacing: 2) {
                Text(caption)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                SkinCareSourceLinks(sources: technique.sources)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

#Preview("Techniques") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))]) {
            ForEach(SkinCareTechnique.allCases, id: \.self) { technique in
                VStack {
                    SkinCareTechniqueAnimation(technique: technique)
                    Text(technique.rawValue).foregroundStyle(.white)
                }
            }
        }
        .padding()
    }
    .background(Color(hex: "0B0618"))
}
