//
//  AIscendDesignSystem.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import CryptoKit
import Foundation
import ImageIO
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

enum AIscendPanelStyle {
    case standard
    case elevated
    case hero
    case muted

    var fill: LinearGradient {
        switch self {
        case .standard:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceGlass,
                    AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .elevated:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.elevatedSurface,
                    AIscendTheme.Colors.surfaceInteractive
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .hero:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.cardGradientStart,
                    AIscendTheme.Colors.accentDeep.opacity(0.52),
                    AIscendTheme.Colors.cardGradientEnd
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .muted:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceMuted.opacity(0.96),
                    AIscendTheme.Colors.secondaryBackground.opacity(0.94)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var border: LinearGradient {
        switch self {
        case .hero:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.borderStrong,
                    AIscendTheme.Colors.accentGlow.opacity(0.34),
                    AIscendTheme.Colors.borderSubtle.opacity(0.9)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.borderStrong,
                    AIscendTheme.Colors.borderSubtle
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var shadowColor: Color {
        switch self {
        case .hero:
            AIscendTheme.Shadow.card
        case .elevated:
            AIscendTheme.Shadow.ambient
        default:
            AIscendTheme.Shadow.subtle
        }
    }

    var shadowRadius: CGFloat {
        switch self {
        case .hero:
            18
        case .elevated:
            14
        default:
            8
        }
    }

    var shadowYOffset: CGFloat {
        switch self {
        case .hero:
            10
        case .elevated:
            8
        default:
            5
        }
    }
}

enum AIscendButtonVariant {
    case primary
    case secondary
    case ghost
    case destructive

    var foreground: Color {
        switch self {
        case .primary:
            AIscendTheme.Colors.textPrimary
        case .secondary, .ghost:
            AIscendTheme.Colors.textPrimary
        case .destructive:
            AIscendTheme.Colors.textPrimary
        }
    }

    var background: LinearGradient {
        switch self {
        case .primary:
            LinearGradient(
                colors: [AIscendTheme.Colors.accentPrimary],
                startPoint: .top,
                endPoint: .bottom
            )
        case .secondary:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceInteractive.opacity(0.95),
                    AIscendTheme.Colors.surfaceMuted.opacity(0.95)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .ghost:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceHighlight.opacity(0.22),
                    AIscendTheme.Colors.surfaceHighlight.opacity(0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .destructive:
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.error.opacity(0.95),
                    Color(hex: "C63C61")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var border: Color {
        switch self {
        case .primary:
            AIscendTheme.Colors.accentPrimary.opacity(0.6)
        case .secondary:
            AIscendTheme.Colors.borderStrong
        case .ghost:
            AIscendTheme.Colors.borderSubtle
        case .destructive:
            AIscendTheme.Colors.error.opacity(0.52)
        }
    }
}

enum AIscendBadgeStyle {
    case accent
    case neutral
    case subtle
    case success
    case locked

    var fill: Color {
        switch self {
        case .accent:
            AIscendTheme.Colors.accentPrimary.opacity(0.18)
        case .neutral:
            AIscendTheme.Colors.surfaceHighlight.opacity(0.88)
        case .subtle:
            AIscendTheme.Colors.surfaceMuted.opacity(0.92)
        case .success:
            AIscendTheme.Colors.success.opacity(0.18)
        case .locked:
            AIscendTheme.Colors.accentDeep.opacity(0.28)
        }
    }

    var border: Color {
        switch self {
        case .accent:
            AIscendTheme.Colors.accentGlow.opacity(0.42)
        case .neutral, .subtle:
            AIscendTheme.Colors.borderSubtle
        case .success:
            AIscendTheme.Colors.success.opacity(0.42)
        case .locked:
            AIscendTheme.Colors.accentSoft.opacity(0.36)
        }
    }

    var foreground: Color {
        switch self {
        case .accent, .neutral, .subtle, .locked:
            AIscendTheme.Colors.textPrimary
        case .success:
            AIscendTheme.Colors.success
        }
    }
}

private struct AIscendPanelModifier: ViewModifier {
    let style: AIscendPanelStyle

    func body(content: Content) -> some View {
        content
            .background(panelBackground)
            .clipShape(shape)
            .overlay(panelBorder)
            .shadow(color: style.shadowColor, radius: style.shadowRadius, x: 0, y: style.shadowYOffset)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
    }

    private var panelBackground: some View {
        shape.fill(style.fill)
    }

    private var panelBorder: some View {
        shape
            .stroke(style.border, lineWidth: AIscendTheme.Stroke.thin)
    }
}

struct AIscendButtonStyle: ButtonStyle {
    let variant: AIscendButtonVariant
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .aiscendTextStyle(.buttonLabel, color: variant.foreground)
            .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
            .padding(.vertical, AIscendTheme.Spacing.medium)
            .frame(minHeight: 52)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(variant.background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(variant.border, lineWidth: AIscendTheme.Stroke.thin)
            )
            .opacity(configuration.isPressed ? 0.96 : 1)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.97 : 1))
            .animation(reduceMotion ? nil : AIscendTheme.Motion.press, value: configuration.isPressed)
    }
}

struct PressableScaleButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97
    var pressedOpacity: Double = 0.96

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? pressedScale : 1))
            .animation(reduceMotion ? nil : AIscendTheme.Motion.press, value: configuration.isPressed)
    }
}

