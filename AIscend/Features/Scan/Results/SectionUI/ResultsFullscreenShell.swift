//
//  ResultsFullscreenShell.swift
//  AIscend
//

import SwiftUI

struct ResultsFullscreenShell<TopRight: View, BottomCTA: View, Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    let title: String
    let subtitle: String
    let step: Int
    let total: Int
    let maxContentWidth: CGFloat
    let showsBottomCTA: Bool
    let showsStepPill: Bool
    private let topRight: TopRight
    private let bottomCTA: BottomCTA
    private let content: Content
    @State private var headerAppeared = false
    @State private var contentAppeared = false

    init(
        title: String,
        subtitle: String,
        step: Int,
        total: Int,
        maxContentWidth: CGFloat = 520,
        showsBottomCTA: Bool = true,
        showsStepPill: Bool = true,
        @ViewBuilder topRight: () -> TopRight,
        @ViewBuilder bottomCTA: () -> BottomCTA,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.step = step
        self.total = max(total, 1)
        self.maxContentWidth = maxContentWidth
        self.showsBottomCTA = showsBottomCTA
        self.showsStepPill = showsStepPill
        self.topRight = topRight()
        self.bottomCTA = bottomCTA()
        self.content = content()
    }

    var body: some View {
        GeometryReader { geometry in
            let horizontalInset = geometry.size.width < 380 ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.screenInset
            let topPadding = geometry.safeAreaInsets.top + (geometry.size.height < 720 ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.large)
            let bottomPadding = geometry.safeAreaInsets.bottom + (showsBottomCTA ? 142 : 108)

            ZStack {
                ResultsFullscreenBackground()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: geometry.size.height < 720 ? AIscendTheme.Spacing.large : AIscendTheme.Spacing.xLarge) {
                        header
                            .opacity(voiceOverEnabled || headerAppeared ? 1 : 0)
                            .offset(y: reduceMotion || voiceOverEnabled ? 0 : (headerAppeared ? 0 : 10))
                        content
                            .opacity(voiceOverEnabled || contentAppeared ? 1 : 0)
                            .offset(y: reduceMotion || voiceOverEnabled ? 0 : (contentAppeared ? 0 : 16))
                    }
                    .frame(maxWidth: maxContentWidth, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, topPadding)
                    .padding(.bottom, bottomPadding)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsBottomCTA {
                bottomBar
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            guard !headerAppeared || !contentAppeared else { return }
            guard !voiceOverEnabled else {
                headerAppeared = true
                contentAppeared = true
                return
            }
            withAnimation(ResultsMotion.animation(ResultsMotion.cardEntrance, reduceMotion: reduceMotion)) {
                headerAppeared = true
            }
            withAnimation(
                ResultsMotion.animation(ResultsMotion.cardEntrance, reduceMotion: reduceMotion)
                    .delay(reduceMotion ? 0 : ResultsMotion.staggerInterval)
            ) {
                contentAppeared = true
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                if showsStepPill {
                    ResultsStepPill(step: step, total: total)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                topRight
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text(title)
                    .font(.system(size: 33, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineSpacing(1)
                    .lineLimit(2)
                    .minimumScaleFactor(0.74)

                if !subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(subtitle)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, AIscendTheme.Spacing.xxSmall)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            .clear,
                            AIscendTheme.Colors.appBackground.opacity(0.78)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: 20)

            bottomCTA
                .frame(maxWidth: maxContentWidth)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, AIscendTheme.Spacing.medium)
                .background(
                    AIscendTheme.Colors.appBackground.opacity(0.90)
                        .background(.ultraThinMaterial)
                )
        }
    }
}

private struct ResultsFullscreenBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "080314"),
                    AIscendTheme.Colors.appBackground,
                    Color(hex: "11101F")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentGlow.opacity(0.28),
                    AIscendTheme.Colors.accentPrimary.opacity(0.12),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 12,
                endRadius: 390
            )
            .scaleEffect(1.02)
            .offset(x: 142, y: -164)

            RadialGradient(
                colors: [
                    Color(hex: "E858FF").opacity(0.16),
                    .clear
                ],
                center: .topLeading,
                startRadius: 0,
                endRadius: 320
            )
            .scaleEffect(1.01)
            .offset(x: -160, y: -106)

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentCyan.opacity(0.08),
                    .clear
                ],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 360
            )
            .offset(x: 150, y: 205)

            LinearGradient(
                colors: [
                    .clear,
                    Color.black.opacity(0.48)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

private struct ResultsStepPill: View {
    let step: Int
    let total: Int

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Circle()
                .fill(AIscendTheme.Colors.accentGlow)
                .frame(width: 7, height: 7)
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.9), radius: 8, x: 0, y: 0)

            Text("\(max(step, 1)) / \(max(total, 1))")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.07))
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}
