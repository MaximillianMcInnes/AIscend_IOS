//
//  ResultsMetricVisuals.swift
//  AIscend
//

import Foundation
import SwiftUI

enum MetricScale {
    static func normalizedPosition(value: Double, domain: ClosedRange<Double>) -> Double {
        guard value.isFinite,
              domain.lowerBound.isFinite,
              domain.upperBound.isFinite,
              domain.upperBound > domain.lowerBound else {
            return 0.5
        }

        let clamped = min(max(value, domain.lowerBound), domain.upperBound)
        return (clamped - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
    }
}

enum MetricValueFormatter {
    static func number(_ value: Double, decimals: Int = 2) -> String {
        guard value.isFinite else { return "—" }
        return String(format: "%.\(decimals)f", value)
    }

    static func range(_ range: ClosedRange<Double>, decimals: Int = 2) -> String {
        "\(number(range.lowerBound, decimals: decimals))–\(number(range.upperBound, decimals: decimals))"
    }

    static func ordinal(_ value: Int) -> String {
        let remainder100 = value % 100
        let suffix: String
        if 11...13 ~= remainder100 {
            suffix = "th"
        } else {
            switch value % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(value)\(suffix)"
    }
}

struct MetricDetailCard<Content: View>: View {
    let title: String?
    let systemImage: String?
    private let content: Content

    init(
        title: String? = nil,
        systemImage: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            if let title {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }

                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
            }

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(cardBackground)
        .clipShape(cardShape)
        .overlay(cardShape.stroke(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 8)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
    }

    private var cardBackground: some View {
        LinearGradient(
            colors: [
                Color.white.opacity(0.055),
                Color(hex: "11101B").opacity(0.96)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct MetricStatusBadge: View {
    let title: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)

            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Capsule(style: .continuous).fill(tint.opacity(0.14)))
        .overlay(Capsule(style: .continuous).stroke(tint.opacity(0.30), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

struct MetricSummaryCard: View {
    let metricTitle: String
    let userValue: Double
    let reference: MetricRatioReference

    private var status: (title: String, tint: Color, supportingText: String) {
        let idealRange = MetricValueFormatter.range(reference.placement.idealRange)

        if reference.placement.idealRange.contains(userValue) {
            return (
                "Ideal",
                AIscendTheme.Colors.success,
                "Within the ideal range of \(idealRange)"
            )
        }

        if reference.placement.warningRanges.contains(where: { $0.contains(userValue) }) {
            return (
                "Near ideal",
                AIscendTheme.Colors.warning,
                "Near the ideal range of \(idealRange)"
            )
        }

        return (
            "Outside range",
            Color(hex: "FF6B7A"),
            "Outside the ideal range of \(idealRange)"
        )
    }

    private var percentile: Int {
        Int(reference.percentile(for: userValue).rounded())
    }

    var body: some View {
        MetricDetailCard {
            Text(metricTitle.uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(AIscendTheme.Colors.textMuted)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.medium) {
                    valueText
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    MetricStatusBadge(title: status.title, tint: status.tint)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    valueText
                    MetricStatusBadge(title: status.title, tint: status.tint)
                }
            }

            Text(status.supportingText)
                .font(.system(size: 15))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("\(MetricValueFormatter.ordinal(percentile)) percentile")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(metricTitle), \(MetricValueFormatter.number(userValue)), \(status.title), "
                + "\(status.supportingText), percentile \(percentile)"
        )
    }

    private var valueText: some View {
        Text(MetricValueFormatter.number(userValue))
            .font(.system(size: 38, weight: .bold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .monospacedDigit()
    }
}

struct MetricPlacementBar: View {
    let value: Double
    let domain: ClosedRange<Double>
    let idealRange: ClosedRange<Double>
    var warningRanges: [ClosedRange<Double>] = []

    private var safeDomain: ClosedRange<Double> {
        domain.upperBound > domain.lowerBound ? domain : 0...1
    }

    private var clampedValue: Double {
        min(max(value.isFinite ? value : safeDomain.lowerBound, safeDomain.lowerBound), safeDomain.upperBound)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            GeometryReader { geometry in
                let width = max(geometry.size.width, 1)
                let markerLabelHalfWidth: CGFloat = 31
                let rawMarkerX = width * CGFloat(MetricScale.normalizedPosition(value: clampedValue, domain: safeDomain))
                let markerX = min(max(rawMarkerX, markerLabelHalfWidth), max(width - markerLabelHalfWidth, markerLabelHalfWidth))

                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color(hex: "5E253B").opacity(0.82))

                        ForEach(warningRanges.indices, id: \.self) { index in
                            zone(
                                range: warningRanges[index],
                                width: width,
                                color: AIscendTheme.Colors.warning.opacity(0.82)
                            )
                        }

                        zone(
                            range: idealRange,
                            width: width,
                            color: AIscendTheme.Colors.success.opacity(0.88)
                        )
                    }
                    .frame(height: 14)
                    .clipShape(Capsule(style: .continuous))
                    .position(x: width / 2, y: 52)

                    Text(MetricValueFormatter.number(clampedValue))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color(hex: "21172E").opacity(0.98))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.40), lineWidth: 1)
                        )
                        .position(x: markerX, y: 14)

                    RoundedRectangle(cornerRadius: 999, style: .continuous)
                        .fill(AIscendTheme.Colors.textPrimary)
                        .frame(width: 2, height: 24)
                        .position(x: markerX, y: 43)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.40), radius: 5)
                }
            }
            .frame(height: 62)

