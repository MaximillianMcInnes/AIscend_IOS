//
//  JawResultsPage.swift
//  AIscend
//

import SwiftUI

struct JawResultsPage: View {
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
            title: "Jaw & Chin",
            subtitle: "Chin proportions and visible jaw contour",
            step: step,
            total: total,
            maxContentWidth: 390,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Next: Side profile", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Lower-face structure",
                    copy: "Chin shape and length are paired with their measurements, while the jaw outline stays clear and descriptive.",
                    systemImage: "viewfinder",
                    score: result?.scores.jaw
                )

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .jaw, result: result),
                    isPaid: isPaid,
                    onUpgrade: onUpgrade
                )
            }
        }
    }
}
