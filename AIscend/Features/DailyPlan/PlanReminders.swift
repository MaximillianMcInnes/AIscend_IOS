//
//  PlanReminders.swift
//  AIscend
//
//  Context-aware reminders for the daily plan: morning check-in, water pace,
//  the evening's remaining action and the pre-bed wind-down.
//
//  The planner is pure: given settings and today's state it returns the exact
//  notifications to have pending. The scheduler replaces all pending plan
//  notifications with that list every time something changes, so completed
//  actions cancel their reminders, nothing stacks up, and only future times are
//  ever scheduled (no backlog when someone returns after days away).
//

import Foundation
import UserNotifications

enum PlanReminderCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case morning
    case water
    case evening
    case windDown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Morning check-in"
        case .water: "Water pace"
        case .evening: "Evening routine"
        case .windDown: "Wind-down"
        }
    }

    var detail: String {
        switch self {
        case .morning: "After you wake: log last night's sleep and see today's priorities."
        case .water: "Only if you're behind the pace for your own goal."
        case .evening: "If a plan action is still open in the evening."
        case .windDown: "30 minutes before your planned bedtime."
        }
    }

    /// Higher fires first when the daily cap bites.
    var priority: Int {
        switch self {
        case .windDown: 4
        case .morning: 3
        case .evening: 2
        case .water: 1
        }
    }

    var deepLink: String {
        switch self {
        case .morning: "aiscend://plan/sleep"
        case .water: "aiscend://plan/water"
        case .evening, .windDown: "aiscend://plan"
        }
    }
}

enum PlanReminderIntensity: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case gentle
    case standard
    case persistent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gentle: "Gentle"
        case .standard: "Standard"
        case .persistent: "Persistent"
        }
    }

    var detail: String {
        switch self {
        case .gentle: "Fewest nudges: one water check, plus morning and wind-down."
        case .standard: "Two water checks and an evening nudge if something's open."
        case .persistent: "One follow-up if you haven't checked in or finished, still within your daily limit."
        }
    }

    /// Points across the waking day (0 = wake, 1 = an hour before bed) to check water pace.
    var waterCheckpoints: [Double] {
        switch self {
        case .gentle: [0.55]
        case .standard: [0.45, 0.75]
        case .persistent: [0.35, 0.6, 0.8]
        }
    }
}

struct PlanReminderSettings: Codable, Equatable, Sendable {
    var isEnabled = false
    var intensity: PlanReminderIntensity = .standard
    var enabledCategories: Set<PlanReminderCategory> = Set(PlanReminderCategory.allCases)
    var quietStartMinutes = 22 * 60 + 30
    var quietEndMinutes = 7 * 60
    var dailyCap = 4
    /// Category → snoozed until.
    var snoozedUntil: [String: Date] = [:]
    /// Category → day key it's skipped for. `all` skips everything that day.
    var skippedDays: [String: String] = [:]

    static let capRange = 1...6

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        intensity = try container.decodeIfPresent(PlanReminderIntensity.self, forKey: .intensity) ?? .standard
        enabledCategories = try container.decodeIfPresent(Set<PlanReminderCategory>.self, forKey: .enabledCategories)
            ?? Set(PlanReminderCategory.allCases)
        quietStartMinutes = try container.decodeIfPresent(Int.self, forKey: .quietStartMinutes) ?? 22 * 60 + 30
        quietEndMinutes = try container.decodeIfPresent(Int.self, forKey: .quietEndMinutes) ?? 7 * 60
        dailyCap = try container.decodeIfPresent(Int.self, forKey: .dailyCap) ?? 4
        snoozedUntil = try container.decodeIfPresent([String: Date].self, forKey: .snoozedUntil) ?? [:]
        skippedDays = try container.decodeIfPresent([String: String].self, forKey: .skippedDays) ?? [:]
    }

    func isQuiet(minutesOfDay minutes: Int) -> Bool {
        let start = quietStartMinutes
        let end = quietEndMinutes
        guard start != end else { return false }
        return start < end ? (minutes >= start && minutes < end) : (minutes >= start || minutes < end)
    }

    func isSkipped(_ category: PlanReminderCategory, dayKey: String) -> Bool {
        skippedDays[category.rawValue] == dayKey || skippedDays["all"] == dayKey
    }
}

