//
//  RoutineReminderScheduler.swift
//  AIscend
//
//  Time-specific routine reminders (morning / evening skin care, water, and
//  "remind me later" tasks). Reminders are scheduled as individual one-off
//  requests over a rolling window so today's reminder can be skipped once the
//  routine is already done, instead of firing a stale repeating nudge.
//

import Combine
import Foundation
import UserNotifications

struct RoutineReminderPreferences: Codable, Equatable {
    var hasConfigured = false
    var skinCareMorningEnabled = false
    var skinCareMorningMinutes = 7 * 60 + 30
    var skinCareEveningEnabled = false
    var skinCareEveningMinutes = 21 * 60 + 45
    var waterEnabled = false
    var waterStartMinutes = 10 * 60
    var waterEndMinutes = 19 * 60
    var waterIntervalHours = 3
    var taskRemindersEnabled = true

    var anyScheduledEnabled: Bool {
        skinCareMorningEnabled || skinCareEveningEnabled || waterEnabled
    }

    /// Defaults derived from the user's wake and bed times.
    static func suggested(wakeMinutes: Int?, bedMinutes: Int?) -> RoutineReminderPreferences {
        var preferences = RoutineReminderPreferences()
        if let wakeMinutes {
            preferences.skinCareMorningMinutes = RoutineReminderClock.normalized(wakeMinutes + 20)
            preferences.waterStartMinutes = RoutineReminderClock.normalized(wakeMinutes + 150)
        }
        if let bedMinutes {
            preferences.skinCareEveningMinutes = RoutineReminderClock.normalized(bedMinutes - 45)
            preferences.waterEndMinutes = RoutineReminderClock.normalized(bedMinutes - 150)
        }
        if preferences.waterEndMinutes <= preferences.waterStartMinutes {
            preferences.waterEndMinutes = min(preferences.waterStartMinutes + 9 * 60, 22 * 60)
        }
        return preferences
    }

    /// Water reminder times for one day, capped so a day never gets more than four.
    var waterSlotMinutes: [Int] {
        let interval = max(waterIntervalHours, 1) * 60
        guard waterEndMinutes > waterStartMinutes else { return [waterStartMinutes] }
        return Array(stride(from: waterStartMinutes, through: waterEndMinutes, by: interval).prefix(4))
    }
}

enum RoutineReminderClock {
    static func normalized(_ minutes: Int) -> Int {
        ((minutes % 1_440) + 1_440) % 1_440
    }

    static func date(minutes: Int, on day: Date = .now, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: day)
        return calendar.date(byAdding: .minute, value: normalized(minutes), to: start) ?? start
    }

    static func minutes(from date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func label(_ minutes: Int) -> String {
        date(minutes: minutes).formatted(date: .omitted, time: .shortened)
    }
}

@MainActor
final class RoutineReminderStore: ObservableObject {
    @Published var preferences: RoutineReminderPreferences {
        didSet { persist() }
    }

