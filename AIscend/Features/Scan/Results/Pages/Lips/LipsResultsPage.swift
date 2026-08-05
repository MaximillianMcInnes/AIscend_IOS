//
//  LipsResultsPage.swift
//  AIscend
//

import SwiftUI

struct LipsResultsPage: View {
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
            title: "Lips",
            subtitle: "Colour, shape, and perioral proportions",
            step: step,
            total: total,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Next: Jaw & chin", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Lip and mouth analysis",
                    copy: "Observed traits are shown alongside supported mouth and lip proportions. Image-derived colour can vary with lighting.",
                    systemImage: "mouth.fill",
                    score: nil
                )

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .lips, result: result),
                    isPaid: isPaid,
                    freeMetricIDs: ["cupids_bow", "fullness", "lower_lip_to_upper_lip_ratio"],
                    onUpgrade: onUpgrade
                )
            }
        }
    }
}
