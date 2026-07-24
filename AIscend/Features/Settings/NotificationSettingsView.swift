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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    heroCard
                    masterControls
                    reminderControls
                    preferenceControls
                    permissionCard
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                }
            }
            .task {
                await notificationManager.refreshAuthorizationStatus()
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "bell.badge.waveform.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AIscendTheme.Colors.accentPrimary.opacity(0.18))
                    )

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Smart routine coach")
                        .aiscendTextStyle(.cardTitle)

                    Text("Helpful nudges for routines, hydration, photos, streaks, and scan progress. AIscend caps volume by default.")
                        .aiscendTextStyle(.secondaryBody)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                NotificationStatusPill(
                    title: notificationManager.authorizationState.badgeTitle,
                    symbol: notificationManager.authorizationState == .enabled ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
                )

                NotificationStatusPill(
                    title: "\(notificationManager.preferences.maxNotificationsPerDay)/day max",
                    symbol: "timer"
                )
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AIscendTheme.Colors.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var masterControls: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            NotificationSettingsToggleRow(
                title: "Enable notifications",
                subtitle: "AIscend asks after a meaningful action, not at launch.",
                symbol: "bell.fill",
                isOn: binding(
                    get: { notificationManager.preferences.notificationsEnabled },
                    set: { enabled in
                        await notificationManager.setNotificationsEnabled(enabled)
                    }
                )
            )

            ForEach(AIScendNotificationCategory.allCases) { category in
                NotificationSettingsToggleRow(
                    title: category.title,
                    subtitle: subtitle(for: category),
                    symbol: symbol(for: category),
                    isOn: binding(
                        get: { notificationManager.preferences.isEnabled(category) },
                        set: { enabled in
                            await notificationManager.setCategoryEnabled(enabled, for: category)
                        }
                    )
                )
                .disabled(!notificationManager.preferences.notificationsEnabled)
                .opacity(notificationManager.preferences.notificationsEnabled ? 1 : 0.48)
            }
        }
    }

    private var reminderControls: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Timing")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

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
            .datePickerStyle(.compact)
            .tint(AIscendTheme.Colors.accentGlow)
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceMuted)
            )
        }
    }

    private var preferenceControls: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Style")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Max notifications per day")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Picker("Max notifications per day", selection: binding(
                    get: { notificationManager.preferences.maxNotificationsPerDay },
                    set: { count in
                        await notificationManager.setMaxNotificationsPerDay(count)
                    }
                )) {
                    ForEach(1...4, id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Notification tone")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Picker("Notification tone", selection: binding(
                    get: { notificationManager.preferences.notificationTone },
                    set: { tone in
                        await notificationManager.setNotificationTone(tone)
                    }
                )) {
                    ForEach(AIScendNotificationTone.allCases) { tone in
                        Text(tone.title).tag(tone)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted)
        )
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Permission")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

            Text(notificationManager.authorizationState.detail)
                .aiscendTextStyle(.secondaryBody)
                .fixedSize(horizontal: false, vertical: true)

            if notificationManager.authorizationState == .denied {
                Button {
                    openAppSettings()
                } label: {
                    AIscendButtonLabel(title: "Open Settings", leadingSymbol: "arrow.up.right.square.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            } else if notificationManager.authorizationState == .unknown {
                Button {
                    Task {
                        _ = await notificationManager.requestPermission()
                    }
                } label: {
                    AIscendButtonLabel(title: "Enable Smart Reminders", leadingSymbol: "bell.badge.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted)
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
            "Suggests a comparison scan after 14 days."
        case .comebackReminder:
            "Encouraging restart copy after a short inactive stretch."
        case .protocolTracking:
            "A protocol checklist nudge when stack or dose actions are open."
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
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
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

private struct NotificationSettingsToggleRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(isOn ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isOn ? AIscendTheme.Colors.accentPrimary.opacity(0.18) : AIscendTheme.Colors.surfaceHighlight)
                )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.buttonLabel)

                Text(subtitle)
                    .aiscendTextStyle(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .tint(AIscendTheme.Colors.accentGlow)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct NotificationStatusPill: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight)
        )
    }
}
