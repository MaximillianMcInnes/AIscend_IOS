//
//  ResultsMetricSections.swift
//  AIscend
//

import SwiftUI

struct ResultsAnimatedPageHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let copy: String
    let systemImage: String
    var score: Double?

    @State private var appeared = false

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 30) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.large) {
                    textLockup
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    if let score { AnimatedMetricRing(score: score, diameter: 92, lineWidth: 10, animate: appeared) }
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    textLockup
                    if let score { AnimatedMetricRing(score: score, diameter: 92, lineWidth: 10, animate: appeared) }
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: reduceMotion ? 0 : (appeared ? 0 : 14))
        }
        .onAppear {
            guard !appeared else { return }
            withAnimation(ResultsMotion.animation(ResultsMotion.gentleSpring, reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }

    private var textLockup: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                    .frame(width: 50, height: 50)

                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                Text(copy)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ResultsOwnedMetricSections: View {
    let sections: [(title: String, metrics: [PageOwnedMetric])]
    let isPaid: Bool
    var freeMetricIDs: Set<String> = []
    let onUpgrade: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            ForEach(Array(sections.enumerated()), id: \.offset) { sectionIndex, section in
                if !section.metrics.isEmpty {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        Text(section.title)
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            ForEach(Array(section.metrics.enumerated()), id: \.element.id) { metricIndex, metric in
                                metricRow(metric)
                                    .resultsCardEntrance(
                                        index: sectionIndex * 3 + metricIndex,
                                        verticalOffset: 10
                                    )
                            }
                        }
                    }
                    .resultsCardEntrance(index: sectionIndex)
                }
            }
        }
    }

    @ViewBuilder
    private func metricRow(_ metric: PageOwnedMetric) -> some View {
        let canView = isPaid || freeMetricIDs.contains(metric.id)

        if canView {
            if metric.supported {
                ResultsTraitRow(
                    label: metric.title,
                    value: metric.value,
                    status: .neutral,
                    disclosureLabel: metric.technicalNumber == nil && metric.details.isEmpty ? nil : "See more",
                    showsDisclosurePulse: metric.ratioReference != nil
                ) {
                    ResultsMetricExplanation(metric: metric)
                }
                .accessibilityLabel("\(metric.title), \(metric.value), supported measurement")
                .accessibilityHint(metric.ratioReference == nil
                    ? "Opens what this means and how it is measured"
                    : "Opens the measured value, reference curve, and ideal range")
            } else {
                ResultsUnsupportedMetricRow(
                    title: metric.title,
                    reason: metric.unsupportedReason ?? "This measurement was not supported by the available scan landmarks."
                )
            }
        } else {
            ResultsLockedRow(
                label: metric.title,
                value: "Premium insight",
                detail: "Unlock this measured result and its explanation.",
                pillTitle: "Unlock",
                onTap: onUpgrade
            )
        }
    }
}

private struct ResultsUnsupportedMetricRow: View {
    let title: String
    let reason: String

    var body: some View {
        ResultsTraitRow(label: title, value: "Unsupported", status: .neutral) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Label("Why this is unavailable", systemImage: "slash.circle.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                Text(reason)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityLabel("\(title), unsupported measurement, \(reason)")
    }
}

struct ResultsMetricExplanation: View {
    let metric: PageOwnedMetric

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            if let value = metric.technicalNumber, let reference = metric.ratioReference {
                MetricSummaryCard(metricTitle: metric.title, userValue: value, reference: reference)
                MetricPlacementCard(userValue: value, reference: reference)
                MetricDistributionCard(userValue: value, reference: reference)
            } else if let technicalValue = metric.technicalValue {
                MetricDetailCard {
                    Text("MEASURED VALUE")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)

                    Text(technicalValue)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }
            }

            explanationBlock(title: "What this means", text: metric.explanation, symbol: "text.bubble.fill")

            if metric.id == "facial_thirds" {
                FacialThirdsProportionBreakdown(details: metric.details)
            }

            explanationBlock(title: "How it is measured", text: metric.measurementExplanation, symbol: "ruler.fill")

