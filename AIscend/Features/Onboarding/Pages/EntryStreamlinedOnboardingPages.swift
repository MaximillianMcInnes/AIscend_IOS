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

/// Wake, bed and work or school times on one page, prefilled with typical times,
/// drawn as a 24-hour day so the free windows Cendi will plan into are visible.
struct EntryYourDayOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentVisible = false
    @State private var editing: EntryRoutineTimeQuestion?

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your day",
            subtitle: nil
        ) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom, spacing: 10) {
                    CendiCharacter(size: 64, cue: CendiCue(.lookToward(CGPoint(x: 0.5, y: 0.6)), then: .curiosity, id: "your-day"), showsHalo: false)
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    Text(cendiLine)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: "2D1F55"), Color(hex: "1E1440")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                        .overlay(
                            UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                                .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), lineWidth: 1)
                        )
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: cendiLine)
                        .accessibilityLabel("Cendi: \(cendiLine)")
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 0))

                EntryDayTimeline(day: day)
                    .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 1))

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(EntryRoutineTimeQuestion.allCases, id: \.self) { question in
                        timeTile(question)
                    }
                }
                .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 2))
            }
            .padding(.top, 4)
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

    private var day: EntryDayWindows {
        EntryDayWindows(
            wake: minutes(.wakeUp), bed: minutes(.bedTime),
            workStart: minutes(.workStart), workEnd: minutes(.workEnd)
        )
    }

    /// Cendi reads the free windows back, so the times feel like they matter.
    private var cendiLine: String {
        let day = day
        let morning = day.morningWindow, evening = day.eveningWindow
        if day.sleepMinutes < 6 * 60 {
            return "That’s under 6 hours of sleep. I’ll keep your routine short and protect your wind-down."
        }
        if morning < 20 {
            return "Tight mornings, so most of your routine goes in your \(Self.duration(evening)) evening window."
        }
        return "Up at \(lifestyle.wakeLabel), so you’ve got \(Self.duration(morning)) before work and \(Self.duration(evening)) after. I’ll fit your routine in there."
    }

    private func timeTile(_ question: EntryRoutineTimeQuestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: question.symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(question.accent)
                Text(question.tileTitle)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(spacing: 4) {
                nudge(question, by: -15)
                Button {
                    EntryOnboardingHaptics.tap()
                    editing = question
                } label: {
                    Text(question.label(for: lifestyle))
                        .font(.system(size: 19, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(question.title), \(question.label(for: lifestyle))")
                .accessibilityHint("Opens a time picker")
                .popover(isPresented: Binding(get: { editing == question }, set: { if !$0 { editing = nil } })) {
                    DatePicker(question.title, selection: timeSelection(for: question), displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(width: 260)
                        .padding(8)
                        .presentationCompactAdaptation(.popover)
                }
                nudge(question, by: 15)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(question.accent.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func nudge(_ question: EntryRoutineTimeQuestion, by delta: Int) -> some View {
        Button {
            EntryOnboardingHaptics.selection()
            let total = (minutes(question) + delta + 1440) % 1440
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
                lifestyle[keyPath: question.hourKeyPath] = total / 60
                lifestyle[keyPath: question.minuteKeyPath] = total % 60
            }
        } label: {
            Image(systemName: delta < 0 ? "minus" : "plus")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.white.opacity(0.08)))
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel("\(question.title) \(delta < 0 ? "15 minutes earlier" : "15 minutes later")")
    }

    private func minutes(_ question: EntryRoutineTimeQuestion) -> Int {
        (lifestyle[keyPath: question.hourKeyPath] ?? question.fallbackHour) * 60
            + (lifestyle[keyPath: question.minuteKeyPath] ?? question.fallbackMinute)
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
            EntryOnboardingHaptics.selection()
        }
    }

    private func fillTypicalTimes() {
        for question in EntryRoutineTimeQuestion.allCases where lifestyle[keyPath: question.hourKeyPath] == nil {
            lifestyle[keyPath: question.hourKeyPath] = question.fallbackHour
            lifestyle[keyPath: question.minuteKeyPath] = question.fallbackMinute
        }
    }

    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }
}

/// The day's four times as minutes after midnight, with the windows between them.
/// Times past midnight (a 1am bedtime) wrap, so every span is forward in time.
struct EntryDayWindows: Equatable {
    var wake: Int
    var bed: Int
    var workStart: Int
    var workEnd: Int

    private static func span(_ from: Int, _ to: Int) -> Int { (to - from + 1440) % 1440 }

    var sleepMinutes: Int { Self.span(bed, wake) }
    /// Awake before work or school begins.
    var morningWindow: Int { Self.span(wake, workStart) < Self.span(wake, bed) ? Self.span(wake, workStart) : 0 }
    /// Awake after work or school ends.
    var eveningWindow: Int { Self.span(workEnd, bed) < Self.span(wake, bed) ? Self.span(workEnd, bed) : 0 }

    /// A wrapped span as one or two 0...1 slices of a 24-hour bar.
    static func slices(from: Int, to: Int) -> [ClosedRange<Double>] {
        guard from != to else { return [] }
        if from < to { return [Double(from) / 1440...Double(to) / 1440] }
        return [Double(from) / 1440...1, 0...Double(to) / 1440]
    }
}

/// A 24-hour bar: sleep, work or school, and the free windows Cendi plans into.
private struct EntryDayTimeline: View {
    let day: EntryDayWindows

    private static let sleepColor = Color(hex: "3A2E7A")
    private static let workColor = Color(hex: "6D2BED")

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(EntryOnboardingStyle.mint.opacity(0.75))
                    ForEach(Array(EntryDayWindows.slices(from: day.bed, to: day.wake).enumerated()), id: \.offset) { _, slice in
                        bar(slice, width: width, color: Self.sleepColor)
                    }
                    ForEach(Array(EntryDayWindows.slices(from: day.workStart, to: day.workEnd).enumerated()), id: \.offset) { _, slice in
                        bar(slice, width: width, color: Self.workColor)
                    }
                    marker("sunrise.fill", at: day.wake, width: width, tint: Color(hex: "FFD166"))
                    marker("moon.fill", at: day.bed, width: width, tint: EntryOnboardingStyle.cyan)
                }
                .clipShape(Capsule())
                .animation(.smooth(duration: 0.25), value: day)
            }
            .frame(height: 34)

            HStack(spacing: 0) {
                let labels = ["12am", "6am", "12pm", "6pm", "12am"]
                ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                    Text(label)
                    if index < labels.count - 1 { Spacer(minLength: 0) }
                }
            }
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.white.opacity(0.35))

            HStack(spacing: 14) {
                legend(EntryOnboardingStyle.mint, "Your windows")
                legend(Self.workColor, "Work / school")
                legend(Self.sleepColor, "Sleep")
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your day: \(EntryYourDayOnboardingPage.duration(day.sleepMinutes)) sleep, \(EntryYourDayOnboardingPage.duration(day.morningWindow)) free before work, \(EntryYourDayOnboardingPage.duration(day.eveningWindow)) free after.")
    }

    private func bar(_ slice: ClosedRange<Double>, width: CGFloat, color: Color) -> some View {
        Rectangle()
            .fill(color)
            .frame(width: max(width * (slice.upperBound - slice.lowerBound), 0))
            .offset(x: width * slice.lowerBound)
    }

    private func marker(_ symbol: String, at minutes: Int, width: CGFloat, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 22, height: 22)
            .background(Circle().fill(EntryOnboardingStyle.canvasMid))
            .offset(x: min(max(width * Double(minutes) / 1440 - 11, 2), width - 24))
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
        }
    }
}

extension EntryRoutineTimeQuestion {
    /// Short label for a tile on the combined Your day page.
    var tileTitle: String {
        switch self {
        case .wakeUp: "Wake up"
        case .bedTime: "Bed time"
        case .workStart: "Work starts"
        case .workEnd: "Work ends"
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
