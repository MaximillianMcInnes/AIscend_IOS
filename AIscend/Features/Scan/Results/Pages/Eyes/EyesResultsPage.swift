//
//  EyesResultsPage.swift
//  AIscend
//

import SwiftUI

struct EyesResultsPage: View {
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
            title: "Eyes & Brows",
            subtitle: "Eye geometry, fissure proportions, and eyebrow traits",
            step: step,
            total: total,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Next: Lips", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Eye-area analysis",
                    copy: "Landmark geometry and descriptive model traits are paired in one read. Technical values remain available inside each disclosure.",
                    systemImage: "eye.fill",
                    score: result?.scores.eyes
                )

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .eyes, result: result),
                    isPaid: isPaid,
                    freeMetricIDs: ["canthal_tilt", "eye_spacing", "eyebrow_type"],
                    onUpgrade: onUpgrade
                )
            }
        }
    }
}
