//
//  NotificationManager.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import SwiftUI
import UserNotifications

enum AIScendReminderKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case dailyCheckIn
    case streakProtection
    case routine
    case waterTracking
    case electrolyteTracking

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dailyCheckIn:
            "Daily check-in"
        case .streakProtection:
            "Streak protection"
        case .routine:
            "Routine reminder"
        case .waterTracking:
            "Water tracking"
        case .electrolyteTracking:
            "Electrolyte tracking"
        }
    }

    var subtitle: String {
        switch self {
        case .dailyCheckIn:
            "A clean nightly nudge to close the day."
        case .streakProtection:
            "A stronger reminder before the chain is exposed."
        case .routine:
            "A lighter prompt to move the plan forward early."
        case .waterTracking:
            "A midday nudge to log water before the gap gets big."
        case .electrolyteTracking:
            "A practical prompt to check sodium, potassium, and balance."
        }
    }

    fileprivate var identifier: String {
        switch self {
        case .dailyCheckIn:
            "aiscend.notifications.dailyCheckIn"
        case .streakProtection:
            "aiscend.notifications.streakProtection"
        case .routine:
            "aiscend.notifications.routine"
        case .waterTracking:
            "aiscend.notifications.waterTracking"
        case .electrolyteTracking:
            "aiscend.notifications.electrolyteTracking"
        }
    }
}

struct AIScendNotificationPreferences: Codable, Hashable, Sendable {
    var dailyCheckInEnabled: Bool = true
    var streakProtectionEnabled: Bool = true
    var routineEnabled: Bool = true
    var waterTrackingEnabled: Bool = true
    var electrolyteTrackingEnabled: Bool = true
    var lastSyncedAt: Date?

    private enum CodingKeys: String, CodingKey {
        case dailyCheckInEnabled
        case streakProtectionEnabled
        case routineEnabled
        case waterTrackingEnabled
        case electrolyteTrackingEnabled
        case lastSyncedAt
    }

    init(
        dailyCheckInEnabled: Bool = true,
        streakProtectionEnabled: Bool = true,
        routineEnabled: Bool = true,
        waterTrackingEnabled: Bool = true,
        electrolyteTrackingEnabled: Bool = true,
        lastSyncedAt: Date? = nil
    ) {
        self.dailyCheckInEnabled = dailyCheckInEnabled
        self.streakProtectionEnabled = streakProtectionEnabled
        self.routineEnabled = routineEnabled
        self.waterTrackingEnabled = waterTrackingEnabled
        self.electrolyteTrackingEnabled = electrolyteTrackingEnabled
        self.lastSyncedAt = lastSyncedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dailyCheckInEnabled = try container.decodeIfPresent(Bool.self, forKey: .dailyCheckInEnabled) ?? true
        streakProtectionEnabled = try container.decodeIfPresent(Bool.self, forKey: .streakProtectionEnabled) ?? true
        routineEnabled = try container.decodeIfPresent(Bool.self, forKey: .routineEnabled) ?? true
        waterTrackingEnabled = try container.decodeIfPresent(Bool.self, forKey: .waterTrackingEnabled) ?? true
        electrolyteTrackingEnabled = try container.decodeIfPresent(Bool.self, forKey: .electrolyteTrackingEnabled) ?? true
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
    }

    func isEnabled(_ kind: AIScendReminderKind) -> Bool {
        switch kind {
        case .dailyCheckIn:
            dailyCheckInEnabled
        case .streakProtection:
            streakProtectionEnabled
        case .routine:
            routineEnabled
        case .waterTracking:
            waterTrackingEnabled
        case .electrolyteTracking:
            electrolyteTrackingEnabled
        }
    }

    mutating func setEnabled(_ enabled: Bool, for kind: AIScendReminderKind) {
        switch kind {
        case .dailyCheckIn:
            dailyCheckInEnabled = enabled
        case .streakProtection:
            streakProtectionEnabled = enabled
        case .routine:
            routineEnabled = enabled
        case .waterTracking:
            waterTrackingEnabled = enabled
        case .electrolyteTracking:
            electrolyteTrackingEnabled = enabled
        }
    }

    var enabledCount: Int {
        [
            dailyCheckInEnabled,
            streakProtectionEnabled,
            routineEnabled,
            waterTrackingEnabled,
            electrolyteTrackingEnabled
        ]
        .filter { $0 }
        .count
    }

    var anyEnabled: Bool {
        enabledCount > 0
    }
}

@MainActor
final class NotificationManager: ObservableObject {
    enum AuthorizationState: Equatable {
        case unknown
        case enabled
        case denied
        case unavailable

        var badgeTitle: String {
            switch self {
            case .unknown:
                "Not Set"
            case .enabled:
                "Enabled"
            case .denied:
                "Denied"
            case .unavailable:
                "Unavailable"
            }
        }

        var detail: String {
            switch self {
            case .unknown:
                "AIScend can protect your streak with daily reminders when you allow notifications."
            case .enabled:
                "Daily check-in and streak reminders are active."
            case .denied:
                "Notifications are currently off. You can re-enable them in Settings."
            case .unavailable:
                "Notifications are unavailable in this build."
            }
        }
    }

