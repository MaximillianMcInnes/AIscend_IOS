//
//  FacialTrainingView.swift
//  AIscend
//
//  Created by Codex on 5/10/26.
//

import SwiftUI

struct FacialTrainingView: View {
    @ObservedObject var store: FacialTrainingStore
    @ObservedObject var notificationManager: NotificationManager
    let onDismiss: () -> Void

    @State private var activeRoutine: FacialRoutine?
    @State private var showingPlan = false
    @State private var selectedExercise: FacialTrainingExerciseSelection?
    @State private var section: Section = .today
    @State private var category: FacialExerciseCategory?
    @State private var profile: UserTrainingGoals = {
        var profile = UserTrainingGoals.empty
        profile.gender = .preferNotToSay
        profile.bodyFatEstimate = .unsure
        return profile
    }()
    @State private var setupPage = 0

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private enum Section: String, CaseIterable {
        case today = "Today"
        case library = "Exercises"
        case progress = "Progress"

        var symbol: String {
            switch self {
            case .today: "play.circle"
            case .library: "square.grid.2x2"
            case .progress: "chart.bar.xaxis"
            }
        }
    }

    /// DEBUG `--facial-guide-gallery`: every form guide on one screen, for checking them.
    private static var showsGuideGallery: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--facial-guide-gallery")
        #else
        false
        #endif
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            if Self.showsGuideGallery {
                #if DEBUG
                FacialTrainingGuideGallery()
                #endif
            } else {
                switch section {
                case .today:
                    if let routine = store.todayRoutine {
                        dashboard(for: routine)
                    } else {
                        FacialTrainingOnboardingView(store: store, profile: $profile, page: $setupPage)
                    }
                case .library:
                    library
                case .progress:
                    progress
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                topBar
                if !Self.showsGuideGallery {
                    sectionPicker
                }
            }
            .frame(maxWidth: 600)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .frame(maxWidth: .infinity)
            .padding(.bottom, AIscendTheme.Spacing.small)
            .background(AIscendTheme.Colors.appBackground)
        }
        .sheet(isPresented: $showingPlan) {
            FacialTrainingPlanView(store: store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $selectedExercise) { selection in
            NavigationStack {
                FacialTrainingExerciseDetail(selection: selection)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { selectedExercise = nil }
                                .tint(AIscendTheme.Colors.textPrimary)
                        }
                    }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $activeRoutine) { routine in
            FacialTrainingSessionView(routine: routine, store: store)
        }
        .task(id: notificationManager.preferences.notificationsEnabled) {
            await store.refreshReminder(appNotificationsEnabled: notificationManager.preferences.notificationsEnabled)
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Text("Facial training")
                .font(.title2.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            AIscendTopBarButton(symbol: "xmark", highlighted: false, action: onDismiss)
                .accessibilityLabel("Close facial training")
        }
        .padding(.top, AIscendTheme.Spacing.xSmall)
    }