            if !remainingDetails.isEmpty {
                MetricDetailCard(title: "Measurement details", systemImage: "list.bullet.rectangle") {
                    ForEach(remainingDetails) { detail in
                        HStack(alignment: .firstTextBaseline) {
                            Text(detail.displayName)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            Spacer()
                            Text(detail.formattedValue)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private var remainingDetails: [NormalizedScanMetric] {
        guard metric.id == "facial_thirds" else { return metric.details }
        return metric.details.filter { detail in
            let key = ScanResultPagePresentation.normalizedKey(detail.id)
            return !key.contains("upper")
                && !key.contains("middle")
                && !key.contains("midface")
                && !key.contains("lower")
        }
    }

    private func explanationBlock(title: String, text: String, symbol: String) -> some View {
        MetricDetailCard(title: title, systemImage: symbol) {
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct FacialThirdsProportionBreakdown: View {
    let details: [NormalizedScanMetric]

    private var rows: [(title: String, value: Double, tint: Color)] {
        let values = Dictionary(uniqueKeysWithValues: details.compactMap { detail -> (String, Double)? in
            let key = ScanResultPagePresentation.normalizedKey(detail.id)
            guard let rawValue = detail.value?.numberValue else { return nil }
            let percentage = abs(rawValue) <= 1 ? rawValue * 100 : rawValue

            if key.contains("upper") {
                return ("upper", percentage)
            }
            if key.contains("middle") || key.contains("midface") {
                return ("middle", percentage)
            }
            if key.contains("lower") {
                return ("lower", percentage)
            }
            return nil
        })

        return [
            values["upper"].map { ("Upper third", $0, AIscendTheme.Colors.accentCyan) },
            values["middle"].map { ("Middle third", $0, AIscendTheme.Colors.accentGlow) },
            values["lower"].map { ("Lower third", $0, AIscendTheme.Colors.accentMint) }
        ].compactMap { $0 }
    }

    var body: some View {
        if !rows.isEmpty {
            MetricDetailCard(title: "Your proportions", systemImage: "rectangle.split.3x1.fill") {
                ForEach(rows, id: \.title) { row in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(row.title)
                            Spacer()
                            Text(ScanResultValueFormatter.percentage(row.value))
                                .monospacedDigit()
                        }
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.08))

                                Capsule(style: .continuous)
                                    .fill(row.tint)
                                    .frame(width: geometry.size.width * CGFloat(min(max(row.value / 100, 0), 1)))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

#if DEBUG
private struct MetricDetailPreviewCanvas: View {
    let metric: PageOwnedMetric
    let archiveWarning: String?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "080314"), AIscendTheme.Colors.appBackground],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text(metric.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    ResultsMetricExplanation(metric: metric)
                }
                .frame(maxWidth: 390, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.large)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                ResultsNextButton(title: "Next: Side profile", action: {})

                if let archiveWarning {
                    ResultsSyncCapsule(
                        text: archiveWarning,
                        state: .failed(archiveWarning)
                    )
                }

                ResultsDotsBar(totalPages: 7, currentPage: 4, onTap: { _ in })
            }
            .frame(maxWidth: 390)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(
                AIscendTheme.Colors.appBackground.opacity(0.94)
                    .background(.ultraThinMaterial)
            )
        }
        .preferredColorScheme(.dark)
    }
}

private enum MetricDetailPreviewFixtures {
    static let standardExplanation =
        "Chin length describes the vertical proportion of the chin relative to the lower face. "
        + "This result sits within the balanced reference range."

    static let longExplanation =
        "Chin length describes the vertical proportion of the chin relative to the lower face. "
        + "It is interpreted alongside jaw shape, facial thirds, projection, and visible contour. "
        + "A balanced value supports lower-face harmony, but it is only one part of the complete "
        + "facial structure and should be read together with the surrounding measurements."

    static func metric(explanation: String = standardExplanation) -> PageOwnedMetric {
        PageOwnedMetric(
            id: "chin_length",
            section: "Chin",
            title: "Chin length",
            value: "Ideal",
            technicalValue: "2.167",
            explanation: explanation,
            measurementExplanation:
                "Calculated from the chin and lower-face landmarks, then normalized against the visible lower-face height.",
            supported: true,
            unsupportedReason: nil,
            details: [],
            technicalNumber: 2.167
        )
    }
}

#Preview("Metric detail · compact iPhone") {
    MetricDetailPreviewCanvas(
        metric: MetricDetailPreviewFixtures.metric(),
        archiveWarning: nil
    )
    .frame(width: 320, height: 568)
}

#Preview("Metric detail · standard iPhone") {
    MetricDetailPreviewCanvas(
        metric: MetricDetailPreviewFixtures.metric(),
        archiveWarning: nil
    )
    .frame(width: 390, height: 844)
}

#Preview("Metric detail · large iPhone") {
    MetricDetailPreviewCanvas(
        metric: MetricDetailPreviewFixtures.metric(),
        archiveWarning: nil
    )
    .frame(width: 430, height: 932)
}

#Preview("Metric detail · long explanation") {
    MetricDetailPreviewCanvas(
        metric: MetricDetailPreviewFixtures.metric(
            explanation: MetricDetailPreviewFixtures.longExplanation
        ),
        archiveWarning: nil
    )
    .frame(width: 390, height: 844)
}

#Preview("Metric detail · archive warning visible") {
    MetricDetailPreviewCanvas(
        metric: MetricDetailPreviewFixtures.metric(),
        archiveWarning: "Archive sync could not finish. Your result remains available on this device."
    )
    .frame(width: 390, height: 844)
}

#Preview("Metric detail · archive warning hidden") {
    MetricDetailPreviewCanvas(
        metric: MetricDetailPreviewFixtures.metric(),
        archiveWarning: nil
    )
    .frame(width: 390, height: 844)
}
#endif
