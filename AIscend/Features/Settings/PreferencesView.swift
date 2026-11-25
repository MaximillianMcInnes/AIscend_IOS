//
//  PreferencesView.swift
//  AIscend
//
//  Everything onboarding asked, editable in place: goals, routine style,
//  daily schedule, body metrics and app feel. Every control saves as soon as
//  it changes, so nobody has to redo onboarding to tweak one answer.
//

import SwiftUI

struct PreferencesView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: AppModel
    @ObservedObject var notificationManager: NotificationManager

    @AppStorage(AIscendSound.enabledDefaultsKey) private var appSoundsEnabled = true
    @AppStorage(CendiChatter.enabledKey) private var cendiChatterEnabled = true
    @AppStorage(CendiVoice.mutedKey) private var cendiVoiceMuted = false
    @AppStorage("aiscend.preferences.usesMetric") private var usesMetric = Locale.current.measurementSystem == .metric
    @State private var showingNotifications = false
    @State private var initialLifestyle: RoutineLifestyleProfile?

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                    SettingsSheetHeader(
                        eyebrow: "Preferences",
                        title: "Make it yours",
                        subtitle: "Change any answer from onboarding. Everything saves instantly and your plan updates around it.",
                        onDone: { dismiss() }
                    )

                    goalsSection
                    focusSection
                    anchorsSection
                    intentionSection
                    scheduleSection
                    lifestyleSection
                    bodySection
                    experienceSection
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("preferences-view")
        .onAppear {
            if initialLifestyle == nil {
                initialLifestyle = model.profile.lifestyle
            }
        }
        .onDisappear {
            // Bedtime feeds the sleep reminder; reschedule once, not per tick of the picker.
            let lifestyle = model.profile.lifestyle
            guard lifestyle != initialLifestyle else { return }
            Task { await notificationManager.updateSleepAccountability(for: lifestyle) }
        }
        .sheet(isPresented: $showingNotifications) {
            NotificationSettingsView(notificationManager: notificationManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: Goals

    private var goalsSection: some View {
        SettingsSection(
            title: "What you want to improve",
            footer: "Scans, tips and your routine lean toward the areas switched on."
        ) {
            ForEach(AnalysisGoal.allCases) { goal in
                SettingsToggleRow(
                    title: goal.title,
                    subtitle: goal.subtitle,
                    symbol: goal.symbol,
                    isOn: Binding(
                        get: { model.analysisGoals.contains(goal) },
                        set: { isOn in
                            var goals = Set(model.analysisGoals)
                            if isOn { goals.insert(goal) } else { goals.remove(goal) }
                            model.analysisGoals = AnalysisGoal.allCases.filter(goals.contains)
                        }
                    )
                )
                .accessibilityIdentifier("preferences-goal-\(goal.rawValue)")
            }
        }
    }

    // MARK: Routine style

    private var focusSection: some View {
        SettingsSection(title: "Routine focus") {
            ForEach(FocusTrack.allCases) { track in
                SettingsChoiceRow(
                    title: track.title,
                    subtitle: track.subtitle,
                    symbol: track.symbol,
                    isSelected: model.profile.focusTrack == track,
                    action: { model.profile.focusTrack = track }
                )
                .accessibilityIdentifier("preferences-focus-\(track.rawValue)")
            }
        }
    }

    private var anchorsSection: some View {
        SettingsSection(
            title: "Habit anchors",
            footer: "Keep at least one on. These shape the small habits in your daily routine."
        ) {
            ForEach(HabitAnchor.allCases) { anchor in
                SettingsToggleRow(
                    title: anchor.title,
                    subtitle: anchor.detail,
                    symbol: anchor.symbol,
                    tint: RoutineAccent.mint.tint,
                    isOn: Binding(
                        get: { model.profile.anchors.contains(anchor) },
                        set: { isOn in
                            var anchors = model.profile.anchors
                            if isOn {
                                guard !anchors.contains(anchor) else { return }
                                anchors.append(anchor)
                            } else {
                                guard anchors.count > 1 else { return }
                                anchors.removeAll { $0 == anchor }
                            }
                            model.profile.anchors = anchors
                        }
                    )
                )
                .accessibilityIdentifier("preferences-anchor-\(anchor.rawValue)")
            }
        }
    }

    private var intentionSection: some View {
        SettingsSection(title: "Your climb statement") {
            TextField(
                "Why you're doing this",
                text: Binding(
                    get: { model.profile.intention },
                    set: { model.profile.intention = $0 }
                ),
                axis: .vertical
            )
            .lineLimit(2...4)
            .font(.system(size: 15, weight: .medium, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.vertical, 13)
            .aiscendReplayMask()
            .accessibilityIdentifier("preferences-intention")
        }
    }

    // MARK: Schedule

    private var scheduleSection: some View {
        SettingsSection(
            title: "Daily schedule",
            footer: "Reminders and routine timing follow these times."
        ) {
            timeRow("Wake up", symbol: "sunrise.fill", tint: RoutineAccent.dawn.tint,
                    hour: \.wakeUpHour, minute: \.wakeUpMinute, fallback: (7, 0))
            timeRow("Bedtime", symbol: "moon.zzz.fill", tint: RoutineAccent.sky.tint,
                    hour: \.bedTimeHour, minute: \.bedTimeMinute, fallback: (23, 0))
            timeRow("Work / school starts", symbol: "briefcase.fill", tint: AIscendTheme.Colors.accentGlow,
                    hour: \.workSchoolStartHour, minute: \.workSchoolStartMinute, fallback: (9, 0))
            timeRow("Work / school ends", symbol: "figure.walk.departure", tint: AIscendTheme.Colors.accentGlow,
                    hour: \.workSchoolEndHour, minute: \.workSchoolEndMinute, fallback: (17, 0))

            VStack(alignment: .leading, spacing: 0) {
                SettingsValueRow(
                    title: "Active days",
                    subtitle: model.profile.lifestyle.activeDaysLabel,
                    symbol: "calendar",
                    tint: RoutineAccent.mint.tint
                ) { EmptyView() }

                SettingsChipRow(
                    options: RoutineWeekday.allCases,
                    label: { $0.shortTitle },
                    isSelected: { model.profile.lifestyle.activeDays.contains($0) },
                    onTap: { day in
                        var schedule = model.profile.lifestyle
                        if schedule.activeDays.contains(day) {
                            guard schedule.activeDays.count > 1 else { return }
                            schedule.activeDays.remove(day)
                        } else {
                            schedule.activeDays.insert(day)
                        }
                        model.profile.applySchedule(schedule)
                    }
                )
                .padding(.top, -6)
            }
            .accessibilityIdentifier("preferences-active-days")
        }
    }

    private func timeRow(
        _ title: String,
        symbol: String,
        tint: Color,
        hour: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        minute: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        fallback: (Int, Int)
    ) -> some View {
        SettingsValueRow(title: title, symbol: symbol, tint: tint) {
            DatePicker(
                title,
                selection: Binding(
                    get: {
                        let schedule = model.profile.lifestyle
                        return Calendar.current.date(
                            bySettingHour: schedule[keyPath: hour] ?? fallback.0,
                            minute: schedule[keyPath: minute] ?? fallback.1,
                            second: 0,
                            of: .now
                        ) ?? .now
                    },
                    set: { date in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                        var schedule = model.profile.lifestyle
                        schedule[keyPath: hour] = parts.hour
                        schedule[keyPath: minute] = parts.minute
                        model.profile.applySchedule(schedule)
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .tint(AIscendTheme.Colors.accentGlow)
        }
    }

    private var lifestyleSection: some View {
        SettingsSection(title: "Your day") {
            ForEach(RoutineDayActivity.allCases) { activity in
                SettingsChoiceRow(
                    title: activity.title,
                    subtitle: activity.detail,
                    symbol: activity.symbol,
                    isSelected: model.profile.lifestyle.dayActivity == activity,
                    action: { updateLifestyle { $0.dayActivity = activity } }
                )
            }

            VStack(alignment: .leading, spacing: 0) {
                SettingsValueRow(title: "Workout timing", symbol: "dumbbell.fill", tint: RoutineAccent.dawn.tint) { EmptyView() }
                SettingsChipRow(
                    options: RoutineWorkoutPreference.allCases,
                    label: \.title,
                    isSelected: { model.profile.lifestyle.workoutPreference == $0 },
                    onTap: { choice in updateLifestyle { $0.workoutPreference = choice } }
                )
                .padding(.top, -6)
            }

            VStack(alignment: .leading, spacing: 0) {
                SettingsValueRow(title: "Meal timing", symbol: "fork.knife", tint: RoutineAccent.mint.tint) { EmptyView() }
                SettingsChipRow(
                    options: RoutineMealTimingPreference.allCases,
                    label: \.title,
                    isSelected: { model.profile.lifestyle.mealTimingPreference == $0 },
                    onTap: { choice in updateLifestyle { $0.mealTimingPreference = choice } }
                )
                .padding(.top, -6)
            }
        }
    }

    private func updateLifestyle(_ change: (inout RoutineLifestyleProfile) -> Void) {
        var schedule = model.profile.lifestyle
        change(&schedule)
        model.profile.applySchedule(schedule)
    }

    // MARK: Body

    private var bodySection: some View {
        SettingsSection(
            title: "Body",
            footer: "Used to size your daily water and electrolyte targets."
        ) {
            VStack(alignment: .leading, spacing: 0) {
                SettingsValueRow(title: "Units", symbol: "ruler.fill", tint: RoutineAccent.sky.tint) { EmptyView() }
                SettingsChipRow(
                    options: [false, true],
                    label: { $0 ? "Metric" : "Imperial" },
                    isSelected: { usesMetric == $0 },
                    onTap: { usesMetric = $0 }
                )
                .padding(.top, -6)
            }

            SettingsValueRow(title: "Height", subtitle: heightLabel, symbol: "figure.stand", tint: RoutineAccent.sky.tint) {
                Stepper(
                    "Height",
                    onIncrement: { adjustHeight(by: 1) },
                    onDecrement: { adjustHeight(by: -1) }
                )
                .labelsHidden()
            }
            .accessibilityIdentifier("preferences-height")

            SettingsValueRow(title: "Weight", subtitle: weightLabel, symbol: "scalemass.fill", tint: RoutineAccent.sky.tint) {
                Stepper(
                    "Weight",
                    onIncrement: { adjustWeight(by: 1) },
                    onDecrement: { adjustWeight(by: -1) }
                )
                .labelsHidden()
            }
            .accessibilityIdentifier("preferences-weight")
        }
    }

    private static let heightRange = 120.0...230.0
    private static let weightRange = 35.0...250.0
    private static let centimetresPerInch = 2.54
    private static let kilogramsPerPound = 0.453_592_37

    private var heightLabel: String {
        guard let cm = model.profile.heightCm else { return "Not set" }
        if usesMetric { return "\(Int(cm.rounded())) cm" }
        let totalInches = Int((cm / Self.centimetresPerInch).rounded())
        return "\(totalInches / 12) ft \(totalInches % 12) in"
    }

    private var weightLabel: String {
        guard let kg = model.profile.weightKg else { return "Not set" }
        return usesMetric
            ? "\(Int(kg.rounded())) kg"
            : "\(Int((kg / Self.kilogramsPerPound).rounded())) lb"
    }

    /// One step is 1 cm or 1 inch, depending on units.
    private func adjustHeight(by steps: Int) {
        let current = model.profile.heightCm ?? 175
        let step = usesMetric ? 1 : Self.centimetresPerInch
        let next = min(max(current + Double(steps) * step, Self.heightRange.lowerBound), Self.heightRange.upperBound)
        model.profile.heightCm = next
    }

    /// One step is 1 kg or 1 lb, depending on units.
    private func adjustWeight(by steps: Int) {
        let current = model.profile.weightKg ?? 75
        let step = usesMetric ? 1 : Self.kilogramsPerPound
        let next = min(max(current + Double(steps) * step, Self.weightRange.lowerBound), Self.weightRange.upperBound)
        model.profile.weightKg = next
    }

    // MARK: App

    private var experienceSection: some View {
        SettingsSection(title: "App") {
            SettingsToggleRow(
                title: "App sounds",
                subtitle: "Soft tones for taps, reveals, timers and wins. Follows your silent switch.",
                symbol: "speaker.wave.2.fill",
                isOn: Binding(
                    get: { appSoundsEnabled },
                    set: { enabled in
                        appSoundsEnabled = enabled
                        if enabled {
                            AIscendSound.prepare()
                            AIscendSound.success.play()
                        }
                    }
                )
            )
            .accessibilityIdentifier("preferences-app-sounds")

            SettingsToggleRow(
                title: "Cendi’s tips and reactions",
                subtitle: "Pop-ups, the daily question and speech bubbles. Off keeps Cendi quiet; everything else works the same.",
                symbol: "bubble.left.and.text.bubble.right.fill",
                isOn: $cendiChatterEnabled
            )
            .accessibilityIdentifier("preferences-cendi-chatter")

            SettingsToggleRow(
                title: "Cendi’s voice",
                subtitle: "The little hum while Cendi’s lines type. Off keeps his words, silently.",
                symbol: "waveform",
                isOn: Binding(get: { !cendiVoiceMuted }, set: { cendiVoiceMuted = !$0 })
            )
            .accessibilityIdentifier("preferences-cendi-voice")

            Button {
                showingNotifications = true
            } label: {
                SettingsValueRow(
                    title: "Notifications",
                    subtitle: "\(notificationManager.preferences.enabledCount) reminder types on",
                    symbol: "bell.badge.fill",
                    tint: RoutineAccent.dawn.tint
                ) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("preferences-notifications")
        }
    }
}
