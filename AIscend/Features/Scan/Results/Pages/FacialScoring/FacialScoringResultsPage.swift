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
    private let onSave: () -> Void
    private let onShare: () -> Void
    private let goNext: () -> Void
    private let onUpgrade: () -> Void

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
        onSave: @escaping () -> Void,
        onShare: @escaping () -> Void,
        goNext: @escaping () -> Void,
        onUpgrade: @escaping () -> Void = {}
    ) {
        presentation = FacialScoringPresentation(result: result)
        self.isPaid = isPaid
        self.step = step
        self.total = total
        self.onSave = onSave
        self.onShare = onShare
        self.goNext = goNext
        self.onUpgrade = onUpgrade
    }

    var body: some View {
        ZStack {
            ResultsFullscreenShell(
                title: "The 4 Pillars",
                subtitle: "Calculated from landmark geometry and measured facial proportions.",
                step: step,
                total: total,
                topRight: {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            scoringPill
                            AIScendShareEntryActions(onSave: onSave, onShare: onShare)
                        }

                        AIScendShareEntryActions(onSave: onSave, onShare: onShare)
                    }
                },
                bottomCTA: {
                    ResultsNextButton(title: "Next: Facial harmony", systemImage: "arrow.right", action: goNext)
                },
                content: {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                        ScoringHero(
                            score: presentation.overallScore,
                            confidence: presentation.overallConfidence,
                            valid: presentation.overallValid,
                            animate: appeared,
                            isPaid: isPaid,
                            onUpgrade: onUpgrade
                        )
                            .resultsCardEntrance(index: 0)

                        ResultsBrandWatermarkBar()
                            .resultsCardEntrance(index: 1)

                        if !presentation.qualityWarnings.isEmpty {
                            ScanQualitySummary(warnings: presentation.qualityWarnings)
                                .resultsCardEntrance(index: 2)
                        }

                        CoreScoringGrid(
                            metrics: presentation.coreScores,
                            animate: appeared,
                            namespace: scoreNamespace,
                            selectedScore: selectedScore,
                            onSelect: openScore,
                            isPaid: isPaid,
                            onUpgrade: onUpgrade
                        )
                        .resultsCardEntrance(index: 3)

                        if !isPaid {
                            PremiumLockedCard(
                                feature: .advancedHarmony,
                                title: "Unlock your ratio breakdown",
                                detail: "See which ratios lift your score and which ones hold it back, ranked against ideal ranges.",
                                onUnlock: onUpgrade
                            )
                            .resultsCardEntrance(index: 4)
                        } else if !presentation.ratioRankings.isEmpty {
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

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(metric.title)
                                    .font(.system(size: 28, weight: .black, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                Text("Landmark category")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            }

                            Spacer()

                            Button(action: closeScore) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .frame(width: 44, height: 44)
                                    .background(Color.white.opacity(0.10), in: Circle())
                            }
                            .accessibilityLabel("Close score details")
                        }

                        if metric.isAvailable {
                            AnimatedMetricRing(
                                score: metric.score,
                                diameter: 148,
                                lineWidth: 12,
                                tint: metric.band?.tint ?? AIscendTheme.Colors.accentPrimary,
                                animate: true
                            )
                            .frame(maxWidth: .infinity)

                            HStack(spacing: AIscendTheme.Spacing.small) {
                                if let band = metric.band {
                                    ScoringBandBadge(band: band)
                                }
                                ConfidenceBadge(confidence: metric.confidence)
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            VStack(spacing: AIscendTheme.Spacing.small) {
                                let isInvalid = metric.hasResult && !metric.valid
                                Image(systemName: isInvalid ? "exclamationmark.triangle.fill" : "minus.circle.fill")
                                    .font(.system(size: 34, weight: .semibold))
                                    .foregroundStyle(isInvalid ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.textMuted)
                                Text(isInvalid ? "Unable to calculate" : "Not available")
                                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                                Text(isInvalid
                                     ? "Retake the scan facing directly forward in even lighting."
                                     : "This saved scan does not include a category score.")
                                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .combine)
                        }

                        Text(metric.explanation)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if let profile = metric.formattedProfile, metric.id == "dimorphism" {
                            Label("Profile: \(profile)", systemImage: "person.crop.circle")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.07), in: Capsule(style: .continuous))
                                .accessibilityLabel("Dimorphism comparison profile \(profile)")
                        }

                        ForEach(metric.warnings, id: \.self) { warning in
                            AnalysisWarningBanner(message: warning)
                        }

                        if !metric.metrics.isEmpty {
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                                SectionHeading(
                                    title: metric.id == "symmetry" ? "Symmetry breakdown" : "Measurement breakdown",
                                    subtitle: "Scores indicate how each supported measurement contributed to this category."
                                )

                                ForEach(metric.metrics) { item in
                                    LandmarkMetricScoreRow(metric: item, animate: appeared)
                                    if item.id != metric.metrics.last?.id {
                                        Divider().overlay(Color.white.opacity(0.08))
                                    }
                                }
                            }
                            .padding(AIscendTheme.Spacing.medium)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        } else if metric.isLegacy {
                            AnalysisWarningBanner(
                                message: "Detailed measurements are available on newer scans.",
                                level: .info
                            )
                        }

                        if metric.isProvisional {
                            AnalysisWarningBanner(
                                message: "This category uses an early calibration model and may be refined as more data becomes available.",
                                level: .info
                            )
                        }

                        if metric.confidenceLabel == ConfidenceBand.low.rawValue {
                            Text("For a more reliable result, retake the photo facing directly forward in even lighting.")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Text("The analysis suggests how landmark geometry and proportions align with this scoring system. It is not a diagnosis or an absolute judgment.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(AIscendTheme.Spacing.large)
                }
                .frame(maxWidth: min(geometry.size.width - 32, 460), maxHeight: min(geometry.size.height - 48, 720))
                .background(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(AIscendTheme.Colors.appBackground)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke((metric.band?.tint ?? AIscendTheme.Colors.textMuted).opacity(0.46), lineWidth: 1)
                )
                .matchedGeometryEffect(id: "landmark-score-\(metric.id)", in: scoreNamespace, isSource: true)
                .accessibilityElement(children: .contain)
            }
        }
    }
}