    private var sectionPicker: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))

        return layout {
            ForEach(Section.allCases, id: \.self) { option in
                Button {
                    section = option
                } label: {
                    Label(option.rawValue, systemImage: option.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(section == option ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            section == option ? AIscendTheme.Colors.surfaceInteractive : Color.clear,
                            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.small)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(section == option ? .isSelected : [])
            }
        }
        .padding(4)
        .background(AIscendTheme.Colors.surfaceMuted, in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium))
    }

    private func dashboard(for routine: FacialRoutine) -> some View {
        sectionScroll {
            todayHero(routine)
            planButton
            agenda(for: routine)
            safetyPanel
        }
    }

    private func todayHero(_ routine: FacialRoutine) -> some View {
        let resume = store.resumePoint(for: routine)
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("WEEK \(routine.weekIndex)  /  DAY \(routine.dayIndex + 1)")
                .font(.caption.weight(.semibold).monospaced())
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityLabel("Week \(routine.weekIndex), day \(routine.dayIndex + 1)")

            Text(routine.title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(routine.focus)
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let resume {
                Label(
                    resume.needsReview == true
                        ? "Ready to review"
                        : "Paused at exercise \(resume.index + 1) of \(routine.prescriptions.count)",
                    systemImage: resume.needsReview == true ? "list.bullet.clipboard" : "pause.circle"
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            } else if store.hasCompletedToday {
                Label("Completed today", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIscendTheme.Colors.success)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    routineFacts(routine)
                }
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    routineFacts(routine)
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                activeRoutine = routine
            } label: {
                AIscendButtonLabel(
                    title: resume != nil ? "Resume session" : store.hasCompletedToday ? "Repeat session" : "Start session",
                    leadingSymbol: "play.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(routine.prescriptions.isEmpty)
            .accessibilityIdentifier("facial-training-start")
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                FacialTrainingLuxuryPanel()

                Image(systemName: "viewfinder")
                    .font(.system(size: 110, weight: .ultraLight))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.13))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 26, y: -18)
                    .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge))
        }
    }

    @ViewBuilder
    private func routineFacts(_ routine: FacialRoutine) -> some View {
        Label("\(routine.estimatedMinutes) min", systemImage: "clock")
            .fixedSize(horizontal: true, vertical: false)
        Label("\(routine.prescriptions.count) exercises", systemImage: "list.bullet")
            .fixedSize(horizontal: true, vertical: false)
    }

    private func agenda(for routine: FacialRoutine) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            FacialTrainingSectionTitle("Session lineup")

            if routine.prescriptions.isEmpty {
                Text("There are no exercises in this session.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(routine.prescriptions) { prescription in
                        let selection = FacialTrainingExerciseSelection(prescription)
                        Button {
                            selectedExercise = selection
                        } label: {
                            FacialTrainingExerciseRow(selection: selection)
                        }
                        .buttonStyle(.plain)

                        if prescription.id != routine.prescriptions.last?.id {
                            Divider().overlay(AIscendTheme.Colors.borderSubtle)
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .aiscendPanel(.standard)
            }
        }
    }

    private var planButton: some View {
        Button {
            showingPlan = true
        } label: {
            AIscendButtonLabel(title: "View 6-week plan", leadingSymbol: "calendar")
        }
        .buttonStyle(AIscendButtonStyle(variant: .secondary))
    }

    private var library: some View {
        sectionScroll {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                FacialTrainingSectionTitle("Exercise library")
                Text("Open an exercise to see its form, steps and equipment.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }

            Menu {
                Picker("Filter exercises", selection: $category) {
                    Text("All exercises").tag(FacialExerciseCategory?.none)
                    ForEach(FacialExerciseCategory.allCases) { category in
                        Text(category.title).tag(Optional(category))
                    }
                }
            } label: {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Label(category?.title ?? "All exercises", systemImage: "line.3.horizontal.decrease")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
                .aiscendPanel(.standard)
            }
            .accessibilityLabel("Filter exercises")
            .accessibilityValue(category?.title ?? "All exercises")

            ForEach(FacialExerciseCategory.allCases.filter { category == nil || $0 == category }) { category in
                exerciseGroup(category)
            }

            safetyPanel
        }
    }

    private func exerciseGroup(_ category: FacialExerciseCategory) -> some View {
        let exercises = FacialTrainingExerciseLibrary.all.filter { $0.category == category }
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            FacialTrainingSectionTitle(category.title)

            VStack(spacing: 0) {
                ForEach(exercises) { exercise in
                    let selection = FacialTrainingExerciseSelection(exercise)
                    Button {
                        selectedExercise = selection
                    } label: {
                        FacialTrainingExerciseRow(selection: selection)
                    }
                    .buttonStyle(.plain)

                    if exercise.id != exercises.last?.id {
                        Divider().overlay(AIscendTheme.Colors.borderSubtle)
                    }
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .aiscendPanel(.standard)
        }
    }

    private var progress: some View {
        sectionScroll {
            FacialTrainingSectionTitle("Your progress")

            if store.hasGeneratedPlan {
                FacialTrainingWeekStrip(store: store)
                planButton

                if let latest = store.progress.max(by: { $0.date < $1.date }) {
                    let readiness = Int(min(max(latest.readinessScore, 0), 1) * 100)
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        FacialTrainingSectionTitle("Last session")
                        Text(latest.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text("\(latest.completedExerciseIDs.count) exercises  ·  \(FacialTrainingFormat.time(max(0, latest.durationSeconds)))")
                            .font(.subheadline)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        Label("Readiness \(readiness)%", systemImage: "gauge.with.dots.needle.50percent")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.large)
                    .aiscendPanel(.standard)
                }
                FacialTrainingReminderPanel(store: store, notificationManager: notificationManager)
            } else {
                Text("Build a plan to see your training days and set a reminder.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Button {
                    section = .today
                } label: {
                    AIscendButtonLabel(title: "Build your plan", leadingSymbol: "calendar.badge.plus")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }

            Label(
                store.isSignedIn ? "Saved for your account" : "Saved on this iPhone",
                systemImage: store.isSignedIn ? "person.crop.circle" : "iphone"
            )
            .font(.footnote)
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
    }

    private func sectionScroll<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large, content: content)
                .frame(maxWidth: 600)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xSmall)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
                .frame(maxWidth: .infinity)
        }
        .aiscendPausesAnimationsWhileScrolling()
    }

    private var safetyPanel: some View {
        Label {
            Text("Stop any exercise that causes pain, dizziness, headaches or numbness. Skip loaded neck and chewing exercises if you have jaw, dental or neck symptoms.")
                .font(.footnote)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.shield")
                .foregroundStyle(AIscendTheme.Colors.warning)
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aiscendPanel(.muted)
    }
}

