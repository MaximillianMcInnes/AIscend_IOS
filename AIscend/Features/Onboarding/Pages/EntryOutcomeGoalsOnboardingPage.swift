//
//  EntryOutcomeGoalsOnboardingPage.swift
//  AIscend
//

import SwiftUI

enum EntryOutcomeGoal: String, CaseIterable, Codable, Identifiable, Hashable {
    case confidence
    case appearance
    case dating
    case socialLife
    case career
    case overallLife

    var id: String { rawValue }

    var title: String {
        switch self {
        case .confidence: "More confidence"
        case .appearance: "Look better"
        case .dating: "Better dating results"
        case .socialLife: "A stronger social life"
        case .career: "Career & money"
        case .overallLife: "A better life"
        }
    }

    var shortTitle: String {
        switch self {
        case .confidence: "Confidence"
        case .appearance: "Appearance"
        case .dating: "Dating"
        case .socialLife: "Social life"
        case .career: "Career"
        case .overallLife: "Better life"
        }
    }

    var detail: String {
        switch self {
        case .confidence: "Build proof through small wins and visible progress."
        case .appearance: "Prioritize presentation, grooming, skin, and style."
        case .dating: "Stand out in photos and in person."
        case .socialLife: "Strengthen presence, energy, and consistency."
        case .career: "Sharper presentation and daily discipline."
        case .overallLife: "Create routines that make progress easier to repeat."
        }
    }

    var symbol: String {
        switch self {
        case .confidence: "figure.arms.open"
        case .appearance: "sparkles"
        case .dating: "heart.fill"
        case .socialLife: "person.2.fill"
        case .career: "briefcase.fill"
        case .overallLife: "sun.max.fill"
        }
    }

    var tint: Color {
        switch self {
        case .confidence: Color(hex: "B273FF")
        case .appearance: Color(hex: "56D7FF")
        case .dating: Color(hex: "FF6F91")
        case .socialLife: Color(hex: "61F0B6")
        case .career: Color(hex: "FFC857")
        case .overallLife: Color(hex: "8DA2FF")
        }
    }

    var planSignal: String {
        switch self {
        case .confidence: "Turn small wins into evidence"
        case .appearance: "Find your highest-impact presentation areas"
        case .dating: "Improve controllable photo and presence signals"
        case .socialLife: "Practice presence and repeatable routines"
        case .career: "Build sharper professional habits and presentation"
        case .overallLife: "Create a realistic daily growth loop"
        }
    }
}

extension Set where Element == EntryOutcomeGoal {
    var ordered: [EntryOutcomeGoal] {
        EntryOutcomeGoal.allCases.filter(contains)
    }

    var primary: EntryOutcomeGoal? {
        ordered.first
    }
}

struct EntryOutcomeGoalsOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: Set<EntryOutcomeGoal>

    @State private var revealsChoices = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What do you want more of?",
            subtitle: "Pick everything that matters. Your plan gets built around it.",
            usesTypewriterSubtitle: false
        ) {
            // Compact rows, so all six choices and the title fit on one screen.
            VStack(spacing: 10) {
                ForEach(Array(EntryOutcomeGoal.allCases.enumerated()), id: \.element.id) { index, goal in
                    goalRow(goal)
                        .opacity(revealsChoices ? 1 : 0)
                        .offset(x: revealsChoices ? 0 : 24)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.82).delay(Double(index) * 0.06),
                            value: revealsChoices
                        )
                }
            }
            .padding(.top, 2)
        }
        .onAppear {
            if reduceMotion {
                revealsChoices = true
            } else {
                revealsChoices = false
                withAnimation(.easeOut(duration: 0.16)) {
                    revealsChoices = true
                }
            }
        }
    }

    private func goalRow(_ goal: EntryOutcomeGoal) -> some View {
        let isSelected = selection.contains(goal)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        return Button {
            EntryOnboardingHaptics.selection()
            if reduceMotion {
                toggle(goal)
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.74)) {
                    toggle(goal)
                }
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: goal.symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(isSelected ? Color.white : goal.tint)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(goal.tint.gradient) : AnyShapeStyle(goal.tint.opacity(0.14)))
                    )
                    .shadow(color: goal.tint.opacity(isSelected ? 0.55 : 0), radius: 10)
                    .scaleEffect(isSelected ? 1.06 : 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(goal.detail)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(isSelected ? 0.72 : 0.5))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 4)

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(isSelected ? 0 : 0.22), lineWidth: 1.5)
                    if isSelected {
                        Circle().fill(goal.tint)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(Color(hex: "100822"))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(
                    isSelected
                        ? AnyShapeStyle(LinearGradient(colors: [goal.tint.opacity(0.20), goal.tint.opacity(0.05)], startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(Color.white.opacity(0.05))
                )
            )
            .overlay(shape.stroke(isSelected ? goal.tint.opacity(0.7) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel(goal.title)
        .accessibilityHint(goal.detail)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func toggle(_ goal: EntryOutcomeGoal) {
        if selection.contains(goal) {
            selection.remove(goal)
        } else {
            selection.insert(goal)
        }
    }
}

struct EntryOutcomePlanOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let selection: Set<EntryOutcomeGoal>

    @State private var revealProgress: CGFloat = 0
    @State private var revealsRows = false

    private var selectedGoals: [EntryOutcomeGoal] {
        selection.ordered
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Here’s how you do it",
            subtitle: "AIscend turns the outcomes you want into a focused loop you can actually follow.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 0) {
                planStep(
                    index: 0,
                    title: "See the signal",
                    detail: "Use scans and honest baselines to find what you can improve.",
                    symbol: "viewfinder",
                    tint: EntryOnboardingStyle.cyan
                )
                connector(after: 0)
                planStep(
                    index: 1,
                    title: "Choose the focus",
                    detail: selectedGoals.prefix(2).map(\.planSignal).joined(separator: " • "),
                    symbol: "scope",
                    tint: EntryOnboardingStyle.purpleSoft
                )
                connector(after: 1)
                planStep(
                    index: 2,
                    title: "Do the next action",
                    detail: "Follow one realistic step at the cue you choose—not a generic overhaul.",
                    symbol: "checkmark.circle.fill",
                    tint: EntryOnboardingStyle.mint
                )
                connector(after: 2)
                planStep(
                    index: 3,
                    title: "Track what changes",
                    detail: "Keep real progress, adjust what stalls, and build confidence from evidence.",
                    symbol: "chart.line.uptrend.xyaxis",
                    tint: Color(hex: "FFC857")
                )
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), EntryOnboardingStyle.purpleSoft.opacity(0.26)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )

            if selectedGoals.count > 2 {
                Text("Also tuned for \(selectedGoals.dropFirst(2).map(\.shortTitle).joined(separator: ", ")).")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
        .onAppear(perform: runReveal)
        .accessibilityElement(children: .contain)
    }

    private func planStep(index: Int, title: String, detail: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.14))
                Circle()
                    .trim(from: 0, to: revealProgress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .opacity(revealsRows ? 1 : 0)
        .offset(x: revealsRows ? 0 : 16)
        .animation(
            reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84).delay(Double(index) * 0.13),
            value: revealsRows
        )
        .accessibilityElement(children: .combine)
    }

    private func connector(after index: Int) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [EntryOnboardingStyle.purpleSoft.opacity(0.65), EntryOnboardingStyle.cyan.opacity(0.30)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 2, height: 24 * revealProgress)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 22)
            .opacity(revealsRows ? 1 : 0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.34).delay(0.24 + Double(index) * 0.13),
                value: revealProgress
            )
            .accessibilityHidden(true)
    }

    private func runReveal() {
        if reduceMotion {
            revealsRows = true
            revealProgress = 1
            return
        }

        revealsRows = false
        revealProgress = 0
        withAnimation(.easeOut(duration: 0.16)) {
            revealsRows = true
        }
        withAnimation(.easeOut(duration: 0.72).delay(0.18)) {
            revealProgress = 1
        }
    }
}

#Preview("Outcome goals") {
    EntryOutcomeGoalsOnboardingPage(selection: .constant([.confidence, .appearance]))
        .background(Color.black)
}

#Preview("Outcome plan") {
    EntryOutcomePlanOnboardingPage(selection: [.confidence, .career, .overallLife])
        .background(Color.black)
}
