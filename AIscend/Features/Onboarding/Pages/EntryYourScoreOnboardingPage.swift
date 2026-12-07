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
            title: "Your visual score",
            subtitle: "Your starting point, from the scan you just took."
        ) {
            EntryResultsReveal(
                title: "Calculating your visual score",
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
            VStack(alignment: .leading, spacing: 16) {
                ResultsAuroraPanel(intensity: .hero) {
                    VStack(spacing: 18) {
                        EntryScoreGauge(score: result.score)
                            .frame(maxWidth: .infinity)

                        if !featureRows.isEmpty {
                            HStack(spacing: 10) {
                                ForEach(featureRows, id: \.label) { row in
                                    EntryScoreFeatureTile(row: row)
                                }
                            }
                        }
                    }
                }

                EntryCendiNote(
                    text: "This is your starting line, not a verdict. It’s an estimate from one photo, and I’ll re-measure every time you scan.",
                    mood: .happy
                )
            }
        } else {
            Text("Retake this baseline to see your score breakdown here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var featureRows: [EntryScoreFeatureTile.Row] {
        guard let result else { return [] }
        var rows: [EntryScoreFeatureTile.Row] = []
        if let best = result.best_point {
            rows.append(.init(label: "Strongest", name: best.name.capitalized, value: best.score, tint: EntryOnboardingStyle.mint))
        }
        if let weakest = result.weakest_point {
            rows.append(.init(label: "Most room", name: weakest.name.capitalized, value: weakest.score, tint: Color(hex: "F5B84A")))
        }
        return rows
    }
}

/// A 270° gauge with the score as the hero number in the middle.
private struct EntryScoreGauge: View {
    let score: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fill: Double = 0

    private static let sweep = 0.75
    private static let size: CGFloat = 214

    var body: some View {
        let rounded = Int(score.rounded())
        ZStack {
            gaugeArc(to: Self.sweep)
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))

            gaugeArc(to: Self.sweep * fill)
                .stroke(
                    AngularGradient(
                        colors: [EntryOnboardingStyle.purpleDeep, EntryOnboardingStyle.purple, EntryOnboardingStyle.purpleSoft, .white],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360 * Self.sweep)
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(135))
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.55), radius: 14)

            VStack(spacing: 2) {
                Text("\(rounded)")
                    .hidden()
                    .overlay { EntryFallingNumber(text: "\(rounded)") }
                    .font(.system(size: 76, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                Text("OUT OF 100")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
            }
            .offset(y: 4)

            Text("ESTIMATE")
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(EntryOnboardingStyle.purple.opacity(0.18)))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: Self.size, height: Self.size)
        .onAppear {
            guard !reduceMotion else {
                fill = score / 100
                return
            }
            withAnimation(.smooth(duration: 1.2).delay(0.2)) { fill = score / 100 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Visual score \(rounded) out of 100, an estimate")
    }

    /// Rotated 135°, the arc starts at the gauge's lower-left and runs clockwise.
    private func gaugeArc(to end: Double) -> some Shape {
        Circle().trim(from: 0, to: max(end, 0.001))
    }
}

private struct EntryScoreFeatureTile: View {
    struct Row {
        let label: String
        let name: String
        let value: Double
        let tint: Color
    }

    let row: Row

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.label.uppercased())
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(row.tint)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(row.name)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Text("\(Int(row.value.rounded()))")
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(row.tint).frame(width: geometry.size.width * min(max(row.value / 100, 0.04), 1))
                }
            }
            .frame(height: 5)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.label): \(row.name), \(Int(row.value.rounded()))")
    }
}

/// Cendi with one short first-person line: the honest "what this means" on the score pages.
struct EntryCendiNote: View {
    let text: String
    var mood: AIscendMascot.Mood = .happy

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            CendiView(mood: mood, size: 64, showsHalo: false, isInteractive: false)
                .frame(width: 64, height: 64)
            CendiBubble(text: text, fontSize: 14)
        }
    }
}

#Preview {
    EntryYourScoreOnboardingPage(
        result: SymmetryAnalysisResult(
            score: 71.3,
            best_point: SymmetryAnalysisPoint(name: "eyes", score: 91),
            weakest_point: SymmetryAnalysisPoint(name: "jaw", score: 58)
        )
    )
    .background(AIscendBackdrop())
}
