//
//  EntryGenderOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryGenderOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft
    /// Called once the choice is final, with the picked card's frame so its
    /// answer chip can fly into the plan card.
    let onSelection: (CGRect) -> Void
    @State private var optionsVisible = false
    @State private var showsCurrentTuningNotice = false
    /// Set once the choice is confirmed; the other cards blur away.
    @State private var committedGender: EntryOnboardingGender?
    @State private var pendingCardFrame: CGRect = .zero

    init(draft: Binding<EntryOnboardingDraft>, onSelection: @escaping (CGRect) -> Void = { _ in }) {
        _draft = draft
        self.onSelection = onSelection
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What’s your gender?",
            subtitle: "Your face analysis and plan are tuned to it.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    card(.male, index: 0, isTall: true)
                    card(.female, index: 1, isTall: true)
                }
                card(.other, index: 2, isTall: false)

                Label("Only used to tune your results.", systemImage: "lock.fill")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .opacity(optionsVisible ? 1 : 0)
                    .animation(.smooth(duration: 0.4).delay(0.3), value: optionsVisible)
            }
            .padding(.top, 6)
            .onAppear {
                committedGender = nil
                optionsVisible = false
                withAnimation(.smooth(duration: 0.1)) {
                    optionsVisible = true
                }
            }
        }
        .alert("AIscend is currently tuned for men", isPresented: $showsCurrentTuningNotice) {
            Button("Review selection", role: .cancel) {}
            Button("Continue anyway") {
                if let gender = draft.gender {
                    commit(gender, cardFrame: pendingCardFrame)
                }
            }
        } message: {
            Text("You can still continue, but some analysis and recommendations may be less accurate or relevant because AIscend is currently tuned primarily for men.")
        }
    }

    private func card(_ gender: EntryOnboardingGender, index: Int, isTall: Bool) -> some View {
        EntryGenderChoiceCard(
            gender: gender,
            isTall: isTall,
            isSelected: draft.gender == gender,
            isMuted: draft.gender != nil && draft.gender != gender,
            isDismissed: committedGender != nil && committedGender != gender
        ) { cardFrame in
            guard committedGender == nil else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                draft.gender = gender
            }

            if gender == .male {
                commit(gender, cardFrame: cardFrame)
            } else {
                pendingCardFrame = cardFrame
                showsCurrentTuningNotice = true
            }
        }
        .opacity(optionsVisible ? 1 : 0)
        .offset(y: optionsVisible ? 0 : 22)
        .animation(.smooth(duration: 0.38).delay(Double(index) * 0.07), value: optionsVisible)
    }

    private func commit(_ gender: EntryOnboardingGender, cardFrame: CGRect) {
        // Let the lit card and check land for a beat before the others fall away.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            committedGender = gender
        }
        onSelection(cardFrame)
    }
}

/// Big tappable gender card: a glowing figure tile and the label. Picking it
/// lights it purple with a check; the other cards dim, then blur away on commit.
private struct EntryGenderChoiceCard: View {
    let gender: EntryOnboardingGender
    let isTall: Bool
    let isSelected: Bool
    let isMuted: Bool
    let isDismissed: Bool
    let action: (CGRect) -> Void

    @State private var frame: CGRect = .zero
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        Button {
            EntryOnboardingHaptics.selection()
            action(frame)
        } label: {
            Group {
                if isTall {
                    VStack(spacing: 18) {
                        figure(size: 96, font: 44)
                        title
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 236)
                } else {
                    HStack(spacing: 16) {
                        figure(size: 48, font: 22)
                        title
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity)
                    .frame(height: 80)
                }
            }
            .background(
                shape.fill(
                    isSelected
                        ? AnyShapeStyle(LinearGradient(
                            colors: [EntryOnboardingStyle.purple.opacity(0.42), EntryOnboardingStyle.purpleDeep.opacity(0.22)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                        : AnyShapeStyle(EntryOnboardingStyle.panelStrong)
                )
                .shadow(color: EntryOnboardingStyle.purple.opacity(isSelected ? 0.45 : 0), radius: 22, y: 6)
            )
            .overlay(
                shape.stroke(
                    isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.08),
                    lineWidth: isSelected ? 2 : 1
                )
            )
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(EntryOnboardingStyle.purpleSoft))
                        .padding(12)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .scaleEffect(isSelected ? 1.02 : 1)
        .opacity(isMuted ? 0.45 : 1)
        .blur(radius: isDismissed ? 8 : 0)
        .opacity(isDismissed ? 0 : 1)
        .offset(y: isDismissed ? 10 : 0)
        .allowsHitTesting(!isDismissed)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(EntryOnboardingPlanFlight.coordinateSpace))
        } action: { newFrame in
            frame = newFrame
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.72), value: isSelected)
        .animation(.smooth(duration: 0.25), value: isMuted)
        .animation(.smooth(duration: 0.35), value: isDismissed)
        .accessibilityLabel(gender.rawValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("entry-gender-\(gender.id.lowercased())")
    }

    private var title: some View {
        Text(gender.rawValue)
            .font(.system(size: isTall ? 22 : 19, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
    }

    private func figure(size: CGFloat, font: CGFloat) -> some View {
        Image(systemName: EntryOnboardingFlowView.symbol(for: gender))
            .font(.system(size: font, weight: .semibold))
            .foregroundStyle(isSelected ? .white : EntryOnboardingStyle.purpleSoft)
            .symbolEffect(.bounce, value: isSelected)
            .frame(width: size, height: size)
            .background(
                Circle().fill(
                    RadialGradient(
                        colors: [
                            EntryOnboardingStyle.purple.opacity(isSelected ? 0.7 : 0.24),
                            EntryOnboardingStyle.purple.opacity(isSelected ? 0.18 : 0.06)
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.6
                    )
                )
            )
            .overlay(Circle().stroke(Color.white.opacity(isSelected ? 0.3 : 0.08), lineWidth: 1))
    }
}

#Preview {
    EntryGenderOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
