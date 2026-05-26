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
                AIScendShareEntryButton(title: "Share", action: onShare)
            },
            bottomCTA: {
                EmptyView()
            }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                PlacementClassPanel(
                    stats: placementStats,
                    accessLevel: result?.accessLevel ?? .free
                )

                PlacementBellCurveHero(stats: placementStats)

                PlacementScoreBreakdownCard(features: placementFeatures)

                PlacementBestFeatureCard(feature: bestFeature)

                ResultsNextButton(
                    title: "Continue to Harmony",
                    action: onContinue
                )
            }
        }
    }

    private var placementStats: PlacementStats {
        PlacementStats(score: result?.overallScore ?? 0)
    }

    private var placementFeatures: [PlacementFeature] {
        let fallback = result?.overallScore ?? 72
        return [
            PlacementFeature(title: "Overall", value: result?.overallScore ?? fallback, note: "Total scan read."),
            PlacementFeature(title: "Potential", value: result?.potentialScore ?? min(fallback + 6, 99), note: "Projected upside from the routine."),
            PlacementFeature(title: "Eyes", value: result?.payload.scores.eyes ?? max(fallback - 3, 0), note: "Upper-face signal."),
            PlacementFeature(title: "Jaw", value: result?.payload.scores.jaw ?? max(fallback - 1, 0), note: "Lower-third structure."),
            PlacementFeature(title: "Side profile", value: result?.payload.scores.side ?? max(fallback - 2, 0), note: "Profile balance."),
            PlacementFeature(title: "Skin", value: result?.payload.scores.skin ?? max(fallback - 4, 0), note: "Surface quality.")
        ]
    }

    private var bestFeature: PlacementFeature {
        let fallback = result?.overallScore ?? 72
        let candidates = [
            PlacementFeature(title: "Eyes", value: result?.payload.scores.eyes ?? max(fallback - 3, 0), note: "Keep this strong and avoid over-correcting."),
            PlacementFeature(title: "Skin", value: result?.payload.scores.skin ?? max(fallback - 4, 0), note: "Surface quality supports the overall read."),
            PlacementFeature(title: "Jaw", value: result?.payload.scores.jaw ?? max(fallback - 1, 0), note: "Lower-third structure is carrying visual weight."),
            PlacementFeature(title: "Side profile", value: result?.payload.scores.side ?? max(fallback - 2, 0), note: "Profile balance shapes the total impression.")
        ]

        return candidates.max(by: { $0.value < $1.value }) ?? candidates[0]
    }
}

private enum PlacementLooksTier: String {
    case sub5 = "Sub-5"
    case ltn = "LTN"
    case mtn = "MTN"
    case htn = "HTN"
    case chadlite = "Chadlite"
    case chad = "Chad"
    case adamlite = "Adamlite"

    static func from(score: Double) -> PlacementLooksTier {
        switch score {
        case ..<35:
            .sub5
        case ..<45:
            .ltn
        case ..<55:
            .mtn
        case ..<65:
            .htn
        case ..<75:
            .chadlite
        case ..<88:
            .chad
        default:
            .adamlite
        }
    }
}

private struct PlacementStats {
    let score: Double
    let zScore: Double
    let percentile: Double
    let topPercent: Double
    let tier: PlacementLooksTier

    init(score: Double) {
        let safeScore = min(max(score.isFinite ? score : 0, 0), 100)
        self.score = safeScore
        self.zScore = (safeScore - Self.mean) / Self.standardDeviation
        self.percentile = Self.percentile(forScore: safeScore)
        self.topPercent = max(0.0001, 100 - percentile)
        self.tier = PlacementLooksTier.from(score: safeScore)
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

        return "Top \(formatted)%"
    }

    static func percentile(forScore score: Double) -> Double {
        let safeScore = min(max(score.isFinite ? score : 0, 0), 100)
        let z = (safeScore - mean) / standardDeviation
        let cdf = 0.5 * (1 + erfApproximation(z / sqrt(2.0)))
        return min(max(cdf * 100, 0.0000001), 99.9999999)
    }

