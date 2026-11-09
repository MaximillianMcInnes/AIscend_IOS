//
//  SkinCareBuilderWizardViews.swift
//  AIscend
//
//  Building blocks for the step-by-step skin care routine builder: the
//  "why skin matters" motivation page, the step progress header, large choice
//  cards, the animated building visual and the result tab bar.
//

import SwiftUI

// MARK: - Motivation

/// Opening page of the builder: an animated face whose skin clears as a scan
/// line passes, followed by research-backed reasons skin is worth the effort.
struct SkinGlowMotivationView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    private struct Reason: Identifiable {
        let id = UUID()
        let symbol: String
        let stat: String
        let title: String
        let detail: String
        let tint: Color
    }

    private let reasons: [Reason] = [
        Reason(
            symbol: "banknote.fill",
            stat: "$",
            title: "The beauty premium",
            detail: "People judged more attractive earn more on average — economists have measured it for decades.",
            tint: Color(hex: "34D399")
        ),
        Reason(
            symbol: "graduationcap.fill",
            stat: "A+",
            title: "Better grades",
            detail: "Studies of in-person classes found more attractive students received higher grades on average.",
            tint: Color(hex: "60A5FA")
        ),
        Reason(
            symbol: "eye.fill",
            stat: "0.1s",
            title: "First impressions",
            detail: "Even, clear skin is one of the strongest cues people read for health and attractiveness — in a glance.",
            tint: Color(hex: "F472B6")
        ),
        Reason(
            symbol: "calendar.badge.checkmark",
            stat: "4–12w",
            title: "Consistency compounds",
            detail: "Most routines show visible change within 4–12 weeks. The routine you keep beats the perfect one you don’t.",
            tint: AIscendTheme.Colors.accentGlow
        )
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            SkinClearingFaceVisual()
                .frame(height: 220)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("KEY PILLAR OF ATTRACTION")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                Text("Great skin pays off")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("Skin is the first thing people read on your face. Here’s why a routine is one of the highest-return habits you can build.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(reasons.enumerated()), id: \.element.id) { index, reason in
                    reasonRow(reason)
                        .opacity(revealed ? 1 : 0)
                        .offset(x: revealed || reduceMotion ? 0 : 40)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.82).delay(0.25 + Double(index) * 0.12),
                            value: revealed
                        )
                }
            }
        }
        .onAppear { revealed = true }
    }

    private func reasonRow(_ reason: Reason) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(reason.tint.opacity(0.16))
                VStack(spacing: 2) {
                    Image(systemName: reason.symbol)
                        .font(.system(size: 16, weight: .bold))
                    Text(reason.stat)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                }
                .foregroundStyle(reason.tint)
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 3) {
                Text(reason.title)
                    .aiscendTextStyle(.cardTitle)
                Text(reason.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(reason.tint.opacity(0.25), lineWidth: 1))
    }
}