    @Published private(set) var authorizationState: AuthorizationState = .unknown
    @Published private(set) var preferences: AIScendNotificationPreferences

    private enum Keys {
        static let preferences = "aiscend.notifications.preferences"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder.dateDecodingStrategy = .iso8601

        if let data = defaults.data(forKey: Keys.preferences),
           let decoded = try? decoder.decode(AIScendNotificationPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = AIScendNotificationPreferences()
        }
    }

    func refreshAuthorizationStatus() async {
        let settings = await currentSettings()
        authorizationState = map(settings.authorizationStatus)
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await currentSettings()
        let mapped = map(settings.authorizationStatus)

        switch mapped {
        case .enabled:
            authorizationState = .enabled
            return true
        case .denied:
            authorizationState = .denied
            return false
        case .unavailable:
            authorizationState = .unavailable
            return false
        case .unknown:
            let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
                    continuation.resume(returning: granted)
                }
            }

            authorizationState = granted ? .enabled : .denied
            return granted
        }
    }

    func scheduleDefaultAIScendReminders() async {
        await syncScheduledReminders(requestAuthorizationIfNeeded: true)
    }

    func removeAIScendReminders() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: AIScendReminderKind.allCases.map(\.identifier))
    }

    func isEnabled(_ kind: AIScendReminderKind) -> Bool {
        preferences.isEnabled(kind)
    }

    func setReminderEnabled(_ enabled: Bool, for kind: AIScendReminderKind) async {
        if enabled {
            let granted = await requestAuthorizationIfNeeded()

            guard granted else {
                preferences.setEnabled(false, for: kind)
                persist()
                return
            }
        }

        preferences.setEnabled(enabled, for: kind)
        persist()

        await syncScheduledReminders(requestAuthorizationIfNeeded: false)
    }

    func enableAllReminders() async {
        preferences.dailyCheckInEnabled = true
        preferences.streakProtectionEnabled = true
        preferences.routineEnabled = true
        preferences.waterTrackingEnabled = true
        preferences.electrolyteTrackingEnabled = true
        persist()

        await syncScheduledReminders(requestAuthorizationIfNeeded: true)
    }

    func activateRemindersForSignedInUser() async {
        guard preferences.anyEnabled else {
            return
        }

        await syncScheduledReminders(requestAuthorizationIfNeeded: true)
    }

    func syncScheduledReminders(requestAuthorizationIfNeeded shouldRequestAuthorizationIfNeeded: Bool = true) async {
        if shouldRequestAuthorizationIfNeeded {
            guard await requestAuthorizationIfNeeded() else {
                return
            }
        } else {
            let settings = await currentSettings()
            authorizationState = map(settings.authorizationStatus)

            guard authorizationState == .enabled else {
                return
            }
        }

        for kind in AIScendReminderKind.allCases {
            if preferences.isEnabled(kind) {
                scheduleCalendarReminder(kind: kind)
            } else {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [kind.identifier])
            }
        }

        preferences.lastSyncedAt = .now
        persist()
    }

    private func scheduleCalendarReminder(kind: AIScendReminderKind) {
        let schedule = reminderSchedule(for: kind)
        let content = UNMutableNotificationContent()
        content.title = schedule.title
        content.body = schedule.body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: kind.identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: schedule.time, repeats: true)
        )

        UNUserNotificationCenter.current().add(request)
    }

    private func reminderSchedule(for kind: AIScendReminderKind) -> (time: DateComponents, title: String, body: String) {
        switch kind {
        case .dailyCheckIn:
            (
                time: DateComponents(hour: 20, minute: 30),
                title: "Keep your streak alive",
                body: "Open the routine, finish today's check-in, and lock in the streak before the day closes."
            )
        case .streakProtection:
            (
                time: DateComponents(hour: 18, minute: 45),
                title: "Protect today's run",
                body: "Your streak is still live. Jump back into the routine and protect it with a fast check-in."
            )
        case .routine:
            (
                time: DateComponents(hour: 9, minute: 15),
                title: "Keep the routine moving",
                body: "Open your routine early, keep the day clean, and make tonight's streak check-in easy."
            )
        case .waterTracking:
            (
                time: DateComponents(hour: 12, minute: 30),
                title: "Log your water",
                body: "Quick check: add your water intake so today's hydration score stays honest."
            )
        case .electrolyteTracking:
            (
                time: DateComponents(hour: 15, minute: 30),
                title: "Check electrolytes",
                body: "Log electrolytes or add a balanced drink if the day has been heavy, sweaty, or low-fluid."
            )
        }
    }

    private func currentSettings() async -> UNNotificationSettings {
        await withCheckedContinuation { (continuation: CheckedContinuation<UNNotificationSettings, Never>) in
            UNUserNotificationCenter.current().getNotificationSettings { continuation.resume(returning: $0) }
        }
    }

    private func map(_ status: UNAuthorizationStatus) -> AuthorizationState {
        switch status {
        case .authorized, .provisional, .ephemeral:
            .enabled
        case .denied:
            .denied
        case .notDetermined:
            .unknown
        @unknown default:
            .unavailable
        }
    }

    private func persist() {
        guard let data = try? encoder.encode(preferences) else {
            return
        }

        defaults.set(data, forKey: Keys.preferences)
    }
}
