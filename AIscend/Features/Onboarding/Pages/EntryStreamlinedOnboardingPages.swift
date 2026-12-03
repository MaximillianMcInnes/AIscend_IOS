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
            // Autocorrect stays on: turning it off hides the QuickType bar the Apple name autofill lives in.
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
                    .fallingDigits()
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

/// Wake, bed and work or school times on one page, prefilled with typical times. The
/// times are set by dragging pins along a 24-hour bar, not in a form: the free windows
/// Cendi plans into glow between them, and Cendi reads them back live.
struct EntryYourDayOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentVisible = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your day",
            subtitle: nil
        ) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom, spacing: 10) {
                    CendiCharacter(
                        size: 64,
                        cue: CendiCue(.lookToward(CGPoint(x: 0.5, y: 0.6)), then: .curiosity, id: "your-day"),
                        expression: day.sleepMinutes < 6 * 60 ? .sleepy : .curiosity,
                        showsHalo: false
                    )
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

                EntryDayTimeline(lifestyle: $lifestyle)
                    .modifier(EntryStaggeredReveal(isVisible: contentVisible, index: 1))

                EntryDayPlanPreview(lifestyle: lifestyle)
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
            wake: EntryRoutineTimeQuestion.wakeUp.minutes(in: lifestyle),
            bed: EntryRoutineTimeQuestion.bedTime.minutes(in: lifestyle),
            workStart: EntryRoutineTimeQuestion.workStart.minutes(in: lifestyle),
            workEnd: EntryRoutineTimeQuestion.workEnd.minutes(in: lifestyle)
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
}

/// A 4am-to-4am bar the user sets by dragging: wake and bed pins above it, work or school
/// pins below. Each pin snaps to 15 minutes with a tick, and the free windows between
/// them glow (that's where Cendi plans).
private struct EntryDayTimeline: View {
    @Binding var lifestyle: RoutineLifestyleProfile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragging: EntryRoutineTimeQuestion?
    @State private var dragOrigin = 0
    @State private var glows = false
    @State private var ticker = UISelectionFeedbackGenerator()

    private static let space = "your-day-bar"
    private static let axisStart = 4 * 60
    private static let pinWidth: CGFloat = 82
    private static let pinHeight: CGFloat = 40
    private static let stem: CGFloat = 12
    private static let barHeight: CGFloat = 46
    private static let order: [EntryRoutineTimeQuestion] = [.wakeUp, .workStart, .workEnd, .bedTime]
    private static let sleepColor = Color(hex: "3A2E7A")
    private static let workColor = Color(hex: "6D2BED")

    /// Minutes since 4am, so a 1am bedtime sits at the right end instead of wrapping.
    private static func axis(_ minutes: Int) -> Int { (minutes - axisStart + 1440) % 1440 }

