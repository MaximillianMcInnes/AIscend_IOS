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
    @State private var showingOnboarding = false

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
            DashboardAmbientLayer()

            if Self.showsGuideGallery {
                #if DEBUG
                FacialTrainingGuideGallery()
                #endif
            } else if store.hasGeneratedPlan {
                trainingDashboard
            } else {
                FacialTrainingOnboardingView(store: store)
            }
        }
        .safeAreaInset(edge: .top) {
            topBar
        }
        .sheet(isPresented: $showingPlan) {
            FacialTrainingPlanView(store: store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $activeRoutine) { routine in
            FacialTrainingSessionView(routine: routine, store: store)
        }
        .task {
            await store.refreshReminder(appNotificationsEnabled: notificationManager.preferences.notificationsEnabled)
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            AIscendBadge(
                title: store.isSignedIn ? "Backed up to your account" : "Saved on this iPhone",
                symbol: store.isSignedIn ? "checkmark.icloud.fill" : "iphone",
                style: .neutral
            )
            Spacer(minLength: 0)
            AIscendTopBarButton(symbol: "xmark", highlighted: false, action: onDismiss)
                .accessibilityLabel("Close Facial Training")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.xSmall)
        .background(.ultraThinMaterial.opacity(0.18))
    }

    private var trainingDashboard: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                header
                if let routine = store.todayRoutine {
                    todayHero(routine)
                    FacialTrainingWeekStrip(store: store)
                    planActions(routine)
                    exerciseStack(routine)
                    FacialTrainingReminderPanel(store: store, notificationManager: notificationManager)
                }
                safetyPanel
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.xxLarge)
        }
        .contentMargins(.top, AIscendTheme.Spacing.large, for: .scrollContent)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(title: "Structured facial performance", symbol: "scope", style: .accent)

            Text("Facial Training")
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Text("Six weeks of jaw, hyoid, neck, posture, breathing, and recovery work built like a performance protocol.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func todayHero(_ routine: FacialRoutine) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.large) {
                    todayCopy(routine)
                    Spacer(minLength: 0)
                    FacialTrainingProgressDial(progress: store.completionProgress, value: "\(routine.estimatedMinutes)", label: "min")
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    todayCopy(routine)
                    HStack {
                        Spacer(minLength: 0)
                        FacialTrainingProgressDial(progress: store.completionProgress, value: "\(routine.estimatedMinutes)", label: "min")
                        Spacer(minLength: 0)
                    }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendStatChip(title: "Week", value: "\(routine.weekIndex)/6", symbol: "calendar", accent: .sky)
                    AIscendStatChip(title: "Streak", value: "\(store.currentStreak)d", symbol: "flame.fill", accent: .dawn)
                    AIscendStatChip(title: "Readiness", value: "\(Int(store.latestReadinessScore * 100))%", symbol: "gauge.with.dots.needle.50percent", accent: .mint)
                    AIscendStatChip(title: "Load", value: routine.dayType.title, symbol: "waveform.path.ecg", accent: .dawn)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    AIscendStatChip(title: "Week", value: "\(routine.weekIndex)/6", symbol: "calendar", accent: .sky)
                    AIscendStatChip(title: "Streak", value: "\(store.currentStreak)d", symbol: "flame.fill", accent: .dawn)
                    AIscendStatChip(title: "Readiness", value: "\(Int(store.latestReadinessScore * 100))%", symbol: "gauge.with.dots.needle.50percent", accent: .mint)
                    AIscendStatChip(title: "Load", value: routine.dayType.title, symbol: "waveform.path.ecg", accent: .dawn)
                }
            }
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .background(FacialTrainingLuxuryPanel())
    }

    private func todayCopy(_ routine: FacialRoutine) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(
                title: store.hasCompletedToday ? "Completed today" : "Today ready",
                symbol: store.hasCompletedToday ? "checkmark.seal.fill" : "play.fill",
                style: store.hasCompletedToday ? .success : .accent
            )

            Text(routine.title)
                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.82)

            Text(routine.focus)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func startTitle(_ routine: FacialRoutine) -> String {
        if store.hasCompletedToday { return "Do Today's Session Again" }
        return store.resumePoint(for: routine) == nil ? "Start Today's Session" : "Resume Today's Session"
    }

    private func planActions(_ routine: FacialRoutine) -> some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                activeRoutine = routine
            } label: {
                AIscendButtonLabel(title: startTitle(routine), leadingSymbol: "play.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            Button {
                showingPlan = true
            } label: {
                AIscendButtonLabel(title: "View 6 Week Plan", leadingSymbol: "calendar.badge.clock")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
    }

    private func exerciseStack(_ routine: FacialRoutine) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Today",
                title: "Session stack",
                subtitle: routine.progressionSummary
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(routine.prescriptions) { prescription in
                    FacialTrainingExerciseRow(prescription: prescription)
                }
            }
        }
    }

    private var safetyPanel: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.warning)
                .padding(.top, 2)

            Text("This is training guidance, not medical care. Skip loaded neck or chewing work if you have pain, TMJ symptoms, dental issues, dizziness, headaches, or nerve symptoms.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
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
            .frame(width: 34, height: 34)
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
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                protocolHeader

                Text(store.todayRoutine?.title ?? "Generate your 6-week protocol")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .minimumScaleFactor(0.88)
                    .fixedSize(horizontal: false, vertical: true)

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.mediumLarge) {
                        protocolDial
                        protocolDetail
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        HStack {
                            Spacer(minLength: 0)
                            protocolDial
                            Spacer(minLength: 0)
                        }
                        protocolDetail
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        FacialTrainingCardAction(title: "View 6 Week Plan", symbol: "calendar.badge.clock")
                        FacialTrainingCardAction(title: "Start Today's Session", symbol: "play.fill", isPrimary: true)
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        FacialTrainingCardAction(title: "View 6 Week Plan", symbol: "calendar.badge.clock")
                        FacialTrainingCardAction(title: "Start Today's Session", symbol: "play.fill", isPrimary: true)
                    }
                }
            }
            .padding(AIscendTheme.Spacing.large)
            .background(FacialTrainingLuxuryPanel())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Facial Training")
    }

    private var protocolHeader: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentAmber.opacity(0.30),
                                AIscendTheme.Colors.accentPrimary.opacity(0.20),
                                AIscendTheme.Colors.surfaceHighlight.opacity(0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 62, height: 62)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
                    )

                Image(systemName: "face.smiling.inverse")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                AIscendBadge(title: "Facial Training", symbol: "sparkles", style: .accent)
                AIscendBadge(
                    title: store.hasCompletedToday ? "Completed" : "\(store.currentStreak)d streak",
                    symbol: store.hasCompletedToday ? "checkmark.seal.fill" : "flame.fill",
                    style: store.hasCompletedToday ? .success : .neutral
                )
            }

            Spacer(minLength: 0)
        }
    }

    private var protocolDial: some View {
        FacialTrainingProgressDial(
            progress: max(store.completionProgress, store.hasGeneratedPlan ? 0.08 : 0.0),
            value: store.todayRoutine.map { "\($0.estimatedMinutes)" } ?? "6",
            label: store.todayRoutine == nil ? "wk" : "min",
            size: 96,
            lineWidth: 8
        )
    }

    private var protocolDetail: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(cardDetail)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Text("Jaw, neck, posture, hyoid control, breathing, and recovery in one adaptive plan.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .layoutPriority(1)
    }

    private var cardDetail: String {
        guard let routine = store.todayRoutine else {
            return "Elite, clinical facial performance training across jaw, neck, posture, hyoid control, breathing, and recovery."
        }

        return "Week \(routine.weekIndex) / \(routine.prescriptions.count) movements / \(routine.estimatedMinutes) minutes / adaptive feedback progression."
    }
}