private struct FacialTrainingSectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.title3.weight(.bold))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The current plan week as real dates: done days, today, recovery days. A day without a
/// session is just left plain; gaps aren't marked as failures.
struct FacialTrainingWeekStrip: View {
    @ObservedObject var store: FacialTrainingStore

    private let calendar = Calendar.current

    var body: some View {
        let progress = store.planProgress
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week \(store.currentWeek?.weekIndex ?? 1) of 6")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    Text(store.currentWeek?.phase ?? "Calibration")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                Spacer(minLength: 0)
                if store.currentStreak > 0 {
                    Label("\(store.currentStreak)-day streak", systemImage: "flame.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(RoutineAccent.dawn.tint)
                }
            }

            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(days, id: \.self) { day in
                    dayCell(day)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                SwiftUI.ProgressView(value: Double(progress.done), total: Double(max(progress.target, 1)))
                    .tint(AIscendTheme.Colors.accentGlow)
                Text("\(progress.done) of \(progress.target) plan sessions done")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .monospacedDigit()
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var days: [Date] {
        guard let start = store.planWeekStart() else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private func dayCell(_ day: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let done = store.didTrain(on: day)
        let isFuture = day > .now && !isToday
        let recovery = store.routine(on: day).map { $0.dayType == .recovery || $0.dayType == .deload } ?? false
        let symbol = done ? "checkmark" : (recovery ? "leaf.fill" : nil)

        return VStack(spacing: 6) {
            Text(day.formatted(.dateTime.weekday(.narrow)))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            ZStack {
                Circle()
                    .fill(done ? AnyShapeStyle(RoutineAccent.sky.gradient) : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(isFuture ? 0.35 : 0.7)))
                if isToday && !done {
                    Circle().stroke(AIscendTheme.Colors.accentGlow, lineWidth: 2)
                }
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(done ? AIscendTheme.Colors.textPrimary : RoutineAccent.mint.tint.opacity(isFuture ? 0.6 : 0.9))
                } else {
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(isFuture ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 34)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dayLabel(day, done: done, recovery: recovery, isToday: isToday))
    }

    private func dayLabel(_ day: Date, done: Bool, recovery: Bool, isToday: Bool) -> String {
        var parts = [day.formatted(.dateTime.weekday(.wide).day().month(.wide))]
        if isToday { parts.append("today") }
        if done { parts.append("session done") } else if recovery { parts.append("lighter recovery day") }
        return parts.joined(separator: ", ")
    }
}

/// Opt-in daily reminder at a chosen time. Says "Scheduled" only once iOS confirms it.
struct FacialTrainingReminderPanel: View {
    @ObservedObject var store: FacialTrainingStore
    @ObservedObject var notificationManager: NotificationManager

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Toggle(isOn: Binding(get: { store.reminder.enabled }, set: setEnabled)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily reminder")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    Text("One nudge at a time you pick. Skipped on days you've already trained.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(AIscendTheme.Colors.accentGlow)

            if store.reminder.enabled {
                DatePicker("Time", selection: Binding(get: { time }, set: setTime), displayedComponents: .hourAndMinute)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                statusLine
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var time: Date {
        Calendar.current.date(bySettingHour: store.reminder.minutesOfDay / 60, minute: store.reminder.minutesOfDay % 60, second: 0, of: .now) ?? .now
    }

    @ViewBuilder
    private var statusLine: some View {
        switch store.reminderStatus {
        case nil:
            status("Checking with iOS…", symbol: "hourglass", tint: AIscendTheme.Colors.textMuted)
        case .scheduled(_, let next):
            status(next.map { "Scheduled. Next one \($0.formatted(.relative(presentation: .named)))." } ?? "Scheduled.", symbol: "checkmark.circle.fill", tint: RoutineAccent.mint.tint)
        case .off:
            EmptyView()
        case .blockedInSettings:
            status("Notifications are off for AIscend in iOS Settings, so this won’t arrive.", symbol: "bell.slash.fill", tint: AIscendTheme.Colors.warning)
        case .offInApp:
            status("All AIscend notifications are switched off in More › Notifications, so this won’t arrive.", symbol: "bell.slash.fill", tint: AIscendTheme.Colors.warning)
        case .notConfirmed:
            status("iOS didn’t confirm the reminder. Try switching it off and on again.", symbol: "exclamationmark.triangle.fill", tint: AIscendTheme.Colors.warning)
        }
    }

    private func status(_ text: String, symbol: String, tint: Color) -> some View {
        Label {
            Text(text).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
    }

    private func setEnabled(_ enabled: Bool) {
        var settings = store.reminder
        settings.enabled = enabled
        Task {
            if enabled { _ = await notificationManager.requestPermission() }
            await store.setReminder(settings, appNotificationsEnabled: notificationManager.preferences.notificationsEnabled)
            AnalyticsManager.logEvent(enabled ? "facial_training_reminder_on" : "facial_training_reminder_off")
        }
    }

    private func setTime(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        var settings = store.reminder
        settings.minutesOfDay = (parts.hour ?? 18) * 60 + (parts.minute ?? 0)
        Task { await store.setReminder(settings, appNotificationsEnabled: notificationManager.preferences.notificationsEnabled) }
    }
}

struct FacialTrainingRoutineCard: View {
    @ObservedObject var store: FacialTrainingStore
    let onOpen: () -> Void

    var body: some View {
        let routine = store.todayRoutine

        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Label("Facial training", systemImage: "face.smiling")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text(routine?.title ?? "Build a 6-week plan")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(routine.map { "\($0.estimatedMinutes) min  ·  \($0.prescriptions.count) exercises" }
                     ?? "Guided jaw, neck, posture and recovery exercises.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)

                Label("Open facial training", systemImage: "arrow.right.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .multilineTextAlignment(.leading)
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FacialTrainingLuxuryPanel())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

private struct FacialTrainingExerciseSelection: Identifiable {
    let exercise: FacialExercise
    let prescription: FacialExercisePrescription?

    var id: String { prescription?.id.uuidString ?? exercise.id }
    var dose: String { prescription?.doseLabel ?? exercise.durationLabel }

    init(_ exercise: FacialExercise) {
        self.exercise = exercise
        prescription = nil
    }

    init(_ prescription: FacialExercisePrescription) {
        exercise = prescription.exercise
        self.prescription = prescription
    }
}

private struct FacialTrainingExerciseRow: View {
    let selection: FacialTrainingExerciseSelection

    private var exercise: FacialExercise { selection.exercise }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: exercise.animation.accent, size: 38)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(selection.dose)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AIscendTheme.Spacing.xSmall)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch exercise.category {
        case .neck: "figure.strengthtraining.traditional"
        case .jawHyoid: "face.smiling.inverse"
        case .posture: "figure.stand"
        case .recovery: "wind"
        }
    }
}

private struct FacialTrainingExerciseDetail: View {
    let selection: FacialTrainingExerciseSelection

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var playsPreview = false

    private var exercise: FacialExercise { selection.exercise }

    private var equipment: String {
        let items = exercise.equipment.filter { $0 != .none }.map(\.title)
        if items.isEmpty { return "No equipment needed" }
        if exercise.equipment.contains(.none) {
            return "Optional: \(items.formatted(.list(type: .or)))"
        }
        return items.formatted(.list(type: .or))
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(exercise.category.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(exercise.animation.accent.tint)

                        Text(exercise.name)
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .accessibilityAddTraits(.isHeader)

                        Text(exercise.muscleFocus)
                            .font(.subheadline)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        ExerciseAnimationView(
                            animation: exercise.animation,
                            progress: 0,
                            rhythm: .rhythm(
                                for: exercise.animation.pattern,
                                durationSeconds: selection.prescription?.durationSeconds ?? exercise.baseDurationSeconds
                            ),
                            playsPreview: playsPreview
                        )

                        if !reduceMotion {
                            Button {
                                playsPreview.toggle()
                            } label: {
                                AIscendButtonLabel(
                                    title: playsPreview ? "Stop preview" : "Play form preview",
                                    leadingSymbol: playsPreview ? "stop.fill" : "play.fill"
                                )
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        detailLine(
                            "Exercise",
                            value: selection.dose,
                            symbol: "timer"
                        )
                        if let prescription = selection.prescription, prescription.restSeconds > 0 {
                            detailLine("Rest", value: "\(prescription.restSeconds) sec", symbol: "pause.circle")
                        }
                        detailLine("Equipment", value: equipment, symbol: "dumbbell")
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        FacialTrainingSectionTitle("How to do it")

                        ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { step, instruction in
                            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                                Text("\(step + 1).")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(exercise.animation.accent.tint)
                                Text(instruction)
                                    .font(.body)
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        detailLine("Breathing", value: exercise.breathingCue, symbol: "wind")
                        detailLine("Safety", value: exercise.safetyCue, symbol: "exclamationmark.shield")
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(AIscendTheme.Spacing.screenInset)
                .frame(maxWidth: .infinity)
            }
            .aiscendPausesAnimationsWhileScrolling()
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { playsPreview = false }
        }
        .onChange(of: reduceMotion) { _, isEnabled in
            if isEnabled { playsPreview = false }
        }
    }

    private func detailLine(_ title: String, value: String, symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(exercise.animation.accent.tint)
        }
        .accessibilityElement(children: .combine)
    }
}

struct FacialTrainingLuxuryPanel: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge)
        shape
            .fill(
                LinearGradient(
                    colors: [AIscendTheme.Colors.tertiaryBackground, AIscendTheme.Colors.secondaryBackground],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
            )
            .overlay {
                shape.strokeBorder(AIscendTheme.Colors.accentGlow.opacity(0.22), lineWidth: 1)
            }
    }
}

private struct FacialTrainingOnboardingView: View {
    @ObservedObject var store: FacialTrainingStore

    @Binding var profile: UserTrainingGoals
    @Binding var page: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        TabView(selection: $page) {
            onboardingPageScroll(step: 0) {
                basicsPage
            }
            .tag(0)

            onboardingPageScroll(step: 1) {
                goalsPage
            }
            .tag(1)

            onboardingPageScroll(step: 2) {
                equipmentPage
            }
            .tag(2)

            onboardingPageScroll(step: 3) {
                reviewPage
            }
            .tag(3)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            onboardingCTA
        }
    }

    private func onboardingHeader(step: Int) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            SwiftUI.ProgressView(value: Double(step + 1), total: 4)
                .tint(AIscendTheme.Colors.accentGlow)
                .accessibilityLabel("Plan setup")
                .accessibilityValue("Step \(step + 1) of 4")

            Text(setupTitle(for: step))
                .font(.title.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(setupSubtitle(for: step))
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func setupTitle(for step: Int) -> String {
        switch step {
        case 0: "Build your plan"
        case 1: "Choose your focus"
        case 2: "Set your starting level"
        default: "Review your plan"
        }
    }

    private func setupSubtitle(for step: Int) -> String {
        switch step {
        case 0: "Tell us how much time you have and what feels comfortable today."
        case 1: "Choose the areas you want your routine to cover."
        case 2: "We’ll match exercises to your experience and the equipment you have."
        default: "Check your preferences before creating your six-week plan."
        }
    }

    @ViewBuilder
    private func onboardingPageScroll<Content: View>(
        step: Int,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                onboardingHeader(step: step)
                content()
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(AIscendTheme.Spacing.screenInset)
            .frame(maxWidth: .infinity)
        }
    }

    private var onboardingCTA: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: AIscendTheme.Spacing.small))
            : AnyLayout(HStackLayout(spacing: AIscendTheme.Spacing.small))

        return layout {
            Button {
                withAnimation(reduceMotion ? nil : AIscendTheme.Motion.reveal) {
                    page = max(page - 1, 0)
                }
            } label: {
                AIscendButtonLabel(title: "Back", leadingSymbol: "chevron.left")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .opacity(page == 0 ? 0.45 : 1)
            .disabled(page == 0)

            Button {
                if page < 3 {
                    withAnimation(reduceMotion ? nil : AIscendTheme.Motion.reveal) {
                        page += 1
                    }
                } else {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    store.generateInitialPlan(profile: profile)
                }
            } label: {
                AIscendButtonLabel(title: page == 3 ? "Create plan" : "Continue", trailingSymbol: page == 3 ? "sparkles" : "chevron.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.appBackground.opacity(0.04),
                    AIscendTheme.Colors.appBackground.opacity(0.86)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
    }

    private var optionColumns: [GridItem] {
        Array(repeating: GridItem(.flexible()), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    private var basicsPage: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            FacialTrainingOptionSection(title: "Gender") {
                optionGrid(FacialTrainingGender.allCases, selection: $profile.gender, title: \.title)
            }

            FacialTrainingStepper(title: "Age", value: $profile.age, range: 13...85, suffix: "years")
            FacialTrainingStepper(title: "Daily time", value: $profile.availableDailyMinutes, range: 10...15, suffix: "minutes")

            FacialTrainingOptionSection(title: "Body fat estimate (optional)") {
                bodyFatGrid
            }

            FacialTrainingOptionSection(title: "Current capacity") {
                VStack(spacing: AIscendTheme.Spacing.small) {
                    capacityPicker(title: "Neck strength", selection: $profile.neckStrengthLevel)
                    capacityPicker(title: "Posture control", selection: $profile.postureLevel)
                }
            }
        }
    }

    private var goalsPage: some View {
        FacialTrainingOptionSection(title: "Facial goals") {
            LazyVGrid(columns: optionColumns, spacing: AIscendTheme.Spacing.small) {
                ForEach(FacialTrainingGoal.allCases) { goal in
                    FacialTrainingSelectionChip(
                        title: goal.title,
                        isSelected: profile.goals.contains(goal),
                        action: {
                            toggle(goal, in: &profile.goals)
                        }
                    )
                }
            }
        }
    }

    private var equipmentPage: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            FacialTrainingOptionSection(title: "Equipment access") {
                LazyVGrid(columns: optionColumns, spacing: AIscendTheme.Spacing.small) {
                    ForEach(FacialTrainingEquipment.allCases) { item in
                        FacialTrainingSelectionChip(
                            title: item.title,
                            isSelected: profile.equipment.contains(item),
                            action: {
                                toggleEquipment(item)
                            }
                        )
                    }
                }
            }

            FacialTrainingOptionSection(title: "Training experience") {
                optionGrid(FacialTrainingExperience.allCases, selection: $profile.experience, title: \.title)
            }
        }
    }

    private var reviewPage: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            FacialTrainingReviewRow(title: "Difficulty tier", value: profile.experience == .advanced ? "Advanced" : profile.experience == .trained ? "Performance" : "Foundation")
            FacialTrainingReviewRow(title: "Primary goals", value: profile.goals.prefix(3).map(\.shortTitle).joined(separator: " / "))
            FacialTrainingReviewRow(title: "Session cap", value: "\(profile.availableDailyMinutes) minutes")
            FacialTrainingReviewRow(title: "Neck strength", value: profile.neckStrengthLevel.title)
            FacialTrainingReviewRow(title: "Posture control", value: profile.postureLevel.title)
            FacialTrainingReviewRow(title: "Recovery", value: "2 deload days weekly")
            FacialTrainingReviewRow(title: "Progression", value: "Adjusted using your session check-ins")
        }
        .padding(AIscendTheme.Spacing.large)
        .background(FacialTrainingLuxuryPanel())
    }

    private var bodyFatGrid: some View {
        LazyVGrid(columns: optionColumns, spacing: AIscendTheme.Spacing.small) {
            ForEach(FacialBodyFatEstimate.allCases) { option in
                FacialTrainingSelectionChip(
                    title: option.title,
                    isSelected: profile.bodyFatEstimate == option,
                    action: { profile.bodyFatEstimate = option }
                )
            }
        }
    }

    private func optionGrid<T: Identifiable & Equatable>(
        _ options: [T],
        selection: Binding<T>,
        title: KeyPath<T, String>
    ) -> some View {
        LazyVGrid(columns: optionColumns, spacing: AIscendTheme.Spacing.small) {
            ForEach(options) { option in
                FacialTrainingSelectionChip(
                    title: option[keyPath: title],
                    isSelected: selection.wrappedValue == option,
                    action: { selection.wrappedValue = option }
                )
            }
        }
    }

    private func capacityPicker(title: String, selection: Binding<FacialTrainingCapacityLevel>) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            optionGrid(FacialTrainingCapacityLevel.allCases, selection: selection, title: \.title)
        }
    }

    private func toggle<T: Equatable>(_ value: T, in array: inout [T]) {
        if array.contains(value) {
            array.removeAll { $0 == value }
        } else {
            array.append(value)
        }
    }

    private func toggleEquipment(_ item: FacialTrainingEquipment) {
        if item == .none {
            profile.equipment = [.none]
            return
        }

        profile.equipment.removeAll { $0 == .none }
        toggle(item, in: &profile.equipment)
        if profile.equipment.isEmpty {
            profile.equipment = [.none]
        }
    }
}