    private func value(_ question: EntryRoutineTimeQuestion) -> Int {
        Self.axis(question.minutes(in: lifestyle))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Drag a pin left or right to set that time", systemImage: "hand.draw.fill")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .accessibilityHidden(true)

            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .topLeading) {
                    bar(width: width)
                        .frame(width: width, height: Self.barHeight)
                        .position(x: width / 2, y: Self.pinHeight + Self.stem + Self.barHeight / 2)
                    pins([.wakeUp, .bedTime], above: true, width: width)
                    pins([.workStart, .workEnd], above: false, width: width)
                }
                .frame(width: width, height: Self.totalHeight, alignment: .topLeading)
                .coordinateSpace(.named(Self.space))
            }
            .frame(height: Self.totalHeight)

            HStack(spacing: 0) {
                let labels = ["4am", "10am", "4pm", "10pm", "4am"]
                ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                    Text(label)
                    if index < labels.count - 1 { Spacer(minLength: 0) }
                }
            }
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.white.opacity(0.35))
            .accessibilityHidden(true)

            HStack(spacing: 14) {
                legend(EntryOnboardingStyle.mint, "Your windows")
                legend(Self.workColor, "Work / school")
                legend(Self.sleepColor, "Sleep")
            }
            .accessibilityHidden(true)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
        .onAppear { if !reduceMotion { glows = true } }
    }

    private static var totalHeight: CGFloat { pinHeight * 2 + stem * 2 + barHeight }

    // MARK: Bar

    private func bar(width: CGFloat) -> some View {
        let wake = value(.wakeUp), bed = value(.bedTime)
        let start = value(.workStart), end = value(.workEnd)
        return ZStack(alignment: .leading) {
            Rectangle().fill(Self.sleepColor)
            segment(from: wake, to: bed, width: width) { Rectangle().fill(Color.white.opacity(0.07)) }
            segment(from: start, to: end, width: width) { Rectangle().fill(Self.workColor) }
            window(from: wake, to: start, width: width)
            window(from: end, to: bed, width: width)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private func segment<Fill: View>(from: Int, to: Int, width: CGFloat, @ViewBuilder fill: () -> Fill) -> some View {
        let x = width * CGFloat(from) / 1440
        let w = max(width * CGFloat(to - from) / 1440, 0)
        return fill().frame(width: w).offset(x: x)
    }

    /// A free window: glowing mint with its length written in when there's room.
    private func window(from: Int, to: Int, width: CGFloat) -> some View {
        let w = max(width * CGFloat(to - from) / 1440, 0)
        return segment(from: from, to: to, width: width) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(EntryOnboardingStyle.mint)
                .padding(.vertical, 5)
                .padding(.horizontal, 1.5)
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow in
                    glow
                        .opacity(glows ? 1 : 0.72)
                        .shadow(color: EntryOnboardingStyle.mint.opacity(glows ? 0.9 : 0.3), radius: glows ? 8 : 3)
                }
                .overlay {
                    if w > 46 {
                        Text(EntryYourDayOnboardingPage.duration(to - from))
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(Color(hex: "100822"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 4)
                    }
                }
        }
    }

    // MARK: Pins

    private func pins(_ row: [EntryRoutineTimeQuestion], above: Bool, width: CGFloat) -> some View {
        let xs = row.map { width * CGFloat(value($0)) / 1440 }
        let shown = Self.spread(xs[0], xs[1], width: width)
        let barTop = Self.pinHeight + Self.stem
        let barBottom = barTop + Self.barHeight
        return ForEach(row.indices, id: \.self) { index in
            let question = row[index]
            Path { path in
                if above {
                    path.move(to: CGPoint(x: shown[index], y: Self.pinHeight))
                    path.addLine(to: CGPoint(x: xs[index], y: barTop))
                } else {
                    path.move(to: CGPoint(x: xs[index], y: barBottom))
                    path.addLine(to: CGPoint(x: shown[index], y: barBottom + Self.stem))
                }
            }
            .stroke(question.accent.opacity(0.85), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .allowsHitTesting(false)

            Capsule()
                .fill(Color.white)
                .frame(width: 3, height: Self.barHeight - 6)
                .shadow(color: question.accent, radius: 4)
                .position(x: xs[index], y: barTop + Self.barHeight / 2)
                .allowsHitTesting(false)

            pin(question, width: width)
                .position(x: shown[index], y: above ? Self.pinHeight / 2 : barBottom + Self.stem + Self.pinHeight / 2)
        }
    }

    /// Two pins on one row never overlap: too close and they're pushed apart around their
    /// midpoint (their stems still point at the real times), then kept on screen.
    private static func spread(_ a: CGFloat, _ b: CGFloat, width: CGFloat) -> [CGFloat] {
        let half = pinWidth / 2, gap = pinWidth + 6
        var left = min(a, b), right = max(a, b)
        if right - left < gap {
            let mid = (left + right) / 2
            left = mid - gap / 2
            right = mid + gap / 2
        }
        if left < half { right += half - left; left = half }
        if right > width - half { left -= right - (width - half); right = width - half }
        return a <= b ? [left, right] : [right, left]
    }

    private func pin(_ question: EntryRoutineTimeQuestion, width: CGFloat) -> some View {
        let isActive = dragging == question
        return HStack(spacing: 5) {
            Image(systemName: question.symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(question.accent)
            Text(question.label(for: lifestyle))
                .font(.system(size: 14, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: Self.pinWidth, height: Self.pinHeight)
        .background(Capsule().fill(EntryOnboardingStyle.canvasMid))
        .background(Capsule().fill(question.accent.opacity(isActive ? 0.3 : 0.12)))
        .overlay(Capsule().stroke(question.accent.opacity(isActive ? 1 : 0.55), lineWidth: isActive ? 2 : 1))
        .shadow(color: question.accent.opacity(isActive ? 0.7 : 0.2), radius: isActive ? 12 : 5)
        .scaleEffect(isActive && !reduceMotion ? 1.1 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isActive)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { drag in
                    if dragging != question {
                        dragging = question
                        dragOrigin = value(question)
                        ticker.prepare()
                    }
                    let delta = Int((drag.translation.width / max(width, 1) * 1440 / 15).rounded()) * 15
                    set(question, toAxis: dragOrigin + delta)
                }
                .onEnded { _ in dragging = nil }
        )
        .accessibilityElement()
        .accessibilityLabel(question.tileTitle)
        .accessibilityValue(question.label(for: lifestyle))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(question, toAxis: value(question) + 15)
            case .decrement: set(question, toAxis: value(question) - 15)
            @unknown default: break
            }
        }
    }

    /// Clamps to the question's own range and keeps the four in order (wake, work starts,
    /// work ends, bed), 15 minutes apart.
    private func set(_ question: EntryRoutineTimeQuestion, toAxis raw: Int) {
        let range = question.sliderRange
        var low = Self.axis(range.start), high = low + range.span
        if let index = Self.order.firstIndex(of: question) {
            if index > 0 { low = max(low, value(Self.order[index - 1]) + 15) }
            if index < Self.order.count - 1 { high = min(high, value(Self.order[index + 1]) - 15) }
        }
        guard low <= high else { return }
        let minutes = (min(max(raw, low), high) + Self.axisStart) % 1440
        guard minutes != question.minutes(in: lifestyle) else { return }
        lifestyle[keyPath: question.hourKeyPath] = minutes / 60
        lifestyle[keyPath: question.minuteKeyPath] = minutes % 60
        ticker.selectionChanged()
    }

    private var summary: String {
        let day = EntryDayWindows(
            wake: EntryRoutineTimeQuestion.wakeUp.minutes(in: lifestyle),
            bed: EntryRoutineTimeQuestion.bedTime.minutes(in: lifestyle),
            workStart: EntryRoutineTimeQuestion.workStart.minutes(in: lifestyle),
            workEnd: EntryRoutineTimeQuestion.workEnd.minutes(in: lifestyle)
        )
        return "Your day: \(EntryYourDayOnboardingPage.duration(day.sleepMinutes)) sleep, \(EntryYourDayOnboardingPage.duration(day.morningWindow)) free before work, \(EntryYourDayOnboardingPage.duration(day.eveningWindow)) free after."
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

/// What Cendi plans around these times, read live from the starter routine the app builds
/// from them, so moving a pin visibly changes the plan. Real items only, no examples.
private struct EntryDayPlanPreview: View {
    let lifestyle: RoutineLifestyleProfile

    var body: some View {
        let blocks = EntryDayPlanBlock.blocks(for: lifestyle)
        VStack(alignment: .leading, spacing: 12) {
            Label("What I’ll plan around it", systemImage: "sparkles")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)

            ForEach(blocks) { block in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(block.isWork ? Color(hex: "6D2BED") : EntryOnboardingStyle.mint)
                            .frame(width: 8, height: 8)
                        Text(block.title)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer(minLength: 0)
                        Text(block.range)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    if block.items.isEmpty {
                        Text(block.isWork ? "Nothing during work. Your routine stays out of the way." : "Too short to fit anything. That’s fine.")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .padding(.leading, 14)
                    }
                    ForEach(block.items) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(item.accent.tint)
                                .frame(width: 18)
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Text(item.timeLabel)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(EntryOnboardingStyle.mutedText)
                                .lineLimit(1)
                        }
                        .padding(.leading, 10)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: blocks)
    }
}

/// Before work, work or school, and after work, each holding the starter-routine items
/// that fall in it, in time order. Items after midnight count as the evening before.
struct EntryDayPlanBlock: Identifiable, Equatable {
    let id: String
    let title: String
    let range: String
    let isWork: Bool
    let items: [RoutineStarterRecommendation]

    static func blocks(for lifestyle: RoutineLifestyleProfile) -> [EntryDayPlanBlock] {
        let wake = EntryRoutineTimeQuestion.wakeUp.minutes(in: lifestyle)
        let start = EntryRoutineTimeQuestion.workStart.minutes(in: lifestyle)
        let end = EntryRoutineTimeQuestion.workEnd.minutes(in: lifestyle)
        // Minutes from wake, so a 12:30am wind-down sorts last instead of first.
        func sinceWake(_ minutes: Int) -> Int { (minutes - wake + 1440) % 1440 }
        let ordered = lifestyle.starterRecommendations
            .filter { $0.id != "work-school-block" }  // the work block's own row says this
            .sorted { sinceWake($0.minutes ?? start) < sinceWake($1.minutes ?? start) }
        func within(from: Int, to: Int) -> [RoutineStarterRecommendation] {
            ordered.filter {
                // No clock time ("every 60-90m") means during the day's main block.
                let time = sinceWake($0.minutes ?? start)
                return time >= sinceWake(from) && time < (to == wake ? 1440 : sinceWake(to))
            }
        }
        return [
            EntryDayPlanBlock(id: "morning", title: "Before work", range: "\(lifestyle.wakeLabel) – \(lifestyle.workSchoolStartLabel)",
                              isWork: false, items: within(from: wake, to: start)),
            EntryDayPlanBlock(id: "work", title: "Work or school", range: "\(lifestyle.workSchoolStartLabel) – \(lifestyle.workSchoolEndLabel)",
                              isWork: true, items: within(from: start, to: end)),
            EntryDayPlanBlock(id: "evening", title: "After work", range: "\(lifestyle.workSchoolEndLabel) – \(lifestyle.bedLabel)",
                              isWork: false, items: within(from: end, to: wake))
        ]
    }
}

extension EntryRoutineTimeQuestion {
    /// Short label for a pin on the combined Your day page.
    var tileTitle: String {
        switch self {
        case .wakeUp: "Wake up"
        case .bedTime: "Bed time"
        case .workStart: "Work starts"
        case .workEnd: "Work ends"
        }
    }

    /// The earliest time a Your day pin can sit and how many minutes it can move. Bed time
    /// runs past midnight, so values wrap.
    var sliderRange: (start: Int, span: Int) {
        switch self {
        case .wakeUp: (4 * 60, 8 * 60)
        case .bedTime: (19 * 60, 8 * 60)
        case .workStart: (5 * 60, 9 * 60)
        case .workEnd: (12 * 60, 11 * 60)
        }
    }

    /// This time as minutes after midnight, or the typical time while it's unanswered.
    func minutes(in lifestyle: RoutineLifestyleProfile) -> Int {
        (lifestyle[keyPath: hourKeyPath] ?? fallbackHour) * 60 + (lifestyle[keyPath: minuteKeyPath] ?? fallbackMinute)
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
