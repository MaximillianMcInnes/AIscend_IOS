//
//  EntryLifestyleOnboardingPage.swift
//  AIscend
//

import SwiftUI

enum EntryRoutineTimeQuestion: Equatable, CaseIterable {
    case wakeUp
    case bedTime
    case workStart
    case workEnd

    var title: String {
        switch self {
        case .wakeUp:
            "What time do you wake up?"
        case .bedTime:
            "What time do you go to bed?"
        case .workStart:
            "When does work or school start?"
        case .workEnd:
            "When does work or school end?"
        }
    }

    var subtitle: String {
        switch self {
        case .wakeUp:
            "We will anchor your first morning actions to the time your day actually begins."
        case .bedTime:
            "Your evening routine will wind down before this, without cutting into sleep."
        case .workStart:
            "This helps AIscend place focused actions before your main commitments begin."
        case .workEnd:
            "We will use the time after this for the parts of your framework that need more space."
        }
    }

    var symbol: String {
        switch self {
        case .wakeUp:
            "sunrise.fill"
        case .bedTime:
            "moon.stars.fill"
        case .workStart:
            "briefcase.fill"
        case .workEnd:
            "door.left.hand.open"
        }
    }

    var accent: Color {
        switch self {
        case .wakeUp, .workStart:
            EntryOnboardingStyle.purpleSoft
        case .bedTime:
            EntryOnboardingStyle.cyan
        case .workEnd:
            EntryOnboardingStyle.mint
        }
    }

    var fallbackHour: Int {
        switch self {
        case .wakeUp:
            7
        case .bedTime:
            22
        case .workStart:
            9
        case .workEnd:
            17
        }
    }

    var fallbackMinute: Int {
        self == .bedTime ? 30 : 0
    }

    var hourKeyPath: WritableKeyPath<RoutineLifestyleProfile, Int?> {
        switch self {
        case .wakeUp:
            \.wakeUpHour
        case .bedTime:
            \.bedTimeHour
        case .workStart:
            \.workSchoolStartHour
        case .workEnd:
            \.workSchoolEndHour
        }
    }

    var minuteKeyPath: WritableKeyPath<RoutineLifestyleProfile, Int?> {
        switch self {
        case .wakeUp:
            \.wakeUpMinute
        case .bedTime:
            \.bedTimeMinute
        case .workStart:
            \.workSchoolStartMinute
        case .workEnd:
            \.workSchoolEndMinute
        }
    }

    func label(for lifestyle: RoutineLifestyleProfile) -> String {
        switch self {
        case .wakeUp:
            lifestyle.wakeLabel
        case .bedTime:
            lifestyle.bedLabel
        case .workStart:
            lifestyle.workSchoolStartLabel
        case .workEnd:
            lifestyle.workSchoolEndLabel
        }
    }
}

struct EntryRoutineTimeOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile
    let question: EntryRoutineTimeQuestion

    var body: some View {
        EntryOnboardingPageContainer(
            title: question.title,
            subtitle: question.subtitle,
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 16) {
                EntryRoutineTimeHero(
                    question: question,
                    timeLabel: question.label(for: lifestyle)
                )

                EntryRoutineTimeWheel(
                    selection: timeSelection,
                    accent: question.accent,
                    accessibilityLabel: question.title
                )
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .onAppear {
                setDefaultIfNeeded()
            }
        }
    }

    private var timeSelection: Binding<Date> {
        Binding {
            date(
                hour: lifestyle[keyPath: question.hourKeyPath] ?? question.fallbackHour,
                minute: lifestyle[keyPath: question.minuteKeyPath] ?? question.fallbackMinute
            )
        } set: { newValue in
            let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            lifestyle[keyPath: question.hourKeyPath] = components.hour ?? question.fallbackHour
            lifestyle[keyPath: question.minuteKeyPath] = components.minute ?? question.fallbackMinute
        }
    }

    private func setDefaultIfNeeded() {
        guard lifestyle[keyPath: question.hourKeyPath] == nil else {
            return
        }

        lifestyle[keyPath: question.hourKeyPath] = question.fallbackHour
        lifestyle[keyPath: question.minuteKeyPath] = question.fallbackMinute
    }

    private func date(hour: Int, minute: Int) -> Date {
        Calendar.current.date(
            from: DateComponents(
                calendar: .current,
                hour: hour,
                minute: minute
            )
        ) ?? .now
    }
}

private struct EntryRoutineTimeHero: View {
    let question: EntryRoutineTimeQuestion
    let timeLabel: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            EntryOnboardingStyle.panelStrong,
                            question.accent.opacity(0.13)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .fill(question.accent.opacity(0.14))
                .frame(width: 190, height: 190)
                .blur(radius: 18)

            VStack(spacing: 13) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [question.accent.opacity(0.34), question.accent.opacity(0.10)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 78, height: 78)

