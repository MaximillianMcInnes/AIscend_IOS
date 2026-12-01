//
//  EntryYourPotentialOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryYourPotentialOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let result: SymmetryAnalysisResult?
    /// Called once the projection is on screen (the flow unlocks Next then).
    var onRevealed: () -> Void = {}

    @State private var revealed = false
    @State private var premiumPulse = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your glow-up potential",
            subtitle: "Where you are now, where casual effort lands, and where a Premium plan can take you."
        ) {
            EntryResultsReveal(
                title: "Projecting your potential",
                steps: ["Starting from your measured score", "Matching your goals to your weakest areas", "Modelling casual vs structured effort", "Capping projections below 100"],
                // Long enough to feel like real work (30 Nov walkthrough: 1 s read as fake).
                duration: 6.0,
                onRevealed: onRevealed
            ) {
                content
            }
            .padding(.top, 0)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let result {
            let current = result.score
            let casual = EntrySymmetryPotential.casualScore(from: current)
            let premium = EntrySymmetryPotential.projectedScore(from: current)

            VStack(alignment: .leading, spacing: 14) {
                Label("Three scores, one starting point", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mint)

                HStack(alignment: .bottom, spacing: 10) {
                    scoreColumn(
                        title: "Now",
                        value: current,
                        detail: "Measured",
                        tint: Color(hex: "FF765F"),
                        index: 0,
                        isHero: false
                    )

                    scoreColumn(
                        title: "Casual",
                        value: casual,
                        detail: "Projected",
                        tint: Color(hex: "F5B84A"),
                        index: 1,
                        isHero: false
                    )

                    scoreColumn(
                        title: "Premium",
                        value: premium,
                        detail: "Projected",
                        tint: EntryOnboardingStyle.purpleSoft,
                        index: 2,
                        isHero: true
                    )
                }
                // Short enough that the callout below sits clear of the footer on a standard phone.
                .frame(height: 220)

                premiumDeltaCallout(delta: premium - casual)
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : 8)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.4).delay(0.68), value: revealed)

                Text("Projected scores are illustrative targets based on consistent use, not guarantees. Only a real follow-up scan measures your change.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(revealed ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.4).delay(0.82), value: revealed)
            }
            .onAppear {
                guard !reduceMotion else {
                    revealed = true
                    return
                }
                revealed = false
                withAnimation(.smooth(duration: 0.8).delay(0.25)) {
                    revealed = true
                }
                // The pulse's repeating animation is scoped to the glow below, so
                // it is started without a global transaction that could leak into
                // the bar and score layout.
                premiumPulse = true
            }
        } else {
            Text("Retake this baseline to see your potential breakdown here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func scoreColumn(
        title: String,
        value: Double,
        detail: String,
        tint: Color,
        index: Int,
        isHero: Bool
    ) -> some View {
        GeometryReader { geometry in
            let barMax = geometry.size.height - (isHero ? 108 : 98)
            // Scale within the compared range so differences read at a glance.
            let floor = (result?.score ?? value) - 10
            let ceiling = EntrySymmetryPotential.projectedScore(from: result?.score ?? value)
            let fill = max(0.18, min((value - floor) / max(ceiling - floor, 1), 1))

            VStack(spacing: 8) {
                Spacer(minLength: 0)

                // Reserves the width, then the digits fall in when the column reveals.
                Text("\(Int(value.rounded()))")
                    .hidden()
                    .overlay {
                        if revealed { EntryFallingNumber(text: "\(Int(value.rounded()))") }
                    }
                    .font(.system(size: isHero ? 38 : 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()

                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isHero
                                ? [EntryOnboardingStyle.purple, EntryOnboardingStyle.purpleSoft, .white.opacity(0.9)]
                                : [tint.opacity(0.55), tint],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(height: revealed ? barMax * fill : 8)
                    .animation(pulseAnimation(isHero: isHero)) { bar in
                        bar.shadow(
                            color: tint.opacity(isHero ? (premiumPulse ? 0.75 : 0.40) : 0.18),
                            radius: isHero ? (premiumPulse ? 22 : 12) : 6
                        )
                    }
                    .overlay(alignment: .top) {
                        if isHero {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 14, weight: .black))
                                .foregroundStyle(.white)
                                .padding(.top, 10)
                                .opacity(revealed ? 1 : 0)
                        }
                    }
                    .animation(
                        reduceMotion ? nil : .smooth(duration: 0.8).delay(0.18 * Double(index)),
                        value: revealed
                    )

                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(isHero ? EntryOnboardingStyle.purpleSoft : tint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(detail)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(tint.opacity(isHero ? 0.14 : 0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(tint.opacity(isHero ? 0.7 : 0.22), lineWidth: isHero ? 1.6 : 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) score \(Int(value.rounded())), \(detail.lowercased())")
    }

    private func pulseAnimation(isHero: Bool) -> Animation? {
        guard isHero, !reduceMotion else { return nil }
        return .easeInOut(duration: 1.4).repeatForever(autoreverses: true).delay(1.1)
    }

    private func premiumDeltaCallout(delta: Double) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.up.right.circle.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)

            Text(
                .onboardingText(
                    "Premium targets +\(Int(delta.rounded())) more points than going it alone.",
                    highlights: ["+\(Int(delta.rounded())) more points"]
                )
            )
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EntryOnboardingStyle.purple.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), lineWidth: 1))
    }
}

#Preview {
    EntryYourPotentialOnboardingPage(
        result: SymmetryAnalysisResult(
            score: 71.3,
            best_point: SymmetryAnalysisPoint(name: "eyes", score: 95),
            weakest_point: SymmetryAnalysisPoint(name: "nose", score: 55)
        )
    )
    .background(AIscendBackdrop())
}
