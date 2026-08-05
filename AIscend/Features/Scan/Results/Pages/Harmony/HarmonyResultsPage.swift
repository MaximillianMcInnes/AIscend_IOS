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
                    copy: "This page interprets how facial regions relate. Your four computational scores remain on The 4 Pillars.",
                    systemImage: "scope",
                    score: nil
                )
                .resultsCardEntrance(index: 0)

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .harmony, result: result),
                    isPaid: isPaid,
                    freeMetricIDs: ["facial_thirds", "cheekbone_setness"],
                    onUpgrade: onUpgrade
                )
            }
        }
    }
}
