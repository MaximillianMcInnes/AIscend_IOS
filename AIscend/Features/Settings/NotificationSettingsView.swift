//
//  NotificationSettingsView.swift
//  AIscend
//
//  Created by Codex on 5/26/26.
//

import SwiftUI
import UIKit

struct NotificationSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var notificationManager: NotificationManager
    @State private var preferredTime: Date
    @AppStorage(CendiChatter.enabledKey) private var chatterEnabled = true

    /// Pause lengths offered as chips. `nil` days means until turned back on.
    private enum PauseLength: Hashable, CaseIterable {
        case day, threeDays, week, untilResumed

        var title: String {
            switch self {
            case .day: "1 day"
            case .threeDays: "3 days"
            case .week: "1 week"
            case .untilResumed: "Until I resume"
            }
        }

        func endDate(from now: Date, calendar: Calendar = .current) -> Date {
            let days: Int
            switch self {
            case .day: days = 1
            case .threeDays: days = 3
            case .week: days = 7
            case .untilResumed: return .distantFuture
            }
            // Resume at the start of a day, not mid-evening.
            let start = calendar.startOfDay(for: now)
            return calendar.date(byAdding: .day, value: days, to: start) ?? now.addingTimeInterval(Double(days) * 86_400)
        }
    }

    init(notificationManager: NotificationManager) {
        self._notificationManager = ObservedObject(wrappedValue: notificationManager)
        _preferredTime = State(
            initialValue: Self.reminderDate(
                hour: notificationManager.preferences.preferredReminderHour,
                minute: notificationManager.preferences.preferredReminderMinute
            )
        )
    }

    private var isMasterOn: Bool { notificationManager.preferences.notificationsEnabled }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    SettingsSheetHeader(
                        eyebrow: "Notifications",
                        title: "Your reminders",
                        subtitle: "Cendi checks in about the plan you chose. Pick which nudges you get and when, or pause them any time.",
                        onDone: { dismiss() }
                    )

                    if notificationManager.authorizationState != .enabled {
                        permissionBanner
                    }

                    SettingsSection(title: "Master switch") {
                        SettingsToggleRow(
                            title: "Allow AIscend notifications",
                            subtitle: "Turn this off to silence every reminder below.",
                            symbol: "bell.fill",
                            isOn: binding(
                                get: { isMasterOn },
                                set: { await notificationManager.setNotificationsEnabled($0) }
                            )
                        )
                        .accessibilityIdentifier("notifications-master")
                    }

                    pauseSection

                    SettingsSection(
                        title: "Reminders",
                        footer: isMasterOn ? nil : "Turn on the master switch to choose reminders."
                    ) {
                        ForEach(AIScendNotificationCategory.allCases) { category in
                            SettingsToggleRow(
                                title: category.title,
                                subtitle: subtitle(for: category),
                                symbol: symbol(for: category),
                                tint: tint(for: category),
                                isOn: binding(
                                    get: { notificationManager.preferences.isEnabled(category) },
                                    set: { await notificationManager.setCategoryEnabled($0, for: category) }
                                )
                            )
                            .disabled(!isMasterOn)
                            .opacity(isMasterOn ? 1 : 0.45)
                            .accessibilityIdentifier("notifications-\(category.rawValue)")
                        }
                    }

                    SettingsSection(title: "Timing") {
                        SettingsValueRow(
                            title: "Reminder time",
                            subtitle: "Routine nudges aim for this time.",
                            symbol: "clock.fill",
                            tint: RoutineAccent.dawn.tint
                        ) {
                            DatePicker(
                                "Preferred reminder time",
                                selection: Binding(
                                    get: { preferredTime },
                                    set: { newValue in
                                        preferredTime = newValue
                                        let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                                        Task {
                                            await notificationManager.setPreferredReminderTime(
                                                hour: components.hour ?? 20,
                                                minute: components.minute ?? 30
                                            )
                                        }
                                    }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .tint(AIscendTheme.Colors.accentGlow)
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            SettingsValueRow(
                                title: "Max per day",
                                subtitle: "Cendi’s check-ins across every tracker, never two within 45 minutes.",
                                symbol: "gauge.with.dots.needle.33percent",
                                tint: RoutineAccent.sky.tint
                            ) { EmptyView() }
                            SettingsChipRow(
                                options: Array(1...4),
                                label: { "\($0)" },
                                isSelected: { notificationManager.preferences.maxNotificationsPerDay == $0 },
                                onTap: { count in
                                    Task { await notificationManager.setMaxNotificationsPerDay(count) }
                                }
                            )
                            .padding(.top, -6)
                        }
                    }
                    .disabled(!isMasterOn)
                    .opacity(isMasterOn ? 1 : 0.45)

                    quietHoursSection
                        .disabled(!isMasterOn)
                        .opacity(isMasterOn ? 1 : 0.45)

                    cendiSection
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await notificationManager.refreshAuthorizationStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // Coming back from iOS Settings.
            Task { await notificationManager.refreshAuthorizationStatus() }
        }
    }

    // MARK: Pause

    private var pausedUntil: Date? {
        let settings = notificationManager.cendiSettings
        return settings.isPaused(at: .now) ? settings.pausedUntil : nil
    }

    private var pauseSection: some View {
        SettingsSection(
            title: "Pause check-ins",
            footer: pausedUntil == nil
                ? "Taking a break? Nothing is lost: your streak history, plan and progress stay saved."
                : "Nothing is lost while paused. Your history and plan stay exactly where they are."
        ) {
            if let pausedUntil {
                SettingsValueRow(
                    title: pausedUntil == .distantFuture
                        ? "Paused until you resume"
                        : "Paused until \(pausedUntil.formatted(.dateTime.weekday(.wide).hour().minute()))",
                    subtitle: "No reminders arrive until then.",
                    symbol: "pause.circle.fill",
                    tint: RoutineAccent.sky.tint
                ) {
                    Button("Resume") {
                        Task { await notificationManager.resumeReminders() }
                    }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .tint(AIscendTheme.Colors.accentGlow)
                    .accessibilityIdentifier("notifications-resume")
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    SettingsValueRow(
                        title: "Pause all reminders",
                        subtitle: "Cendi goes quiet, then picks up where you left off.",
                        symbol: "pause.circle.fill",
                        tint: RoutineAccent.sky.tint
                    ) { EmptyView() }
                    SettingsChipRow(
                        options: PauseLength.allCases,
                        label: \.title,
                        isSelected: { _ in false },
                        onTap: { length in
                            Task { await notificationManager.pauseReminders(until: length.endDate(from: .now)) }
                        }
                    )
                    .padding(.top, -6)
                }
                .accessibilityIdentifier("notifications-pause")
            }
        }
    }

    // MARK: Quiet hours

    private var quietHoursSection: some View {
        let settings = notificationManager.cendiSettings
        return SettingsSection(
            title: "Quiet hours",
            footer: "Quiet hours and the daily limit cover Cendi’s check-ins. Reminders you set for an exact time (skin care, water, sleep) still arrive then. Pausing stops everything."
        ) {
            SettingsToggleRow(
                title: "Quiet hours",
                subtitle: "No check-ins overnight.",
                symbol: "moon.fill",
                tint: RoutineAccent.sky.tint,
                isOn: binding(
                    get: { settings.quietHoursEnabled },
                    set: { value in await notificationManager.updateCendiSettings { $0.quietHoursEnabled = value } }
                )
            )
            .accessibilityIdentifier("notifications-quiet-hours")

            if settings.quietHoursEnabled {
                SettingsValueRow(title: "From", symbol: "moon.zzz.fill", tint: RoutineAccent.sky.tint) {
                    quietPicker(minutes: settings.quietStartMinutes) { value in
                        await notificationManager.updateCendiSettings { $0.quietStartMinutes = value }
                    }
                }
                SettingsValueRow(title: "Until", symbol: "sunrise.fill", tint: RoutineAccent.dawn.tint) {
                    quietPicker(minutes: settings.quietEndMinutes) { value in
                        await notificationManager.updateCendiSettings { $0.quietEndMinutes = value }
                    }
                }
            }
        }
    }

    private func quietPicker(minutes: Int, set: @escaping (Int) async -> Void) -> some View {
        DatePicker(
            "Time",
            selection: Binding(
                get: { Self.reminderDate(hour: minutes / 60, minute: minutes % 60) },
                set: { date in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                    Task { await set((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) }
                }
            ),
            displayedComponents: .hourAndMinute
        )
        .labelsHidden()
        .tint(AIscendTheme.Colors.accentGlow)
    }

    // MARK: Cendi

    private var cendiSection: some View {
        SettingsSection(
            title: "Cendi",
            footer: "Reminders are written in Cendi’s voice but come from the AIscend app. They only mention things you’ve logged or planned."
        ) {
            SettingsToggleRow(
                title: "Cendi’s tips and reactions",
                subtitle: "Bubbles, the daily question and milestone toasts in the app.",
                symbol: "bubble.left.and.text.bubble.right.fill",
                tint: AIscendTheme.Colors.accentGlow,
                isOn: $chatterEnabled
            )
            .accessibilityIdentifier("notifications-cendi-chatter")

            VStack(alignment: .leading, spacing: 0) {
                SettingsValueRow(
                    title: "Celebrations",
                    subtitle: notificationManager.cendiSettings.celebration.detail,
                    symbol: "party.popper.fill",
                    tint: RoutineAccent.mint.tint
                ) { EmptyView() }
                SettingsChipRow(
                    options: CendiCelebrationLevel.allCases,
                    label: \.title,
                    isSelected: { notificationManager.cendiSettings.celebration == $0 },
                    onTap: { level in
                        Task { await notificationManager.updateCendiSettings { $0.celebration = level } }
                    }
                )
                .padding(.top, -6)
            }
            .accessibilityIdentifier("notifications-celebrations")
        }
    }

    /// Shown while iOS permission is missing; the toggles can't deliver anything until then.
    private var permissionBanner: some View {
        let isDenied = notificationManager.authorizationState == .denied
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                SettingsIconTile(symbol: "bell.slash.fill", tint: AIscendTheme.Colors.warning)

                VStack(alignment: .leading, spacing: 2) {
                    Text(isDenied ? "Notifications are off in iOS" : "Notifications aren't on yet")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(isDenied
                         ? "Turn them on in Settings so scan results and reminders can reach you."
                         : "Allow them so scan results and reminders can reach you.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if notificationManager.authorizationState != .unavailable {
                Button {
                    if isDenied {
                        openNotificationSettings()
                    } else {
                        Task { _ = await notificationManager.requestPermission() }
                    }
                } label: {
                    AIscendButtonLabel(
                        title: isDenied ? "Open Settings" : "Turn on notifications",
                        leadingSymbol: isDenied ? "arrow.up.right.square.fill" : "bell.badge.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("notifications-enable")
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            AIscendTheme.Colors.warning.opacity(0.08),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.warning.opacity(0.3), lineWidth: 1)
        )
    }

    private func binding<Value>(
        get: @escaping () -> Value,
        set: @escaping (Value) async -> Void
    ) -> Binding<Value> {
        Binding(
            get: get,
            set: { value in
                Task {
                    await set(value)
                }
            }
        )
    }

    private func subtitle(for category: AIScendNotificationCategory) -> String {
        switch category {
        case .routineReminder:
            "Default 8:30 PM, tuned toward your preferred routine time."
        case .streakRisk:
            "One evening check-in when today’s plan is still open and a streak is running."
        case .hydrationNudge:
            "Early afternoon only when water has not been logged."
        case .dailyPhoto:
            "A clean prompt to keep your progress timeline complete."
        case .scanProgress:
            "Results-ready alerts, plus a comparison scan after 14 days."
        case .comebackReminder:
            "A friendly hello after a few days away, with one easy way back in."
        case .protocolTracking:
            "A protocol checklist nudge when stack or dose actions are open."
        case .sleepAccountability:
            "A wind-down heads-up an hour before bed if you’ve planned under 8h 30m."
        }
    }

    private func symbol(for category: AIScendNotificationCategory) -> String {
        switch category {
        case .routineReminder:
            "checklist.checked"
        case .streakRisk:
            "flame.fill"
        case .hydrationNudge:
            "drop.fill"
        case .dailyPhoto:
            "camera.fill"
        case .scanProgress:
            "faceid"
        case .comebackReminder:
            "arrow.counterclockwise.circle.fill"
        case .protocolTracking:
            "atom"
        case .sleepAccountability:
            "moon.zzz.fill"
        }
    }

    private func tint(for category: AIScendNotificationCategory) -> Color {
        switch category {
        case .routineReminder, .scanProgress:
            AIscendTheme.Colors.accentGlow
        case .streakRisk, .comebackReminder:
            RoutineAccent.dawn.tint
        case .hydrationNudge, .sleepAccountability:
            RoutineAccent.sky.tint
        case .dailyPhoto, .protocolTracking:
            RoutineAccent.mint.tint
        }
    }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else {
            return
        }

        UIApplication.shared.open(url)
    }

    private static func reminderDate(hour: Int, minute: Int) -> Date {
        Calendar.current.date(
            bySettingHour: min(max(hour, 0), 23),
            minute: min(max(minute, 0), 59),
            second: 0,
            of: .now
        ) ?? .now
    }
}