struct AIscendButtonLabel: View {
    let title: String
    let leadingSymbol: String?
    let trailingSymbol: String?

    init(title: String, leadingSymbol: String? = nil, trailingSymbol: String? = nil) {
        self.title = title
        self.leadingSymbol = leadingSymbol
        self.trailingSymbol = trailingSymbol
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            if let leadingSymbol {
                Image(systemName: leadingSymbol)
                    .font(.system(size: 15, weight: .semibold))
            }

            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.76)

            if let trailingSymbol {
                Spacer(minLength: 0)

                Image(systemName: trailingSymbol)
                    .font(.system(size: 14, weight: .semibold))
            }
        }
    }
}

struct AIscendSectionHeader: View {
    enum Prominence {
        case hero
        case standard
    }

    let eyebrow: String?
    let title: String
    let subtitle: String?
    let prominence: Prominence

    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        prominence: Prominence = .standard
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.prominence = prominence
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            // Sentence case and muted, so the title stays the one thing that reads first.
            if let eyebrow, !eyebrow.isEmpty {
                Text(eyebrow)
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
            }

            Text(title)
                .aiscendTextStyle(prominence == .hero ? .heroTitle : .sectionTitle)
                .lineSpacing(prominence == .hero ? 2 : 0)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .aiscendTextStyle(prominence == .hero ? .body : .secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AIscendBadge: View {
    let title: String
    let symbol: String?
    let style: AIscendBadgeStyle

    init(title: String, symbol: String? = nil, style: AIscendBadgeStyle = .neutral) {
        self.title = title
        self.symbol = symbol
        self.style = style
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
            }

            Text(title)
                .aiscendTextStyle(.caption, color: style.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(style.fill)
                .overlay(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.03))
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(style.border, lineWidth: AIscendTheme.Stroke.thin)
        )
    }
}

struct AIscendBrandMark: View {
    var size: CGFloat = 64
    var showsWordmark: Bool = true
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        let emblemSize = size
        let wordmarkSpacing = max(AIscendTheme.Spacing.xSmall, size * 0.14)

        Group {
            if showsWordmark {
                HStack(spacing: wordmarkSpacing) {
                    emblem(size: emblemSize)

                    VStack(alignment: alignment, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("AIscend")
                            .font(.system(size: max(18, size * 0.34), weight: .bold, design: .default))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text("Your Personal aesthetician")
                            .font(.system(size: max(10, size * 0.15), weight: .semibold, design: .default))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
            } else {
                emblem(size: emblemSize)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("AIscend, Your Personal aesthetician")
    }

    private func emblem(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceGlass,
                            AIscendTheme.Colors.cardGradientEnd.opacity(0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.borderStrong,
                                    AIscendTheme.Colors.accentGlow.opacity(0.34)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: AIscendTheme.Stroke.thin
                        )
                )

            Image("BrandMark")
                .resizable()
                .scaledToFit()
                .padding(size * 0.09)
        }
        .frame(width: size, height: size)
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.24), radius: size * 0.22, x: 0, y: size * 0.08)
    }
}

