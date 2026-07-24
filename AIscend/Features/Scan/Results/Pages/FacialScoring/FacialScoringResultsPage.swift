//
//  FacialScoringResultsPage.swift
//  AIscend
//

import SwiftUI

struct FacialScoringResultsPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let presentation: FacialScoringPresentation
    private let isPaid: Bool
    private let step: Int
    private let total: Int
    private let goNext: () -> Void

    @Namespace private var scoreNamespace
    @Namespace private var ratioNamespace
    @State private var appeared = false
    @State private var selectedScore: LandmarkScoreMetric?
    @State private var selectedContribution: RatioRankingDisplay?
    @State private var showsRatioAnalysis = false

    init(
        result: ScanResult?,
        isPaid: Bool,
        step: Int,
        total: Int,
        goNext: @escaping () -> Void
    ) {
        presentation = FacialScoringPresentation(result: result)
        self.isPaid = isPaid
        self.step = step
        self.total = total
        self.goNext = goNext
    }

    var body: some View {
        ZStack {
            ResultsFullscreenShell(
                title: "Facial Scoring",
                subtitle: "Calculated from landmark geometry and measured facial proportions.",
                step: step,
                total: total,
                topRight: { scoringPill },
                bottomCTA: {
                    ResultsNextButton(title: "Next: Facial harmony", systemImage: "arrow.right", action: goNext)
                },
                content: {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                        ScoringHero(score: presentation.overallScore, animate: appeared)
                            .resultsCardEntrance(index: 0)

                        if !presentation.coreScores.isEmpty {
                            CoreScoringGrid(
                                metrics: presentation.coreScores,
                                animate: appeared,
                                namespace: scoreNamespace,
                                selectedScore: selectedScore,
                                onSelect: openScore
                            )
                            .resultsCardEntrance(index: 1)
                        }

                        if !presentation.dimorphismMetrics.isEmpty {
                            DimorphismBreakdown(metrics: presentation.dimorphismMetrics, animate: appeared)
                                .resultsCardEntrance(index: 2)
                        }

                        if !presentation.harmonySummary.isEmpty {
                            HarmonySummary(items: presentation.harmonySummary)
                                .resultsCardEntrance(index: 3)
                        }

                        if !presentation.ratioRankings.isEmpty {
                            RatioContributionPreview(
                                positive: presentation.topPositiveContributors,
                                weakest: presentation.weakestContributors,
                                namespace: ratioNamespace,
                                selectedContribution: selectedContribution,
                                onSelect: openContribution,
                                onViewAll: {
                                    AIscendHaptics.selection()
                                    showsRatioAnalysis = true
                                }
                            )
                            .resultsCardEntrance(index: 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            )
            .allowsHitTesting(selectedScore == nil && selectedContribution == nil)

            if let selectedScore {
                scoreDetailOverlay(selectedScore)
                    .zIndex(10)
            }

            if let selectedContribution {
                contributionDetailOverlay(selectedContribution)
                    .zIndex(11)
            }
        }
        .sheet(isPresented: $showsRatioAnalysis) {
            RatioAnalysisResultsPage(
                presentation: presentation,
                isPaid: isPaid,
                onDismiss: { showsRatioAnalysis = false }
            )
            .preferredColorScheme(.dark)
        }
        .onAppear {
            guard !appeared else { return }
            withAnimation(ResultsMotion.animation(ResultsMotion.countUp, reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }

    private var scoringPill: some View {
        HStack(spacing: 7) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 11, weight: .bold))
            Text("Landmarks")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(AIscendTheme.Colors.accentCyan.opacity(0.14), in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).stroke(AIscendTheme.Colors.accentCyan.opacity(0.32), lineWidth: 1))
        .accessibilityLabel("Landmark-based scoring")
    }

    private func openScore(_ metric: LandmarkScoreMetric) {
        AIscendHaptics.selection()
        withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
            selectedScore = metric
        }
    }

    private func closeScore() {
        AIscendHaptics.lightTap()
        withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
            selectedScore = nil
        }
    }

    private func openContribution(_ item: RatioRankingDisplay) {
        AIscendHaptics.selection()
        withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
            selectedContribution = item
        }
    }

    private func closeContribution() {
        AIscendHaptics.lightTap()
        withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
            selectedContribution = nil
        }
    }

    private func contributionDetailOverlay(_ item: RatioRankingDisplay) -> some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(0.72)
                    .ignoresSafeArea()
                    .onTapGesture(perform: closeContribution)
                    .accessibilityHidden(true)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.ranking.displayName)
                                    .font(.system(size: 26, weight: .black, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                Text(item.category.title)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            }

                            Spacer()

                            Button(action: closeContribution) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .frame(width: 38, height: 38)
                                    .background(Color.white.opacity(0.10), in: Circle())
                            }
                            .accessibilityLabel("Close ratio details")
                        }

                        RatioContributionCard(item: item)
                        RatioDetailsDisclosure(item: item)
                    }
                    .padding(AIscendTheme.Spacing.large)
                }
                .frame(maxWidth: min(geometry.size.width - 32, 450), maxHeight: min(geometry.size.height - 64, 650))
                .background(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(AIscendTheme.Colors.appBackground)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(AIscendTheme.Colors.accentCyan.opacity(0.42), lineWidth: 1)
                )
                .matchedGeometryEffect(
                    id: "ratio-contribution-\(item.id)",
                    in: ratioNamespace,
                    isSource: true
                )
            }
        }
    }

    private func scoreDetailOverlay(_ metric: LandmarkScoreMetric) -> some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(0.72)
                    .ignoresSafeArea()
                    .onTapGesture(perform: closeScore)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(metric.title)
                                .font(.system(size: 28, weight: .black, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Text("Computational landmark score")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        }

                        Spacer()

                        Button(action: closeScore) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.10), in: Circle())
                        }
                        .accessibilityLabel("Close score details")
                    }

                    AnimatedMetricRing(
                        score: metric.score,
                        diameter: 158,
                        lineWidth: 13,
                        tint: metric.band.tint,
                        animate: true
                    )
                    .frame(maxWidth: .infinity)

                    ScoringBandBadge(band: metric.band)

                    Text(metric.explanation)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("This score is calculated from landmark geometry and proportions. It is separate from descriptive feature observations.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(AIscendTheme.Spacing.large)
                .frame(maxWidth: min(geometry.size.width - 32, 430))
                .background(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(AIscendTheme.Colors.appBackground)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(metric.band.tint.opacity(0.46), lineWidth: 1)
                )
                .matchedGeometryEffect(id: "landmark-score-\(metric.id)", in: scoreNamespace, isSource: true)
                .accessibilityElement(children: .contain)
            }
        }
    }
}

