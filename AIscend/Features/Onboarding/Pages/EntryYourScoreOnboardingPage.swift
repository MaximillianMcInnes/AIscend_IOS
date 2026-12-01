//
//  EntryYourScoreOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryYourScoreOnboardingPage: View {
    let result: SymmetryAnalysisResult?
    /// Called once the score itself is on screen (the flow unlocks Next then).
    var onRevealed: () -> Void = {}

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Here’s your casual score",
            subtitle: "Your starting point, based on the scan you just took."
        ) {
            EntryResultsReveal(
                title: "Calculating your casual score",
                steps: ["Loading your symmetry baseline", "Reading your 3D proportions", "Weighting your features", "Placing you on the 0–100 scale"],
                // Long enough to feel like real work (30 Nov walkthrough: 1 s read as fake).
                duration: 6.0,
                onRevealed: onRevealed
            ) {
                content
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let result {
            VStack(alignment: .leading, spacing: 24) {
                EntryMetricBarMeterCard(
                    headline: MetricBarHeadline(
                        symbol: "faceid",
                        title: "Casual score",
                        valueText: "\(Int(result.score.rounded()))",
                        value: result.score / 100,
                        accentColor: EntryOnboardingStyle.purpleSoft,
                        gradient: EntryOnboardingStyle.primaryGradient
                    ),
                    rows: scoreRows
                )

                Text(
                    .onboardingText(
                        "This is where you're starting. Everything from here is about closing the gap.",
                        highlights: ["closing the gap"]
                    )
                )
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Retake this baseline to see your score breakdown here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var scoreRows: [MetricBarRow] {
        guard let result else { return [] }
        var rows: [MetricBarRow] = []
        if let best = result.best_point {
            rows.append(MetricBarRow(symbol: "sparkles", title: "Strongest · \(best.name.capitalized)", value: best.score / 100))
        }
        if let weakest = result.weakest_point {
            rows.append(MetricBarRow(symbol: "scope", title: "Most room · \(weakest.name.capitalized)", value: weakest.score / 100))
        }
        return rows
    }
}

#Preview {
    EntryYourScoreOnboardingPage(
        result: SymmetryAnalysisResult(
            score: 81.3,
            best_point: SymmetryAnalysisPoint(name: "eyes", score: 95),
            weakest_point: SymmetryAnalysisPoint(name: "nose", score: 55)
        )
    )
    .background(Color.black)
}
