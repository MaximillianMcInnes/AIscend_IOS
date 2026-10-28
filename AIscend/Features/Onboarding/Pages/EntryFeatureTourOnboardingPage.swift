//
//  EntryFeatureTourOnboardingPage.swift
//  AIscend
//

import SwiftUI

enum EntryFeatureTour {
    case skinLabs
    case protocolTracker
    case ratingsAndMore

    var eyebrow: String {
        switch self {
        case .skinLabs: "SKIN LABS"
        case .protocolTracker: "PEPTIDES & PROTOCOLS"
        case .ratingsAndMore: "RATINGS & MORE"
        }
    }

    var title: String {
        switch self {
        case .skinLabs: "See your skin signals clearly"
        case .protocolTracker: "Keep every protocol detail together"
        case .ratingsAndMore: "Choose the tools that help you"
        }
    }

    var subtitle: String {
        switch self {
        case .skinLabs:
            "Skin Labs organises visible cosmetic signals from your scans so you can follow patterns over time—not diagnose a condition."
        case .protocolTracker:
            "Explore evidence-aware peptide information and keep doses, inventory, active levels, bloodwork, and notes in one control centre."
        case .ratingsAndMore:
            "Optional community Ratings sit alongside daily check-ins, Voice Maxxing, routines, and progress tools. Use only what fits your goals."
        }
    }

    var tint: Color {
        switch self {
        case .skinLabs: EntryOnboardingStyle.mint
        case .protocolTracker: EntryOnboardingStyle.cyan
        case .ratingsAndMore: EntryOnboardingStyle.purpleSoft
        }
    }

    var symbol: String {
        switch self {
        case .skinLabs: "sparkles.rectangle.stack.fill"
        case .protocolTracker: "waveform.path.ecg.rectangle.fill"
        case .ratingsAndMore: "person.2.wave.2.fill"
        }
    }

    var callout: String {
        switch self {
        case .skinLabs: "Cosmetic guidance—not a medical diagnosis"
        case .protocolTracker: "Educational tracking—not medical advice"
        case .ratingsAndMore: "Private controls and clear consent come first"
        }
    }

    var highlights: [EntryFeatureHighlight] {
        switch self {
        case .skinLabs:
            [
                EntryFeatureHighlight(symbol: "circle.hexagongrid.fill", title: "Visible signals", detail: "Review available acne, texture, redness, pores, pigmentation, and under-eye signals."),
                EntryFeatureHighlight(symbol: "chart.xyaxis.line", title: "Progress history", detail: "Compare repeat scans and look for patterns instead of reacting to one photo."),
                EntryFeatureHighlight(symbol: "lock.shield.fill", title: "Clear limits", detail: "Results are private cosmetic guidance and never replace a clinician.")
            ]
        case .protocolTracker:
            [
                EntryFeatureHighlight(symbol: "books.vertical.fill", title: "Evidence-aware library", detail: "See evidence levels, research status, and safety context before tracking anything."),
                EntryFeatureHighlight(symbol: "calendar.badge.clock", title: "One timeline", detail: "Log schedules, doses, inventory, active levels, wellbeing, and daily notes together."),
                EntryFeatureHighlight(symbol: "cross.case.fill", title: "Clinical context", detail: "Keep bloodwork and documents organised for conversations with qualified professionals.")
            ]
        case .ratingsAndMore:
            [
                EntryFeatureHighlight(symbol: "rectangle.split.2x1.fill", title: "Optional Ratings", detail: "Join subjective comparisons only if you choose, with controls for your photo."),
                EntryFeatureHighlight(symbol: "waveform.and.mic", title: "Voice & presence", detail: "Build vocal consistency with guided practice and baseline progress."),
                EntryFeatureHighlight(symbol: "checkmark.circle.fill", title: "Daily momentum", detail: "Use routines, check-ins, hydration, and progress tools to keep small actions visible.")
            ]
        }
    }
}

struct EntryFeatureHighlight: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String
}

struct EntryFeatureTourOnboardingPage: View {
    let feature: EntryFeatureTour

    @State private var isVisible = false
    @State private var isGlowing = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: feature.title,
            subtitle: feature.subtitle,
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 14) {
                heroCard

                ForEach(Array(feature.highlights.enumerated()), id: \.element.id) { index, highlight in
                    highlightRow(highlight)
                        .opacity(isVisible ? 1 : 0)
                        .offset(y: isVisible ? 0 : 18)
                        .animation(
                            .spring(response: 0.46, dampingFraction: 0.84)
                                .delay(0.10 + Double(index) * 0.07),
                            value: isVisible
                        )
                }

                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(feature.tint)

                    Text(feature.callout)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(feature.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(feature.tint.opacity(0.22), lineWidth: 1)
                )
                .accessibilityElement(children: .combine)
            }
            .padding(.top, 4)
            .onAppear {
                isVisible = false
                isGlowing = false

                withAnimation(.spring(response: 0.48, dampingFraction: 0.84).delay(0.04)) {
                    isVisible = true
                }

                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    isGlowing = true
                }
            }
        }
    }

    private var heroCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.065),
                            feature.tint.opacity(0.16),
                            EntryOnboardingStyle.purple.opacity(0.09)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .fill(feature.tint.opacity(isGlowing ? 0.19 : 0.09))
                .frame(width: 190, height: 190)
                .blur(radius: 18)
                .offset(x: 118, y: -58)

            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(feature.tint.opacity(0.14))
                        .frame(width: 82, height: 82)

                    Circle()
                        .stroke(feature.tint.opacity(0.42), lineWidth: 1)
                        .frame(width: 82, height: 82)
                        .scaleEffect(isGlowing ? 1.12 : 0.94)
                        .opacity(isGlowing ? 0.10 : 0.70)

                    Image(systemName: feature.symbol)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(feature.tint)
                        .shadow(color: feature.tint.opacity(0.42), radius: 12)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(feature.eyebrow)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(feature.tint)

                    Text(heroMessage)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .frame(minHeight: 126)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.10), feature.tint.opacity(0.34)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: feature.tint.opacity(isGlowing ? 0.18 : 0.08), radius: 26, x: 0, y: 12)
        .opacity(isVisible ? 1 : 0)
        .scaleEffect(isVisible ? 1 : 0.96)
        .animation(.spring(response: 0.48, dampingFraction: 0.82), value: isVisible)
        .accessibilityElement(children: .combine)
    }

    private var heroMessage: String {
        switch feature {
        case .skinLabs: "Turn repeat scans into a readable skin-progress view."
        case .protocolTracker: "Bring evidence, schedules, and context into one timeline."
        case .ratingsAndMore: "Build your own toolkit without being forced into every feature."
        }
    }

    private func highlightRow(_ highlight: EntryFeatureHighlight) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: highlight.symbol)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(feature.tint)
                .frame(width: 44, height: 44)
                .background(feature.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(highlight.title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                Text(highlight.detail)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.075), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview("Skin Labs") {
    EntryFeatureTourOnboardingPage(feature: .skinLabs)
        .background(Color.black)
}

#Preview("Protocols") {
    EntryFeatureTourOnboardingPage(feature: .protocolTracker)
        .background(Color.black)
}

#Preview("Ratings") {
    EntryFeatureTourOnboardingPage(feature: .ratingsAndMore)
        .background(Color.black)
}