struct AIscendIconOrb: View {
    let symbol: String
    let accent: RoutineAccent
    let size: CGFloat

    init(symbol: String, accent: RoutineAccent = .sky, size: CGFloat = 44) {
        self.symbol = symbol
        self.accent = accent
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(accent.tint.opacity(0.14))

            Circle()
                .stroke(accent.tint.opacity(0.3), lineWidth: AIscendTheme.Stroke.thin)

            Image(systemName: symbol)
                .font(.system(size: size * 0.35, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .frame(width: size, height: size)
    }
}

struct AIscendMetricCard: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    var highlighted: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 42)

                Spacer()

                AIscendBadge(
                    title: accent.rawValue,
                    style: highlighted ? .accent : .subtle
                )
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(value)
                    .aiscendTextStyle(.metricCompact)

                Text(title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 164, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(highlighted ? .hero : .standard)
    }
}

struct AIscendLoadingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var size: CGFloat = 28
    var lineWidth: CGFloat = 2.5

    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    AIscendTheme.Colors.borderSubtle.opacity(0.55),
                    lineWidth: lineWidth
                )

            Circle()
                .trim(from: 0.08, to: 0.34)
                .stroke(
                    AIscendTheme.Colors.textPrimary,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(isAnimating ? 360 : 0))
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) {
                isAnimating = true
            }
        }
    }
}

/// Branded indeterminate progress: a glowing segment sweeping along a hairline track.
/// Use instead of a spinner wherever the app is waiting on account/session work.
struct AIscendSweepBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var width: CGFloat = 140
    var height: CGFloat = 4

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let period = 1.3
            let phase = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: period) / period
            // Ease in-out so the segment glides instead of moving linearly.
            let eased = 0.5 - cos(phase * .pi * 2) / 2
            let segment = width * 0.38

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.10))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow.opacity(0),
                                AIscendTheme.Colors.accentGlow,
                                AIscendTheme.Colors.accentMint
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: segment)
                    .offset(x: reduceMotion ? (width - segment) / 2 : (width - segment) * eased)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.6), radius: 6)
            }
            .frame(width: width, height: height)
            .clipShape(Capsule(style: .continuous))
        }
        .frame(width: width, height: height)
        .accessibilityLabel("Loading")
    }
}

/// Full-screen branded wait state (logo that breathes + sweep bar). No spinners.
struct AIscendBrandLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var title: String
    var subtitle: String

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [AIscendTheme.Colors.accentGlow.opacity(0.32), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 96
                        )
                    )
                    .frame(width: 192, height: 192)
                    .scaleEffect(breathe ? 1.08 : 0.9)
                    .opacity(breathe ? 1 : 0.55)

                CendiView(mood: .scanning, size: 120, state: .thinking, isInteractive: false)
                    .scaleEffect(breathe ? 1 : 0.96)
            }

            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            AIscendSweepBar()
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
    }
}

private struct AIscendInputModifier: ViewModifier {
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .aiscendReplayMask()
            .font(AIscendTheme.Typography.input)
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.fieldFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(Color.white.opacity(0.02))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(
                        isFocused ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.borderSubtle,
                        lineWidth: AIscendTheme.Stroke.thin
                    )
            )
            .shadow(
                color: isFocused ? AIscendTheme.Shadow.focus : .clear,
                radius: isFocused ? 22 : 0,
                x: 0,
                y: 0
            )
            .tint(AIscendTheme.Colors.accentSoft)
    }
}

struct AIscendCapsule: View {
    let title: String
    let symbol: String
    let isActive: Bool

    var body: some View {
        AIscendBadge(
            title: title,
            symbol: symbol,
            style: isActive ? .accent : .neutral
        )
    }
}