struct PlanReminderContext: Equatable, Sendable {
    var wakeMinutes: Int
    var bedMinutes: Int
    var sleepCheckedIn: Bool
    var openActionCount: Int
    var nextActionTitle: String?
    var waterLoggedMl: Int
    var waterGoalMl: Int
    var waterServingLabel: String

    static let fallback = PlanReminderContext(
        wakeMinutes: 7 * 60, bedMinutes: 23 * 60, sleepCheckedIn: false, openActionCount: 0,
        nextActionTitle: nil, waterLoggedMl: 0, waterGoalMl: HydrationGoalProfile.defaultTargetMl,
        waterServingLabel: "a glass"
    )
}

struct PlannedPlanReminder: Equatable, Hashable, Sendable {
    let identifier: String
    let category: PlanReminderCategory
    let fireDate: Date
    let title: String
    let body: String
}

enum PlanReminderPlanner {
    static let identifierPrefix = "aiscend.plan."

    static func plan(
        settings: PlanReminderSettings,
        context: PlanReminderContext,
        now: Date,
        calendar: Calendar = .current
    ) -> [PlannedPlanReminder] {
        guard settings.isEnabled else { return [] }
        let startOfToday = calendar.startOfDay(for: now)
        guard let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) else { return [] }

        let today = candidates(settings: settings, context: context, day: startOfToday, isToday: true, now: now, calendar: calendar)
        // Tomorrow's morning check-in is always worth having pending in case the app isn't opened.
        let tomorrow = candidates(
            settings: settings,
            context: PlanReminderContext(
                wakeMinutes: context.wakeMinutes, bedMinutes: context.bedMinutes, sleepCheckedIn: false,
                openActionCount: 1, nextActionTitle: nil, waterLoggedMl: 0, waterGoalMl: context.waterGoalMl,
                waterServingLabel: context.waterServingLabel
            ),
            day: startOfTomorrow, isToday: false, now: now, calendar: calendar
        ).filter { $0.category == .morning }