    private static let mean = 50.0
    private static let standardDeviation = 10.0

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

private struct PlacementClassPanel: View {
    let stats: PlacementStats
    let accessLevel: ScanResultsAccess

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 28) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.mediumLarge) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("YOU ARE")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)

                    HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(stats.tier.rawValue)
                            .font(.system(size: 36, weight: .black, design: .default))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.66)

                        Text("class")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                    }

                    Text("Normal model: mean 50, standard deviation 10.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                VStack(alignment: .trailing, spacing: 5) {
                    Text("PLACEMENT")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)

                    Text(stats.topPercentLabel)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()

                    Text("\(accessLevel == .premium ? "Full" : "Preview") | \(String(format: "z %.1f", stats.zScore))")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.small)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.24))
                        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
            }
        }
    }
}

private struct PlacementBellCurveHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let stats: PlacementStats
    @State private var appeared = false

    private var markerProgress: Double {
        min(max(stats.percentile / 100.0, 0.04), 0.96)
    }

    private var minusOneSDProgress: Double {
        PlacementStats.percentile(forScore: 40) / 100.0
    }

    private var meanProgress: Double {
        PlacementStats.percentile(forScore: 50) / 100.0
    }

    private var plusOneSDProgress: Double {
        PlacementStats.percentile(forScore: 60) / 100.0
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
                let liveMarkerProgress = appeared || reduceMotion ? markerProgress : 0.50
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
                        .opacity(appeared || reduceMotion ? 1 : 0)

                    PlacementBellLine()
                        .trim(from: 0, to: appeared || reduceMotion ? 1 : 0.001)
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

                    ForEach([minusOneSDProgress, meanProgress, plusOneSDProgress], id: \.self) { xRatio in
                        PlacementDashedVerticalLine()
                            .stroke(
                                Color.white.opacity(abs(xRatio - meanProgress) < 0.001 ? 0.34 : 0.16),
                                style: StrokeStyle(lineWidth: 1.4, dash: [7, 7])
                            )
                            .frame(width: 1, height: chartRect.height + 18)
                            .position(
                                x: chartRect.minX + chartRect.width * xRatio,
                                y: chartRect.midY + 8
                            )
                    }

                    PlacementDashedVerticalLine()
                        .stroke(
                            AIscendTheme.Colors.textPrimary.opacity(0.78),
                            style: StrokeStyle(lineWidth: 2, dash: [8, 7])
                        )
                        .frame(width: 1, height: markerHeight)
                        .position(x: markerX, y: chartRect.midY + 4)
                        .opacity(appeared || reduceMotion ? 1 : 0.2)

                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: chartRect.width, height: 2)
                        .position(x: chartRect.midX, y: chartRect.maxY)

                    HStack {
                        Text("-1 SD")
                        Spacer()
                        Text("Mean")
                        Spacer()
                        Text("+1 SD")
                    }
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .padding(.horizontal, 28)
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
                }
                .overlay(alignment: .topTrailing) {
                    Text(stats.topPercentLabel)
                        .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                        .padding(.horizontal, AIscendTheme.Spacing.medium)
                        .padding(.vertical, 10)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.black.opacity(0.44))
                                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(Color.white.opacity(0.14), lineWidth: 1)
                        )
                        .padding(AIscendTheme.Spacing.medium)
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
            withAnimation(reduceMotion ? nil : .spring(response: 1.04, dampingFraction: 0.86).delay(0.10)) {
                appeared = true
            }
        }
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
                    ForEach(features) { feature in
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(ScanJSONValue.formatted(number: feature.clampedValue.rounded()))
                                    .font(.system(size: 22, weight: .black, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .monospacedDigit()

                                Text("/100")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            }

                            Text(feature.title)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.76)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AIscendTheme.Spacing.small)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.white.opacity(0.055))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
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

                GeometryReader { geometry in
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
                            .frame(width: max(geometry.size.width * CGFloat(revealed ? feature.clampedValue / 100 : 0), 10))
                            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.32), radius: 10, x: 0, y: 0)
                    }
                }
                .frame(height: 11)

                Text(feature.note)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.84, dampingFraction: 0.88).delay(0.14)) {
                revealed = true
            }
        }
    }
}