private struct FacialTrainingOptionSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }
}

private struct FacialTrainingSelectionChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, AIscendTheme.Spacing.small)
                .padding(.vertical, AIscendTheme.Spacing.xSmall)
                .background(
                    isSelected ? AIscendTheme.Colors.surfaceInteractive : AIscendTheme.Colors.surfaceHighlight,
                    in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium)
                        .strokeBorder(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.borderSubtle)
                        .allowsHitTesting(false)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct FacialTrainingStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let suffix: String

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Text("\(value) \(suffix)")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
            }
            .layoutPriority(1)

            Spacer(minLength: 0)

            HStack(spacing: 0) {
                stepButton(symbol: "minus", isEnabled: value > range.lowerBound) {
                    value = max(value - 1, range.lowerBound)
                }

                Rectangle()
                    .fill(AIscendTheme.Colors.borderSubtle)
                    .frame(width: 1, height: 28)

                stepButton(symbol: "plus", isEnabled: value < range.upperBound) {
                    value = min(value + 1, range.upperBound)
                }
            }
            .background(
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
            .fixedSize()
        }
        .padding(.horizontal, AIscendTheme.Spacing.large)
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
    }

    private func stepButton(symbol: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isEnabled ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted.opacity(0.45))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(symbol == "minus" ? "Decrease \(title)" : "Increase \(title)")
    }
}