/// A stylised face: blemish dots fade as a scan line sweeps down, then the
/// skin glows. Loops on a clock so it never stalls inside a sheet.
struct SkinClearingFaceVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let blemishes: [CGPoint] = [
        CGPoint(x: 0.36, y: 0.40), CGPoint(x: 0.62, y: 0.36), CGPoint(x: 0.42, y: 0.58),
        CGPoint(x: 0.58, y: 0.62), CGPoint(x: 0.50, y: 0.30), CGPoint(x: 0.66, y: 0.52),
        CGPoint(x: 0.34, y: 0.66), CGPoint(x: 0.47, y: 0.72)
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 3.0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4.5)
            let sweep = min(max((t - 0.4) / 2.2, 0), 1)
            let glow = min(max((t - 2.6) / 0.6, 0), 1) * (t > 4.1 ? max(0, 1 - (t - 4.1) / 0.4) : 1)

            Canvas { context, size in
                let side = min(size.width, size.height)
                let rect = CGRect(x: (size.width - side * 0.72) / 2, y: side * 0.04, width: side * 0.72, height: side * 0.92)
                let face = Path(ellipseIn: rect)

                context.fill(
                    Path(ellipseIn: rect.insetBy(dx: -24, dy: -24)),
                    with: .radialGradient(
                        Gradient(colors: [AIscendTheme.Colors.accentGlow.opacity(0.35 * glow), .clear]),
                        center: CGPoint(x: rect.midX, y: rect.midY),
                        startRadius: rect.width * 0.3,
                        endRadius: rect.width * 0.8
                    )
                )
                context.fill(face, with: .linearGradient(
                    Gradient(colors: [Color(hex: "F2C6A6"), Color(hex: "D9A07E")]),
                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                ))

                let eyeY = rect.minY + rect.height * 0.42
                for x in [0.36, 0.64] {
                    let eye = CGRect(x: rect.minX + rect.width * x - 9, y: eyeY - 4, width: 18, height: 8)
                    context.fill(Path(ellipseIn: eye), with: .color(Color(hex: "3B2A22").opacity(0.85)))
                }
                var mouth = Path()
                mouth.move(to: CGPoint(x: rect.midX - 18, y: rect.minY + rect.height * 0.74))
                mouth.addQuadCurve(
                    to: CGPoint(x: rect.midX + 18, y: rect.minY + rect.height * 0.74),
                    control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.74 + 10 * glow + 2)
                )
                context.stroke(mouth, with: .color(Color(hex: "9A4B4B")), style: StrokeStyle(lineWidth: 3, lineCap: .round))

                let sweepY = rect.minY + rect.height * sweep
                for point in Self.blemishes {
                    let position = CGPoint(x: rect.minX + rect.width * point.x, y: rect.minY + rect.height * point.y)
                    let cleared = position.y < sweepY
                    let r: CGFloat = 4.5
                    context.fill(
                        Path(ellipseIn: CGRect(x: position.x - r, y: position.y - r, width: r * 2, height: r * 2)),
                        with: .color(Color(hex: "C2615A").opacity(cleared ? 0 : 0.75))
                    )
                }

                if sweep > 0, sweep < 1 {
                    var line = Path()
                    line.move(to: CGPoint(x: rect.minX - 10, y: sweepY))
                    line.addLine(to: CGPoint(x: rect.maxX + 10, y: sweepY))
                    context.stroke(line, with: .color(AIscendTheme.Colors.accentGlow), lineWidth: 2.5)
                    var blurred = context
                    blurred.addFilter(.blur(radius: 6))
                    blurred.stroke(line, with: .color(AIscendTheme.Colors.accentGlow.opacity(0.8)), lineWidth: 8)
                }

                if glow > 0.05 {
                    for (index, angle) in stride(from: 0.0, to: 360.0, by: 60.0).enumerated() {
                        let radians = (angle + Double(index) * 8) * .pi / 180
                        let point = CGPoint(
                            x: rect.midX + cos(radians) * rect.width * 0.62,
                            y: rect.midY + sin(radians) * rect.height * 0.55
                        )
                        let s = 5 * glow
                        var star = Path()
                        star.move(to: CGPoint(x: point.x, y: point.y - s * 2))
                        star.addLine(to: CGPoint(x: point.x + s * 0.5, y: point.y))
                        star.addLine(to: CGPoint(x: point.x, y: point.y + s * 2))
                        star.addLine(to: CGPoint(x: point.x - s * 0.5, y: point.y))
                        star.closeSubpath()
                        context.fill(star, with: .color(.white.opacity(glow)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Wizard chrome

struct SkinCareWizardProgressHeader: View {
    let step: Int
    let total: Int
    let title: String
    let onBack: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Button { onBack?() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                }
                .buttonStyle(.plain)
                .opacity(onBack == nil ? 0 : 1)
                .disabled(onBack == nil)
                .accessibilityLabel("Previous step")

                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Text("Step \(step + 1) of \(total)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .frame(maxWidth: .infinity)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close routine builder")
            }

            HStack(spacing: 5) {
                ForEach(0..<total, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? AnyShapeStyle(AIscendTheme.Colors.accentGlow) : AnyShapeStyle(Color.white.opacity(0.12)))
                        .frame(height: 5)
                        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: step)
                }
            }
        }
    }
}

