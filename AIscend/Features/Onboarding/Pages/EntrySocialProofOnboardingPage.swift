//
//  EntrySocialProofOnboardingPage.swift
//  AIscend
//

import SwiftUI

/// The pre-sign-in Premium offer. It used to show made-up stats, results and reviews
/// (App Review 2.3.1, and the v28 buyer panel's top trust killer). Only add real
/// figures or reviews here once they exist and you have permission to show them.
enum EntrySocialProof {
    struct Benefit: Identifiable {
        var id: String { title }
        let symbol: String
        let title: String
        let detail: String
    }

    /// Claims the Premium paywall already makes, in plain words.
    static let benefits: [Benefit] = [
        Benefit(symbol: "doc.text.magnifyingglass", title: "Your full report", detail: "Every area your scan measured, with the ideal range for each one."),
        Benefit(symbol: "checklist", title: "A plan built from your face", detail: "Morning and evening steps with Cendi, plus reminders that keep you consistent."),
        Benefit(symbol: "photo.on.rectangle.angled", title: "Proof on your own face", detail: "A day-30 rescan reminder and before/after comparisons of your own photos.")
    ]
}

struct EntrySocialProofOnboardingPage: View {
    var body: some View {
        EntryOnboardingPageContainer(
            title: "What Premium adds",
            subtitle: "No made-up reviews or stats here. Judge it on your own rescan."
        ) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(EntrySocialProof.benefits) { benefitCard($0) }

                EntryCendiNote(
                    text: "Your day-30 rescan is the only proof that counts, and I’ll remind you when it’s time.",
                    mood: .happy
                )
                .padding(.top, 6)
            }
        }
    }

    private func benefitCard(_ benefit: EntrySocialProof.Benefit) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: benefit.symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 44, height: 44)
                .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.18)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(benefit.title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(benefit.detail)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(EntryOnboardingStyle.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1)
                )
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    EntrySocialProofOnboardingPage()
        .background(EntryOnboardingStyle.canvas)
}
