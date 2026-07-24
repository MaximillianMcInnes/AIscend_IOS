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

                ResultsBrandWatermarkBar()

                if !overviewScores.isEmpty {
                    ResultsOverviewScoreGrid(items: overviewScores)
                }

                if let insight = overviewInsight {
                    ResultsOverviewInsightPanel(insight: insight)
                }

                ResultsNextButton(
                    title: continueTitle,
                    action: onContinue
                )
            }
        }
    }

    private var overviewScores: [ResultsOverviewScoreItem] {
        return [
            result?.potentialScoreValue.map { ResultsOverviewScoreItem(title: "Potential", value: $0) },
            result?.payload.result.landmarkScores.overall.map { ResultsOverviewScoreItem(title: "Landmark overall", value: $0) },
            result?.payload.result.scores.eyes.map { ResultsOverviewScoreItem(title: "Eyes", value: $0) },
            result?.payload.result.scores.jaw.map { ResultsOverviewScoreItem(title: "Jaw", value: $0) },
            result?.payload.result.scores.sideProfile.map { ResultsOverviewScoreItem(title: "Side profile", value: $0) },
            result?.payload.result.scores.skin.map { ResultsOverviewScoreItem(title: "Skin", value: $0) }
        ].compactMap { $0 }
    }

    private var overviewInsight: ResultsOverviewInsight? {
        guard let result else { return nil }
        let candidates = [
            result.payload.result.scores.eyes.map { ("Eyes", $0) },
            result.payload.result.scores.jaw.map { ("Jaw", $0) },
            result.payload.result.scores.sideProfile.map { ("Side profile", $0) },
            result.payload.result.scores.skin.map { ("Skin", $0) }
        ].compactMap { $0 }
        let strongest = candidates.max { $0.1 < $1.1 }
        let summary = result.payload.result.scores.combinedSummary
            ?? strongest.map { "\($0.0) is the strongest available feature score in this scan. Detailed geometry and trait interpretations follow on their dedicated pages." }
        guard strongest != nil || summary != nil else { return nil }
        return ResultsOverviewInsight(strongestFeature: strongest?.0, summary: summary)
    }
}

private struct ResultsOverviewInsight {
    let strongestFeature: String?
    let summary: String?
}

private struct ResultsOverviewInsightPanel: View {
    let insight: ResultsOverviewInsight

    var body: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                if let strongestFeature = insight.strongestFeature {
                    Label("Strongest feature score: \(strongestFeature)", systemImage: "star.fill")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                }
                if let summary = insight.summary {
                    Text(summary)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct ResultsBrandWatermarkBar: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Rectangle()
                .fill(barGradient(startFaded: true))
                .frame(height: 1)

            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image("BrandMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .clipShape(Circle())
                    .opacity(0.72)

                Text("AIscend")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary.opacity(0.72))
                    .tracking(0.6)
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.035))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .accessibilityHidden(true)

            Rectangle()
                .fill(barGradient(startFaded: false))
                .frame(height: 1)
        }
        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
        .opacity(0.82)
    }

    private func barGradient(startFaded: Bool) -> LinearGradient {
        LinearGradient(
            colors: startFaded
                ? [.clear, Color.white.opacity(0.16)]
                : [Color.white.opacity(0.16), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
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
                    .resultsHeroPhotoEntrance()
                    .frame(width: 210)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    ResultsHeroScoreLockup(result: result)

                    ResultsPhotoStrip(
                        frontRawValue: result?.meta.frontUrl,
                        sideRawValue: result?.meta.sideUrl
                    )
                    .resultsHeroPhotoEntrance()
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: reduceMotion ? 0 : (appeared ? 0 : 16))
            .onAppear {
                withAnimation(ResultsMotion.animation(ResultsMotion.gentleSpring, reduceMotion: reduceMotion)) {
                    appeared = true
                }
            }
        }
    }
}

private struct ResultsHeroScoreLockup: View {
    let result: PersistedScanRecord?

    private var score: Double? {
        result?.overallScoreValue.map { min(max($0, 0), 100) }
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

            if let score {
                AnimatedMetricRing(score: score, diameter: 118, lineWidth: 11)
            } else {
                Text("Overall score unavailable")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            Text("Overall score")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
    }
}

private struct ResultsOverviewScoreGrid: View {
    let items: [ResultsOverviewScoreItem]

    private let columns = [
        GridItem(.adaptive(minimum: 148), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                ResultsOverviewScoreTile(item: item)
                    .resultsCardEntrance(index: index)
            }
        }
    }
}

private struct ResultsOverviewScoreItem: Identifiable {
    let title: String
    let value: Double

    var id: String { title }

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
                        .scaleEffect(
                            x: revealed ? CGFloat(item.clampedValue / 100) : 0.001,
                            y: 1,
                            anchor: .leading
                        )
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
            withAnimation(ResultsMotion.animation(ResultsMotion.progressDraw, reduceMotion: reduceMotion)) {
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
                ResultsAnimatedScoreText(
                    value: revealed ? value : 0,
                    fontSize: size > 70 ? 26 : 19
                )
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)

                Text("/100")
                    .font(.system(size: size > 70 ? 12 : 8, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .monospacedDigit()
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(ResultsMotion.animation(ResultsMotion.progressDraw, reduceMotion: reduceMotion)) {
                revealed = true
            }
        }
    }
}
