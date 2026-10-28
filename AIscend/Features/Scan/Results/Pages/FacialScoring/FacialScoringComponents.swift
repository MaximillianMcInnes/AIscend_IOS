//
//  FacialScoringComponents.swift
//  AIscend
//

import SwiftUI

extension ScoringBand {
    var tint: Color {
        switch self {
        case .exceptional: AIscendTheme.Colors.accentCyan
        case .high: AIscendTheme.Colors.accentPrimary
        case .aboveAverage: AIscendTheme.Colors.accentGlow
        case .average: AIscendTheme.Colors.accentGlow
        case .belowAverage: AIscendTheme.Colors.accentAmber
        case .low: AIscendTheme.Colors.textSecondary
        }
    }
}

extension RatioDisplayCategory {
    var symbol: String {
        switch self {
        case .eyesBrows: "eye.fill"
        case .jawLowerFace: "triangle.bottomhalf.filled"
        case .facialProportions: "ruler.fill"
        case .noseMidface: "face.smiling.inverse"
        case .lipsMouth: "mouth.fill"
        case .faceWidthStructure: "arrow.left.and.right"
        case .other: "circle.grid.2x2.fill"
        }
    }
}

struct AnimatedMetricRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let score: Double?
    var diameter: CGFloat = 132
    var lineWidth: CGFloat = 12
    var tint: Color = AIscendTheme.Colors.accentPrimary
    var animate: Bool = true

    @State private var displayedScore = 0.0
    @State private var hasAnimated = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.10), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: score == nil ? 0 : min(max(displayedScore / 100, 0), 1))
                .stroke(
                    AngularGradient(
                        colors: [tint.opacity(0.52), tint, AIscendTheme.Colors.accentGlow],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.42), radius: 12)

            VStack(spacing: 2) {
                if score != nil {
                    ResultsAnimatedScoreText(
                        value: displayedScore,
                        fontSize: diameter * 0.24,
                        fractionDigits: 1
                    )

                    Text("out of 100")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                } else {
                    Text("—")
                        .font(.system(size: diameter * 0.25, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)

                    Text("Unavailable")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .onAppear(perform: startIfNeeded)
        .onChange(of: animate) { _, _ in startIfNeeded() }
    }

    private var accessibilityLabel: String {
        guard let score else { return "Score unavailable" }
        return "\(ScanResultValueFormatter.raw(score, maximumFractionDigits: 1)) out of 100"
    }

    private func startIfNeeded() {
        guard animate, !hasAnimated, let score else { return }
        hasAnimated = true
        if reduceMotion {
            displayedScore = score
        } else {
            withAnimation(ResultsMotion.countUp) {
                displayedScore = score
            }
        }
    }
}

struct ScoringBandBadge: View {
    let band: ScoringBand

    var body: some View {
        Text(band.rawValue)
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(band.tint.opacity(0.18), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).stroke(band.tint.opacity(0.42), lineWidth: 1))
            .accessibilityLabel(band.accessibilityDescription)
    }
}

struct LandmarkScoreCard: View {
    let metric: LandmarkScoreMetric
    let animate: Bool
    let namespace: Namespace.ID
    let isMatchedSource: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(metric.title)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .allowsTightening(true)

                        if metric.confidenceLabel != nil {
                            ConfidenceBadge(confidence: metric.confidence, compact: true)
                        }
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }

                if metric.isAvailable {
                    AnimatedMetricRing(
                        score: metric.score,
                        diameter: 92,
                        lineWidth: 8,
                        tint: metric.band?.tint ?? AIscendTheme.Colors.accentPrimary,
                        animate: animate
                    )
                    .frame(maxWidth: .infinity)

                    if let band = metric.band {
                        ScoringBandBadge(band: band)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(metric.hasResult && !metric.valid ? "Unable to calculate" : "Not available")
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(metric.hasResult && !metric.valid ? "Retake scan" : "No score in this scan")
                            .aiscendTextStyle(
                                .caption,
                                color: metric.hasResult && !metric.valid
                                    ? AIscendTheme.Colors.accentAmber
                                    : AIscendTheme.Colors.textMuted
                            )
                    }
                    .frame(maxWidth: .infinity, minHeight: 98, alignment: .center)
                }

                // Same reserved height on every card so the 2×2 grid lines up.
                Text(metric.explanation)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(4, reservesSpace: true)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 250, alignment: .topLeading)
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.white.opacity(0.055))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke((metric.band?.tint ?? AIscendTheme.Colors.textMuted).opacity(0.30), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .matchedGeometryEffect(id: "landmark-score-\(metric.id)", in: namespace, isSource: isMatchedSource)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(metric.accessibilitySummary)
        .accessibilityHint("Opens score details")
    }
}

