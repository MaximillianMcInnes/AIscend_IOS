//
//  PlacementResultsPage.swift
//  AIscend
//

import Foundation
import SwiftUI

struct PlacementResultsPage: View {
    let pageIndex: Int
    let totalPages: Int
    let title: String
    let subtitle: String
    let result: PersistedScanRecord?
    let onSave: () -> Void
    let onShare: () -> Void
    let onContinue: () -> Void

    var body: some View {
        ResultsFullscreenShell(
            title: "Your placement",
            subtitle: "",
            step: pageIndex + 1,
            total: totalPages,
            showsBottomCTA: false,
            showsStepPill: false,
            topRight: {
                AIScendShareEntryActions(onSave: onSave, onShare: onShare)
            },
            bottomCTA: {
                EmptyView()
            }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                if let placementStats {
                    PlacementClassPanel(
                        stats: placementStats,
                        accessLevel: result?.accessLevel ?? .free
                    )
                    .resultsCardEntrance(index: 0)

                    PlacementBellCurveHero(stats: placementStats)
                        .resultsCardEntrance(index: 1)

                    PlacementShareActionsRow(onSave: onSave, onShare: onShare)
                        .resultsCardEntrance(index: 2)

                    PlacementDistributionDisclosure()
                        .resultsCardEntrance(index: 3)
                }

                if !placementFeatures.isEmpty {
                    PlacementScoreBreakdownCard(features: placementFeatures)
                        .resultsCardEntrance(index: 4)
                }

                if let bestFeature {
                    PlacementBestFeatureCard(feature: bestFeature)
                        .resultsCardEntrance(index: 5)
                }

                ResultsNextButton(
                    title: "Continue to the 4 Pillars",
                    action: onContinue
                )
                .resultsCardEntrance(index: 6)
            }
        }
    }

    private var placementStats: PlacementStats? {
        guard let score = result?.overallScoreValue, score.isFinite else { return nil }
        return PlacementStats(score: score)
    }

    private var placementFeatures: [PlacementFeature] {
        return [
            result?.overallScoreValue.map { PlacementFeature(title: "Overall", value: $0, note: "Total scan read.") },
            result?.potentialScoreValue.map { PlacementFeature(title: "Potential", value: $0, note: "Projected upside from the routine.") },
            result?.payload.result.scores.eyes.map { PlacementFeature(title: "Eyes", value: $0, note: "Upper-face signal.") },
            result?.payload.result.scores.jaw.map { PlacementFeature(title: "Jaw", value: $0, note: "Lower-third structure.") },
            result?.payload.result.scores.sideProfile.map { PlacementFeature(title: "Side profile", value: $0, note: "Profile balance.") },
            result?.payload.result.scores.skin.map { PlacementFeature(title: "Skin", value: $0, note: "Surface quality.") }
        ].compactMap { $0 }
    }

    private var bestFeature: PlacementFeature? {
        let candidates = [
            result?.payload.result.scores.eyes.map { PlacementFeature(title: "Eyes", value: $0, note: "Keep this strong and avoid over-correcting.") },
            result?.payload.result.scores.skin.map { PlacementFeature(title: "Skin", value: $0, note: "Surface quality supports the overall read.") },
            result?.payload.result.scores.jaw.map { PlacementFeature(title: "Jaw", value: $0, note: "Lower-third structure is carrying visual weight.") },
            result?.payload.result.scores.sideProfile.map { PlacementFeature(title: "Side profile", value: $0, note: "Profile balance shapes the total impression.") }
        ].compactMap { $0 }

        return candidates.max(by: { $0.value < $1.value })
    }
}

enum ScanPlacementDistribution {
    static let mean = 5.0
    static let standardDeviation = 0.5

    static func rating(forScore score: Double) -> Double {
        min(max(score.isFinite ? score / 10 : 0, 0), 10)
    }

    static func percentile(forScore score: Double) -> Double {
        percentile(forRating: rating(forScore: score))
    }