struct AIscendTopBarButton: View {
    let symbol: String
    var highlighted: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: highlighted
                                ? [
                                    AIscendTheme.Colors.accentPrimary.opacity(0.30),
                                    AIscendTheme.Colors.accentDeep.opacity(0.34)
                                ]
                                : [
                                    AIscendTheme.Colors.surfaceHighlight.opacity(0.92),
                                    AIscendTheme.Colors.surfaceMuted.opacity(0.92)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(highlighted ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textPrimary)
            }
            .frame(width: 44, height: 44)
            .overlay(
                Circle()
                    .stroke(
                        highlighted ? AIscendTheme.Colors.accentGlow.opacity(0.42) : AIscendTheme.Colors.borderSubtle,
                        lineWidth: AIscendTheme.Stroke.thin
                    )
            )
            .shadow(color: highlighted ? AIscendTheme.Colors.accentPrimary.opacity(0.18) : .clear, radius: 16, x: 0, y: 8)
        }
        .buttonStyle(.plain)
    }
}

struct AIscendStatChip: View {
    let title: String
    let value: String
    var symbol: String? = nil
    var accent: RoutineAccent = .sky

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            if let symbol {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 34)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(value)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
                .overlay(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.025))
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(accent.tint.opacity(0.24), lineWidth: AIscendTheme.Stroke.thin)
        )
    }
}

struct AIscendEditorialHeroCard<Content: View>: View {
    let eyebrow: String?
    let title: String
    let subtitle: String?
    var accent: RoutineAccent = .sky
    private let content: Content

    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        accent: RoutineAccent = .sky,
        @ViewBuilder content: () -> Content
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.cardGradientStart,
                            accent.tint.opacity(0.22),
                            AIscendTheme.Colors.cardGradientEnd
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .fill(accent.gradient)
                .frame(width: 220, height: 220)
                .blur(radius: 34)
                .opacity(0.34)
                .offset(x: 140, y: -90)

            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.mediaScrimTop,
                            .clear,
                            AIscendTheme.Colors.mediaScrimBottom
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: eyebrow,
                    title: title,
                    subtitle: subtitle,
                    prominence: .hero
                )

                content
            }
            .padding(AIscendTheme.Spacing.xLarge)
        }
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.borderStrong,
                            accent.tint.opacity(0.26),
                            AIscendTheme.Colors.borderSubtle
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: AIscendTheme.Stroke.thin
                )
        )
        .shadow(color: Color.black.opacity(0.42), radius: 26, x: 0, y: 18)
        .shadow(color: accent.glow.opacity(0.52), radius: 30, x: 0, y: 0)
    }
}

struct AIscendPreferenceCard<Content: View>: View {
    let title: String
    let subtitle: String?
    let symbol: String
    var accent: RoutineAccent = .sky
    private let content: Content

    init(
        title: String,
        subtitle: String? = nil,
        symbol: String,
        accent: RoutineAccent = .sky,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 42)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                }
            }

            content
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }
}

extension View {
    func aiscendPanel(_ style: AIscendPanelStyle = .standard) -> some View {
        modifier(AIscendPanelModifier(style: style))
    }

    func aiscendCard(highlighted: Bool = false) -> some View {
        aiscendPanel(highlighted ? .hero : .standard)
    }

    func aiscendInputField(isFocused: Bool = false) -> some View {
        modifier(AIscendInputModifier(isFocused: isFocused))
    }
}

#if canImport(UIKit)
private final class AIscendImageMemoryCache {
    static let shared = AIscendImageMemoryCache()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 160
        cache.totalCostLimit = 96 * 1_024 * 1_024
    }

    func image(for key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func insert(_ image: UIImage, for key: String) {
        let pixelCount = Int(image.size.width * image.scale * image.size.height * image.scale)
        cache.setObject(image, forKey: key as NSString, cost: pixelCount * 4)
    }
}

/// Downsampled copies of remote photos, kept in Caches so saved scans don't
/// re-download the full-size uploads (up to ~3.5 MB each) every time they appear.
private enum AIscendImageDiskCache {
    private static let directory: URL = {
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return root.appendingPathComponent("AIscendImageCache", isDirectory: true)
    }()

