//
//  SideProfileResultsPage.swift
//  AIscend
//

import SwiftUI

struct SideProfileResultsPage: View {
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
            title: "Side Profile",
            subtitle: "Profile line, jaw relationship, nose, and brow ridge",
            step: step,
            total: total,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Next: Colour analysis", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Profile analysis",
                    copy: "Profile values depend on capture angle, posture, and lens distance. Bite balance is a visual estimate, not a dental diagnosis.",
                    systemImage: "person.crop.square",
                    score: result?.scores.sideProfile
                )

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .sideProfile, result: result),
                    isPaid: isPaid,
                    onUpgrade: onUpgrade
                )
            }
        }
    }
}
