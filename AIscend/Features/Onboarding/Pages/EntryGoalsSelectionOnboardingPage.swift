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
            tileLabel(goal, isSelected: isSelected)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
    }

    /// Every tile is the same height (fixed, not content-sized) so the grid lines up.
    private func tileLabel(_ goal: AnalysisGoal, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let tint = goal.onboardingTint

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Image(systemName: goal.symbol)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(isSelected ? Color.white : tint)
                    .frame(width: 42, height: 42)
                    .background(
                        Circle().fill(
                            isSelected
                                ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(tint.opacity(0.16))
                        )
                    )
                    .overlay(Circle().stroke(tint.opacity(isSelected ? 0 : 0.35), lineWidth: 1))
                    .shadow(color: tint.opacity(isSelected ? 0.6 : 0), radius: 12)

                Spacer(minLength: 6)

                ZStack {
                    Circle().stroke(Color.white.opacity(isSelected ? 0 : 0.24), lineWidth: 1.5)
                    if isSelected {
                        Circle().fill(tint)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(Color(hex: "100822"))
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .frame(width: 24, height: 24)
            }

            Spacer(minLength: 10)

            Text(goal.shortTitle)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(goal.onboardingBlurb)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(isSelected ? 0.78 : 0.55))
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.9)
                .padding(.top, 3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 146)
        .background(
            shape.fill(
                isSelected
                    ? AnyShapeStyle(LinearGradient(colors: [tint.opacity(0.26), tint.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    : AnyShapeStyle(EntryOnboardingStyle.panelStrong.opacity(0.85))
            )
        )
        .overlay(shape.stroke(isSelected ? tint.opacity(0.78) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.5 : 1))
        .shadow(color: tint.opacity(isSelected ? 0.24 : 0), radius: 14, y: 4)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goal.title)
        .accessibilityHint(goal.onboardingBlurb)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private extension AnalysisGoal {
    var onboardingTint: Color {
        switch self {
        case .jawline: Color(hex: "8DA2FF")
        case .skin: Color(hex: "FF9FC8")
        case .eyes: Color(hex: "56D7FF")
        case .hair: Color(hex: "FFC857")
        case .symmetry: Color(hex: "61F0B6")
        case .overallAttractiveness: Color(hex: "B273FF")
        }
    }

    /// Short enough to fit two lines in a half-width tile.
    var onboardingBlurb: String {
        switch self {
        case .jawline: "Sharper lower-face definition."
        case .skin: "Clearer, smoother texture."
        case .eyes: "A more awake, open look."
        case .hair: "Framing, density and shape."
        case .symmetry: "A more balanced overall read."
        case .overallAttractiveness: "Lift your first impression."
        }
    }
}

#Preview {
    EntryGoalsSelectionOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
