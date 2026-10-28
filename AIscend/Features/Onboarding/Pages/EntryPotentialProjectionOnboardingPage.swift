//
//  EntryPotentialProjectionOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryPotentialProjectionOnboardingPage: View {
    let result: SymmetryAnalysisResult?

    var body: some View {
        EntryOnboardingPageContainer(
            title: "AIscend Premium vs casual",
            subtitle: "Three paths from the same starting score. The structured one pulls away fast."
        ) {
            content
                .padding(.top, 26)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let result {
            VStack(spacing: 14) {
                EntryProjectionChartCard(title: "Progress approach", curves: curves(for: result.score))

                Text("Projected paths for consistent use—illustrative, not guaranteed. Only future scans measure real change.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .multilineTextAlignment(.center)
            }
        } else {
            Text("Retake this baseline to see your projection here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func curves(for score: Double) -> [ProgressCurve] {
        // Scale to the scores being compared (not 0–100) so the three paths
        // fan out visibly even for high starting scores.
        let low = max(score - 3, 0) - 4
        let high = EntrySymmetryPotential.projectedScore(from: score) + 1
        func y(for value: Double) -> CGFloat {
            let fraction = (value - low) / max(high - low, 1)
            return CGFloat(min(max(0.86 - fraction * 0.74, 0.08), 0.90))
        }

        let startY = y(for: score)
        let idleEndY = y(for: max(score - 3, 0))
        let casualEndY = y(for: EntrySymmetryPotential.casualScore(from: score))
        let premiumScore = EntrySymmetryPotential.projectedScore(from: score)
        let premiumEndY = y(for: premiumScore)

        return [
            ProgressCurve(
                title: "Doing nothing · \(Int(max(score - 3, 0).rounded()))",
                color: Color.white.opacity(0.45),
                lineWidth: 3,
                glowRadius: 0,
                glowOpacity: 0,
                endProgress: 0.92,
                startY: startY,
                endY: idleEndY,
                control1Y: startY + 0.01,
                control2Y: idleEndY
            ),
            ProgressCurve(
                title: "Casual / free · \(Int(EntrySymmetryPotential.casualScore(from: score).rounded()))",
                color: Color(hex: "FF553E"),
                lineWidth: 4,
                glowRadius: 10,
                glowOpacity: 0.30,
                endProgress: 0.96,
                startY: startY,
                endY: casualEndY,
                control1Y: startY + 0.02,
                control2Y: casualEndY + 0.02
            ),
            ProgressCurve(
                title: "AIscend Premium · \(Int(premiumScore.rounded()))",
                color: EntryOnboardingStyle.purpleSoft,
                lineWidth: 8,
                glowRadius: 26,
                glowOpacity: 0.75,
                endProgress: 1,
                startY: startY,
                endY: premiumEndY,
                control1Y: startY - 0.08,
                control2Y: premiumEndY + 0.10
            )
        ]
    }
}

#Preview {
    EntryPotentialProjectionOnboardingPage(
        result: SymmetryAnalysisResult(
            score: 81.3,
            best_point: SymmetryAnalysisPoint(name: "eyes", score: 95),
            weakest_point: SymmetryAnalysisPoint(name: "nose", score: 55)
        )
    )
    .background(Color.black)
}
