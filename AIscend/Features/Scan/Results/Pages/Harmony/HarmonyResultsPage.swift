//
//  HarmonyResultsPage.swift
//  AIscend
//

import SwiftUI

struct HarmonyResultsPage: View {
    private let result: ScanResult?
    private let isPaid: Bool
    private let step: Int
    private let total: Int
    private let goNext: () -> Void
    private let onUpgrade: () -> Void

    init(result: ScanResult?, isPaid: Bool, step: Int, total: Int, goNext: @escaping () -> Void, onUpgrade: @escaping () -> Void) {
        self.result = result
        self.isPaid = isPaid
        self.step = step
        self.total = total
        self.goNext = goNext
        self.onUpgrade = onUpgrade
    }

    var body: some View {
        ResultsFullscreenShell(
            title: "Facial Harmony",
            subtitle: "Vertical balance, width relationships, and midface structure",
            step: step,
            total: total,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Next: Eyes & brows", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Balance and proportions",
                    copy: "This page interprets how facial regions relate. Numerical landmark scoring remains on Facial Scoring.",
                    systemImage: "scope",
                    score: nil
                )
                .resultsCardEntrance(index: 0)

                if let thirds = facialThirds {
                    FacialThirdsActualVisualization(values: thirds)
                        .resultsCardEntrance(index: 1)
                }

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .harmony, result: result),
                    isPaid: isPaid,
                    freeMetricIDs: ["facial_thirds", "cheekbone_setness"],
                    onUpgrade: onUpgrade
                )
            }
        }
    }

    private var facialThirds: FacialThirdValues? {
        guard let ranking = result?.ratioRankings.first(where: { ScanResultPagePresentation.normalizedKey($0.id) == "facialthirds" }) else {
            return nil
        }
        let values = Dictionary(uniqueKeysWithValues: ranking.details.compactMap { detail in
            detail.value?.numberValue.map { (ScanResultPagePresentation.normalizedKey(detail.id), $0) }
        })
        guard let upper = values["upper"], let middle = values["middle"], let lower = values["lower"] else { return nil }
        return FacialThirdValues(upper: upper, middle: middle, lower: lower)
    }
}

private struct FacialThirdValues {
    let upper: Double
    let middle: Double
    let lower: Double
}

private struct FacialThirdsActualVisualization: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let values: FacialThirdValues
    @State private var appeared = false

    private var rows: [(String, Double, Color)] {
        [
            ("Upper third", values.upper, AIscendTheme.Colors.accentCyan),
            ("Middle third", values.middle, AIscendTheme.Colors.accentGlow),
            ("Lower third", values.lower, AIscendTheme.Colors.accentMint)
        ]
    }

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 28) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Actual facial thirds")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                Text("Each bar uses the upper, middle, and lower values returned by the landmark analysis.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

                ForEach(rows, id: \.0) { row in
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        HStack {
                            Text(row.0)
                            Spacer()
                            Text(ScanResultValueFormatter.percentage(row.1))
                                .monospacedDigit()
                        }
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)

                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(row.2)
                                .scaleEffect(
                                    x: appeared ? CGFloat(min(max(row.1 / 100, 0), 1)) : 0.001,
                                    y: 1,
                                    anchor: .leading
                                )
                        }
                        .frame(height: 10)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Facial thirds. Upper \(ScanResultValueFormatter.percentage(values.upper)), middle \(ScanResultValueFormatter.percentage(values.middle)), lower \(ScanResultValueFormatter.percentage(values.lower))")
        .onAppear {
            guard !appeared else { return }
            withAnimation(ResultsMotion.animation(ResultsMotion.progressDraw, reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }
}