private struct ScoringHero: View {
    let score: Double?
    let confidence: Double?
    let valid: Bool
    let animate: Bool
    let isPaid: Bool
    let onUpgrade: () -> Void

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

                ZStack {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AnimatedMetricRing(
                            score: score,
                            diameter: 168,
                            lineWidth: 14,
                            tint: score.map { ScoringBand.band(for: $0).tint } ?? AIscendTheme.Colors.textMuted,
                            animate: animate
                        )
                        .frame(maxWidth: .infinity)

                        if let score {
                            HStack(spacing: AIscendTheme.Spacing.small) {
                                ScoringBandBadge(band: .band(for: score))
                                ConfidenceBadge(confidence: confidence)
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            Text(valid
                                 ? "An overall score is not available for this scan."
                                 : "The overall landmark score could not be calculated.")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .blur(radius: isPaid ? 0 : 16)
                    .saturation(isPaid ? 1 : 0.45)
                    .opacity(isPaid ? 1 : 0.5)
                    .allowsHitTesting(isPaid)
                    .accessibilityHidden(!isPaid)

                    if !isPaid {
                        Button(action: onUpgrade) {
                            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                                Image(systemName: "lock.fill")
                                Text("Premium Analysis")
                                    .aiscendTextStyle(.cardTitle)
                                Text("Unlock your overall landmark score")
                                    .aiscendTextStyle(.caption)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(AIscendTheme.Spacing.medium)
                            .frame(maxWidth: .infinity)
                            .background(Color.black.opacity(0.56), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Premium analysis. Unlock your overall landmark score.")
                    }
                }
            }
        }
    }
}

private struct ScanQualitySummary: View {
    let warnings: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            SectionHeading(
                title: "Scan quality",
                subtitle: "Capture conditions that may have affected this result."
            )

            ForEach(warnings, id: \.self) { warning in
                AnalysisWarningBanner(message: warning)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct CoreScoringGrid: View {
    static let freePillarID = "symmetry"

    let metrics: [LandmarkScoreMetric]
    let animate: Bool
    let namespace: Namespace.ID
    let selectedScore: LandmarkScoreMetric?
    let onSelect: (LandmarkScoreMetric) -> Void
    let isPaid: Bool
    let onUpgrade: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small, alignment: .top),
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small, alignment: .top)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            SectionHeading(
                title: "Core scoring systems",
                subtitle: "Each system is calculated independently and reported out of 100."
            )

            LazyVGrid(columns: columns, alignment: .center, spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(metrics.enumerated()), id: \.element.id) { index, metric in
                    // Free accounts get the symmetry pillar; the other three stay locked.
                    if isPaid || metric.id == Self.freePillarID {
                        LandmarkScoreCard(
                            metric: metric,
                            animate: animate,
                            namespace: namespace,
                            isMatchedSource: selectedScore?.id != metric.id,
                            onTap: { onSelect(metric) }
                        )
                        .resultsCardEntrance(index: index)
                    } else {
                        ZStack {
                            LandmarkScoreCard(
                                metric: metric,
                                animate: false,
                                namespace: namespace,
                                isMatchedSource: false,
                                onTap: {}
                            )
                            .blur(radius: 14)
                            .saturation(0.45)
                            .opacity(0.48)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)

                            Button(action: onUpgrade) {
                                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                                    Image(systemName: "lock.fill")
                                    Text("Premium Analysis")
                                        .aiscendTextStyle(.cardTitle)
                                    Text("Unlock pillar score + ranking")
                                        .aiscendTextStyle(.caption)
                                        .multilineTextAlignment(.center)
                                }
                                .padding(AIscendTheme.Spacing.medium)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color.black.opacity(0.62))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Premium analysis. Unlock pillar score and ranking")
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .resultsCardEntrance(index: index)
                    }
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
