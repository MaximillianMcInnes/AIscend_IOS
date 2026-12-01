//
//  MotionReminders.swift
//  AIscend
//
//  Two opt-in step notifications, both off by default, ids under `aiscend.motion.`:
//  - Step goal reached: checked each time step data refreshes, including when Apple
//    Health wakes AIscend with new steps (hourly background delivery). At most once a
//    day, through Cendi's nudge limits, and never while the app is open.
//  - Evening steps check at the user's time: one request per day for the next week, so
//    today's can be dropped once the goal is reached. It can't know the count when it
//    fires, so its wording never states one.
//

import Foundation
import UIKit
import UserNotifications

struct MotionReminderPreferences: Codable, Equatable, Sendable {
    var goalReached = false
    var evening = false
    /// Minutes after midnight.
    var eveningMinutes = 19 * 60 + 30

    var anyOn: Bool { goalReached || evening }
}

/// Steps belong to the phone, so these settings are device-wide like the wake-up alarm.
@MainActor
final class MotionReminders: ObservableObject {
    static let shared = MotionReminders()

    static let prefix = "aiscend.motion."
    static let goalReachedID = "aiscend.motion.goalReached"
    static let eveningPrefix = "aiscend.motion.evening."
    static let daysAhead = 7

    private enum Keys {
        static let preferences = "aiscend.motion.reminders.v1"
        static let goalNotifiedDay = "aiscend.motion.goalNotifiedDay.v1"
    }

    @Published private(set) var preferences: MotionReminderPreferences
    /// Evening reminders iOS confirmed as pending; nil until checked.
    @Published private(set) var confirmedEvenings: Int?
    /// The last switch-on failed because notifications are off for AIscend.
    @Published private(set) var blocked = false
    /// The app's notification manager, set once the main UI is up. Nil during a
    /// background HealthKit wake, when the same pause and quiet-hours rules apply directly.
    weak var notifier: NotificationManager?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = defaults.data(forKey: Keys.preferences)
            .flatMap { try? JSONDecoder().decode(MotionReminderPreferences.self, from: $0) } ?? MotionReminderPreferences()
    }

    /// Saves the new settings (asking for notification permission when one is switched
    /// on), then re-plans what's pending.
    func apply(_ next: MotionReminderPreferences) async {
        var next = next
        blocked = false
        let switchedOn = (next.goalReached && !preferences.goalReached) || (next.evening && !preferences.evening)
        if switchedOn, !(await requestPermission()) {
            next.goalReached = false
            next.evening = false
            blocked = true
        }
        preferences = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Keys.preferences) }
        AnalyticsManager.shared.logEvent("motion_reminders_changed", parameters: [
            "goal_reached": next.goalReached, "evening": next.evening
        ])
        let health = HealthDataManager.shared
        await stepsDidUpdate(steps: health.steps, goal: health.stepGoal, fromHealth: health.isConnected)
    }

    /// Called after every step refresh, awaited so a background wake finishes scheduling
    /// before HealthKit's completion handler lets the app sleep again.
    func stepsDidUpdate(steps: Int, goal: Int, fromHealth: Bool, now: Date = .now) async {
        let todayKey = AIscendDayKey.string(for: now)
        if preferences.goalReached, goal > 0, steps >= goal,
           defaults.string(forKey: Keys.goalNotifiedDay) != todayKey {
            // Marked even while the app is open: the user sees it there, and a banner later would be stale.
            defaults.set(todayKey, forKey: Keys.goalNotifiedDay)
            if UIApplication.shared.applicationState != .active, notificationsEnabled {
                let content = UNMutableNotificationContent()
                content.title = "Step goal reached"
                content.body = Self.goalReachedBody(steps: steps, goal: goal, fromHealth: fromHealth)
                content.sound = .default
                await add(
                    UNNotificationRequest(
                        identifier: Self.goalReachedID,
                        content: content,
                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
                    ),
                    kind: .nudge,
                    now: now
                )
            }
        }
        await syncEvenings(steps: steps, goal: goal, now: now)
    }

    // MARK: Delivery

    private var notificationsEnabled: Bool {
        notifier?.preferences.notificationsEnabled ?? NotificationManager.storedNotificationsEnabled()
    }

    private func requestPermission() async -> Bool {
        if let notifier { return await notifier.requestPermission() }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    }

    /// Through the manager's `addReminder` when it exists; otherwise the same pause and
    /// quiet-hours gate, without its crowding check (that needs the live manager).
    private func add(_ request: UNNotificationRequest, kind: CendiReminderKind, now: Date) async {
        if let notifier {
            await notifier.addReminder(request, kind: kind, throwing: true, now: now)
            return
        }
        let fire = CendiReminderGate.nextFireDate(of: request.trigger)
        guard CendiReminderGate.allows(
            kind: kind,
            fireDate: fire,
            minutesOfDay: fire.map { RoutineReminderClock.minutes(from: $0) } ?? 0,
            settings: CendiReminderSettingsStore.load(),
            now: now
        ) else { return }
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// Removes every motion reminder (the app-wide "turn everything off" and pause paths).
    nonisolated static func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    // MARK: Evening plan

    private func syncEvenings(steps: Int, goal: Int, now: Date) async {
        let center = UNUserNotificationCenter.current()
        let wanted = notificationsEnabled
            ? Self.eveningPlan(preferences, stepsToday: steps, goal: goal, now: now)
            : []
        let body = Self.eveningBody(goal: goal)
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.eveningPrefix) }
        let wantedIDs = Set(wanted.map(\.id))
        // Drop what's no longer wanted, and copies that still name an old goal.
        center.removePendingNotificationRequests(withIdentifiers: pending
            .filter { !wantedIDs.contains($0.identifier) || $0.content.body != body }
            .map(\.identifier))
        let kept = Set(pending.filter { wantedIDs.contains($0.identifier) && $0.content.body == body }.map(\.identifier))

        for item in wanted where !kept.contains(item.id) {
            let content = UNMutableNotificationContent()
            content.title = "Steps check"
            content.body = body
            content.sound = .default
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.fire)
            await add(
                UNNotificationRequest(
                    identifier: item.id,
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                ),
                kind: .scheduled,
                now: now
            )
        }
        confirmedEvenings = preferences.evening
            ? await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.eveningPrefix) }.count
            : nil
    }

    /// The evening reminders that should be pending: the next `daysAhead` days at the
    /// chosen time, skipping times already past and today once the goal is reached.
    nonisolated static func eveningPlan(
        _ preferences: MotionReminderPreferences,
        stepsToday: Int,
        goal: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> [(id: String, fire: Date)] {
        guard preferences.evening else { return [] }
        let today = calendar.startOfDay(for: now)
        return (0..<daysAhead).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(
                    bySettingHour: preferences.eveningMinutes / 60,
                    minute: preferences.eveningMinutes % 60,
                    second: 0,
                    of: day
                  ),
                  fire > now,
                  !(offset == 0 && goal > 0 && stepsToday >= goal) else { return nil }
            return (eveningPrefix + AIscendDayKey.string(for: day, calendar: calendar), fire)
        }
    }

    /// Written before the day's count is known, so it never states one.
    nonisolated static func eveningBody(goal: Int) -> String {
        "Your goal is \(goal.formatted()) steps. Tap to see today's count, and if there's room, a short walk still counts."
    }

    nonisolated static func goalReachedBody(steps: Int, goal: Int, fromHealth: Bool) -> String {
        "\(fromHealth ? "Apple Health shows" : "Your iPhone counted") \(steps.formatted()) steps today, past your \(goal.formatted()) goal."
    }
}
