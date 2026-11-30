//
//  ResultsMetricVisuals.swift
//  AIscend
//

import Foundation
import SwiftUI

enum MetricScale {
    static func normalizedPosition(value: Double, domain: ClosedRange<Double>) -> Double {
        guard value.isFinite,
              domain.lowerBound.isFinite,
              domain.upperBound.isFinite,
              domain.upperBound > domain.lowerBound else {
            return 0.5
        }

        let clamped = min(max(value, domain.lowerBound), domain.upperBound)
        return (clamped - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
    }
}

enum MetricValueFormatter {
    static func number(_ value: Double, decimals: Int = 2) -> String {
        guard value.isFinite else { return "—" }
        return String(format: "%.\(decimals)f", value)
    }

    /// Up to two decimals with trailing zeros dropped: 1.00 → "1", 0.57 → "0.57", 46.20 → "46.2".
    static func compact(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        var text = String(format: "%.2f", value)
        while text.contains("."), text.hasSuffix("0") || text.hasSuffix(".") { text.removeLast() }
        return text == "-0" ? "0" : text
    }

    static func range(_ range: ClosedRange<Double>, decimals: Int = 2) -> String {
        "\(number(range.lowerBound, decimals: decimals))–\(number(range.upperBound, decimals: decimals))"
    }

    static func ordinal(_ value: Int) -> String {
        let remainder100 = value % 100
        let suffix: String
        if 11...13 ~= remainder100 {
            suffix = "th"
        } else {
            switch value % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(value)\(suffix)"
    }
}

/// Where a measured value sits against its ideal band, with direction.
/// The old badge said "Near ideal" for 0.57 against 1–4 without saying it was *below*;
/// this keeps the side so the copy can say "a touch flatter than ideal".
struct MetricReading: Equatable {
    enum Zone: Equatable {
        case ideal, nearLow, nearHigh, low, high
    }

    let zone: Zone

    init(value: Double, reference: MetricRatioReference) {
        let ideal = reference.placement.idealRange
        let isNear = reference.placement.warningRanges.contains { $0.contains(value) }
        if !value.isFinite || ideal.contains(value) {
            zone = .ideal
        } else if value < ideal.lowerBound {
            zone = isNear ? .nearLow : .low
        } else {
            zone = isNear ? .nearHigh : .high
        }
    }

    var tint: Color {
        switch zone {
        case .ideal: AIscendTheme.Colors.success
        case .nearLow, .nearHigh: AIscendTheme.Colors.warning
        case .low, .high: Color(hex: "FF8A9A")
        }
    }

    func headline(_ story: MetricStory) -> String {
        switch zone {
        case .ideal: "Right in the ideal range"
        case .nearLow: "A touch \(story.lowWord) than ideal"
        case .nearHigh: "A touch \(story.highWord) than ideal"
        case .low: "\(story.lowWord.capitalizedFirst) than ideal"
        case .high: "\(story.highWord.capitalizedFirst) than ideal"
        }
    }
}

/// Plain-words copy for one metric: what it changes about how you look, and the honest lever.
struct MetricStory {
    /// What this metric shapes in how you look.
    let looks: String
    /// What actually helps. For structural metrics this names what frames it, never a fix for bone.
    let lever: String
    /// False when the measurement itself is bone/structure and won't move with habits.
    let changeable: Bool
    var lowWord = "lower"
    var highWord = "higher"
    var unit = ""

    func format(_ value: Double) -> String {
        MetricValueFormatter.compact(value) + unit
    }

    func format(_ range: ClosedRange<Double>) -> String {
        "\(MetricValueFormatter.compact(range.lowerBound))–\(MetricValueFormatter.compact(range.upperBound))\(unit)"
    }

    static func story(for metricID: String) -> MetricStory? {
        stories[ScanResultPagePresentation.normalizedKey(metricID)]
    }

    private static let structural = "This one's bone, so I won't pretend it'll move."