    static func percentile(forRating rating: Double) -> Double {
        let safeRating = min(max(rating.isFinite ? rating : 0, 0), 10)
        let z = (safeRating - mean) / standardDeviation
        let cdf = 0.5 * (1 + erfApproximation(z / sqrt(2.0)))
        return min(max(cdf * 100, 0.0000001), 99.9999999)
    }

    private static func erfApproximation(_ x: Double) -> Double {
        let sign = x < 0 ? -1.0 : 1.0
        let ax = abs(x)
        let a1 = 0.254829592
        let a2 = -0.284496736
        let a3 = 1.421413741
        let a4 = -1.453152027
        let a5 = 1.061405429
        let p = 0.3275911
        let t = 1 / (1 + p * ax)
        let y = 1 - (((((a5 * t + a4) * t + a3) * t + a2) * t + a1) * t) * exp(-ax * ax)
        return sign * y
    }
}

enum ScanPlacementTier: String, CaseIterable, Hashable, Sendable {
    case subLTN = "Sub LTN"
    case ltn = "LTN"
    case mtn = "MTN"
    case htn = "HTN"
    case chadlite = "Chadlite"
    case chad = "Chad"
    case adamlite = "Adamlite"

    static func tier(for score: Double) -> ScanPlacementTier {
        switch min(max(score.isFinite ? score : 0, 0), 100) {
        case 90...: .adamlite
        case 80...: .chad
        case 70...: .chadlite
        case 60...: .htn
        case 50...: .mtn
        case 40...: .ltn
        default: .subLTN
        }
    }
}

private struct PlacementStats {
    let score: Double
    let percentile: Double
    let topPercent: Double
    let tier: ScanPlacementTier

    init(score: Double) {
        let safeScore = min(max(score.isFinite ? score : 0, 0), 100)
        self.score = safeScore
        self.percentile = Self.percentile(forScore: safeScore)
        self.topPercent = max(0.0001, 100 - percentile)
        self.tier = ScanPlacementTier.tier(for: safeScore)
    }

    var topPercentLabel: String {
        let formatted: String
        switch topPercent {
        case ..<0.001:
            formatted = String(format: "%.4f", topPercent)
        case ..<0.01:
            formatted = String(format: "%.3f", topPercent)
        case ..<0.1:
            formatted = String(format: "%.2f", topPercent)
        case ..<1:
            formatted = String(format: "%.1f", topPercent)
        default:
            formatted = String(Int(topPercent.rounded()))
        }

        return "Illustrative top \(formatted)%"
    }

    static func percentile(forScore score: Double) -> Double {
        ScanPlacementDistribution.percentile(forScore: score)
    }
}

private struct PlacementClassPanel: View {
    let stats: PlacementStats
    let accessLevel: ScanResultsAccess

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 30) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.mediumLarge) {
                    classLockup
                    Spacer(minLength: AIscendTheme.Spacing.medium)
                    placementPill
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    classLockup
                    placementPill
                }
            }
        }
    }

    private var classLockup: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text(accessLevel == .premium ? "MODEL SCORE PLACEMENT" : "PLACEMENT PREVIEW")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            }

            Text(stats.tier.rawValue)
                .font(.system(size: 42, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
        }
    }

    private var placementPill: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AnimatedMetricRing(score: stats.score, diameter: 72, lineWidth: 8)

            VStack(alignment: .leading, spacing: 4) {
                Text("Illustrative placement")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(stats.topPercentLabel)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.black.opacity(0.24))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

