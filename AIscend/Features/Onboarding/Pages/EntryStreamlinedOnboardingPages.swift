//
//  EntryStreamlinedOnboardingPages.swift
//  AIscend
//
//  Merged question pages for the streamlined journey: each asks what several
//  single-question pages used to, so the same answers take fewer taps.
//

import SwiftUI

// MARK: - About you

/// Gender, first name and age on one card.
struct EntryAboutYouOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft
    @FocusState private var isNameFocused: Bool
    @State private var contentVisible = false
    @State private var showsTuningNotice = false
    /// The profile picked before a non-male choice, restored on "Review selection".
    @State private var genderBeforeNotice: EntryOnboardingGender?

    private var filteredName: Binding<String> {
        Binding(
            get: { draft.name },
            set: { newValue in
                let filteredValue = EntryOnboardingNameValidator.filtered(newValue)
                guard filteredValue != draft.name else { return }
                draft.name = filteredValue
            }
        )
    }

    private var ageValue: Int {
        Int(draft.age.rounded())
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: "A bit about you",
            subtitle: "Three quick answers so your scan and plan fit you.",
            usesTypewriterSubtitle: false
        ) {
            VStack(alignment: .leading, spacing: 22) {
                EntryStreamlinedSection(title: "PROFILE") {
                    genderPicker
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 0))

                EntryStreamlinedSection(title: "FIRST NAME") {
                    nameField
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 1))

                EntryStreamlinedSection(title: "AGE") {
                    ageControl
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 2))
            }
            .padding(.top, 14)
        }
        .accessibilityIdentifier("entry-onboarding-about-you")
        .onAppear {
            contentVisible = false
            withAnimation(.smooth(duration: 0.1)) {
                contentVisible = true
            }
        }
        .alert("AIscend is currently tuned for men", isPresented: $showsTuningNotice) {
            Button("Review selection", role: .cancel) {
                withAnimation(.smooth(duration: 0.22)) {
                    draft.gender = genderBeforeNotice
                }
            }
            Button("Continue anyway") {}
        } message: {
            Text("You can still continue, but some analysis and recommendations may be less accurate or relevant because AIscend is currently tuned primarily for men.")
        }
    }

    private var genderPicker: some View {
        HStack(spacing: 10) {
            ForEach(EntryOnboardingGender.allCases) { gender in
                let isSelected = draft.gender == gender

                Button {
                    guard draft.gender != gender else { return }
                    EntryOnboardingHaptics.selection()
                    isNameFocused = false
                    let previous = draft.gender
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        draft.gender = gender
                    }
                    if gender != .male {
                        genderBeforeNotice = previous
                        showsTuningNotice = true
                    }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: EntryOnboardingFlowView.symbol(for: gender))
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : .white.opacity(0.85))
                        Text(gender.rawValue)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, minHeight: 78)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isSelected ? EntryOnboardingStyle.selectedFill : EntryOnboardingStyle.panelStrong)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isSelected ? EntryOnboardingStyle.selectedStroke : EntryOnboardingStyle.panelStroke, lineWidth: isSelected ? 1.5 : 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityLabel(gender.rawValue)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var nameField: some View {
        TextField("First name", text: filteredName)
            .aiscendReplayMask()
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
            .tint(EntryOnboardingStyle.purpleSoft)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .textContentType(.givenName)
            .submitLabel(.done)
            .focused($isNameFocused)
            .onSubmit {
                draft.name = EntryOnboardingNameValidator.normalized(draft.name)
                isNameFocused = false
            }
            .padding(.horizontal, 18)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        isNameFocused ? EntryOnboardingStyle.selectedStroke : EntryOnboardingStyle.panelStroke,
                        lineWidth: 1
                    )
            )
            .accessibilityIdentifier("entry-about-you-name")
    }

    private var ageControl: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ageValue >= 65 ? "65+" : "\(ageValue)")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .monospacedDigit()
                Text("years old")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                Spacer(minLength: 0)
            }

            Slider(value: $draft.age, in: 13...65, step: 1) {
                Text("Age")
            }
            .tint(EntryOnboardingStyle.purpleSoft)
            .onChange(of: draft.age) { _, _ in
                EntryOnboardingHaptics.selection()
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(EntryOnboardingStyle.panelStrong)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1)
        )
    }
}

// MARK: - Goals