            HStack {
                Text("Low")
                Spacer()
                Text("Ideal")
                    .foregroundStyle(AIscendTheme.Colors.success)
                Spacer()
                Text("High")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(AIscendTheme.Colors.textMuted)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                    valueLabel
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    idealLabel
                }

                VStack(alignment: .leading, spacing: 5) {
                    valueLabel
                    idealLabel
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Placement range")
        .accessibilityValue(
            "Your value \(MetricValueFormatter.number(clampedValue)). "
                + "Ideal range \(MetricValueFormatter.range(idealRange))."
        )
    }

    private var valueLabel: some View {
        Text("Your value: \(MetricValueFormatter.number(clampedValue))")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .monospacedDigit()
    }

    private var idealLabel: some View {
        Text("Ideal range: \(MetricValueFormatter.range(idealRange))")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .monospacedDigit()
    }

    private func zone(range: ClosedRange<Double>, width: CGFloat, color: Color) -> some View {
        let lower = min(max(range.lowerBound, safeDomain.lowerBound), safeDomain.upperBound)
        let upper = min(max(range.upperBound, lower), safeDomain.upperBound)
        let start = width * CGFloat(MetricScale.normalizedPosition(value: lower, domain: safeDomain))
        let end = width * CGFloat(MetricScale.normalizedPosition(value: upper, domain: safeDomain))

        return Capsule(style: .continuous)
            .fill(color)
            .frame(width: max(end - start, 3), height: 14)
            .offset(x: start)
    }
}

struct MetricPlacementCard: View {
    let userValue: Double
    let reference: MetricRatioReference

    var body: some View {
        MetricDetailCard(title: "Placement", systemImage: "scope") {
            MetricPlacementBar(
                value: userValue,
                domain: reference.placement.domain,
                idealRange: reference.placement.idealRange,
                warningRanges: reference.placement.warningRanges
            )
        }
    }
}