    private static let stories: [String: MetricStory] = [
        // Eyes
        "canthaltilt": MetricStory(looks: "How lifted and alert your eyes read.", lever: "The angle is bone, but groomed brows and rested under-eyes make the whole eye area read more lifted.", changeable: false, lowWord: "flatter", highWord: "steeper", unit: "°"),
        "eyespacing": MetricStory(looks: "How balanced your eyes look across your face.", lever: "Spacing is fixed. Brow shape and a tidy gap between the brows change how it's framed.", changeable: false),
        "eyeaspectratio": MetricStory(looks: "How open or almond-shaped your eyes look.", lever: "Shape is fixed, but steady sleep and less morning puffiness make eyes look more open.", changeable: false, lowWord: "rounder", highWord: "longer"),
        "eyeseparationratio": MetricStory(looks: "How balanced your eyes look across your face.", lever: "Spacing is fixed. Brow shape and a tidy gap between the brows change how it's framed.", changeable: false, lowWord: "closer-set", highWord: "wider-set", unit: "%"),
        "eyebrowtype": MetricStory(looks: "The shape that frames your eyes.", lever: "Brows are one of the easiest features to change. Shaping and letting them grow in reshapes them in weeks.", changeable: true),
        "eyebrowtilt": MetricStory(looks: "Whether your brows read calm, sharp or tired.", lever: "Shaping the tail of each brow changes its angle within a couple of weeks.", changeable: true, lowWord: "flatter", highWord: "more arched", unit: "°"),
        "eyebrowsetness": MetricStory(looks: "How close your brows sit to your eyes.", lever: "Bone sets the base, but shaping the lower brow line shifts how high they read.", changeable: false),
        "eyebrowlowsetedness": MetricStory(looks: "How close your brows sit to your eyes.", lever: "Bone sets the base, but shaping the lower brow line shifts how high they read.", changeable: false),
        "eyebrowsymmetry": MetricStory(looks: "How even your brows look side to side.", lever: "Matching both brows when you groom is a quick, visible fix.", changeable: true),
        "eyebrowscolour": MetricStory(looks: "How much your brows stand out.", lever: "A clear brow gel or a light tint adds definition if you want it.", changeable: true),
        "intercanthalnasalwidthratio": MetricStory(looks: "How your eye spacing and nose width balance.", lever: "Both are structural. Brows and grooming change the frame around them.", changeable: false),
        // Harmony
        "faceshape": MetricStory(looks: "Your overall outline.", lever: "Bone sets the outline. Lower body fat and the right haircut change how it reads.", changeable: false),
        "facialsymmetry": MetricStory(looks: "How balanced your face looks side to side.", lever: "Mostly bone. Even grooming and posture remove the small asymmetries that come from habit.", changeable: false),
        "facialthirds": MetricStory(looks: "How evenly your face splits from top to bottom.", lever: "Bone sets the thirds. Your hairstyle changes how the top third reads.", changeable: false),
        "cheekboneprominence": MetricStory(looks: "How defined your midface looks.", lever: "Lower body fat and less puffiness show more of the cheekbones you already have.", changeable: true),
        "cheekbonesetness": MetricStory(looks: "Where your cheekbones sit, high or low.", lever: "Height is bone. Lower body fat makes it easier to see.", changeable: false, lowWord: "lower", highWord: "higher", unit: "%"),
        "fwhr": MetricStory(looks: "How broad and solid your face looks.", lever: "Structural. Lower body fat sharpens the frame around it.", changeable: false, lowWord: "narrower", highWord: "broader"),
        "facelength": MetricStory(looks: "Whether your face reads long or compact.", lever: "Structural. Volume on the sides or top of your hair changes how it reads.", changeable: false, lowWord: "shorter", highWord: "longer"),
        "noselengthratio": MetricStory(looks: "How your nose sits in your midface.", lever: structural, changeable: false),
        "nosewidth": MetricStory(looks: "How your nose sits in your midface.", lever: structural, changeable: false),
        "nosesymmetry": MetricStory(looks: "How straight your nose looks.", lever: structural, changeable: false),
        "philtrum": MetricStory(looks: "The space between your nose and lip.", lever: "Structural. A moustache or beard is the only thing that changes how it reads.", changeable: false),
        // Lips
        "colour": MetricStory(looks: "How healthy and defined your lips look.", lever: "Water and a lip balm with SPF change this within days.", changeable: true),
        "cupidsbow": MetricStory(looks: "How defined your upper lip looks.", lever: "The shape is fixed. Hydrated lips show the contour more clearly.", changeable: false, lowWord: "sharper", highWord: "flatter", unit: "°"),
        "cupidsbowdepth": MetricStory(looks: "How defined your upper lip looks.", lever: "The shape is fixed. Hydrated lips show the contour more clearly.", changeable: false),
        "fullness": MetricStory(looks: "How full your lips look.", lever: "Hydration helps a little. The shape itself is set.", changeable: false),
        "lowerliptoupperlipratio": MetricStory(looks: "How your top and bottom lip balance.", lever: structural, changeable: false, lowWord: "more top-heavy", highWord: "more bottom-heavy"),
        "mouthtonosewidth": MetricStory(looks: "How wide your smile sits under your nose.", lever: structural, changeable: false, lowWord: "narrower", highWord: "wider"),
        // Jaw
        "jawscore": MetricStory(looks: "The overall read of your jaw.", lever: "Body fat and posture move how your jaw reads more than anything else.", changeable: true),
        "chinroundness": MetricStory(looks: "How sharp or soft your chin looks.", lever: "Lower body fat and upright posture make the chin read sharper.", changeable: true, lowWord: "sharper", highWord: "rounder"),
        "chinlength": MetricStory(looks: "How strong your lower face looks.", lever: "Bone sets the length. Posture and facial hair change how it reads.", changeable: false, lowWord: "shorter", highWord: "longer"),
        "chinwidth": MetricStory(looks: "How wide your chin looks.", lever: "Structural. Facial hair can change how it reads.", changeable: false),
        "jawtobigonialclassification": MetricStory(looks: "How your jaw tapers toward the chin.", lever: "Bone sets the shape. Lower body fat shows more of it.", changeable: false),
        "frontjawvisibility": MetricStory(looks: "How clearly your jawline shows.", lever: "One of your most changeable reads: body fat, posture and lighting all move it.", changeable: true),
        // Side profile
        "chinprojection": MetricStory(looks: "How strong your profile looks.", lever: "Bone sets it. Head back over your shoulders, not forward, shows the chin you have.", changeable: false),
        "facialconvexityangle": MetricStory(looks: "How straight or curved your profile looks.", lever: structural, changeable: false, lowWord: "more curved", highWord: "flatter", unit: "°"),
        "gonialangle": MetricStory(looks: "How sharp the corner of your jaw looks.", lever: "Bone sets the angle. Lower body fat makes it easier to see.", changeable: false, lowWord: "sharper", highWord: "softer", unit: "°"),
        "sidejawvisibility": MetricStory(looks: "How clearly your jawline shows from the side.", lever: "One of your most changeable reads: body fat, posture and lighting all move it.", changeable: true),
        "mandible": MetricStory(looks: "Where your lower jaw sits in profile.", lever: "Structural. Good posture shows it at its best.", changeable: false),
        "overunderbite": MetricStory(looks: "How your upper and lower jaw line up.", lever: "This is a visual estimate, not a dental check. A dentist is the person to ask.", changeable: false),
        "ramusfaceheightratio": MetricStory(looks: "How tall and strong your jaw looks from the side.", lever: "Bone sets it. Lower body fat sharpens it.", changeable: false, lowWord: "shorter", highWord: "taller"),
        "browridgeprominence": MetricStory(looks: "How deep-set your eyes look from the side.", lever: structural, changeable: false),
        "nosebump": MetricStory(looks: "The line of your nose bridge.", lever: structural, changeable: false),
        "noseshape": MetricStory(looks: "Your nose's side silhouette.", lever: structural, changeable: false)
    ]
}

/// What Cendi says about one metric: a single short reaction, honest about what can move.
enum MetricCendiLine {
    static func line(reading: MetricReading?, story: MetricStory?) -> String {
        guard let story else { return "Here's what I measured from your photos." }
        switch reading?.zone {
        case .ideal?:
            return story.changeable ? "That's already working for you. Keep it that way." : "That's already working for you. Nothing to fix here."
        case .nearLow?, .nearHigh?:
            return story.changeable ? "So close. Small habits can tip this one over." : "Close to ideal. It's bone-deep, so I won't pretend it'll move."
        case .low?, .high?:
            return story.changeable ? "This is one of your easier wins. Here's what moves it." : "The number won't change, but what frames it can."
        case nil:
            return story.changeable ? "This one responds to habits. Here's how." : "This one's structural, so I'll work on what frames it."
        }
    }