                    Circle()
                        .stroke(question.accent.opacity(0.44), lineWidth: 1)
                        .frame(width: 78, height: 78)

                    Image(systemName: question.symbol)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 36, weight: .black))
                        .foregroundStyle(question.accent)
                        .shadow(color: question.accent.opacity(0.55), radius: 12)
                }

                Text(timeLabel)
                    .font(.system(size: 46, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .shadow(color: question.accent.opacity(0.24), radius: 14)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 214)
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [question.accent.opacity(0.50), Color.white.opacity(0.07)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Selected time, \(timeLabel)")
    }
}

private struct EntryRoutineTimeWheel: View {
    @Environment(\.locale) private var locale

    @Binding var selection: Date
    let accent: Color
    let accessibilityLabel: String

    private var usesTwelveHourClock: Bool {
        DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale)?.contains("a") == true
    }

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = locale
        return calendar
    }

    private var hour24: Int {
        calendar.component(.hour, from: selection)
    }

    private var minute: Int {
        calendar.component(.minute, from: selection)
    }

    private var displayHour: Int {
        let hour = hour24 % 12
        return hour == 0 ? 12 : hour
    }

    private var isPM: Bool {
        hour24 >= 12
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.055))

            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(accent.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(accent.opacity(0.32), lineWidth: 1)
                )
                .frame(height: 46)
                .padding(.horizontal, 16)
                .allowsHitTesting(false)

            HStack(spacing: 0) {
                Picker("Hour", selection: hourBinding) {
                    ForEach(hourValues, id: \.self) { hour in
                        Text(formattedHour(hour))
                            .font(.system(size: 25, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .tag(hour)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 82)
                .clipped()

                Text(":")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(accent)
                    .frame(width: 20)
                    .accessibilityHidden(true)

                Picker("Minute", selection: minuteBinding) {
                    ForEach(0..<60, id: \.self) { minute in
                        Text(String(format: "%02d", minute))
                            .font(.system(size: 25, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .tag(minute)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 82)
                .clipped()

                if usesTwelveHourClock {
                    Picker("AM or PM", selection: periodBinding) {
                        Text("AM")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .tag(false)
                        Text("PM")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .tag(true)
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 76)
                    .clipped()
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 176)
        .clipped()
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
        .tint(accent)
        .colorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var hourValues: [Int] {
        usesTwelveHourClock ? Array(1...12) : Array(0...23)
    }

    private var hourBinding: Binding<Int> {
        Binding {
            usesTwelveHourClock ? displayHour : hour24
        } set: { newHour in
            let updatedHour: Int
            if usesTwelveHourClock {
                updatedHour = (newHour % 12) + (isPM ? 12 : 0)
            } else {
                updatedHour = newHour
            }
            update(hour: updatedHour, minute: minute)
        }
    }

    private var minuteBinding: Binding<Int> {
        Binding {
            minute
        } set: { newMinute in
            update(hour: hour24, minute: newMinute)
        }
    }

    private var periodBinding: Binding<Bool> {
        Binding {
            isPM
        } set: { newIsPM in
            let updatedHour = (hour24 % 12) + (newIsPM ? 12 : 0)
            update(hour: updatedHour, minute: minute)
        }
    }

    private func update(hour: Int, minute: Int) {
        guard hour != hour24 || minute != self.minute else {
            return
        }

        var components = calendar.dateComponents([.year, .month, .day], from: selection)
        components.hour = hour
        components.minute = minute

        guard let newDate = calendar.date(from: components) else {
            return
        }

        selection = newDate
        EntryOnboardingHaptics.selection()
    }

    private func formattedHour(_ hour: Int) -> String {
        usesTwelveHourClock ? String(hour) : String(format: "%02d", hour)
    }
}

struct EntryRoutineActiveDaysOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Which days should your routine run?",
            subtitle: "Choose the days that reflect your real week. You can change these later.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    ForEach(RoutineWeekday.allCases) { day in
                        let isSelected = lifestyle.activeDays.contains(day)

                        Button {
                            EntryOnboardingHaptics.selection()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                toggle(day)
                            }
                        } label: {
                            HStack(spacing: 14) {
                                Text(day.shortTitle)
                                    .font(.system(size: 16, weight: .black, design: .rounded))
                                    .foregroundStyle(isSelected ? .white : Color.white.opacity(0.48))
                                    .frame(width: 38, height: 38)
                                    .background(
                                        Circle().fill(isSelected ? EntryOnboardingStyle.purple.opacity(0.34) : Color.white.opacity(0.07))
                                    )

                                Text(day.title)
                                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)

                                Spacer(minLength: 0)

                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 23, weight: .bold))
                                    .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.22))
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 58)
                            .background(
                                RoundedRectangle(cornerRadius: 19, style: .continuous)
                                    .fill(isSelected ? EntryOnboardingStyle.purple.opacity(0.13) : EntryOnboardingStyle.panelStrong)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 19, style: .continuous)
                                    .stroke(isSelected ? EntryOnboardingStyle.purpleSoft.opacity(0.42) : Color.white.opacity(0.07), lineWidth: 1)
                            )
                        }
                        .buttonStyle(EntryOnboardingTactileButtonStyle())
                        .accessibilityLabel(day.title)
                        .accessibilityValue(isSelected ? "Selected" : "Not selected")
                    }
                }

                Text(lifestyle.activeDaysLabel)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(lifestyle.activeDays.isEmpty ? Color.red.opacity(0.86) : EntryOnboardingStyle.mutedText)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func toggle(_ day: RoutineWeekday) {
        if lifestyle.activeDays.contains(day) {
            lifestyle.activeDays.remove(day)
        } else {
            lifestyle.activeDays.insert(day)
        }
    }
}

struct EntryRoutineDayActivityOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What does a normal day feel like?",
            subtitle: "This helps us balance movement prompts with everything you already do.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                ForEach(RoutineDayActivity.allCases) { activity in
                    EntryRoutineSelectionRow(
                        title: activity.title,
                        detail: activity.detail,
                        symbol: activity.symbol,
                        isSelected: lifestyle.dayActivity == activity
                    ) {
                        EntryOnboardingHaptics.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            lifestyle.dayActivity = activity
                        }
                    }
                }
            }
        }
    }
}

struct EntryRoutineWorkoutOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile

    var body: some View {
        EntryOnboardingPageContainer(
            title: "When do workouts fit best?",
            subtitle: "Pick the window you are most likely to protect. Flexible keeps several options open.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                ForEach(RoutineWorkoutPreference.allCases) { preference in
                    EntryRoutineSelectionRow(
                        title: preference.title,
                        detail: workoutDetail(for: preference),
                        symbol: workoutSymbol(for: preference),
                        isSelected: lifestyle.workoutPreference == preference
                    ) {
                        EntryOnboardingHaptics.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            lifestyle.workoutPreference = preference
                        }
                    }
                }
            }
        }
    }

    private func workoutDetail(for preference: RoutineWorkoutPreference) -> String {
        switch preference {
        case .flexible:
            "Use whichever opening works best that day."
        case .morning:
            "Build movement into the start of your day."
        case .midday:
            "Use a break to reset energy and focus."
        case .evening:
            "Train after work or school is finished."
        }
    }

    private func workoutSymbol(for preference: RoutineWorkoutPreference) -> String {
        switch preference {
        case .flexible:
            "arrow.triangle.2.circlepath"
        case .morning:
            "sunrise.fill"
        case .midday:
            "sun.max.fill"
        case .evening:
            "moon.fill"
        }
    }
}

struct EntryRoutineMealsOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile

    var body: some View {
        EntryOnboardingPageContainer(
            title: "When do you prefer to eat?",
            subtitle: "One last signal helps AIscend avoid placing routine blocks over meals.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                ForEach(RoutineMealTimingPreference.allCases) { preference in
                    EntryRoutineSelectionRow(
                        title: preference.title,
                        detail: mealDetail(for: preference),
                        symbol: mealSymbol(for: preference),
                        isSelected: lifestyle.mealTimingPreference == preference
                    ) {
                        EntryOnboardingHaptics.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            lifestyle.mealTimingPreference = preference
                        }
                    }
                }

                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                    Text("Next, AIscend builds your personal framework.")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                }
                .padding(.top, 12)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func mealDetail(for preference: RoutineMealTimingPreference) -> String {
        switch preference {
        case .balanced:
            "Keep meals spread naturally across the day."
        case .earlier:
            "Favor earlier meals and an earlier evening finish."
        case .later:
            "Leave more room for meals later in the day."
        }
    }

    private func mealSymbol(for preference: RoutineMealTimingPreference) -> String {
        switch preference {
        case .balanced:
            "scale.3d"
        case .earlier:
            "sun.horizon.fill"
        case .later:
            "moon.stars.fill"
        }
    }
}

private struct EntryRoutineSelectionRow: View {
    let title: String
    let detail: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.50))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.white.opacity(0.07)))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)

                    Text(detail)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23, weight: .bold))
                    .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.22))
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isSelected ? EntryOnboardingStyle.purple.opacity(0.15) : EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? EntryOnboardingStyle.purpleSoft.opacity(0.46) : Color.white.opacity(0.07), lineWidth: 1)
            )
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }
}

#Preview("Routine time") {
    EntryRoutineTimeOnboardingPage(
        lifestyle: .constant(RoutineLifestyleProfile()),
        question: .wakeUp
    )
    .background(Color.black)
}

#Preview("Routine days") {
    EntryRoutineActiveDaysOnboardingPage(lifestyle: .constant(RoutineLifestyleProfile()))
        .background(Color.black)
}