struct MetricDistributionChart: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let userValue: Double
    let reference: MetricRatioReference

    private var percentile: Double {
        min(max(reference.percentile(for: userValue), 0), 100)
    }

    private var idealPercentileRange: ClosedRange<Double> {
        let source = reference.idealPercentileRange
        let lower = min(max(source.lowerBound, 0), 100)
        let upper = min(max(source.upperBound, lower), 100)
        return lower...upper
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            GeometryReader { geometry in
                let rect = CGRect(
                    x: 10,
                    y: 10,
                    width: max(geometry.size.width - 20, 1),
                    height: max(geometry.size.height - 20, 1)
                )
                let markerX = xPosition(for: percentile, in: rect)
                let rangeStart = xPosition(for: idealPercentileRange.lowerBound, in: rect)
                let rangeEnd = xPosition(for: idealPercentileRange.upperBound, in: rect)

                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.16))

                    Rectangle()
                        .fill(AIscendTheme.Colors.success.opacity(0.09))
                        .frame(width: max(rangeEnd - rangeStart, 3), height: rect.height)
                        .position(x: rangeStart + max(rangeEnd - rangeStart, 3) / 2, y: rect.midY)

                    bellFill(in: rect)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentGlow.opacity(0.20),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    bellLine(in: rect)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentGlow,
                                    AIscendTheme.Colors.accentPrimary,
                                    Color(hex: "E858FF")
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                        )

                    Rectangle()
                        .fill(AIscendTheme.Colors.textPrimary)
                        .frame(width: 2, height: rect.height * 0.78)
                        .position(x: markerX, y: rect.midY + rect.height * 0.06)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.48), radius: 6)

                    Text("YOU")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .position(
                            x: min(max(markerX, rect.minX + 18), rect.maxX - 18),
                            y: rect.minY + 10
                        )
                }
            }
            .frame(height: 142)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    statLabel("Mean", MetricValueFormatter.number(reference.curve.mean))
                    statLabel("Standard deviation", MetricValueFormatter.number(reference.curve.standardDeviation))
                    statLabel("Percentile", "\(Int(percentile.rounded()))")
                    statLabel(
                        "Ideal percentile range",
                        "\(Int(idealPercentileRange.lowerBound.rounded()))–\(Int(idealPercentileRange.upperBound.rounded()))"
                    )
                }
            } else {
                Grid(alignment: .leading, horizontalSpacing: AIscendTheme.Spacing.large, verticalSpacing: AIscendTheme.Spacing.small) {
                    GridRow {
                        statLabel("Mean", MetricValueFormatter.number(reference.curve.mean))
                        statLabel("Standard deviation", MetricValueFormatter.number(reference.curve.standardDeviation))
                    }

                    GridRow {
                        statLabel("Percentile", "\(Int(percentile.rounded()))")
                        statLabel(
                            "Ideal percentile range",
                            "\(Int(idealPercentileRange.lowerBound.rounded()))–\(Int(idealPercentileRange.upperBound.rounded()))"
                        )
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reference distribution")
        .accessibilityValue(
            "Mean \(MetricValueFormatter.number(reference.curve.mean)). "
                + "Standard deviation \(MetricValueFormatter.number(reference.curve.standardDeviation)). "
                + "Percentile \(Int(percentile.rounded())). "
                + "Ideal percentile range \(Int(idealPercentileRange.lowerBound.rounded())) "
                + "to \(Int(idealPercentileRange.upperBound.rounded()))."
        )
    }

    private func statLabel(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(AIscendTheme.Colors.textMuted)

            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func xPosition(for percentile: Double, in rect: CGRect) -> CGFloat {
        rect.minX + rect.width * CGFloat(min(max(percentile, 0), 100) / 100)
    }

    private func bellLine(in rect: CGRect) -> Path {
        Path { path in
            for index in 0...96 {
                let t = CGFloat(index) / 96
                let x = rect.minX + t * rect.width
                let normalized = Double((t - 0.5) * 6)
                let gaussian = CGFloat(exp(-0.5 * normalized * normalized))
                let y = rect.minY + rect.height * (0.90 - 0.72 * gaussian)

                if index == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }

    private func bellFill(in rect: CGRect) -> Path {
        var path = bellLine(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct MetricDistributionCard: View {
    let userValue: Double
    let reference: MetricRatioReference

    var body: some View {
        MetricDetailCard(title: "Reference distribution", systemImage: "chart.xyaxis.line") {
            MetricDistributionChart(userValue: userValue, reference: reference)
        }
    }
}
