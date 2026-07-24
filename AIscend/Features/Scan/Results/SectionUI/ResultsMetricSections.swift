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
                    ResultsAuroraPanel(intensity: .standard, cornerRadius: 28) {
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
                    status: .neutral
                ) {
                    ResultsMetricExplanation(metric: metric)
                }
                .accessibilityLabel("\(metric.title), \(metric.value), supported measurement")
                .accessibilityHint("Opens what this means and how it is measured")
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
            explanationBlock(title: "What this means", text: metric.explanation, symbol: "text.bubble.fill")

            if let technicalValue = metric.technicalValue {
                HStack(alignment: .firstTextBaseline) {
                    Text("Measured value")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    Spacer()
                    Text(technicalValue)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }
                .padding(AIscendTheme.Spacing.small)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            explanationBlock(title: "How it is measured", text: metric.measurementExplanation, symbol: "ruler.fill")

            if !metric.details.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Measurement details")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)

                    ForEach(metric.details) { detail in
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

    private func explanationBlock(title: String, text: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Label(title, systemImage: symbol)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

            Text(text)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
