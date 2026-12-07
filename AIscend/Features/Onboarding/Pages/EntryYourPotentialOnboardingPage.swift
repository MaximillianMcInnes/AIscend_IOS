//
//  EntryYourPotentialOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryYourPotentialOnboardingPage: View {
    let result: SymmetryAnalysisResult?
    /// Called once the projection is on screen (the flow unlocks Next then).
    var onRevealed: () -> Void = {}

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your potential",
            subtitle: "An estimate of where steady effort could take your score."
        ) {
            EntryResultsReveal(
                title: "Estimating your potential",
                steps: ["Starting from your measured score", "Matching your goals to your weakest areas", "Modelling casual vs structured effort", "Capping estimates below 100"],
                // Long enough to feel like real work (30 Nov walkthrough: 1 s read as fake).
                duration: 6.0,
                onRevealed: onRevealed
            ) {
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let result {
            let current = result.score
            let casual = EntrySymmetryPotential.casualScore(from: current)
            let steady = EntrySymmetryPotential.projectedScore(from: current)

            VStack(alignment: .leading, spacing: 16) {
                ResultsAuroraPanel(intensity: .hero) {
                    VStack(alignment: .leading, spacing: 18) {
                        EntryPotentialHero(now: current, potential: steady)
                        EntryPotentialTrack(now: current, casual: casual, potential: steady)

                        VStack(spacing: 6) {
                            pathRow("Now", detail: "Measured", value: current, tint: .white, isHero: false)
                            pathRow("Casual effort", detail: "Estimate", value: casual, tint: Color(hex: "F5B84A"), isHero: false)
                            pathRow("Following your plan daily", detail: "Estimate", value: steady, tint: EntryOnboardingStyle.purpleSoft, isHero: true)
                        }
                    }
                }

                EntryCendiNote(
                    text: "Potential is an estimate, not a promise. Only a follow-up scan shows real change, and I’ll track it with you.",
                    mood: .happy
                )
            }
        } else {
            Text("Retake this baseline to see your potential breakdown here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func pathRow(_ title: String, detail: String, value: Double, tint: Color, isHero: Bool) -> some View {
        HStack(spacing: 10) {
            Circle().fill(tint).frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail.uppercased())
                .font(.system(size: 9, weight: .black, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Color.white.opacity(0.45))
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 6)
            Text("\(Int(value.rounded()))")
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(isHero ? tint : .white)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isHero ? tint.opacity(0.14) : Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isHero ? tint.opacity(0.45) : .clear, lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail.lowercased()): \(Int(value.rounded()))")
    }
}

/// "Now → Potential" as two hero numbers. Shared with the classic projection page.
struct EntryPotentialHero: View {
    let now: Double
    let potential: Double

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 14) {
            number("NOW", value: now, size: 46, color: Color.white.opacity(0.75), label: EntryOnboardingStyle.mutedText)

            Image(systemName: "arrow.right")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .padding(.bottom, 10)

            number("POTENTIAL", value: potential, size: 68, color: .white, label: EntryOnboardingStyle.purpleSoft)
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.7), radius: 18)

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now \(Int(now.rounded())), estimated potential \(Int(potential.rounded()))")
    }

    private func number(_ title: String, value: Double, size: CGFloat, color: Color, label: Color) -> some View {
        let text = "\(Int(value.rounded()))"
        return VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.3)
                .foregroundStyle(label)
            Text(text)
                .hidden()
                .overlay(alignment: .leading) { EntryFallingNumber(text: text) }
                .font(.system(size: size, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// One 0–100 track: the measured score, the casual estimate, and the potential glowing at the end.
private struct EntryPotentialTrack: View {
    let now: Double
    let casual: Double
    let potential: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let x = { (value: Double) in width * min(max(value / 100, 0), 1) }
            let reach = grown ? x(potential) : x(now)

            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08)).frame(height: 10)

                Capsule().fill(Color.white.opacity(0.35)).frame(width: x(now), height: 10)

                Capsule()
                    .fill(LinearGradient(colors: [EntryOnboardingStyle.purpleDeep, EntryOnboardingStyle.purpleSoft], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(reach - x(now), 0), height: 10)
                    .offset(x: x(now))
                    .shadow(color: EntryOnboardingStyle.purple.opacity(0.6), radius: 10)

                Capsule().fill(Color(hex: "F5B84A")).frame(width: 3, height: 18).offset(x: x(casual) - 1.5)

                Circle().fill(.white).frame(width: 16, height: 16).offset(x: x(now) - 8)

                Circle()
                    .fill(EntryOnboardingStyle.purpleSoft)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .frame(width: 20, height: 20)
                    .shadow(color: EntryOnboardingStyle.purple, radius: 10)
                    .offset(x: reach - 10)
            }
            .frame(height: 20)
        }
        .frame(height: 20)
        .padding(.horizontal, 10)
        .onAppear {
            guard !reduceMotion else {
                grown = true
                return
            }
            withAnimation(.smooth(duration: 1.1).delay(0.45)) { grown = true }
        }
        .accessibilityHidden(true)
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
