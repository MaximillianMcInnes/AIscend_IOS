//
//  HealthStepInsightsCard.swift
//  AIscend
//
//  Steps section on the routine Insights tab: the last 7 days against the
//  (smart) goal, goal hits, typical day and a one-line insight, plus the
//  MyFitnessPal link guide. Shows a connect prompt until Health is connected.
//  With Motion & Fitness access: a live count while the card is on screen and
//  walking/running minutes. Also today's hourly strip and the opt-in step reminders.
//

import SwiftUI

struct HealthStepInsightsCard: View {
    @ObservedObject private var health = HealthDataManager.shared
    @ObservedObject private var reminders = MotionReminders.shared
    @State private var showingHealthConnect = false
    @State private var isUpdatingReminders = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if health.isAvailable {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                RoutineHomeSectionTitle(title: "Steps", detail: sectionDetail)
                if health.hasSteps {
                    connectedContent
                } else {
                    connectPrompt
                }
                if health.hasSteps {
                    remindersSection
                }
                MyFitnessPalLinkButton()
            }
            .task {
                await health.refresh()
            }
            .onAppear { health.startLiveSteps() }
            .onDisappear { health.stopLiveSteps() }
            .sheet(isPresented: $showingHealthConnect) {
                HealthConnectView(onDismiss: { showingHealthConnect = false })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var sectionDetail: String? {
        guard health.hasSteps else { return nil }
        return health.stepGoalIsCustom ? "Your goal" : "Smart goal"
    }

    @ViewBuilder
    private var connectedContent: some View {
        if let insight = health.stepInsight {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                todayHeader
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(health.stepGoal.formatted())
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                    Text("steps a day")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Spacer()
                }

                StepWeekBars(days: insight.lastSevenDays, goal: health.stepGoal)

                if health.stepsByHour.contains(where: { $0 > 0 }) {
                    StepHourStrip(hours: health.stepsByHour)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    metric("Goal hit", "\(insight.goalHitsLast7)/7")
                    metric("7-day avg", insight.averageLast7.map(Self.compact) ?? "–")
                    metric("Best (4 wk)", insight.bestDay.map { Self.compact($0.steps) } ?? "–")
                }

                Text(insight.headline)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if health.stepGoalIsCustom,
                   let recommendation = health.stepGoalRecommendation,
                   recommendation.goal != health.stepGoal {
                    Button {
                        health.useSmartStepGoal()
                    } label: {
                        Label("Switch to smart goal: \(recommendation.goal.formatted())", systemImage: "sparkles")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .buttonStyle(.plain)
                }
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        } else {
            Text("No steps from Apple Health yet. Carry your iPhone or wear your Watch for a few days and AIscend will set a goal from your own data.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        }
    }

    private var todayHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(health.stepsTodayShown.formatted())
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: health.stepsTodayShown)
                Text("steps today")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Spacer()
                if health.liveStepsToday != nil {
                    Label("Live", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.success)
                        .accessibilityLabel("Counting live from this iPhone")
                }
            }
            if let minutes = health.activeMinutesToday {
                Text("\(minutes) \(minutes == 1 ? "minute" : "minutes") walking or running today, as your iPhone saw it")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Reminders

    private var remindersSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoutineHomeSectionTitle(title: "Step reminders", detail: "Off until you turn them on")
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                reminderToggle(
                    title: "Goal reached",
                    subtitle: health.isConnected
                        ? "Once a day, when Apple Health passes AIscend new steps. That can be up to an hour after you hit it."
                        : "Needs Apple Health: without it, AIscend only sees steps while it's open.",
                    isOn: reminders.preferences.goalReached
                ) { on in
                    var next = reminders.preferences
                    next.goalReached = on
                    return next
                }
                .disabled(!health.isConnected && !reminders.preferences.goalReached)

                reminderToggle(
                    title: "Evening steps check",
                    subtitle: "A nudge at your time to look at today's steps. Skipped once today's goal is reached.",
                    isOn: reminders.preferences.evening
                ) { on in
                    var next = reminders.preferences
                    next.evening = on
                    return next
                }

                if reminders.preferences.evening {
                    DatePicker(
                        "Time",
                        selection: Binding(
                            get: { RoutineReminderClock.date(minutes: reminders.preferences.eveningMinutes) },
                            set: { date in
                                var next = reminders.preferences
                                next.eveningMinutes = RoutineReminderClock.minutes(from: date)
                                applyReminders(next)
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }

                if let status = reminderStatus {
                    Text(status)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("motion-reminder-status")
                }
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
            .disabled(isUpdatingReminders)
        }
    }

    private var reminderStatus: String? {
        if reminders.blocked {
            return "Notifications are off for AIscend. Turn them on in iPhone Settings → Notifications → AIscend."
        }
        guard reminders.preferences.evening, let count = reminders.confirmedEvenings else { return nil }
        return count > 0
            ? "Scheduled for the next \(count) \(count == 1 ? "evening" : "evenings")."
            : "Not scheduled. Check that AIscend notifications are on and reminders aren't paused."
    }

    private func reminderToggle(
        title: String,
        subtitle: String,
        isOn: Bool,
        change: @escaping (Bool) -> MotionReminderPreferences
    ) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: { applyReminders(change($0)) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                Text(subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(AIscendTheme.Colors.accentGlow)
    }

    private func applyReminders(_ next: MotionReminderPreferences) {
        isUpdatingReminders = true
        Task {
            await reminders.apply(next)
            isUpdatingReminders = false
        }
    }

    private var connectPrompt: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            let saved = health.savedStepDays()
            if saved.contains(where: { $0.steps > 0 }) {
                StepWeekBars(days: saved, goal: health.stepGoal)
                Text("Saved on this iPhone from before. Reconnect to add new days.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            Text("Connect Apple Health and AIscend sets a daily step goal from your own walking, then tracks how often you hit it.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showingHealthConnect = true
            } label: {
                AIscendButtonLabel(title: "Connect Apple Health", leadingSymbol: "heart.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// 8,420 → "8.4k"; under 1,000 stays exact.
    private static func compact(_ steps: Int) -> String {
        steps < 1_000 ? "\(steps)" : String(format: "%.1fk", Double(steps) / 1_000)
    }
}

/// Seven daily bars with a dashed goal line; today is the last bar.
private struct StepWeekBars: View {
    let days: [HealthStepDay]
    let goal: Int

    private let chartHeight: CGFloat = 84

    var body: some View {
        let scale = Double(max(days.map(\.steps).max() ?? 0, goal, 1)) * 1.08
        let goalY = chartHeight * (1 - CGFloat(Double(goal) / scale))

        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(days) { day in
                        let isToday = Calendar.current.isDateInToday(day.date)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(barColor(day, isToday: isToday))
                            .frame(height: max(4, chartHeight * CGFloat(Double(day.steps) / scale)))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: chartHeight, alignment: .bottom)

                Rectangle()
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(AIscendTheme.Colors.textMuted.opacity(0.7))
                    .frame(height: 1)
                    .offset(y: goalY)
            }
            .frame(height: chartHeight)

            HStack(spacing: 8) {
                ForEach(days) { day in
                    Text(Calendar.current.isDateInToday(day.date) ? "Today" : day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func barColor(_ day: HealthStepDay, isToday: Bool) -> Color {
        let base = day.steps >= goal ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow
        return isToday ? base : base.opacity(0.55)
    }

    private var accessibilitySummary: String {
        let parts = days.map { day in
            "\(day.date.formatted(.dateTime.weekday(.wide))) \(day.steps.formatted()) steps"
        }
        return "Last 7 days against a goal of \(goal.formatted()) steps. " + parts.joined(separator: ", ")
    }
}

/// Today's steps by hour, midnight → midnight, so the user can see when they moved.
private struct StepHourStrip: View {
    let hours: [Int]

    private let height: CGFloat = 36

    var body: some View {
        let peak = Double(max(hours.max() ?? 0, 1))
        let currentHour = Calendar.current.component(.hour, from: .now)
        VStack(alignment: .leading, spacing: 4) {
            Text("When you moved today")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(hours.enumerated()), id: \.offset) { hour, count in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(hour > currentHour ? Color.white.opacity(0.06) : AIscendTheme.Colors.success.opacity(count > 0 ? 0.85 : 0.18))
                        .frame(height: max(3, height * CGFloat(Double(count) / peak)))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: height, alignment: .bottom)
            HStack {
                ForEach(["12am", "6am", "12pm", "6pm"], id: \.self) { label in
                    Text(label)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        guard let busiest = hours.indices.max(by: { hours[$0] < hours[$1] }), hours[busiest] > 0 else {
            return "No steps by hour yet today."
        }
        let start = Calendar.current.date(bySettingHour: busiest, minute: 0, second: 0, of: .now) ?? .now
        return "Steps by hour today. Most steps in the hour from \(start.formatted(date: .omitted, time: .shortened)): \(hours[busiest].formatted())."
    }
}