private struct FacialTrainingReviewRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Spacer(minLength: 16)
            Text(value.isEmpty ? "Adaptive" : value)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct FacialTrainingPlanView: View {
    @ObservedObject var store: FacialTrainingStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            planScroll {
                if let plan = store.plan {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(plan.difficultyTier.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        Text(plan.recoverySchedule)
                            .font(.body)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }

                    ForEach(plan.weeks) { week in
                        NavigationLink {
                            weekDetail(week)
                        } label: {
                            planLink(
                                title: week.title,
                                detail: week.phase,
                                isCurrent: week.weekIndex == store.currentWeek?.weekIndex
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("6-week plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .tint(AIscendTheme.Colors.textPrimary)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func weekDetail(_ week: TrainingWeek) -> some View {
        planScroll {
            FacialTrainingSectionTitle(week.phase)
            Text(week.improvementGoal)
                .font(.body)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)

            ForEach(week.routines) { routine in
                NavigationLink {
                    routineDetail(routine)
                } label: {
                    planLink(
                        title: "Day \(routine.dayIndex + 1) · \(routine.title)",
                        detail: "\(routine.estimatedMinutes) min  ·  \(routine.prescriptions.count) exercises"
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle(week.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func routineDetail(_ routine: FacialRoutine) -> some View {
        planScroll {
            FacialTrainingSectionTitle(routine.title)
            Text(routine.focus)
                .font(.body)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)

            VStack(spacing: 0) {
                ForEach(routine.prescriptions) { prescription in
                    let selection = FacialTrainingExerciseSelection(prescription)
                    NavigationLink {
                        FacialTrainingExerciseDetail(selection: selection)
                    } label: {
                        FacialTrainingExerciseRow(selection: selection)
                    }
                    .buttonStyle(.plain)

                    if prescription.id != routine.prescriptions.last?.id {
                        Divider().overlay(AIscendTheme.Colors.borderSubtle)
                    }
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .aiscendPanel(.standard)
        }
        .navigationTitle("Day \(routine.dayIndex + 1)")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func planLink(title: String, detail: String, isCurrent: Bool = false) -> some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                if isCurrent {
                    Text("Current week")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityHidden(true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func planScroll<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            AIscendBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium, content: content)
                    .frame(maxWidth: 600, alignment: .leading)
                    .padding(AIscendTheme.Spacing.screenInset)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