private struct PlacementBellCurveHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let stats: PlacementStats
    @State private var curveDrawn = false
    @State private var markerPlaced = false
    @State private var annotationVisible = false

    private var markerProgress: Double {
        min(max(stats.percentile / 100.0, 0.04), 0.96)
    }

    private var meanProgress: Double {
        ScanPlacementDistribution.percentile(forRating: ScanPlacementDistribution.mean) / 100.0
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            GeometryReader { geometry in
                let size = geometry.size
                let chartHeight = max(size.height * 0.48, 1)
                let chartRect = CGRect(
                    x: 24,
                    y: size.height * 0.29,
                    width: max(size.width - 48, 1),
                    height: chartHeight
                )
                let liveMarkerProgress = markerPlaced || reduceMotion ? markerProgress : 0.50
                let markerX = chartRect.minX + chartRect.width * CGFloat(liveMarkerProgress)
                let markerHeight = chartRect.height + 34

                ZStack {
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(hex: "2A0757"),
                                    Color(hex: "180029"),
                                    Color(hex: "09030F")
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    RadialGradient(
                        colors: [
                            AIscendTheme.Colors.accentPrimary.opacity(0.46),
                            Color(hex: "E858FF").opacity(0.16),
                            .clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 230
                    )

                    PlacementBellFill()
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentPrimary.opacity(0.38),
                                    Color(hex: "D64EFF").opacity(0.18),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: chartRect.width, height: chartRect.height)
                        .position(x: chartRect.midX, y: chartRect.midY)
                        .opacity(curveDrawn || reduceMotion ? 1 : 0)

                    PlacementBellLine()
                        .trim(from: 0, to: curveDrawn || reduceMotion ? 1 : 0.001)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentPrimary,
                                    AIscendTheme.Colors.accentGlow,
                                    Color(hex: "D64EFF")
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: chartRect.width, height: chartRect.height)
                        .position(x: chartRect.midX, y: chartRect.midY)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.42), radius: 18, x: 0, y: 0)

                    PlacementDashedVerticalLine()
                        .stroke(
                            Color.white.opacity(0.22),
                            style: StrokeStyle(lineWidth: 1.2, dash: [7, 7])
                        )
                        .frame(width: 1, height: chartRect.height + 18)
                        .position(
                            x: chartRect.minX + chartRect.width * meanProgress,
                            y: chartRect.midY + 8
                        )

                    PlacementDashedVerticalLine()
                        .stroke(
                            AIscendTheme.Colors.textPrimary.opacity(0.78),
                            style: StrokeStyle(lineWidth: 2, dash: [8, 7])
                        )
                        .frame(width: 1, height: markerHeight)
                        .position(x: markerX, y: chartRect.midY + 4)
                        .opacity(markerPlaced || reduceMotion ? 1 : 0.2)

                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: chartRect.width, height: 2)
                        .position(x: chartRect.midX, y: chartRect.maxY)

                    PlacementTierAxis(activeTier: stats.tier)
                        .frame(width: chartRect.width)
                        .position(x: size.width / 2, y: chartRect.maxY + 30)

                    Text(stats.topPercentLabel)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, AIscendTheme.Spacing.small)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.black.opacity(0.42))
                        )
                        .position(
                            x: min(max(markerX, 74), size.width - 74),
                            y: chartRect.minY - 18
                        )
                        .opacity(annotationVisible ? 1 : 0)
                }
            }
        }
        .frame(height: 330)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.16),
                            AIscendTheme.Colors.accentGlow.opacity(0.22),
                            Color(hex: "E858FF").opacity(0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.16), radius: 28, x: 0, y: 18)
        .onAppear {
            guard !curveDrawn || !markerPlaced || !annotationVisible else { return }
            if reduceMotion {
                curveDrawn = true
                markerPlaced = true
                withAnimation(ResultsMotion.reducedMotionFallback) {
                    annotationVisible = true
                }
                return
            }

            withAnimation(ResultsMotion.progressDraw) {
                curveDrawn = true
            }
            withAnimation(ResultsMotion.gentleSpring) {
                markerPlaced = true
            }
            withAnimation(ResultsMotion.cardEntrance) {
                annotationVisible = true
            }
        }
    }
}

private struct PlacementShareActionsRow: View {
    let onSave: () -> Void
    let onShare: () -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onSave) {
                AIscendButtonLabel(title: "Save", leadingSymbol: "arrow.down.to.line")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))

            Button(action: onShare) {
                AIscendButtonLabel(title: "Share", leadingSymbol: "square.and.arrow.up")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }
}

