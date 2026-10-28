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
                        subtitle: "Pick exactly which nudges you get and when. AIscend caps how many arrive each day.",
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

                    SettingsSection(title: "Timing & style") {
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

                        VStack(alignment: .leading, spacing: 0) {
                            SettingsValueRow(
                                title: "Tone",
                                symbol: "text.bubble.fill",
                                tint: RoutineAccent.mint.tint
                            ) { EmptyView() }
                            SettingsChipRow(
                                options: AIScendNotificationTone.allCases,
                                label: \.title,
                                isSelected: { notificationManager.preferences.notificationTone == $0 },
                                onTap: { tone in
                                    Task { await notificationManager.setNotificationTone(tone) }
                                }
                            )
                            .padding(.top, -6)
                        }
                    }
                    .disabled(!isMasterOn)
                    .opacity(isMasterOn ? 1 : 0.45)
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
            "Evening-only protection when today’s routine is still open."
        case .hydrationNudge:
            "Early afternoon only when water has not been logged."
        case .dailyPhoto:
            "A clean prompt to keep your progress timeline complete."
        case .scanProgress:
            "Results-ready alerts, plus a comparison scan after 14 days."
        case .comebackReminder:
            "Encouraging restart copy after a short inactive stretch."
        case .protocolTracking:
            "A protocol checklist nudge when stack or dose actions are open."
        case .sleepAccountability:
            "Roasts you an hour before bed if you're planning under 8h 30m of sleep."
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