struct ConfidenceBadge: View {
    let confidence: Double?
    var compact = false

    var body: some View {
        if let band = ConfidenceBand.band(for: confidence) {
            HStack(spacing: 5) {
                Image(systemName: symbol(for: band))
                    .font(.system(size: compact ? 9 : 10, weight: .bold))
                Text(band.rawValue)
                    .aiscendTextStyle(.caption, color: foreground(for: band))
            }
            .foregroundStyle(foreground(for: band))
            .padding(.horizontal, compact ? 7 : 9)
            .padding(.vertical, compact ? 4 : 6)
            .background(foreground(for: band).opacity(0.12), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).stroke(foreground(for: band).opacity(0.24), lineWidth: 1))
            .accessibilityLabel(band.rawValue)
        }
    }

    private func foreground(for band: ConfidenceBand) -> Color {
        switch band {
        case .high: AIscendTheme.Colors.accentCyan
        case .moderate: AIscendTheme.Colors.accentGlow
        case .low: AIscendTheme.Colors.accentAmber
        }
    }

    private func symbol(for band: ConfidenceBand) -> String {
        band == .low ? "exclamationmark.triangle.fill" : "checkmark.shield.fill"
    }
}

struct AnalysisWarningBanner: View {
    let message: String
    var level: AnalysisWarningLevel = .caution

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            Text(message)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(tint.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(level.rawValue.capitalized) analysis note. \(message)")
    }

    private var tint: Color {
        switch level {
        case .info: AIscendTheme.Colors.accentCyan
        case .caution: AIscendTheme.Colors.accentAmber
        case .error: Color.red.opacity(0.9)
        }
    }

    private var symbol: String {
        switch level {
        case .info: "info.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }
}

struct LandmarkMetricScoreRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let metric: LandmarkMetricDisplay
    let animate: Bool
    @State private var progress = 0.0
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Button {
                guard hasDetails else { return }
                AIscendHaptics.selection()
                withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                    Text(metric.title)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(metric.formattedScore)
                        .aiscendTextStyle(.metricCompact, color: metric.score == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                    if hasDetails {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasDetails)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous).fill(Color.white.opacity(0.09))
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.accentPrimary)
                        .frame(width: geometry.size.width * min(max(progress / 100, 0), 1))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            if let warning = metric.result.warning {
                Label(AnalysisWarningFormatter.message(warning), systemImage: "exclamationmark.triangle.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 5) {
                    if let confidence = metric.confidenceLabel {
                        Text(confidence)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                    if let weight = metric.result.weight {
                        Text("Contribution weight: \(ScanResultValueFormatter.percentage(weight <= 1 ? weight * 100 : weight))")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                    if let rawMeasurement = metric.rawMeasurement {
                        Text(rawMeasurement)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .onAppear {
            guard let score = metric.score else { return }
            if reduceMotion || !animate {
                progress = score
            } else {
                withAnimation(ResultsMotion.progressDraw) {
                    progress = score
                }
            }
        }
    }

    private var hasDetails: Bool {
        metric.confidenceLabel != nil || metric.result.weight != nil || metric.rawMeasurement != nil
    }

    private var accessibilityLabel: String {
        var parts = [metric.title, metric.score.map { "\(Int($0.rounded())) out of 100" } ?? "not available"]
        if let confidence = metric.confidenceLabel { parts.append(confidence) }
        if let warning = metric.result.warning { parts.append(AnalysisWarningFormatter.message(warning)) }
        return parts.joined(separator: ". ")
    }
}

struct DimorphismMetricBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let metric: DimorphismMetric
    let animate: Bool
    var delay: Double = 0

    @State private var progress = 0.0
    @State private var hasAnimated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                Text(metric.title)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Text(metric.formattedScore)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .monospacedDigit()
            }

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.10))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .scaleEffect(
                        x: min(max(progress / 100, 0.001), 1),
                        y: 1,
                        anchor: .leading
                    )
            }
            .frame(height: 9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.title) component score, \(metric.formattedScore)")
        .onAppear(perform: startIfNeeded)
        .onChange(of: animate) { _, _ in startIfNeeded() }
    }

    private func startIfNeeded() {
        guard animate, !hasAnimated else { return }
        hasAnimated = true
        if reduceMotion {
            progress = metric.score
        } else {
            withAnimation(ResultsMotion.progressDraw.delay(min(delay, ResultsMotion.maximumStaggerDuration))) {
                progress = metric.score
            }
        }
    }
}

struct RatioContributionCard: View {
    let item: RatioRankingDisplay
    var namespace: Namespace.ID? = nil
    var isMatchedSource = true
    var onTap: (() -> Void)? = nil