    static func data(for key: String) -> Data? {
        try? Data(contentsOf: fileURL(for: key), options: [.mappedIfSafe])
    }

    static func store(_ image: UIImage, for key: String) {
        guard let data = image.jpegData(compressionQuality: 0.86) else {
            return
        }

        // Created on each write: account deletion removes the whole folder.
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL(for: key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private static func fileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return directory.appendingPathComponent("\(digest).jpg")
    }
}

/// Collapses simultaneous requests for the same image (e.g. the archive card and the
/// results page) into one download/decode.
private actor AIscendImageRequestCoalescer {
    static let shared = AIscendImageRequestCoalescer()

    private var tasks: [String: Task<UIImage?, Never>] = [:]

    func image(for key: String, load: @escaping @Sendable () async -> UIImage?) async -> UIImage? {
        if let task = tasks[key] {
            return await task.value
        }

        let task = Task.detached(priority: .userInitiated) {
            await load()
        }
        tasks[key] = task
        let image = await task.value
        tasks[key] = nil
        return image
    }
}

enum AIscendImageLoader {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(
            memoryCapacity: 16 * 1_024 * 1_024,
            diskCapacity: 256 * 1_024 * 1_024
        )
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.timeoutIntervalForRequest = 30
        configuration.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: configuration)
    }()

    /// Synchronous memory-cache lookup so views can show an already-loaded photo on
    /// their first frame instead of flashing the placeholder.
    static func memoryCachedImage(
        localURL: URL?,
        remoteURL: URL?,
        maxPixelDimension: CGFloat
    ) -> UIImage? {
        for url in [localURL, remoteURL].compactMap({ $0 }) {
            let key = cacheKey(for: url, maxPixelDimension: maxPixelDimension)
            if let image = AIscendImageMemoryCache.shared.image(for: key) {
                return image
            }
        }

        return nil
    }

    static func cachedImage(
        localURL: URL?,
        remoteURL: URL?,
        maxPixelDimension: CGFloat
    ) async -> UIImage? {
        if let image = memoryCachedImage(
            localURL: localURL,
            remoteURL: remoteURL,
            maxPixelDimension: maxPixelDimension
        ) {
            return image
        }

        // Prefer the on-device capture, but fall back to the uploaded copy when the
        // local file is gone or unreadable instead of showing an empty tile.
        if let localURL,
           let image = await image(from: localURL, maxPixelDimension: maxPixelDimension) {
            if let remoteURL {
                AIscendImageMemoryCache.shared.insert(
                    image,
                    for: cacheKey(for: remoteURL, maxPixelDimension: maxPixelDimension)
                )
            }
            return image
        }

        if let remoteURL {
            return await image(from: remoteURL, maxPixelDimension: maxPixelDimension)
        }

        return nil
    }

    /// Warms the caches for photos that are about to scroll into view.
    static func prefetch(
        localURL: URL?,
        remoteURL: URL?,
        maxPixelDimension: CGFloat
    ) {
        Task.detached(priority: .utility) {
            _ = await cachedImage(
                localURL: localURL,
                remoteURL: remoteURL,
                maxPixelDimension: maxPixelDimension
            )
        }
    }

    private static func image(from url: URL, maxPixelDimension: CGFloat) async -> UIImage? {
        let key = cacheKey(for: url, maxPixelDimension: maxPixelDimension)

        return await AIscendImageRequestCoalescer.shared.image(for: key) {
            if let image = AIscendImageMemoryCache.shared.image(for: key) {
                return image
            }

            if !url.isFileURL,
               let data = AIscendImageDiskCache.data(for: key),
               let image = downsampledImage(from: data, maxPixelDimension: maxPixelDimension) {
                AIscendImageMemoryCache.shared.insert(image, for: key)
                return image
            }

            guard let data = await sourceData(from: url),
                  let image = downsampledImage(from: data, maxPixelDimension: maxPixelDimension)
            else {
                return nil
            }

            AIscendImageMemoryCache.shared.insert(image, for: key)
            if !url.isFileURL {
                AIscendImageDiskCache.store(image, for: key)
            }
            return image
        }
    }

    private static func cacheKey(for url: URL, maxPixelDimension: CGFloat) -> String {
        "\(url.absoluteString)#\(Int(maxPixelDimension.rounded()))"
    }

    private static func sourceData(from url: URL) async -> Data? {
        if url.isFileURL {
            return try? Data(contentsOf: url, options: [.mappedIfSafe])
        }

        for attempt in 0..<2 {
            do {
                let (data, response) = try await session.data(from: url)
                if let httpResponse = response as? HTTPURLResponse,
                   !(200..<300).contains(httpResponse.statusCode) {
                    return nil
                }
                return data
            } catch is CancellationError {
                return nil
            } catch {
                if attempt == 0 {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                }
            }
        }

        return nil
    }

    private static func downsampledImage(
        from data: Data,
        maxPixelDimension: CGFloat
    ) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, options) else {
            return UIImage(data: data)
        }

        let dimension = max(320, Int(maxPixelDimension.rounded(.up)))
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: dimension
        ] as CFDictionary

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, thumbnailOptions) else {
            return UIImage(data: data)
        }

        return UIImage(cgImage: cgImage)
    }
}