/// Why the person is here and which areas to start with, on one page.
struct EntryFocusGoalsOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var draft: EntryOnboardingDraft
    @State private var contentVisible = false

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What are you working toward?",
            subtitle: "Pick everything that matters. Your plan gets built around it.",
            usesTypewriterSubtitle: false
        ) {
            VStack(alignment: .leading, spacing: 22) {
                EntryStreamlinedSection(title: "WHY YOU’RE HERE") {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(EntryOutcomeGoal.allCases) { goal in
                            EntryCompactChoicePill(
                                symbol: goal.symbol,
                                title: goal.shortTitle,
                                tint: goal.tint,
                                isSelected: draft.outcomeGoals.contains(goal)
                            ) {
                                toggle(goal)
                            }
                        }
                    }
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 0))

                EntryStreamlinedSection(title: "WHERE TO START") {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(AnalysisGoal.allCases) { goal in
                            EntryCompactChoicePill(
                                symbol: goal.symbol,
                                title: goal.shortTitle,
                                tint: EntryOnboardingStyle.purpleSoft,
                                isSelected: draft.goals.contains(goal)
                            ) {
                                toggle(goal)
                            }
                        }
                    }
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 1))
            }
            .padding(.top, 10)
        }
        .accessibilityIdentifier("entry-onboarding-focus-goals")
        .onAppear {
            contentVisible = false
            withAnimation(.smooth(duration: 0.1)) {
                contentVisible = true
            }
        }
    }

    private func toggle(_ goal: EntryOutcomeGoal) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.76)) {
            if draft.outcomeGoals.contains(goal) {
                draft.outcomeGoals.remove(goal)
            } else {
                draft.outcomeGoals.insert(goal)
            }
        }
    }

    private func toggle(_ goal: AnalysisGoal) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.76)) {
            if let index = draft.goals.firstIndex(of: goal) {
                draft.goals.remove(at: index)
            } else {
                draft.goals.append(goal)
                // Same order as the single goals page, so the first goal stays the primary one.
                draft.goals = AnalysisGoal.allCases.filter(draft.goals.contains)
            }
        }
    }
}

// MARK: - Your day

/// Wake, bed and work or school times on one page, prefilled with typical times.
struct EntryYourDayOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile
    @State private var contentVisible = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your day",
            subtitle: "I’ve filled in a typical day. Change anything that doesn’t match yours.",
            usesTypewriterSubtitle: false
        ) {
            VStack(alignment: .leading, spacing: 22) {
                EntryStreamlinedSection(title: "MORNING & NIGHT") {
                    VStack(spacing: 10) {
                        timeRow(.wakeUp)
                        timeRow(.bedTime)
                    }
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 0))

                EntryStreamlinedSection(title: "WORK OR SCHOOL") {
                    VStack(spacing: 10) {
                        timeRow(.workStart)
                        timeRow(.workEnd)
                    }
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 1))
            }
            .padding(.top, 14)
        }
        .accessibilityIdentifier("entry-onboarding-your-day")
        .onAppear {
            fillTypicalTimes()
            contentVisible = false
            withAnimation(.smooth(duration: 0.1)) {
                contentVisible = true
            }
        }
    }

    private func timeRow(_ question: EntryRoutineTimeQuestion) -> some View {
        HStack(spacing: 14) {
            Image(systemName: question.symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(question.accent)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(question.accent.opacity(0.14))
                )

            Text(question.rowTitle)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 8)

            DatePicker(
                question.title,
                selection: timeSelection(for: question),
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(question.accent)
            .onChange(of: question.label(for: lifestyle)) { _, _ in
                EntryOnboardingHaptics.selection()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(EntryOnboardingStyle.panelStrong)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1)
        )
    }

    private func timeSelection(for question: EntryRoutineTimeQuestion) -> Binding<Date> {
        Binding {
            Calendar.current.date(
                from: DateComponents(
                    calendar: .current,
                    hour: lifestyle[keyPath: question.hourKeyPath] ?? question.fallbackHour,
                    minute: lifestyle[keyPath: question.minuteKeyPath] ?? question.fallbackMinute
                )
            ) ?? .now
        } set: { newValue in
            let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            lifestyle[keyPath: question.hourKeyPath] = components.hour ?? question.fallbackHour
            lifestyle[keyPath: question.minuteKeyPath] = components.minute ?? question.fallbackMinute
        }
    }

    private func fillTypicalTimes() {
        for question in EntryRoutineTimeQuestion.allCases where lifestyle[keyPath: question.hourKeyPath] == nil {
            lifestyle[keyPath: question.hourKeyPath] = question.fallbackHour
            lifestyle[keyPath: question.minuteKeyPath] = question.fallbackMinute
        }
    }
}

extension EntryRoutineTimeQuestion {
    /// Short label for a row on the combined Your day page.
    var rowTitle: String {
        switch self {
        case .wakeUp: "Wake up"
        case .bedTime: "Bed time"
        case .workStart: "Starts"
        case .workEnd: "Ends"
        }
    }
}

// MARK: - Building blocks

/// Small uppercase caption above a group of controls.
private struct EntryStreamlinedSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)

            content
        }
    }
}

/// Two-column multi-select chip: icon tile, short label, check when picked.
private struct EntryCompactChoicePill: View {
    let symbol: String
    let title: String
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        Button {
            EntryOnboardingHaptics.selection()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isSelected ? Color.white : tint)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(0.14)))
                    )

                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(tint)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(
                shape.fill(
                    isSelected
                        ? AnyShapeStyle(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.06)], startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(EntryOnboardingStyle.panelStrong)
                )
            )
            .overlay(shape.stroke(isSelected ? tint.opacity(0.7) : EntryOnboardingStyle.panelStroke, lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("About you") {
    EntryAboutYouOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}

#Preview("Goals") {
    EntryFocusGoalsOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}

#Preview("Your day") {
    EntryYourDayOnboardingPage(lifestyle: .constant(RoutineLifestyleProfile()))
        .background(Color.black)
}