private struct FacialTrainingCardAction: View {
    let title: String
    let symbol: String
    var isPrimary = false

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
        .frame(maxWidth: .infinity, minHeight: 48)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(isPrimary ? AnyShapeStyle(RoutineAccent.dawn.gradient.opacity(0.95)) : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.70)))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(isPrimary ? AIscendTheme.Colors.accentAmber.opacity(0.44) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct FacialTrainingExerciseRow: View {
    let prescription: FacialExercisePrescription

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: prescription.exercise.animation.accent, size: 42)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(prescription.exercise.name)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                Text("\(prescription.exercise.muscleFocus) / Rest \(prescription.restSeconds)s")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Text(prescription.doseLabel)
                .aiscendTextStyle(.caption, color: prescription.exercise.animation.accent.tint)
                .monospacedDigit()
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(prescription.exercise.animation.accent.tint.opacity(0.18), lineWidth: 1)
        )
    }

    private var symbol: String {
        switch prescription.exercise.category {
        case .neck:
            "figure.strengthtraining.traditional"
        case .jawHyoid:
            "face.smiling.inverse"
        case .posture:
            "figure.stand"
        case .recovery:
            "wind"
        }
    }
}

private struct FacialTrainingProgressDial: View {
    let progress: Double
    let value: String
    let label: String
    var size: CGFloat = 132
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: min(max(progress, 0.04), 1))
                .stroke(
                    RoutineAccent.dawn.gradient,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: AIscendTheme.Colors.accentAmber.opacity(0.26), radius: 16, x: 0, y: 0)

            VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                Text(value)
                    .font(.system(size: max(20, size * 0.21), weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text(label)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: size, height: size)
    }
}

struct FacialTrainingLuxuryPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(hex: "140B29").opacity(0.98),
                        Color(hex: "171822").opacity(0.98),
                        AIscendTheme.Colors.accentDeep.opacity(0.34),
                        Color(hex: "100822").opacity(0.99)
                    ],
                    startPoint: pulse ? .topTrailing : .topLeading,
                    endPoint: pulse ? .bottomLeading : .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(0.10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentAmber.opacity(0.34),
                                AIscendTheme.Colors.accentGlow.opacity(0.22),
                                AIscendTheme.Colors.borderSubtle
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.42), radius: 28, x: 0, y: 18)
            .shadow(color: AIscendTheme.Colors.accentAmber.opacity(pulse ? 0.16 : 0.08), radius: 34, x: 0, y: 0)
            .onAppear {
                guard !reduceMotion else {
                    return
                }
                withAnimation(.easeInOut(duration: 4.8).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

private struct FacialTrainingOnboardingView: View {
    @ObservedObject var store: FacialTrainingStore

    @State private var profile = UserTrainingGoals.empty
    @State private var page = 0

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
            onboardingHeader

            TabView(selection: $page) {
                onboardingPageScroll {
                    basicsPage
                }
                .tag(0)

                onboardingPageScroll {
                    goalsPage
                }
                .tag(1)

                onboardingPageScroll {
                    equipmentPage
                }
                .tag(2)

                onboardingPageScroll {
                    reviewPage
                }
                .tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .safeAreaPadding(.top, AIscendTheme.Spacing.large)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            onboardingCTA
        }
    }

    private var onboardingHeader: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(title: "Plan generation", symbol: "wand.and.stars", style: .accent)

            Text("Build the protocol")
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.86)

            Text("AIscend will generate a six-week progression with intensity, recovery, and equipment constraints built in.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func onboardingPageScroll<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(showsIndicators: false) {
            content()
                .padding(.bottom, AIscendTheme.Spacing.large)
        }
        .contentMargins(.bottom, AIscendTheme.Spacing.medium, for: .scrollContent)
    }

    private var onboardingCTA: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                withAnimation(AIscendTheme.Motion.reveal) {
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
                    withAnimation(AIscendTheme.Motion.reveal) {
                        page += 1
                    }
                } else {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    store.generateInitialPlan(profile: profile)
                }
            } label: {
                AIscendButtonLabel(title: page == 3 ? "Generate Plan" : "Continue", trailingSymbol: page == 3 ? "sparkles" : "chevron.right")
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

    private var basicsPage: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            FacialTrainingOptionSection(title: "Gender") {
                optionGrid(FacialTrainingGender.allCases, selection: $profile.gender)
            }

            FacialTrainingStepper(title: "Age", value: $profile.age, range: 13...85, suffix: "years")
            FacialTrainingStepper(title: "Daily time", value: $profile.availableDailyMinutes, range: 10...15, suffix: "minutes")

            FacialTrainingOptionSection(title: "Current bodyfat estimate") {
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
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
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
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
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
                optionGrid(FacialTrainingExperience.allCases, selection: $profile.experience)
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
            FacialTrainingReviewRow(title: "Progression", value: "Feedback-adjusted weekly overload")
        }
        .padding(AIscendTheme.Spacing.large)
        .background(FacialTrainingLuxuryPanel())
    }

    private var bodyFatGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
            ForEach(FacialBodyFatEstimate.allCases) { option in
                FacialTrainingSelectionChip(
                    title: option.title,
                    subtitle: bodyFatSubtitle(for: option),
                    isSelected: profile.bodyFatEstimate == option,
                    minHeight: option == .unsure ? 74 : 92,
                    action: { profile.bodyFatEstimate = option }
                )
                .gridCellColumns(option == .unsure ? 2 : 1)
            }
        }
    }

    private func optionGrid<T: Identifiable & Equatable>(_ options: [T], selection: Binding<T>) -> some View where T.ID == String {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
            ForEach(options) { option in
                let title = title(for: option)
                FacialTrainingSelectionChip(
                    title: title,
                    isSelected: selection.wrappedValue == option,
                    action: { selection.wrappedValue = option }
                )
            }
        }
    }

    private func bodyFatSubtitle(for option: FacialBodyFatEstimate) -> String {
        switch option {
        case .lean:
            "Visible definition, lower softness"
        case .athletic:
            "Balanced definition and fullness"
        case .average:
            "Moderate softness, typical range"
        case .higher:
            "Softer features, higher storage"
        case .unsure:
            "Let AIscend adapt conservatively"
        }
    }

    private func title<T>(for option: T) -> String {
        switch option {
        case let option as FacialTrainingGender:
            return option.title
        case let option as FacialBodyFatEstimate:
            return option.title
        case let option as FacialTrainingExperience:
            return option.title
        case let option as FacialTrainingCapacityLevel:
            return option.title
        default:
            return ""
        }
    }

    private func capacityPicker(title: String, selection: Binding<FacialTrainingCapacityLevel>) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            optionGrid(FacialTrainingCapacityLevel.allCases, selection: selection)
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
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
            content
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }
}