struct AIscendCachedImage<Placeholder: View>: View {
    let localURL: URL?
    let remoteURL: URL?
    let maxPixelDimension: CGFloat
    let contentMode: ContentMode
    @ViewBuilder let placeholder: Placeholder

    @State private var image: UIImage?
    @State private var loadedKey: String?

    private var sourceKey: String {
        "\(localURL?.absoluteString ?? "")|\(remoteURL?.absoluteString ?? "")|\(Int(maxPixelDimension.rounded()))"
    }

    init(
        localURL: URL? = nil,
        remoteURL: URL? = nil,
        maxPixelDimension: CGFloat = 900,
        contentMode: ContentMode = .fill,
        @ViewBuilder placeholder: () -> Placeholder
    ) {
        self.localURL = localURL
        self.remoteURL = remoteURL
        self.maxPixelDimension = maxPixelDimension
        self.contentMode = contentMode
        self.placeholder = placeholder()
        _image = State(
            initialValue: AIscendImageLoader.memoryCachedImage(
                localURL: localURL,
                remoteURL: remoteURL,
                maxPixelDimension: maxPixelDimension
            )
        )
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                placeholder
            }
        }
        .task(id: sourceKey) {
            await loadImage()
        }
    }

    @MainActor
    private func loadImage() async {
        guard loadedKey != sourceKey else {
            return
        }

        // Keep showing the current photo while a new source loads (e.g. the archive
        // swapping a local path for its uploaded URL) rather than blanking the tile.
        if let cachedImage = AIscendImageLoader.memoryCachedImage(
            localURL: localURL,
            remoteURL: remoteURL,
            maxPixelDimension: maxPixelDimension
        ) {
            image = cachedImage
            loadedKey = sourceKey
            return
        }

        // Performance: decode and resize camera/remote images off-main so scroll and transitions stay smooth.
        let loadedImage = await AIscendImageLoader.cachedImage(
            localURL: localURL,
            remoteURL: remoteURL,
            maxPixelDimension: maxPixelDimension
        )

        guard !Task.isCancelled else {
            return
        }

        loadedKey = sourceKey
        if let loadedImage {
            withAnimation(.easeOut(duration: 0.18)) {
                image = loadedImage
            }
        } else {
            image = nil
        }
    }
}
#endif

/// Covers the status bar with the canvas colour and fades out just below it, so
/// scrolled content never sits under the clock.
struct AIscendStatusBarScrim: View {
    // Read from the window: screens hosted under the tab shell report a zero
    // SwiftUI safe-area inset, which left the scrim only 22pt tall.
    private var statusBarHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.top }
            .first ?? 0
    }

    var body: some View {
        let inset = statusBarHeight
        let total = inset + 22
        LinearGradient(
            stops: [
                .init(color: AIscendTheme.Colors.canvasTop, location: 0),
                .init(color: AIscendTheme.Colors.canvasTop.opacity(0.92), location: inset / total),
                .init(color: AIscendTheme.Colors.canvasTop.opacity(0), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: total)
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
