//
//  MewingTongueAnimationView.swift
//  AIscend
//
//  Side-profile (sagittal) cross-section that demonstrates correct tongue
//  posture: the tongue starts low, the back third lifts first (the "NG"
//  cue), the whole tongue seals flat to the palate with the tip behind the
//  front teeth, then holds with light suction while breathing through the nose.
//
//  Driven by TimelineView rather than an onAppear repeatForever animation so it
//  keeps running inside sheets, lists and page transitions.
//

import SwiftUI

struct MewingTongueAnimationView: View {
    var accent: Color = AIscendTheme.Colors.accentGlow
    /// Hides the step captions for small thumbnails.
    var showsCaption: Bool = true
    /// Freezes the demo, e.g. while a training session is paused.
    var isPaused: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aiscendIsScrolling) private var isScrolling
    /// When this view appeared; the cycle is timed from here so it always opens on step 1.
    @State private var startDate: Date?

    static let cycleDuration: Double = 9
    /// How long step 1 is held before the cycle starts playing.
    static let startDelay: Double = 2

    struct Stage {
        let caption: String
        let detail: String
    }

    static let stages: [Stage] = [
        Stage(caption: "Tongue resting low", detail: "Where most people’s tongue sits by default."),
        Stage(caption: "Say “NG” — lift the back third", detail: "Feel the back of the tongue rise first."),
        Stage(caption: "Seal the whole tongue to the palate", detail: "Tip just behind the front teeth, no gaps."),
        Stage(caption: "Light suction hold", detail: "Lips closed, teeth lightly together, breathe through your nose."),
        Stage(caption: "Relax and repeat", detail: "Gentle pressure only — never force it.")
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 30.0, paused: startDate == nil || isScrolling || isPaused)) { timeline in
            let time = reduceMotion ? Self.cycleDuration * 0.6 : elapsed(at: timeline.date)
            let state = Self.state(at: time)

            VStack(spacing: showsCaption ? 10 : 0) {
                Canvas { context, size in
                    draw(in: &context, size: size, state: state, time: time)
                }
                .aspectRatio(1, contentMode: .fit)
                // Soft edges instead of a hard crop line through the head.
                .mask(EllipticalGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.62))

                if showsCaption {
                    stageTrack(time: time, stageIndex: state.stageIndex)

                    VStack(spacing: 3) {
                        Text("\(state.stageIndex + 1) · \(Self.stages[state.stageIndex].caption)\(holdSuffix(time: time, stageIndex: state.stageIndex))")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(Self.stages[state.stageIndex].detail)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: state.stageIndex)
                }
            }
        }
        .onAppear { startDate = .now }
        .onDisappear { startDate = nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tongue posture demonstration: lift the back of the tongue, seal the whole tongue to the roof of the mouth with the tip behind the front teeth, then hold lightly while breathing through the nose.")
    }

    /// Seconds into the cycle: zero (step 1) until `startDelay` has passed since appearing.
    private func elapsed(at date: Date) -> Double {
        guard let startDate else { return 0 }
        return max(date.timeIntervalSince(startDate) - Self.startDelay, 0)
    }

    /// Five segments that fill as the cycle moves through each stage.
    private func stageTrack(time: Double, stageIndex: Int) -> some View {
        let t = time.truncatingRemainder(dividingBy: Self.cycleDuration)
        let bounds = Self.stageBounds
        return HStack(spacing: 5) {
            ForEach(0..<Self.stages.count, id: \.self) { index in
                let range = bounds[index]
                let fill = min(max((t - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(accent)
                            .frame(width: proxy.size.width * (index < stageIndex ? 1 : (index == stageIndex ? fill : 0)))
                            .shadow(color: accent.opacity(index == stageIndex ? 0.7 : 0), radius: 4)
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.horizontal, 8)
        .accessibilityHidden(true)
    }

    /// Counts the hold down so the user knows how long to keep the seal.
    private func holdSuffix(time: Double, stageIndex: Int) -> String {
        guard stageIndex == 3 else { return "" }
        let t = time.truncatingRemainder(dividingBy: Self.cycleDuration)
        let remaining = Int(ceil(Self.stageBounds[3].upperBound - t))
        return " · \(max(remaining, 1))s"
    }

    private static let stageBounds: [ClosedRange<Double>] = [0...1.2, 1.2...2.8, 2.8...4.2, 4.2...7.6, 7.6...9]

    // MARK: - Timeline

    struct AnimationState {
        /// 0 = tongue low, 1 = fully sealed to the palate.
        let lift: Double
        /// Extra lift applied to the back of the tongue during the "NG" stage.
        let backBias: Double
        /// 0...1 suction glow + airflow visibility.
        let hold: Double
        let stageIndex: Int
    }

    static func state(at time: Double) -> AnimationState {
        let t = time.truncatingRemainder(dividingBy: cycleDuration)
        func ease(_ x: Double) -> Double {
            let c = min(max(x, 0), 1)
            return c * c * (3 - 2 * c)
        }

        switch t {
        case ..<1.2:
            return AnimationState(lift: 0, backBias: 0, hold: 0, stageIndex: 0)
        case ..<2.8:
            let p = ease((t - 1.2) / 1.6)
            return AnimationState(lift: 0.35 * p, backBias: 0.65 * p, hold: 0, stageIndex: 1)
        case ..<4.2:
            let p = ease((t - 2.8) / 1.4)
            return AnimationState(lift: 0.35 + 0.65 * p, backBias: 0.65 * (1 - p), hold: 0, stageIndex: 2)
        case ..<7.6:
            let p = ease((t - 4.2) / 0.6)
            return AnimationState(lift: 1, backBias: 0, hold: p, stageIndex: 3)
        default:
            let p = ease((t - 7.6) / 1.4)
            return AnimationState(lift: 1 - p, backBias: 0, hold: 1 - p, stageIndex: 4)
        }
    }

    // MARK: - Geometry
    //
    // Unit-square coordinates, face looking right. Tongue and palate points run
    // from the tip (behind the front teeth) to the root (towards the throat).

    private static let palatePoints: [(Double, Double)] = [
        (0.722, 0.572), (0.695, 0.548), (0.650, 0.532), (0.600, 0.530),
        (0.555, 0.540), (0.518, 0.560), (0.498, 0.588)
    ]
    /// Tongue resting low on the floor of the mouth, tip behind the lower teeth.
    private static let restTongue: [(Double, Double)] = [
        (0.720, 0.618), (0.690, 0.614), (0.645, 0.616), (0.600, 0.621),
        (0.555, 0.633), (0.520, 0.656), (0.502, 0.690)
    ]
    /// Tongue sealed flat to the palate, a hair below it along its whole length.
    private static let sealedTongue: [(Double, Double)] = palatePoints.enumerated().map { index, point in
        (point.0 - 0.002, point.1 + (index == 0 ? 0.016 : 0.013))
    }
    private static let nasalAirway: [(Double, Double)] = [
        (0.815, 0.530), (0.740, 0.505), (0.640, 0.494), (0.555, 0.497),
        (0.500, 0.520), (0.476, 0.565), (0.474, 0.700), (0.478, 0.880)
    ]

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize, state: AnimationState, time: Double) {
        // Frame the lower face so the tongue movement reads clearly.
        context.clip(to: Path(CGRect(origin: .zero, size: size)))
        let crop = CGRect(x: 0.26, y: 0.24, width: 0.66, height: 0.66)
        let w = size.width / crop.width
        let h = size.height / crop.height
        let unit = min(w, h)
        func p(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: (x - crop.minX) * w, y: (y - crop.minY) * h)
        }
        func points(_ list: [(Double, Double)]) -> [CGPoint] { list.map { p($0.0, $0.1) } }

        let contact = Self.ease((state.lift - 0.82) / 0.18)
        let pulse = 0.6 + 0.4 * (sin(time * 3.4) + 1) / 2

        // Ambient glow behind the mouth, stronger once the tongue is sealed.
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [accent.opacity(0.16 + 0.22 * contact * pulse), .clear]),
                center: p(0.62, 0.57),
                startRadius: 0,
                endRadius: 0.32 * unit
            )
        )

        // Head profile: dark glass fill with a neon outline.
        let head = Self.headPath(p)
        context.fill(head, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.025)]),
            startPoint: p(0.3, 0.1),
            endPoint: p(0.7, 1.0)
        ))
        var outlineGlow = context
        outlineGlow.addFilter(.blur(radius: unit * 0.018))
        outlineGlow.stroke(head, with: .color(accent.opacity(0.35)), lineWidth: unit * 0.012)
        context.stroke(head, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.85), accent]),
            startPoint: p(0.25, 0.1),
            endPoint: p(0.8, 0.9)
        ), style: StrokeStyle(lineWidth: unit * 0.006, lineCap: .round, lineJoin: .round))

        // Nasal passage and airway.
        let airway = Self.spline(through: points(Self.nasalAirway))
        context.stroke(airway, with: .color(Color.white.opacity(0.07)), style: StrokeStyle(lineWidth: unit * 0.014, lineCap: .round, lineJoin: .round))

        // Jawline sits behind the mouth and lights up during the hold — the
        // look this posture supports.
        var jaw = Path()
        jaw.move(to: p(0.700, 0.768))
        jaw.addQuadCurve(to: p(0.430, 0.690), control: p(0.550, 0.805))
        if state.hold > 0.01 {
            var jawGlow = context
            jawGlow.addFilter(.blur(radius: unit * 0.016))
            jawGlow.stroke(jaw, with: .color(accent.opacity(0.7 * state.hold)), lineWidth: unit * 0.022)
        }
        context.stroke(jaw, with: .color(Color.white.opacity(0.14 + 0.6 * state.hold)), style: StrokeStyle(lineWidth: unit * 0.005, lineCap: .round))

        // Oral cavity under the palate.
        let palate = points(Self.palatePoints)
        var cavity = Self.spline(through: palate)
        cavity.addLine(to: p(0.490, 0.790))
        cavity.addQuadCurve(to: p(0.640, 0.728), control: p(0.560, 0.780))
        cavity.addQuadCurve(to: p(0.722, 0.640), control: p(0.700, 0.700))
        cavity.closeSubpath()
        context.fill(cavity, with: .color(Color.black.opacity(0.62)))

        // Roof of the mouth.
        let palatePath = Self.spline(through: palate)
        context.stroke(palatePath, with: .color(Color(hex: "F9A8D4").opacity(0.55)), style: StrokeStyle(lineWidth: unit * 0.014, lineCap: .round))

        // Tongue: each point eases from rest to sealed; the back lifts first ("NG").
        var surface: [CGPoint] = []
        for index in Self.restTongue.indices {
            let backWeight = Double(index) / Double(Self.restTongue.count - 1)
            let localLift = min(1, state.lift + state.backBias * backWeight)
            let rest = Self.restTongue[index]
            let sealed = Self.sealedTongue[index]
            surface.append(p(rest.0 + (sealed.0 - rest.0) * localLift, rest.1 + (sealed.1 - rest.1) * localLift))
        }

        var tongue = Self.spline(through: surface)
        // The root curves down into the throat rather than ending in a hard edge.
        tongue.addQuadCurve(to: p(0.508, 0.762), control: p(0.492, 0.730))
        tongue.addQuadCurve(to: p(0.628, 0.712), control: p(0.552, 0.758))
        tongue.addQuadCurve(to: p(0.722, 0.640), control: p(0.700, 0.690))
        tongue.closeSubpath()
        context.fill(tongue, with: .linearGradient(
            Gradient(colors: [Color(hex: "FDA4AF"), Color(hex: "FB7185"), Color(hex: "9D174D")]),
            startPoint: p(0.6, 0.53),
            endPoint: p(0.6, 0.75)
        ))
        context.stroke(Self.spline(through: surface), with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: unit * 0.004, lineCap: .round))

        // Teeth sit in front of the tongue tip.
        let upperTooth = CGRect(origin: p(0.724, 0.563), size: CGSize(width: 0.024 * w, height: 0.036 * h))
        let lowerTooth = CGRect(origin: p(0.719, 0.603), size: CGSize(width: 0.023 * w, height: 0.032 * h))
        context.fill(Path(roundedRect: upperTooth, cornerRadius: unit * 0.006), with: .color(.white.opacity(0.92)))
        context.fill(Path(roundedRect: lowerTooth, cornerRadius: unit * 0.006), with: .color(.white.opacity(0.85)))

        // "Lift" chevrons rise above the tongue while it travels up.
        let lifting = (state.stageIndex == 1 || state.stageIndex == 2) ? 1 - contact : 0
        if lifting > 0.01 {
            for chevronIndex in 0..<2 {
                let travel = ((time * 1.3) + Double(chevronIndex) * 0.5).truncatingRemainder(dividingBy: 1)
                let anchor = state.stageIndex == 1 ? surface[5] : surface[2]
                let y = anchor.y - CGFloat(0.015 + 0.045 * travel) * h
                var chevron = Path()
                chevron.move(to: CGPoint(x: anchor.x - 0.022 * w, y: y + 0.012 * h))
                chevron.addLine(to: CGPoint(x: anchor.x, y: y))
                chevron.addLine(to: CGPoint(x: anchor.x + 0.022 * w, y: y + 0.012 * h))
                context.stroke(
                    chevron,
                    with: .color(accent.opacity(lifting * (1 - travel))),
                    style: StrokeStyle(lineWidth: unit * 0.007, lineCap: .round, lineJoin: .round)
                )
            }
        }

        // Seal: the palate lights up where the tongue presses, with a pressure
        // pulse sweeping from the tip to the back.
        if contact > 0.01 {
            var sealGlow = context
            sealGlow.addFilter(.blur(radius: unit * 0.02))
            sealGlow.stroke(palatePath, with: .color(accent.opacity(0.75 * contact * pulse)), lineWidth: unit * 0.03)
            context.stroke(palatePath, with: .color(accent.opacity(0.95 * contact)), style: StrokeStyle(lineWidth: unit * 0.008, lineCap: .round))

            let sweep = (time * 0.55).truncatingRemainder(dividingBy: 1)
            let spark = Self.point(along: palate, at: sweep)
            var sparkGlow = context
            sparkGlow.addFilter(.blur(radius: unit * 0.012))
            let sparkRadius = unit * 0.02
            sparkGlow.fill(
                Path(ellipseIn: CGRect(x: spark.x - sparkRadius, y: spark.y - sparkRadius, width: sparkRadius * 2, height: sparkRadius * 2)),
                with: .color(.white.opacity(0.9 * contact))
            )
        }

        if showsCaption, size.width > 200 {
            drawLabel("Roof of mouth", at: p(0.31, 0.50), to: palate[palate.count - 2], in: &context, unit: unit)
            drawLabel("Tongue", at: p(0.31, 0.66), to: surface[surface.count - 2], in: &context, unit: unit)
        }

        // Nasal breathing: air flows in through the nose and down the airway.
        if state.hold > 0.01 {
            let airPoints = points(Self.nasalAirway)
            let flow = (time * 0.42).truncatingRemainder(dividingBy: 1)
            for dot in 0..<6 {
                let u = (flow + Double(dot) / 6).truncatingRemainder(dividingBy: 1)
                let point = Self.point(along: airPoints, at: u)
                let radius = unit * 0.009
                context.fill(
                    Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(Color(hex: "7DD3FC").opacity(state.hold * sin(u * .pi)))
                )
            }
        }
    }

    /// A small caption, left-aligned at `anchor`, with a hairline leader to the part it names.
    private func drawLabel(_ title: String, at anchor: CGPoint, to target: CGPoint, in context: inout GraphicsContext, unit: CGFloat) {
        let text = context.resolve(Text(title).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(Color.white.opacity(0.75)))
        let textSize = text.measure(in: CGSize(width: 200, height: 40))
        var leader = Path()
        leader.move(to: CGPoint(x: anchor.x + textSize.width + 4, y: anchor.y))
        leader.addLine(to: target)
        context.stroke(leader, with: .color(Color.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 3]))
        context.fill(Path(ellipseIn: CGRect(x: target.x - 2, y: target.y - 2, width: 4, height: 4)), with: .color(.white.opacity(0.8)))
        context.draw(text, at: anchor, anchor: .leading)
    }

    private static func headPath(_ p: (Double, Double) -> CGPoint) -> Path {
        var head = Path()
        head.move(to: p(0.30, 1.0))
        head.addCurve(to: p(0.19, 0.56), control1: p(0.28, 0.84), control2: p(0.17, 0.70))
        head.addCurve(to: p(0.52, 0.07), control1: p(0.20, 0.30), control2: p(0.33, 0.08))
        head.addCurve(to: p(0.735, 0.30), control1: p(0.66, 0.07), control2: p(0.74, 0.17))
        head.addQuadCurve(to: p(0.750, 0.390), control: p(0.725, 0.350))
        head.addQuadCurve(to: p(0.835, 0.495), control: p(0.800, 0.430))
        head.addQuadCurve(to: p(0.770, 0.535), control: p(0.840, 0.530))
        head.addQuadCurve(to: p(0.785, 0.575), control: p(0.790, 0.550))
        head.addQuadCurve(to: p(0.765, 0.600), control: p(0.790, 0.595))
        head.addQuadCurve(to: p(0.775, 0.630), control: p(0.785, 0.610))
        head.addQuadCurve(to: p(0.755, 0.665), control: p(0.765, 0.650))
        head.addQuadCurve(to: p(0.765, 0.735), control: p(0.785, 0.700))
        head.addQuadCurve(to: p(0.640, 0.790), control: p(0.730, 0.780))
        head.addQuadCurve(to: p(0.580, 1.0), control: p(0.580, 0.830))
        head.closeSubpath()
        return head
    }

    private static func ease(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }

    /// Smooth open curve through the points (Catmull-Rom as cubic Béziers).
    private static func spline(through points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }
        for index in 0..<(points.count - 1) {
            let p0 = points[max(index - 1, 0)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(index + 2, points.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }

    /// Point at fraction `u` of a polyline's length.
    private static func point(along points: [CGPoint], at u: Double) -> CGPoint {
        guard points.count > 1 else { return points.first ?? .zero }
        var lengths: [CGFloat] = []
        for index in 1..<points.count {
            lengths.append(hypot(points[index].x - points[index - 1].x, points[index].y - points[index - 1].y))
        }
        var remaining = CGFloat(min(max(u, 0), 1)) * lengths.reduce(0, +)
        for (index, length) in lengths.enumerated() {
            if remaining <= length || index == lengths.count - 1 {
                let t = length > 0 ? min(remaining / length, 1) : 0
                let a = points[index]
                let b = points[index + 1]
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            remaining -= length
        }
        return points[points.count - 1]
    }
}

#Preview {
    MewingTongueAnimationView()
        .frame(width: 320)
        .padding()
        .background(Color.black)
}