        return capped(today, cap: settings.dailyCap) + capped(tomorrow, cap: settings.dailyCap)
    }

    private static func capped(_ reminders: [PlannedPlanReminder], cap: Int) -> [PlannedPlanReminder] {
        Array(
            reminders
                .sorted { ($0.category.priority, $1.fireDate) > ($1.category.priority, $0.fireDate) }
                .prefix(max(cap, 0))
        )
        .sorted { $0.fireDate < $1.fireDate }
    }

    private static func candidates(
        settings: PlanReminderSettings,
        context: PlanReminderContext,
        day: Date,
        isToday: Bool,
        now: Date,
        calendar: Calendar
    ) -> [PlannedPlanReminder] {
        let dayKey = PlanDay.key(for: day, calendar: calendar)
        var result: [PlannedPlanReminder] = []

        func at(_ minutes: Int) -> Date? {
            // Minutes past midnight of `day`; values past 24h roll into the next day.
            calendar.date(byAdding: .minute, value: minutes, to: day)
        }

        func add(_ category: PlanReminderCategory, minutes: Int, index: Int, title: String, body: String) {
            guard settings.enabledCategories.contains(category), !settings.isSkipped(category, dayKey: dayKey),
                  let fire = at(minutes), fire > now.addingTimeInterval(60)
            else { return }
            if let snoozed = settings.snoozedUntil[category.rawValue], fire < snoozed { return }
            let minuteOfDay = ((minutes % 1440) + 1440) % 1440
            guard !settings.isQuiet(minutesOfDay: minuteOfDay) else { return }
            result.append(
                PlannedPlanReminder(
                    identifier: "\(identifierPrefix)\(category.rawValue).\(dayKey.replacingOccurrences(of: "-", with: "")).\(index)",
                    category: category,
                    fireDate: fire,
                    title: title,
                    body: body
                )
            )
        }

        let wake = context.wakeMinutes
        var bed = context.bedMinutes
        if bed <= wake { bed += 1440 }

        // Morning
        if !context.sleepCheckedIn || context.openActionCount > 0 {
            let body = isToday && context.sleepCheckedIn
                ? (context.nextActionTitle.map { "Your next step is ready: \($0)." } ?? "Your next step is ready.")
                : "One quick sleep check-in, then today's plan."
            add(.morning, minutes: wake + 30, index: 0, title: "Good morning", body: body)
            if settings.intensity == .persistent, !context.sleepCheckedIn {
                add(.morning, minutes: wake + 150, index: 1, title: "Quick check-in", body: "Log last night's sleep. It takes ten seconds.")
            }
        }

        // Water: only checkpoints where today's current total would already be behind pace.
        if isToday, context.waterGoalMl > 0, context.waterLoggedMl < context.waterGoalMl {
            let windowEnd = bed - 60
            for (index, fraction) in settings.intensity.waterCheckpoints.enumerated() {
                let minutes = wake + Int(Double(windowEnd - wake) * fraction)
                let expected = Int(Double(context.waterGoalMl) * fraction)
                guard context.waterLoggedMl < expected - Int(Double(context.waterGoalMl) * 0.15) else { continue }
                add(
                    .water, minutes: minutes, index: index,
                    title: "Water check",
                    body: "\(context.waterServingLabel.prefix(1).uppercased() + context.waterServingLabel.dropFirst()) now keeps you on pace. No need to catch up all at once."
                )
            }
        }

        // Evening: the remaining routine action.
        if isToday, context.openActionCount > 0 {
            let title = context.nextActionTitle ?? "Your plan"
            add(.evening, minutes: bed - 180, index: 0, title: "Still open today", body: "\(title). A couple of minutes now keeps today on track.")
            if settings.intensity == .persistent {
                add(.evening, minutes: bed - 90, index: 1, title: "Last nudge for today", body: "\(title) is still open. Skip it if today isn't the day.")
            }
        }

        // Wind-down
        add(.windDown, minutes: bed - 30, index: 0, title: "Wind-down time", body: "Bedtime is \(PlanClock.label(bed)). Phone on charge, lights low.")

        // A snoozed reminder comes back once, at the snooze time, if it still applies.
        if isToday {
            for category in PlanReminderCategory.allCases {
                guard let until = settings.snoozedUntil[category.rawValue], until > now,
                      calendar.isDate(until, inSameDayAs: day)
                else { continue }
                let stillRelevant: Bool
                switch category {
                case .morning: stillRelevant = !context.sleepCheckedIn || context.openActionCount > 0
                case .water: stillRelevant = context.waterLoggedMl < context.waterGoalMl
                case .evening: stillRelevant = context.openActionCount > 0
                case .windDown: stillRelevant = true
                }
                guard stillRelevant else { continue }
                let minutes = Int(until.timeIntervalSince(day) / 60)
                add(category, minutes: minutes, index: 9, title: category.title, body: "Snoozed reminder: your plan is ready when you are.")
            }
        }
        return result
    }
}

// MARK: - Scheduler

@MainActor
final class PlanReminderScheduler: ObservableObject {
    static let shared = PlanReminderScheduler()

    static let notificationCategoryID = "aiscend.plan.reminder"
    static let snoozeActionID = "aiscend.plan.snooze"
    static let skipTodayActionID = "aiscend.plan.skipToday"

    static var notificationCategory: UNNotificationCategory {
        UNNotificationCategory(
            identifier: notificationCategoryID,
            actions: [
                UNNotificationAction(identifier: snoozeActionID, title: "Snooze 1 hour", options: []),
                UNNotificationAction(identifier: skipTodayActionID, title: "Skip today", options: [])
            ],
            intentIdentifiers: [],
            options: []
        )
    }

