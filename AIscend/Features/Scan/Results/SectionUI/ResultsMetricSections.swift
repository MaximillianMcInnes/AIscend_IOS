//
//  ResultsMetricSections.swift
//  AIscend
//

import SwiftUI

struct ResultsAnimatedPageHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let copy: String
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
            // Cendi introduces each results page; the copy is written in Cendi's voice.
            CendiView(mood: .happy, size: 50, showsHalo: false, isInteractive: false)
                .frame(width: 54, height: 54)
                .accessibilityHidden(true)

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

/// One metric, opened: Cendi's reaction, a plain-words headline, one visual, and what you can gain.
struct ResultsMetricExplanation: View {
    let metric: PageOwnedMetric

    private var story: MetricStory? { MetricStory.story(for: metric.id) }

    private var rangeInput: (value: Double, reference: MetricRatioReference, reading: MetricReading)? {
        guard let value = metric.technicalNumber, value.isFinite, let reference = metric.ratioReference else { return nil }
        return (value, reference, MetricReading(value: value, reference: reference))
    }

    private var headline: String {
        if let story, let rangeInput { return rangeInput.reading.headline(story) }
        return metric.value.capitalizedFirst
    }

    var body: some View {
        let reading = rangeInput?.reading

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: 10) {
                CendiView(mood: MetricCendiLine.mood(reading), size: 44, showsHalo: false, isInteractive: false)
                    .frame(width: 48, height: 48)
                    .accessibilityHidden(true)
                CendiBubble(text: MetricCendiLine.line(reading: reading, story: story), fontSize: 14)
                    .accessibilityLabel("Cendi: \(MetricCendiLine.line(reading: reading, story: story))")
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(headline)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(reading?.tint ?? AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(story?.looks ?? metric.explanation)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let story, let rangeInput {
                    MetricRangeVisual(value: rangeInput.value, reference: rangeInput.reference, story: story, reading: rangeInput.reading)
                } else if metric.id == "facial_thirds" {
                    FacialThirdsProportionBreakdown(details: metric.details)
                }

                if let story {
                    gainRow(story, isIdeal: reading?.zone == .ideal)
                }
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "241845"), Color(hex: "160E2C")], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

            Text(footnote)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private var footnote: String {
        let measured = rangeInput == nil ? metric.technicalValue.map { "Measured value \($0). " } ?? "" : ""
        return measured + "How I measured it: " + metric.measurementExplanation
    }

    private func gainRow(_ story: MetricStory, isIdeal: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isIdeal ? "checkmark.seal.fill" : (story.changeable ? "arrow.up.right.circle.fill" : "sparkles"))
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(story.changeable ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(isIdeal ? "Keep it working" : (story.changeable ? "What you can gain" : "What you can change"))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(story.lever)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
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
            VStack(alignment: .leading, spacing: 10) {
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
