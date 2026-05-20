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

                ResultsBrandPill()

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
        if showsOnlyOverallScore {
            return [
                ResultsOverviewScoreItem(title: "Overall", value: result?.overallScore ?? fallback),
                ResultsOverviewScoreItem(title: "Eyes", value: result?.payload.scores.eyes ?? max(fallback - 3, 0))
            ]
        }

        return [
            ResultsOverviewScoreItem(title: "Overall", value: result?.overallScore ?? fallback),
            ResultsOverviewScoreItem(title: "Potential", value: result?.potentialScore ?? min(fallback + 6, 99)),
            ResultsOverviewScoreItem(title: "Eyes", value: result?.payload.scores.eyes ?? max(fallback - 3, 0)),
            ResultsOverviewScoreItem(title: "Skin", value: result?.payload.scores.skin ?? max(fallback - 4, 0)),
            ResultsOverviewScoreItem(title: "Jaw", value: result?.payload.scores.jaw ?? max(fallback - 1, 0)),
            ResultsOverviewScoreItem(title: "Side", value: result?.payload.scores.side ?? max(fallback - 2, 0))
        ]
    }
}

private struct ResultsOverviewHero: View {
    let result: PersistedScanRecord?

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 32) {
            VStack(spacing: AIscendTheme.Spacing.large) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    ResultsPhotoCard(
                        title: "Front",
                        rawValue: result?.meta.frontUrl
                    )

                    ResultsPhotoCard(
                        title: "Profile",
                        rawValue: result?.meta.sideUrl
                    )
                }

                VStack(spacing: AIscendTheme.Spacing.medium) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            Text("AIScend")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                                .textCase(.uppercase)

                            Text(result?.headline ?? "AIScend sees a strong base with visible upside.")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: AIscendTheme.Spacing.small)
                    }
                }
            }
        }
    }
}

private struct ResultsBrandPill: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: "triangle")
                .font(.system(size: 12, weight: .bold))

            Text("AIScend")
                .font(.system(size: 14, weight: .black, design: .default))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 10)
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentPrimary.opacity(0.88),
                            Color(hex: "A827FF").opacity(0.78),
                            AIscendTheme.Colors.accentCyan.opacity(0.54)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.28), lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.26), radius: 18, x: 0, y: 8)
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
                        reduceMotion ? nil : .easeOut(duration: 0.26).delay(Double(index) * 0.04),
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
    let item: ResultsOverviewScoreItem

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
                            .frame(width: max(8, geometry.size.width * CGFloat(item.clampedValue / 100)))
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
    let value: Double
    let text: String
    var size: CGFloat = 94
    var lineWidth: CGFloat = 12

    private var progress: Double {
        min(max(value / 100, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress)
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
    }
}
