//
//  FacialTrainingReminders.swift
//  AIscend
//
//  Opt-in daily reminder at a time the user picks. It is booked as one-off
//  notifications for the next seven days, so a day already trained can be left out;
//  every visit and every completion re-books the week.
//

import Foundation
import UserNotifications

enum FacialTrainingReminderScheduler {
    static let prefix = "aiscend.facialtraining."
    static let identifiers = (0..<7).map { "\(prefix)daily.\($0)" }
    /// Lands on Routine › Today, where today's session is a step.
    static let deepLink = "aiscend://routine"

    /// The next seven fire times, skipping today when it's done or the time has passed.
    static func fireDates(minutesOfDay: Int, doneToday: Bool, now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0...7).compactMap { offset -> Date? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: minutesOfDay / 60, minute: minutesOfDay % 60, second: 0, of: day),
                  fire > now,
                  !(offset == 0 && doneToday)
            else { return nil }
            return fire
        }
        .prefix(identifiers.count)
        .map { $0 }
    }

    /// Replaces any pending facial training reminders, then reports what iOS confirms.
    @MainActor
    static func apply(
        _ settings: FacialTrainingReminderSettings,
        hasPlan: Bool,
        doneToday: Bool,
        appNotificationsEnabled: Bool,
        now: Date = .now
    ) async -> SleepReminderScheduler.Status {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        guard settings.enabled, hasPlan else { return .off }
        guard appNotificationsEnabled else { return .offInApp }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return .blockedInSettings
        }

        let dates = fireDates(minutesOfDay: settings.minutesOfDay, doneToday: doneToday, now: now)
        for (identifier, date) in zip(identifiers, dates) {
            let content = UNMutableNotificationContent()
            content.title = "Facial training"
            content.body = "Today's session is ready when you are. It takes about 10 to 15 minutes."
            content.sound = .default
            content.userInfo = ["deep_link": deepLink]
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            try? await center.add(UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            ))
        }
        return await currentStatus(expecting: dates.count)
    }

    @MainActor
    static func currentStatus(expecting expected: Int) async -> SleepReminderScheduler.Status {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(prefix) }
        guard !pending.isEmpty else { return expected == 0 ? .off : .notConfirmed }
        let next = pending.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min()
        return .scheduled(count: pending.count, next: next)
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}