struct SkinCareChoiceCard: View {
    let title: String
    let detail: String
    let symbol: String
    let isSelected: Bool
    var badge: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(isSelected ? .white : AIscendTheme.Colors.accentGlow)
                    .frame(width: 54, height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isSelected ? AIscendTheme.Colors.accentPrimary : AIscendTheme.Colors.accentPrimary.opacity(0.14))
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(AIscendTheme.Colors.accentGlow))
                        }
                    }
                    Text(detail)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.18) : AIscendTheme.Colors.surfaceGlass.opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.7) : AIscendTheme.Colors.borderSubtle, lineWidth: isSelected ? 1.6 : 1)
            )
            .scaleEffect(isSelected ? 1.0 : 0.985)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Building

/// Ingredient chips orbit a bottle that fills as the routine is assembled.
/// Cendi works inside a progress ring while the ingredients it is matching orbit
/// around it, passing behind on the far side and in front on the near side.
struct SkinCareBuildingVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double

    private let chips = ["Niacinamide", "SPF 50", "Ceramides", "Retinoid", "Hyaluronic", "Azelaic"]
    private let ringDiameter: CGFloat = 172

    private var isDone: Bool { progress >= 0.999 }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                chipLayer(front: false)

                Circle()
                    .fill(RadialGradient(colors: [AIscendTheme.Colors.accentGlow.opacity(0.30), .clear], center: .center, startRadius: 4, endRadius: 100))
                    .frame(width: ringDiameter + 40, height: ringDiameter + 40)

                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 8)
                    .frame(width: ringDiameter, height: ringDiameter)

                Circle()
                    .trim(from: 0, to: max(progress, 0.02))
                    .stroke(
                        AngularGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentMint], center: .center),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: ringDiameter, height: ringDiameter)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.55), radius: 10)

                CendiView(
                    mood: isDone ? .celebrating : .thinking,
                    size: 108,
                    state: isDone ? .idle : .thinking,
                    outfit: .skincare,
                    isInteractive: false
                )

                chipLayer(front: true)
            }
            .frame(height: 210)

            Text("\(Int((progress * 100).rounded()))%")
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .contentTransition(.numericText(value: progress))
        }
        .accessibilityHidden(true)
    }

    /// One half of the orbit. Splitting the chips lets Cendi sit between the far and near sides.
    private func chipLayer(front: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(Array(chips.enumerated()), id: \.offset) { index, chip in
                    let angle = Double(index) / Double(chips.count) * 2 * .pi + time * 0.45
                    let depth = sin(angle)
                    if (depth >= 0) == front {
                        let matched = Double(index + 1) / Double(chips.count) <= progress + 0.01
                        chipView(chip, matched: matched)
                            .scaleEffect(0.82 + 0.18 * CGFloat((depth + 1) / 2))
                            .opacity(front ? 1 : 0.45 + 0.4 * (depth + 1))
                            .offset(x: cos(angle) * 140, y: depth * 82)
                    }
                }
            }
        }
    }

    private func chipView(_ chip: String, matched: Bool) -> some View {
        HStack(spacing: 4) {
            if matched {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
            }
            Text(chip)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color(hex: matched ? "2A1A52" : "1C1238")))
        .overlay(Capsule().stroke((matched ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow).opacity(matched ? 0.55 : 0.30), lineWidth: 1))
    }
}

// MARK: - Result tabs

struct SkinCareResultTab: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let count: Int
}

struct SkinCareResultTabBar: View {
    let tabs: [SkinCareResultTab]
    @Binding var selection: String
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                let isSelected = selection == tab.id
                Button {
                    AIscendHaptics.selection()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { selection = tab.id }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 14, weight: .bold))
                        Text(tab.count > 0 ? "\(tab.title) · \(tab.count)" : tab.title)
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(isSelected ? .white : AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.55))
                                .matchedGeometryEffect(id: "tab", in: namespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
    }
}
