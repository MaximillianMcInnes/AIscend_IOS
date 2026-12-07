//
//  EntrySocialProofOnboardingPage.swift
//  AIscend
//

import SwiftUI

/// PLACEHOLDER content: every number, review and result below is made up for layout.
/// Swap in real figures, real reviews (with permission) and real before/after photos
/// before an App Store release: invented testimonials break App Review guideline 2.3.1.
enum EntrySocialProof {
    static let trustedCount = "50,000+"
    static let stats: [(value: String, label: String)] = [
        ("4.8★", "App Store rating"),
        ("1M+", "Face scans"),
        ("60 days", "Avg. to first win")
    ]

    struct Result: Identifiable {
        let id = UUID()
        let name: String
        let days: Int
        let before: Double
        let after: Double
        let focus: String
    }

    static let results: [Result] = [
        Result(name: "Jake, 19", days: 60, before: 6.2, after: 7.1, focus: "Skin + jawline"),
        Result(name: "Sam, 23", days: 45, before: 5.8, after: 6.6, focus: "Skin clarity"),
        Result(name: "Leo, 21", days: 90, before: 6.5, after: 7.4, focus: "Posture + jaw")
    ]

    struct Review: Identifiable {
        let id = UUID()
        let title: String
        let body: String
        let author: String
    }

    static let reviews: [Review] = [
        Review(title: "Actually changed my routine", body: "First app that told me what to fix instead of just giving me a number. My skin is clearer after 6 weeks.", author: "Placeholder A."),
        Review(title: "Cendi keeps me consistent", body: "The daily plan is short enough that I actually do it. Streak is at 38 days.", author: "Placeholder B."),
        Review(title: "Worth it for the scan alone", body: "Seeing my rescan go up was the push I needed. Recommended it to my whole group chat.", author: "Placeholder C.")
    ]
}

struct EntrySocialProofOnboardingPage: View {
    var body: some View {
        EntryOnboardingPageContainer(
            title: "Thousands found their glow-up",
            subtitle: "Same plan, same Cendi. Here’s what they got."
        ) {
            VStack(alignment: .leading, spacing: 22) {
                trustedBy
                statsRow
                sectionLabel("Results")
                carousel { ForEach(EntrySocialProof.results) { resultCard($0) } }
                sectionLabel("Reviews")
                carousel { ForEach(EntrySocialProof.reviews) { reviewCard($0) } }
            }
        }
    }

    private var trustedBy: some View {
        HStack(spacing: 12) {
            HStack(spacing: -10) {
                ForEach(["J", "S", "L", "M"], id: \.self) { initial in
                    Text(initial)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(EntryOnboardingStyle.primaryGradient))
                        .overlay(Circle().stroke(EntryOnboardingStyle.canvasTop, lineWidth: 2))
                }
            }
            .accessibilityHidden(true)
            Text("Trusted by **\(EntrySocialProof.trustedCount)** people")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            ForEach(EntrySocialProof.stats, id: \.label) { stat in
                VStack(spacing: 4) {
                    HStack(spacing: 2) {
                        Image(systemName: "laurel.leading")
                        Text(stat.value)
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "laurel.trailing")
                    }
                    .foregroundStyle(.white)
                    Text(stat.label)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(panel)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Sideways rows keep the page about one screen tall, so the offer stays close.
    private func carousel<Cards: View>(@ViewBuilder _ cards: () -> Cards) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) { cards() }
        }
        .scrollClipDisabled()
    }

    private func resultCard(_ result: EntrySocialProof.Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                photoSlot("Day 1")
                photoSlot("Day \(result.days)")
            }
            HStack(alignment: .firstTextBaseline) {
                Text(result.before.formatted(.number.precision(.fractionLength(1))))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.mint)
                Text(result.after.formatted(.number.precision(.fractionLength(1))))
                    .foregroundStyle(EntryOnboardingStyle.mint)
            }
            .font(.system(size: 22, weight: .black, design: .rounded))
            .lineLimit(1)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(result.focus)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
            }
        }
        .padding(14)
        .frame(width: 236)
        .background(panel)
        .accessibilityElement(children: .combine)
    }

    // shortcut: grey slot instead of a photo, swap for real before/after images once you have consent.
    private func photoSlot(_ label: String) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(EntryOnboardingStyle.panelStrong)
            .frame(height: 128)
            .overlay(
                Image(systemName: "person.crop.square")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.white.opacity(0.22))
            )
            .overlay(alignment: .bottomLeading) {
                Text(label)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .padding(6)
            }
    }

    private func reviewCard(_ review: EntrySocialProof.Review) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { _ in
                    Image(systemName: "star.fill")
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(Color(hex: "FFC94D"))
            .accessibilityLabel("5 stars")
            Text(review.title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(review.body)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
            Text(review.author)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
        }
        .padding(16)
        .frame(width: 280, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(panel)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .tracking(1.2)
            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
            .padding(.bottom, -10)
    }

    private var panel: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(EntryOnboardingStyle.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1)
            )
    }
}

#Preview {
    EntrySocialProofOnboardingPage()
        .background(EntryOnboardingStyle.canvas)
}
