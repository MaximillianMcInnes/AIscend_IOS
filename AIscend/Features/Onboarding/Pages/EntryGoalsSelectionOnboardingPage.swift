//
//  EntryGoalsSelectionOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryGoalsSelectionOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft
    @State private var goalsVisible = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Choose your goals",
            subtitle: "Pick the areas AIscend should prioritize first. You can choose more than one.",
            usesTypewriterSubtitle: false
        ) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Array(AnalysisGoal.allCases.enumerated()), id: \.element.id) { index, goal in
                    goalTile(goal)
                        .opacity(goalsVisible ? 1 : 0)
                        .offset(y: goalsVisible ? 0 : -46)
                        .scaleEffect(goalsVisible ? 1 : 0.94, anchor: .top)
                        .animation(
                            .spring(response: 0.5, dampingFraction: 0.78).delay(0.12 + Double(index) * 0.07),
                            value: goalsVisible
                        )
                }
            }
            .padding(.top, 18)
            .onAppear {
                goalsVisible = false
                withAnimation(.smooth(duration: 0.1)) {
                    goalsVisible = true
                }
            }
        }
    }

    private func goalTile(_ goal: AnalysisGoal) -> some View {
        let isSelected = draft.goals.contains(goal)

        return Button {
            EntryOnboardingHaptics.selection()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                if let index = draft.goals.firstIndex(of: goal) {
                    draft.goals.remove(at: index)
                } else {
                    draft.goals.append(goal)
                    draft.goals.sort { lhs, rhs in
                        let lhsIndex = AnalysisGoal.allCases.firstIndex(of: lhs) ?? 0
                        let rhsIndex = AnalysisGoal.allCases.firstIndex(of: rhs) ?? 0
                        return lhsIndex < rhsIndex
                    }
                }
            }
        } label: {
            EntryOnboardingChoiceTileLabel(
                symbol: goal.symbol,
                title: goal.shortTitle,
                detail: goal.subtitle,
                isSelected: isSelected
            )
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
    }
}

#Preview {
    EntryGoalsSelectionOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