private struct ScoringHero: View {
    let score: Double?
    let animate: Bool

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 30) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Overall landmark score")
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                    Text("A combined computational summary of the supported landmark scoring systems below.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                AnimatedMetricRing(
                    score: score,
                    diameter: 168,
                    lineWidth: 14,
                    tint: score.map { ScoringBand.band(for: $0).tint } ?? AIscendTheme.Colors.textMuted,
                    animate: animate
                )
                .frame(maxWidth: .infinity)

                if let score {
                    ScoringBandBadge(band: .band(for: score))
                        .frame(maxWidth: .infinity)
                } else {
                    Text("The backend did not return an overall landmark score for this scan.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct CoreScoringGrid: View {
    let metrics: [LandmarkScoreMetric]
    let animate: Bool
    let namespace: Namespace.ID
    let selectedScore: LandmarkScoreMetric?
    let onSelect: (LandmarkScoreMetric) -> Void

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: AIscendTheme.Spacing.small)]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            SectionHeading(
                title: "Core scoring systems",
                subtitle: "Each system is calculated independently and reported out of 100."
            )

            LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(metrics.enumerated()), id: \.element.id) { index, metric in
                    LandmarkScoreCard(
                        metric: metric,
                        animate: animate,
                        namespace: namespace,
                        isMatchedSource: selectedScore?.id != metric.id,
                        onTap: { onSelect(metric) }
                    )
                    .resultsCardEntrance(index: index)
                }
            }
        }
    }
}

private struct DimorphismBreakdown: View {
    let metrics: [DimorphismMetric]
    let animate: Bool

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 30) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                SectionHeading(
                    title: "Dimorphism breakdown",
                    subtitle: "These bars are component scores used by the dimorphism system, not raw facial measurements."
                )

                VStack(spacing: AIscendTheme.Spacing.medium) {
                    ForEach(Array(metrics.enumerated()), id: \.element.id) { index, metric in
                        DimorphismMetricBar(metric: metric, animate: animate, delay: Double(index) * 0.045)
                    }
                }
            }
        }
    }
}

private struct HarmonySummary: View {
    let items: [HarmonySummaryItem]
    private let columns = [GridItem(.adaptive(minimum: 132), spacing: AIscendTheme.Spacing.small)]

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 30) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                SectionHeading(
                    title: "Harmony calculation summary",
                    subtitle: "How the ratio-ranking calculation was configured for this scan."
                )

                LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.title)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(item.value)
                                .aiscendTextStyle(.metricCompact, color: AIscendTheme.Colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
                        .padding(AIscendTheme.Spacing.small)
                        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.accessibilityExplanation), \(item.value)")
                    }
                }
            }
        }
    }
}

private struct RatioContributionPreview: View {
    let positive: [RatioRankingDisplay]
    let weakest: [RatioRankingDisplay]
    let namespace: Namespace.ID
    let selectedContribution: RatioRankingDisplay?
    let onSelect: (RatioRankingDisplay) -> Void
    let onViewAll: () -> Void

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 30) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                SectionHeading(
                    title: "Ratio contributions",
                    subtitle: "A preview of how supported ratios contribute to the computational score."
                )

                if !positive.isEmpty {
                    contributionGroup(title: "Top positive contributors", items: positive)
                }

                if !weakest.isEmpty {
                    contributionGroup(title: "Weakest contributors", items: weakest)
                }

                Button(action: onViewAll) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Text("View All Ratios")
                            .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .frame(minHeight: 52)
                    .background(AIscendTheme.Colors.accentPrimary.opacity(0.22), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the complete ratio analysis with search, sorting, and filters")
            }
        }
    }

    private func contributionGroup(title: String, items: [RatioRankingDisplay]) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
            ForEach(items) { item in
                RatioContributionCard(
                    item: item,
                    namespace: namespace,
                    isMatchedSource: selectedContribution?.id != item.id,
                    onTap: { onSelect(item) }
                )
            }
        }
    }
}

private struct SectionHeading: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
