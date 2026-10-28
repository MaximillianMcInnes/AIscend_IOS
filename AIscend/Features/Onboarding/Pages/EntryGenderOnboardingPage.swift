//
//  EntryGenderOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryGenderOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft
    /// Called once the choice is final, with the picked row's frame so its
    /// answer chip can fly into the plan card.
    let onSelection: (CGRect) -> Void
    @State private var optionsVisible = false
    @State private var showsCurrentTuningNotice = false
    /// Set once the choice is confirmed; the other rows blur away.
    @State private var committedGender: EntryOnboardingGender?
    @State private var pendingRowFrame: CGRect = .zero

    init(draft: Binding<EntryOnboardingDraft>, onSelection: @escaping (CGRect) -> Void = { _ in }) {
        _draft = draft
        self.onSelection = onSelection
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Select your profile",
            subtitle: "This helps AIscend tune your analysis context and create a more relevant plan.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 10) {
                ForEach(Array(EntryOnboardingGender.allCases.enumerated()), id: \.element.id) { index, gender in
                    EntryOnboardingOptionRow(
                        title: gender.rawValue,
                        symbol: EntryOnboardingFlowView.symbol(for: gender),
                        isSelected: draft.gender == gender,
                        isDismissed: committedGender != nil && committedGender != gender
                    ) { rowFrame in
                        guard committedGender == nil else { return }
                        withAnimation(.smooth(duration: 0.22)) {
                            draft.gender = gender
                        }

                        if gender == .male {
                            commit(gender, rowFrame: rowFrame)
                        } else {
                            pendingRowFrame = rowFrame
                            showsCurrentTuningNotice = true
                        }
                    }
                    .opacity(optionsVisible ? 1 : 0)
                    .offset(y: optionsVisible ? 0 : 22)
                    .animation(
                        .smooth(duration: 0.34).delay(Double(index) * 0.055),
                        value: optionsVisible
                    )
                }
            }
            .padding(.top, 10)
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
                    commit(gender, rowFrame: pendingRowFrame)
                }
            }
        } message: {
            Text("You can still continue, but some analysis and recommendations may be less accurate or relevant because AIscend is currently tuned primarily for men.")
        }
    }

    private func commit(_ gender: EntryOnboardingGender, rowFrame: CGRect) {
        // Let the white row and check land for a beat before the others fall away.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            committedGender = gender
        }
        onSelection(rowFrame)
    }
}

#Preview {
    EntryGenderOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