private struct PlacementTierAxis: View {
    let activeTier: ScanPlacementTier

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ScanPlacementTier.allCases, id: \.self) { tier in
                Text(tier.rawValue)
                    .font(.system(size: 8, weight: tier == activeTier ? .bold : .medium, design: .rounded))
                    .foregroundStyle(
                        tier == activeTier
                            ? AIscendTheme.Colors.textPrimary
                            : AIscendTheme.Colors.textMuted
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                tier == activeTier
                                    ? AIscendTheme.Colors.accentPrimary.opacity(0.24)
                                    : Color.clear
                            )
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Placement tiers from Sub LTN through Adamlite. Current tier: \(activeTier.rawValue)."
        )
    }
}

private struct PlacementDashedVerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

private struct PlacementBellLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for index in 0...120 {
                let t = CGFloat(index) / 120
                let x = rect.minX + t * rect.width
                let normalized = Double((t - 0.5) * 4.8)
                let gaussian = CGFloat(exp(-0.5 * normalized * normalized))
                let y = rect.maxY - rect.height * (0.06 + 0.78 * gaussian)

                if index == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }
}

private struct PlacementBellFill: Shape {
    func path(in rect: CGRect) -> Path {
        var path = PlacementBellLine().path(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct PlacementFeature: Identifiable {
    let id = UUID()
    let title: String
    let value: Double
    let note: String

    var clampedValue: Double {
        min(max(value.isFinite ? value : 0, 0), 100)
    }
}

private struct PlacementDistributionDisclosure: View {
    var body: some View {
        ResultsTraitRow(
            label: "Illustrative distribution",
            value: "Simulated — not a backend percentile",
            status: .neutral
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("What this means")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    Text("The curve provides visual context for the model score. The backend response does not contain a population percentile or empirical distribution.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("How it is measured")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    Text("The marker converts the 100-point score to a 10-point rating, then uses a clearly labeled simulated normal curve centred at 5 with a standard deviation of 0.5. It must not be interpreted as population research.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            }
        }
        .accessibilityLabel("Illustrative distribution, simulated, not a backend percentile")
    }
}

private struct PlacementScoreBreakdownCard: View {
    let features: [PlacementFeature]

    private let columns = [
        GridItem(.adaptive(minimum: 132), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("SCORES")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)

                LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
                    ForEach(Array(features.enumerated()), id: \.element.id) { index, feature in
                        PlacementFeatureScore(feature: feature)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: 62, alignment: .center)
                        .padding(AIscendTheme.Spacing.small)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.white.opacity(0.055))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                        .resultsCardEntrance(index: index)
                    }
                }
            }
        }
    }
}

private struct PlacementBestFeatureCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let feature: PlacementFeature
    @State private var revealed = false

    var body: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text("BEST SCORING FEATURE")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)

                        Text(feature.title)
                            .aiscendTextStyle(.cardTitle)
                    }

                    Spacer()

                    Text("\(Int(feature.clampedValue.rounded()))/100")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                        .padding(.horizontal, AIscendTheme.Spacing.small)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.black.opacity(0.28))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                }

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.12))

                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentGlow,
                                    AIscendTheme.Colors.accentPrimary,
                                    Color(hex: "E858FF")
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .scaleEffect(
                            x: max(CGFloat(revealed ? feature.clampedValue / 100 : 0.001), 0.001),
                            y: 1,
                            anchor: .leading
                        )
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.32), radius: 10, x: 0, y: 0)
                }
                .frame(height: 11)
            }
        }
        .onAppear {
            withAnimation(ResultsMotion.animation(ResultsMotion.progressDraw, reduceMotion: reduceMotion)) {
                revealed = true
            }
        }
    }
}

private struct PlacementFeatureScore: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let feature: PlacementFeature
    @State private var displayedValue = 0.0
    @State private var hasAnimated = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                ResultsAnimatedScoreText(value: displayedValue, fontSize: 22)

                Text("/100")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            Text(feature.title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
        }
        .onAppear {
            guard !hasAnimated else { return }
            hasAnimated = true
            withAnimation(ResultsMotion.animation(ResultsMotion.countUp, reduceMotion: reduceMotion)) {
                displayedValue = feature.clampedValue
            }
        }
    }
}