    private let defaults: UserDefaults
    private static let key = "aiscend.routine.reminders.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(RoutineReminderPreferences.self, from: data) {
            preferences = decoded
        } else {
            preferences = RoutineReminderPreferences()
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

/// Everything the scheduler needs to know about today, captured at schedule time.
struct RoutineReminderPlan: Equatable {
    struct SkinCare: Equatable {
        var stepCount: Int
        var firstStepTitle: String?
        var isCompleteToday: Bool
    }

    struct LaterTask: Equatable {
        var id: String
        var title: String
        var fireDate: Date
    }

    var preferences: RoutineReminderPreferences
    var morning: SkinCare
    var evening: SkinCare
    var waterTargetMl: Int
    var waterGoalMetToday: Bool
    var laterTasks: [LaterTask]
}

extension NotificationManager {
    static let routineReminderPrefix = "aiscend.routineReminder."
    private static let routineReminderWindowDays = 7

    /// Replaces every pending routine reminder with the plan's schedule.
    func rescheduleRoutineReminders(_ plan: RoutineReminderPlan, now: Date = .now) async {
        await clearRoutineReminders()
        await refreshAuthorizationStatus()
        guard authorizationState == .enabled, preferences.notificationsEnabled else { return }

        let calendar = Calendar.current
        var requests: [UNNotificationRequest] = []

        for dayOffset in 0..<Self.routineReminderWindowDays {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now)) else {
                continue
            }
            let dayKey = RoutineDateKey.value(for: day)
            let isToday = dayOffset == 0

            if plan.preferences.skinCareMorningEnabled, !(isToday && plan.morning.isCompleteToday) {
                requests.append(contentsOf: skinCareRequest(
                    period: "am",
                    title: "Morning skin care",
                    skinCare: plan.morning,
                    minutes: plan.preferences.skinCareMorningMinutes,
                    day: day,
                    dayKey: dayKey,
                    now: now
                ))
            }

            if plan.preferences.skinCareEveningEnabled, !(isToday && plan.evening.isCompleteToday) {
                requests.append(contentsOf: skinCareRequest(
                    period: "pm",
                    title: "Evening skin care",
                    skinCare: plan.evening,
                    minutes: plan.preferences.skinCareEveningMinutes,
                    day: day,
                    dayKey: dayKey,
                    now: now
                ))
            }

            if plan.preferences.waterEnabled, !(isToday && plan.waterGoalMetToday) {
                for (index, minutes) in plan.preferences.waterSlotMinutes.enumerated() {
                    let fireDate = RoutineReminderClock.date(minutes: minutes, on: day, calendar: calendar)
                    guard fireDate > now else { continue }
                    let target = HydrationTrackingEngine.formatWater(plan.waterTargetMl, prefersCompact: true)
                    let copy = CendiReminderVoice.waterSlot(target: target, on: fireDate, slot: index)
                    requests.append(routineRequest(
                        id: "water.\(dayKey).\(index)",
                        title: copy.title,
                        body: copy.body,
                        deepLink: "aiscend://routine/water",
                        fireDate: fireDate,
                        calendar: calendar
                    ))
                }
            }
        }

        if plan.preferences.taskRemindersEnabled {
            for task in plan.laterTasks where task.fireDate > now {
                let copy = CendiReminderVoice.remindLater(taskTitle: task.title)
                requests.append(routineRequest(
                    id: "task.\(task.id)",
                    title: copy.title,
                    body: copy.body,
                    deepLink: "aiscend://routine",
                    fireDate: task.fireDate,
                    calendar: calendar
                ))
            }
        }

        // Times the user picked: only a pause holds them back, and nearby nudges give way.
        for request in requests {
            await addReminder(request, kind: .scheduled, throwing: true, now: now)
        }
    }

    func clearRoutineReminders() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let identifiers = pending.map(\.identifier).filter { $0.hasPrefix(Self.routineReminderPrefix) }
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    private func skinCareRequest(
        period: String,
        title: String,
        skinCare: RoutineReminderPlan.SkinCare,
        minutes: Int,
        day: Date,
        dayKey: String,
        now: Date
    ) -> [UNNotificationRequest] {
        let fireDate = RoutineReminderClock.date(minutes: minutes, on: day)
        guard fireDate > now, skinCare.stepCount > 0 else { return [] }

        let copy = CendiReminderVoice.skinCare(
            isMorning: period == "am",
            stepCount: skinCare.stepCount,
            firstStep: skinCare.firstStepTitle,
            on: fireDate
        )

        return [routineRequest(
            id: "skincare.\(period).\(dayKey)",
            title: copy.title,
            body: copy.body,
            deepLink: "aiscend://routine/skincare/\(period)",
            fireDate: fireDate,
            calendar: .current
        )]
    }

    private func routineRequest(
        id: String,
        title: String,
        body: String,
        deepLink: String,
        fireDate: Date,
        calendar: Calendar
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["deep_link": deepLink]
        content.threadIdentifier = "aiscend.routine"

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        return UNNotificationRequest(
            identifier: Self.routineReminderPrefix + id,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }
}