    var body: some View {
        Group {
            if let onTap {
                Button(action: onTap) {
                    cardContent
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens ratio details")
            } else {
                cardContent
            }
        }
        .modifier(
            OptionalRatioMatchedGeometryModifier(
                id: item.id,
                namespace: namespace,
                isSource: isMatchedSource
            )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: item.category.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
                    .frame(width: 22, height: 22)

                Text(item.ranking.displayName)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Text(item.ranking.formattedValue)
                    .aiscendTextStyle(.metricCompact, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Spacer(minLength: 4)

                if let rank = item.ranking.rank {
                    Text("Rank \(rank)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
            }

            if let points = item.ranking.points {
                Text(Self.pointsText(points))
                    .aiscendTextStyle(.caption, color: points < 0 ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentCyan)
                    .monospacedDigit()
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    static func pointsText(_ points: Double) -> String {
        let prefix = points > 0 ? "+" : ""
        return "\(prefix)\(ScanResultValueFormatter.raw(points)) points"
    }

    private var accessibilityLabel: String {
        var parts = [item.ranking.displayName, item.ranking.formattedValue]
        if let rank = item.ranking.rank { parts.append("rank \(rank)") }
        if let points = item.ranking.points {
            parts.append(Self.pointsText(points))
            if points < 0 { parts.append("Negative points reduce the computed total and are not a personal judgment") }
        }
        return parts.joined(separator: ", ")
    }
}

struct RatioRankingCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let item: RatioRankingDisplay
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                AIscendHaptics.selection()
                withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    Image(systemName: item.category.symbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentCyan)
                        .frame(width: 32, height: 32)
                        .background(AIscendTheme.Colors.accentCyan.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 7) {
                        Text(item.ranking.displayName)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(item.category.title)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                        HStack(spacing: 10) {
                            Text(item.ranking.formattedValue)
                                .aiscendTextStyle(.metricCompact, color: AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()

                            if let rank = item.ranking.rank {
                                Text("Rank \(rank)")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            }

                            if let points = item.ranking.points {
                                Text(RatioContributionCard.pointsText(points))
                                    .aiscendTextStyle(.caption, color: points < 0 ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentCyan)
                                    .monospacedDigit()
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint(isExpanded ? "Collapses ratio details" : "Expands ratio details")

            if isExpanded {
                Divider()
                    .overlay(Color.white.opacity(0.10))
                    .padding(.vertical, AIscendTheme.Spacing.medium)

                RatioDetailsDisclosure(item: item)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.11), lineWidth: 1))
    }

    private var accessibilityLabel: String {
        var parts = [item.ranking.displayName, "supported measurement", item.category.title, item.ranking.formattedValue]
        if let rank = item.ranking.rank { parts.append("rank \(rank)") }
        if let points = item.ranking.points {
            parts.append(RatioContributionCard.pointsText(points))
            if points < 0 { parts.append("Negative points indicate a computational contribution, not a personal judgment") }
        }
        return parts.joined(separator: ", ")
    }
}

struct RatioDetailsDisclosure: View {
    let item: RatioRankingDisplay
    @State private var showsRawValue = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text(item.explanation)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !item.ranking.details.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Measurement details")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    MetricDetailRows(metrics: item.ranking.details, depth: 0)
                }
            }

            if item.ranking.value != nil {
                DisclosureGroup(isExpanded: $showsRawValue) {
                    Text("Backend measurement: \(item.ranking.formattedValue)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .padding(.top, 6)
                } label: {
                    Text("Raw measurement")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                }
                .tint(AIscendTheme.Colors.accentCyan)
            }
        }
    }
}

struct UnsupportedMetricCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let item: RatioRankingDisplay
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Button {
                AIscendHaptics.selection()
                withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                    Image(systemName: "slash.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.ranking.displayName)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("Unsupported measurement")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Text(item.ranking.unsupportedReason ?? "The available landmarks could not support this measurement reliably.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.ranking.displayName), unsupported measurement. \(item.ranking.unsupportedReason ?? "No supported value is available")")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }
}

private struct MetricDetailRows: View {
    let metrics: [NormalizedScanMetric]
    let depth: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                        Text(metric.displayName)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(metric.formattedValue)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.trailing)
                    }

                    if !metric.details.isEmpty {
                        MetricDetailRows(metrics: metric.details, depth: depth + 1)
                            .padding(.leading, 12)
                    }
                }
                .padding(.leading, CGFloat(depth) * 8)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct OptionalRatioMatchedGeometryModifier: ViewModifier {
    let id: String
    let namespace: Namespace.ID?
    let isSource: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if let namespace {
            content.matchedGeometryEffect(id: "ratio-contribution-\(id)", in: namespace, isSource: isSource)
        } else {
            content
        }
    }
}