private struct FacialTrainingSelectionChip: View {
    let title: String
    var subtitle: String? = nil
    let isSelected: Bool
    var minHeight: CGFloat = 48
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.caption, color: isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .aiscendTextStyle(.caption, color: isSelected ? AIscendTheme.Colors.textPrimary.opacity(0.78) : AIscendTheme.Colors.textMuted)
                        .lineLimit(3)
                        .minimumScaleFactor(0.82)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(RoutineAccent.dawn.gradient.opacity(0.86)) : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.74)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isSelected ? AIscendTheme.Colors.accentAmber.opacity(0.48) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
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
                .frame(width: 44, height: 40)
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
            ZStack {
                AIscendBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        if let plan = store.plan {
                            AIscendSectionHeader(
                                eyebrow: plan.difficultyTier.title,
                                title: "6 Week Plan",
                                subtitle: plan.recoverySchedule
                            )

                            ForEach(plan.weeks) { week in
                                weekCard(week)
                            }
                        }
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func weekCard(_ week: TrainingWeek) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: week.title,
                title: week.phase,
                subtitle: week.improvementGoal
            )

            ForEach(week.routines) { routine in
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    Text("D\(routine.dayIndex + 1)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                        .frame(width: 34)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(routine.title)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("\(routine.dayType.title) / \(routine.estimatedMinutes)m / \(routine.prescriptions.count) movements")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 0)
                }
                .padding(AIscendTheme.Spacing.medium)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
                )
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }
}
