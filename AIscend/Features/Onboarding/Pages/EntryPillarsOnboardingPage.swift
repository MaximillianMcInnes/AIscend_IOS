//
//  EntryPillarsOnboardingPage.swift
//  AIscend
//
//  "The five things I read", right before the first photo: the five pillars every scan
//  is scored on, each with what habits can move and what stays. Teaching only, no
//  numbers (there's no scan yet). Replaces the explainer that used to pop up after the
//  first signed-in scan.
//

import SwiftUI

struct EntryPillarsOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open: FacePillar? = .harmony
    @State private var shown = 0
    @State private var cue: CendiCue? = CendiCue(.introduce(toward: CGPoint(x: 0.2, y: 0.9)), then: .attention, id: "pillars-intro")

    var body: some View {
        EntryOnboardingPageContainer(
            title: "The five things I read",
            subtitle: "Every scan scores your face on five pillars. Some you can move. Some you can’t."
        ) {
            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    CendiCharacter(size: 70, cue: cue, expression: .attention, showsHalo: false)
                        .frame(width: 76, height: 70)
                        .accessibilityHidden(true)
                    CendiBubble(text: "Tap one to see what moves it. I’ll be straight about what doesn’t.", fontSize: 15)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 4)

                ForEach(Array(FacePillar.allCases.enumerated()), id: \.element) { index, pillar in
                    card(pillar)
                        .opacity(index < shown ? 1 : 0)
                        .offset(y: index < shown || reduceMotion ? 0 : 16)
                }
            }
        }
        .onAppear(perform: revealCards)
    }

    private func card(_ pillar: FacePillar) -> some View {
        let isOpen = open == pillar
        let tint = pillar.tint
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        return Button {
            EntryOnboardingHaptics.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84)) {
                open = isOpen ? nil : pillar
            }
            cue = CendiCue(.lookToward(CGPoint(x: 0.3, y: 0.9)), then: .attention)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: pillar.symbol)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 42, height: 42)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(tint.opacity(0.16)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pillar.title)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(pillar.meaning)
                            .font(.system(size: 13.5, weight: .medium, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }

                if isOpen {
                    VStack(alignment: .leading, spacing: 10) {
                        detail(symbol: "arrow.up.right", tint: EntryOnboardingStyle.mint, label: "What moves it", text: pillar.improves)
                        detail(symbol: "lock.fill", tint: Color.white.opacity(0.45), label: "What stays", text: pillar.fixed)
                    }
                    .padding(.leading, 54)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(
                    LinearGradient(
                        colors: [tint.opacity(isOpen ? 0.18 : 0.08), Color.white.opacity(0.03)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            )
            .overlay(shape.stroke(tint.opacity(isOpen ? 0.5 : 0.16), lineWidth: isOpen ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(isOpen ? "Hides the detail" : "Shows what moves it and what stays")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    private func detail(symbol: String, tint: Color, label: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(tint)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(tint)
                Text(text)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func revealCards() {
        guard shown == 0 else { return }
        guard !reduceMotion else {
            shown = FacePillar.allCases.count
            return
        }
        for index in FacePillar.allCases.indices {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + 0.1 * Double(index)) {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.84)) { shown = index + 1 }
            }
        }
    }
}

private extension FacePillar {
    var tint: Color {
        switch self {
        case .harmony: EntryOnboardingStyle.purpleSoft
        case .symmetry: EntryOnboardingStyle.cyan
        case .dimorphism: Color(hex: "FF7A90")
        case .angularity: Color(hex: "FFC857")
        case .miscellaneous: EntryOnboardingStyle.mint
        }
    }
}

#Preview {
    EntryPillarsOnboardingPage()
        .background(EntryOnboardingBackdrop())
}
