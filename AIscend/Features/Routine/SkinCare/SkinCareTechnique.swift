//
//  SkinCareTechnique.swift
//  AIscend
//
//  How each skincare phase is done, shown as a small looping demo on a face outline:
//  a fingertip spreading, circling, sweeping or tapping, water rinsing, the five-dot
//  sunscreen method, or "read the label" when only the product's directions apply.
//  Drawn in code, paused for Reduce Motion (the still frame still shows the path).
//

import SwiftUI

enum SkinCareTechnique: String, CaseIterable, Equatable {
    /// Smooth an even layer outward from the centre.
    case spread
    /// Small circles over damp skin.
    case cleanse
    /// Water splashed over the face.
    case rinse
    /// Leave it on; nothing to do but wait.
    case wait
    /// Five dots (forehead, cheeks, nose, chin), then spread to ears and neck.
    case sunscreen
    /// Follow the product's own directions.
    case label
    /// Centre out, then trace the lip line.
    case lips
    /// Tap along the orbital bone, inner to outer corner.
    case eyes
    /// Lymphatic-style glide: chin along the jaw to the ear, then down the neck.
    case sweep

    var symbol: String {
        switch self {
        case .spread: "hand.point.up.left.fill"
        case .cleanse: "hands.and.sparkles.fill"
        case .rinse: "drop.fill"
        case .wait: "hourglass"
        case .sunscreen: "sun.max.fill"
        case .label: "list.bullet.rectangle.portrait.fill"
        case .lips: "mouth.fill"
        case .eyes: "eye.fill"
        case .sweep: "hand.draw.fill"
        }
    }

    /// Seconds per loop of the demo.
    fileprivate var period: Double {
        switch self {
        case .cleanse: 1.6
        case .rinse: 1.4
        case .wait: 4
        case .sunscreen: 3.6
        case .label: 2.8
        case .lips: 2.4
        case .eyes: 2
        case .spread, .sweep: 2.2
        }
    }

    /// Where the fingertip is at `u` (0..<1 through one loop), in unit face space.
    /// Nil when this technique has no fingertip.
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
            // Taps along the orbital bone under the left eye, inner to outer.
            let t = u
            let x = 0.45 - 0.14 * t
            let y = 0.47 + 0.035 * sin(t * .pi)
            return CGPoint(x: x, y: y)
        case .rinse, .wait, .sunscreen, .label:
            return nil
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
            let time = reduceMotion ? technique.period * 0.6 : timeline.date.timeIntervalSinceReferenceDate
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
        case .cleanse: "Demo: small circles over the face"
        case .rinse: "Demo: rinse with water"
        case .wait: "Demo: leave it on and wait"
        case .sunscreen: "Demo: five dots, then spread to ears and neck"
        case .label: "Demo: follow the product label"
        case .lips: "Demo: centre out, then trace the lip line"
        case .eyes: "Demo: tap along the bone under the eye"
        case .sweep: "Demo: glide from chin along the jaw, then down the neck"
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let s = min(size.width, size.height)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
        let u = (time / technique.period).truncatingRemainder(dividingBy: 1)
        let line = GraphicsContext.Shading.color(Color.white.opacity(0.55))

        if technique == .label {
            drawLabel(in: &context, p: p, s: s, u: u)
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
            // Five dots appear one by one, then the layer spreads to the ears and neck.
            let dots = [p(0.5, 0.25), p(0.35, 0.56), p(0.65, 0.56), p(0.5, 0.54), p(0.5, 0.78)]
            let shown = min(Int(u / 0.12), 5)
            for dot in dots.prefix(shown) {
                context.fill(Path(ellipseIn: CGRect(x: dot.x - 0.03 * s, y: dot.y - 0.03 * s, width: 0.06 * s, height: 0.06 * s)), with: .color(Color.white.opacity(0.9)))
            }
            if u > 0.62 {
                let spread = CGFloat(min((u - 0.62) / 0.3, 1))
                var layer = context
                layer.opacity = 0.35 * Double(spread)
                layer.fill(face, with: .color(Color(hex: "FFE7A3")))
                var edges = Path()
                edges.move(to: p(0.2, 0.42)); edges.addLine(to: p(0.2, 0.58))
                edges.move(to: p(0.8, 0.42)); edges.addLine(to: p(0.8, 0.58))
                edges.move(to: p(0.38, 0.88)); edges.addLine(to: p(0.62, 0.88))
                layer.stroke(edges, with: .color(Color(hex: "FFE7A3")), style: StrokeStyle(lineWidth: s * 0.04, lineCap: .round))
            }
        default:
            break
        }

        // The fingertip, with a fading trail along its path.
        guard let tip = technique.fingertip(at: u) else { return }
        for step in stride(from: 8, through: 1, by: -1) {
            let back = u - Double(step) * 0.025
            guard back >= 0, let earlier = technique.fingertip(at: back) else { continue }
            let alpha = 0.35 * (1 - Double(step) / 9)
            context.fill(Path(ellipseIn: CGRect(x: (earlier.x - 0.02) * s, y: (earlier.y - 0.02) * s, width: 0.04 * s, height: 0.04 * s)), with: .color(tint.opacity(alpha)))
        }
        // Eye taps press in and out.
        let press = technique == .eyes ? 0.8 + 0.4 * abs(sin(u * 5 * .pi)) : 1
        let r = 0.05 * press
        var glow = context
        glow.addFilter(.blur(radius: s * 0.03))
        glow.fill(Path(ellipseIn: CGRect(x: (tip.x - r * 1.4) * s, y: (tip.y - r * 1.4) * s, width: r * 2.8 * s, height: r * 2.8 * s)), with: .color(tint.opacity(0.6)))
        context.fill(Path(ellipseIn: CGRect(x: (tip.x - r) * s, y: (tip.y - r) * s, width: r * 2 * s, height: r * 2 * s)), with: .color(tint))
        context.stroke(Path(ellipseIn: CGRect(x: (tip.x - r) * s, y: (tip.y - r) * s, width: r * 2 * s, height: r * 2 * s)), with: .color(.white), lineWidth: max(1, s * 0.012))
    }

    /// A product bottle whose directions get highlighted line by line.
    private func drawLabel(in context: inout GraphicsContext, p: (CGFloat, CGFloat) -> CGPoint, s: CGFloat, u: Double) {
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

#Preview("Techniques") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))]) {
        ForEach(SkinCareTechnique.allCases, id: \.self) { technique in
            VStack {
                SkinCareTechniqueAnimation(technique: technique)
                Text(technique.rawValue).foregroundStyle(.white)
            }
        }
    }
    .padding()
    .background(Color(hex: "0B0618"))
}