    static func mood(_ reading: MetricReading?) -> AIscendMascot.Mood {
        switch reading?.zone {
        case .ideal?: .proud
        case .low?, .high?: .curious
        default: .happy
        }
    }
}

/// One compact visual: the reference bell curve with the ideal slice shaded green, a labelled
/// axis, and a "You" marker sitting on the curve. The curve draws in, then the marker drops on.
/// Values outside the scale pin to the edge with an arrow pointing off it.
struct MetricRangeVisual: View {
    let value: Double
    let reference: MetricRatioReference
    let story: MetricStory
    let reading: MetricReading

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var markerIn = false

    private var domain: ClosedRange<Double> { reference.placement.domain }
    private static let baseline: CGFloat = 96
    private static let peak: CGFloat = 34

    private func x(_ v: Double, _ width: CGFloat) -> CGFloat {
        width * CGFloat(MetricScale.normalizedPosition(value: v, domain: domain))
    }

    /// -1 below the scale, 1 above it, 0 on it.
    private var offScale: Int {
        guard value.isFinite else { return 0 }
        return value < domain.lowerBound ? -1 : (value > domain.upperBound ? 1 : 0)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let baseline = Self.baseline
            let ideal = reference.placement.idealRange
            let idealStart = x(ideal.lowerBound, width)
            let idealEnd = max(x(ideal.upperBound, width), idealStart + 3)
            let markerX = x(value, width)
            let markerY = curveY(at: MetricScale.normalizedPosition(value: value, domain: domain))
            let band = Path(CGRect(x: idealStart, y: 0, width: idealEnd - idealStart, height: baseline))

            ZStack(alignment: .topLeading) {
                curve(width: width, closed: true)
                    .fill(LinearGradient(colors: [AIscendTheme.Colors.accentGlow.opacity(0.20), AIscendTheme.Colors.accentGlow.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .opacity(Double(drawn))
                curve(width: width, closed: true)
                    .fill(LinearGradient(colors: [AIscendTheme.Colors.success.opacity(0.50), AIscendTheme.Colors.success.opacity(0.10)], startPoint: .top, endPoint: .bottom))
                    .clipShape(band)
                    .opacity(Double(drawn))
                Path { path in
                    for edge in [idealStart, idealEnd] {
                        path.move(to: CGPoint(x: edge, y: Self.peak - 4))
                        path.addLine(to: CGPoint(x: edge, y: baseline))
                    }
                }
                .stroke(AIscendTheme.Colors.success.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .opacity(Double(drawn))

                curve(width: width, closed: false)
                    .trim(from: 0, to: drawn)
                    .stroke(
                        LinearGradient(colors: [AIscendTheme.Colors.accentGlow.opacity(0.6), AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentGlow.opacity(0.6)], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )

                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: width, height: 6)
                    .offset(y: baseline - 3)
                Capsule()
                    .fill(AIscendTheme.Colors.success)
                    .frame(width: idealEnd - idealStart, height: 6)
                    .offset(x: idealStart, y: baseline - 3)

                marker(x: markerX, y: markerY, width: width)
                    .opacity(markerIn ? 1 : 0)
                    .offset(y: markerIn ? 0 : -8)

                // Axis labels: the two directions at the ends, the ideal range under its band.
                HStack {
                    Text(story.lowWord.capitalizedFirst)
                    Spacer(minLength: 8)
                    Text(story.highWord.capitalizedFirst)
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: width)
                .offset(y: baseline + 8)

                Text("Ideal \(story.format(ideal))")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(AIscendTheme.Colors.success)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(AIscendTheme.Colors.success.opacity(0.14)))
                    .position(x: min(max((idealStart + idealEnd) / 2, 52), width - 52), y: baseline + 38)
            }
        }
        .frame(height: Self.baseline + 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your value \(story.format(value)). Ideal range \(story.format(reference.placement.idealRange)). \(reading.headline(story)).")
        .onAppear {
            guard drawn == 0 else { return }
            if reduceMotion {
                drawn = 1
                markerIn = true
            } else {
                withAnimation(.easeOut(duration: 0.9).delay(0.1)) { drawn = 1 }
                withAnimation(ResultsMotion.gentleSpring.delay(0.85)) { markerIn = true }
            }
        }
    }

    /// "You" pill at the top, a stem down to a dot sitting on the curve.
    private func marker(x markerX: CGFloat, y markerY: CGFloat, width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.9), reading.tint.opacity(0.5)], startPoint: .top, endPoint: .bottom))
                .frame(width: 1.5, height: max(markerY - 22, 0))
                .position(x: markerX, y: 22 + max(markerY - 22, 0) / 2)
            HStack(spacing: 4) {
                if offScale < 0 { Image(systemName: "arrow.left") }
                Text("You · \(story.format(value))")
                    .monospacedDigit()
                if offScale > 0 { Image(systemName: "arrow.right") }
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(reading.tint.opacity(0.22)))
            .background(Capsule().fill(Color(hex: "2D1F55")))
            .overlay(Capsule().stroke(reading.tint.opacity(0.8), lineWidth: 1))
            .position(x: min(max(markerX, 56), width - 56), y: 11)
            Circle()
                .fill(Color.white)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(reading.tint, lineWidth: 3.5))
                .shadow(color: reading.tint.opacity(0.8), radius: 7)
                .position(x: markerX, y: markerY)
        }
    }

    /// Curve height at a 0...1 position along the scale.
    private func curveY(at t: Double) -> CGFloat {
        let v = domain.lowerBound + t * (domain.upperBound - domain.lowerBound)
        let sd = reference.curve.standardDeviation > 0 ? reference.curve.standardDeviation : 1
        let z = (v - reference.curve.mean) / sd
        let floor = Self.baseline - 4
        return floor - (floor - Self.peak) * CGFloat(exp(-0.5 * z * z))
    }

    /// Reference curve drawn across the scale's domain from the configured mean and spread.
    private func curve(width: CGFloat, closed: Bool) -> Path {
        Path { path in
            for index in 0...80 {
                let t = Double(index) / 80
                let point = CGPoint(x: CGFloat(t) * width, y: curveY(at: t))
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
            if closed {
                path.addLine(to: CGPoint(x: width, y: Self.baseline))
                path.addLine(to: CGPoint(x: 0, y: Self.baseline))
                path.closeSubpath()
            }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
