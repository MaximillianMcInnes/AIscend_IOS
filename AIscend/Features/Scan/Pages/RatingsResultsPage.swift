//
//  RatingsResultsPage.swift
//  AIscend
//

import SwiftUI

struct RatingsResultsPage: View {
    let pageIndex: Int
    let totalPages: Int
    let title: String
    let subtitle: String
    let result: PersistedScanRecord?
    let scoreCards: [ResultsMetricCardModel]
    var showsOnlyOverallScore: Bool = false
    var continueTitle: String = "Continue to Placement"
    let onShare: () -> Void
    let onContinue: () -> Void

    var body: some View {
        ResultsFullscreenShell(
            title: "Your results",
            subtitle: subtitle,
            step: pageIndex + 1,
            total: totalPages,
            showsBottomCTA: false,
            showsStepPill: false,
            topRight: {
                AIScendShareEntryButton(title: "Share", action: onShare)
            },
            bottomCTA: {
                EmptyView()
            }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsOverviewHero(result: result)

                ResultsOverviewScoreGrid(items: overviewScores)

                ResultsNextButton(
                    title: continueTitle,
                    action: onContinue
                )
            }
        }
    }

    private var overviewScores: [ResultsOverviewScoreItem] {
        let fallback = result?.overallScore ?? 72

        return [
            ResultsOverviewScoreItem(title: "Overall", value: result?.overallScore ?? fallback),
            ResultsOverviewScoreItem(title: "Potential", value: result?.potentialScore ?? min(fallback + 6, 99)),
            ResultsOverviewScoreItem(title: "Eyes", value: result?.payload.scores.eyes ?? max(fallback - 3, 0)),
            ResultsOverviewScoreItem(title: "Jaw", value: result?.payload.scores.jaw ?? max(fallback - 1, 0)),
            ResultsOverviewScoreItem(title: "Side profile", value: result?.payload.scores.side ?? max(fallback - 2, 0)),
            ResultsOverviewScoreItem(title: "Skin", value: result?.payload.scores.skin ?? max(fallback - 4, 0))
        ]
    }
}

private struct ResultsOverviewHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let result: PersistedScanRecord?
    @State private var appeared = false

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 32) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.large) {
                    ResultsHeroScoreLockup(result: result)
                        .frame(minWidth: 205, maxWidth: .infinity, alignment: .leading)

                    ResultsPhotoStrip(
                        frontRawValue: result?.meta.frontUrl,
                        sideRawValue: result?.meta.sideUrl
                    )
                    .frame(width: 210)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    ResultsHeroScoreLockup(result: result)

                    ResultsPhotoStrip(
                        frontRawValue: result?.meta.frontUrl,
                        sideRawValue: result?.meta.sideUrl
                    )
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: reduceMotion ? 0 : (appeared ? 0 : 16))
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(response: 0.64, dampingFraction: 0.88)) {
                    appeared = true
                }
            }
        }
    }
}

private struct ResultsHeroScoreLockup: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let result: PersistedScanRecord?
    @State private var scoreProgress = 0.0

    private var score: Double {
        min(max(result?.overallScore ?? 72, 0), 100)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text(result?.tierTitle ?? "AIScend read")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }

            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(ScanJSONValue.formatted(number: score.rounded()))
                    .font(.system(size: 58, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("/100")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.11))

                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentMint,
                                    AIscendTheme.Colors.accentGlow,
                                    Color(hex: "E858FF")
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(10, geometry.size.width * CGFloat(scoreProgress)))
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.42), radius: 14, x: 0, y: 0)
                }
            }
            .frame(height: 10)

            Text("Overall score")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .onAppear {
            let target = min(max(score / 100, 0), 1)
            withAnimation(reduceMotion ? nil : .spring(response: 0.96, dampingFraction: 0.88).delay(0.10)) {
                scoreProgress = target
            }
        }
    }
}

private struct ResultsOverviewScoreGrid: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let items: [ResultsOverviewScoreItem]
    @State private var appeared = false

    private let columns = [
        GridItem(.adaptive(minimum: 148), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                ResultsOverviewScoreTile(item: item)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: reduceMotion ? 0 : (appeared ? 0 : 12))
                    .animation(
                        reduceMotion ? nil : .easeOut(duration: 0.38).delay(Double(index) * 0.055),
                        value: appeared
                    )
            }
        }
        .onAppear {
            appeared = true
        }
    }
}

private struct ResultsOverviewScoreItem: Identifiable {
    let id = UUID()
    let title: String
    let value: Double

    var clampedValue: Double {
        min(max(value.isFinite ? value : 0, 0), 100)
    }

    var displayValue: String {
        ScanJSONValue.formatted(number: clampedValue.rounded())
    }
}

private struct ResultsOverviewScoreTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let item: ResultsOverviewScoreItem
    @State private var revealed = false

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            ResultsScoreRing(
                value: item.clampedValue,
                text: item.displayValue,
                size: 58,
                lineWidth: 7
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(item.title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.10))

                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        AIscendTheme.Colors.accentMint,
                                        AIscendTheme.Colors.accentGlow
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, geometry.size.width * CGFloat(revealed ? item.clampedValue / 100 : 0)))
                    }
                }
                .frame(height: 7)

                Text(scoreDescriptor)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 86)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.08),
                            Color(hex: "211033").opacity(0.72),
                            Color.white.opacity(0.035)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 16, x: 0, y: 10)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.82, dampingFraction: 0.90).delay(0.10)) {
                revealed = true
            }
        }
    }

    private var scoreDescriptor: String {
        switch item.clampedValue {
        case 86...:
            "High signal"
        case 70..<86:
            "Strong base"
        case 50..<70:
            "Buildable"
        default:
            "Needs focus"
        }
    }
}

private struct ResultsScoreRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let value: Double
    let text: String
    var size: CGFloat = 94
    var lineWidth: CGFloat = 12
    @State private var revealed = false

    private var progress: Double {
        min(max(value / 100, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: revealed ? progress : 0.001)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color(hex: "7CF35A"),
                            AIscendTheme.Colors.success,
                            AIscendTheme.Colors.accentMint
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: AIscendTheme.Colors.success.opacity(0.40), radius: 10, x: 0, y: 0)

            VStack(spacing: 2) {
                Text(text)
                    .font(.system(size: size > 70 ? 26 : 19, weight: .black, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)

                if size > 70 {
                    Text("/100")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                }
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.94, dampingFraction: 0.88).delay(0.08)) {
                revealed = true
            }
        }
    }
}
