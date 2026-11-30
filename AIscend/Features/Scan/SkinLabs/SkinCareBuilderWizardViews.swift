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

/// Opening beat of the builder: Cendi, in its skin care outfit, makes the case
/// for skin with three sourced reasons.
struct SkinGlowMotivationView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    private struct Reason: Identifiable {
        let id: String
        let symbol: String
        let stat: String
        let title: String
        let detail: String
        let tint: Color
        let sources: [GlowPlanSource]
    }

    private let reasons: [Reason] = [
        Reason(
            id: "glance",
            symbol: "eye.fill",
            stat: "0.1s",
            title: "Read in a glance",
            detail: "People judge a face in a tenth of a second, and even, smooth skin reads as younger and healthier.",
            tint: Color(hex: "F472B6"),
            sources: [SkinCareSources.firstImpressions, SkinCareSources.skinAppearance]
        ),
        Reason(
            id: "premium",
            symbol: "banknote.fill",
            stat: "5–10%",
            title: "The beauty premium",
            detail: "Economists found plainer-looking people earn 5–10% less on average.",
            tint: Color(hex: "34D399"),
            sources: [SkinCareSources.beautyPremium]
        ),
        Reason(
            id: "consistency",
            symbol: "calendar.badge.checkmark",
            stat: "6w+",
            title: "Consistency compounds",
            detail: "Most skin care takes at least six weeks to show. The routine you keep beats the perfect one.",
            tint: AIscendTheme.Colors.accentGlow,
            sources: [SkinCareSources.antiAgingTips]
        )
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                CendiView(
                    mood: .happy,
                    size: 104,
                    wavesOnAppear: true,
                    state: .curious,
                    outfit: .skincare,
                    isInteractive: false
                )
                .frame(width: 112, height: 112)
                CendiBubble(text: "Skin is the first thing people read on your face. Here's why I'd start here.", fontSize: 15)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("KEY PILLAR OF ATTRACTION")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                Text("Great skin pays off")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(reasons.enumerated()), id: \.element.id) { index, reason in
                    reasonRow(reason)
                        .opacity(revealed ? 1 : 0)
                        .offset(y: revealed || reduceMotion ? 0 : 18)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.85).delay(0.6 + Double(index) * 0.15),
                            value: revealed
                        )
                }
            }
        }
        .onAppear { revealed = true }
    }

    private func reasonRow(_ reason: Reason) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: 2) {
                Image(systemName: reason.symbol)
                    .font(.system(size: 15, weight: .bold))
                Text(reason.stat)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(reason.tint)
            .frame(width: 54, height: 54)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(reason.tint.opacity(0.16)))

            VStack(alignment: .leading, spacing: 4) {
                Text(reason.title)
                    .aiscendTextStyle(.cardTitle)
                Text(reason.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                SkinCareSourceLinks(sources: reason.sources)
            }
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(reason.tint.opacity(0.25), lineWidth: 1))
    }
}

/// Compact, tappable source links under a claim, the way Learn with Cendi cites.
struct SkinCareSourceLinks: View {
    let sources: [GlowPlanSource]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(sources, id: \.id) { source in
                if let url = URL(string: source.url) {
                    Link(destination: url) {
                        Label(Self.shortName(source), systemImage: "arrow.up.right.square")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .lineLimit(1)
                            .frame(minHeight: 24, alignment: .leading)
                    }
                    .accessibilityLabel("Source: \(source.title)")
                    .simultaneousGesture(TapGesture().onEnded {
                        AnalyticsManager.logEvent("skin_routine_source_opened", parameters: ["source_id": source.id])
                    })
                }
            }
        }
    }

    /// "American Academy of Dermatology: Face washing 101" -> "AAD: Face washing 101";
    /// papers keep their authors and year, "Lambers et al. (2006)".
    static func shortName(_ source: GlowPlanSource) -> String {
        let parts = source.title.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let publishers = ["American Academy of Dermatology": "AAD", "Cleveland Clinic": "Cleveland Clinic", "NHS": "NHS", "U.S. FDA": "FDA"]
        guard parts.count == 2, let publisher = publishers[parts[0]] else { return parts.first ?? source.title }
        return "\(publisher): \(parts[1])"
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

/// Cendi works inside a progress ring while the routine's real steps orbit
/// around it, passing behind on the far side and in front on the near side,
/// each ticking once the build has got that far.
struct SkinCareBuildingVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double
    let chips: [String]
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
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: progress)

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