    @Published private(set) var settings: PlanReminderSettings
    @Published private(set) var pending: [PlannedPlanReminder] = []
    private var lastContext: PlanReminderContext = .fallback
    private let defaults: UserDefaults
    private let center: UNUserNotificationCenter?
    private nonisolated static let key = "aiscend.dailyPlan.reminders.v1"

    init(defaults: UserDefaults = .standard, center: UNUserNotificationCenter? = .current()) {
        self.defaults = defaults
        self.center = center
        if let data = defaults.data(forKey: Self.key), let decoded = try? JSONDecoder().decode(PlanReminderSettings.self, from: data) {
            settings = decoded
        } else {
            settings = PlanReminderSettings()
        }
    }

    /// True once plan reminders cover water and bedtime, so the older generic
    /// hydration and sleep notifications stand down instead of duplicating them.
    nonisolated static var managesDailyHabits: Bool {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(PlanReminderSettings.self, from: data)
        else { return false }
        return settings.isEnabled
    }

    func update(_ mutate: (inout PlanReminderSettings) -> Void) {
        let wasEnabled = settings.isEnabled
        var copy = settings
        let before = copy.enabledCategories
        mutate(&copy)
        copy.dailyCap = min(max(copy.dailyCap, PlanReminderSettings.capRange.lowerBound), PlanReminderSettings.capRange.upperBound)
        settings = copy
        persist()
        if wasEnabled, !copy.isEnabled {
            DailyPlanAnalytics.log(.reminderDisabled, ["category": "all"])
        }
        for category in before.subtracting(copy.enabledCategories) {
            DailyPlanAnalytics.log(.reminderDisabled, ["category": category.rawValue])
        }
        Task { await sync() }
    }

    func sync(context: PlanReminderContext? = nil, now: Date = .now) async {
        if let context { lastContext = context }
        pruneExpired(now: now)
        let planned = PlanReminderPlanner.plan(settings: settings, context: lastContext, now: now)
        pending = planned
        guard let center else { return }
        let existing = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(PlanReminderPlanner.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: existing)

        guard settings.isEnabled else { return }
        let authorization = await center.notificationSettings().authorizationStatus
        guard authorization == .authorized || authorization == .provisional || authorization == .ephemeral else { return }

        for reminder in planned {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            content.categoryIdentifier = Self.notificationCategoryID
            content.threadIdentifier = "aiscend.plan"
            content.userInfo = ["deep_link": reminder.category.deepLink, "plan_category": reminder.category.rawValue]
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(
                identifier: reminder.identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            try? await center.add(request)
        }
    }

    /// Called from the notification delegate for plan notifications.
    func handle(actionIdentifier: String, category rawCategory: String?, now: Date = .now) async {
        let category = rawCategory.flatMap(PlanReminderCategory.init(rawValue:))
        switch actionIdentifier {
        case Self.snoozeActionID:
            guard let category else { return }
            settings.snoozedUntil[category.rawValue] = now.addingTimeInterval(3600)
            persist()
            DailyPlanAnalytics.log(.reminderSnoozed, ["category": category.rawValue])
            await sync(now: now)
        case Self.skipTodayActionID:
            settings.skippedDays[category?.rawValue ?? "all"] = PlanDay.key(for: now)
            persist()
            DailyPlanAnalytics.log(.reminderSkippedToday, ["category": category?.rawValue ?? "all"])
            await sync(now: now)
        default:
            DailyPlanAnalytics.log(.reminderOpened, ["category": category?.rawValue ?? "unknown"])
        }
    }

    private func pruneExpired(now: Date) {
        let today = PlanDay.key(for: now)
        let snoozed = settings.snoozedUntil.filter { $0.value > now }
        let skipped = settings.skippedDays.filter { $0.value >= today }
        guard snoozed != settings.snoozedUntil || skipped != settings.skippedDays else { return }
        settings.snoozedUntil = snoozed
        settings.skippedDays = skipped
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
