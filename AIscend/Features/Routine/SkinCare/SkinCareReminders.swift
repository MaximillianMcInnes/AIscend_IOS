//
//  SkinCareReminders.swift
//  AIscend
//
//  Opt-in morning and evening skin care reminders at times the user picks (off by
//  default). Evening reminders follow the routine's night plan: on a retinoid night
//  the reminder says so, other nights say it's a recovery night. Exact user-chosen
//  times, so they're scheduled directly rather than through Cendi's nudge limits.
//  Every id starts with `aiscend.skincare.` (NotificationManager clears that prefix).
//

import SwiftUI
import UserNotifications

struct SkinCareReminderPreferences: Codable, Equatable {
    var morningEnabled = false
    var morningMinutes = 7 * 60 + 30
    var eveningEnabled = false
    var eveningMinutes = 21 * 60 + 30

    private static let key = "aiscend.skincare.reminders.v1"

    static func load(defaults: UserDefaults = .standard) -> SkinCareReminderPreferences {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? .init()
    }

    func save(defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

enum SkinCareReminderScheduler {
    static let prefix = "aiscend.skincare."

    struct Plan: Equatable {
        let identifier: String
        let period: SkinCareSessionPeriod
        /// Calendar weekday (1 = Sunday), or nil for every day.
        let weekday: Int?
        let minutes: Int
        let title: String
        let body: String
    }

    /// One daily morning reminder; evenings are per weekday when a night plan exists,
    /// so retinoid nights and recovery nights each get the right wording.
    static func plans(_ preferences: SkinCareReminderPreferences, nightPlan: SkinCareNightPlan?) -> [Plan] {
        var plans: [Plan] = []
        if preferences.morningEnabled {
            plans.append(Plan(
                identifier: "\(prefix)am.daily", period: .morning, weekday: nil, minutes: preferences.morningMinutes,
                title: "Morning skin care", body: "Cleanse, moisturise, then SPF last."
            ))
        }
        guard preferences.eveningEnabled else { return plans }
        let schedule = nightPlan?.activeByWeekday ?? [:]
        guard !schedule.isEmpty else {
            plans.append(Plan(
                identifier: "\(prefix)pm.daily", period: .evening, weekday: nil, minutes: preferences.eveningMinutes,
                title: "Evening skin care", body: "Your evening routine is ready when you are."
            ))
            return plans
        }
        for weekday in 1...7 {
            plans.append(Plan(
                identifier: "\(prefix)pm.\(weekday)", period: .evening, weekday: weekday, minutes: preferences.eveningMinutes,
                title: "Evening skin care", body: eveningBody(schedule[weekday].flatMap(SkinCareActive.init(rawValue:)))
            ))
        }
        return plans
    }

    static func eveningBody(_ active: SkinCareActive?) -> String {
        switch active {
        case .retinol: "Retinol night: about a pea-sized amount on clean, dry skin, then moisturise."
        case .prescribed: "Treatment night: use it exactly as prescribed, then moisturise."
        case let active?: "\(active.shortName.prefix(1).uppercased() + active.shortName.dropFirst()) night: thin layer on dry skin, then moisturise."
        case nil: "Recovery night: no actives tonight. Cleanse and moisturise."
        }
    }

    /// Replaces every pending skin care reminder, then reports what iOS confirms.
    @MainActor
    static func apply(
        _ preferences: SkinCareReminderPreferences,
        nightPlan: SkinCareNightPlan?,
        appNotificationsEnabled: Bool
    ) async -> SleepReminderScheduler.Status {
        await cancelAll()
        let plans = plans(preferences, nightPlan: nightPlan)
        guard !plans.isEmpty else { return .off }
        guard appNotificationsEnabled else { return .offInApp }
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return .blockedInSettings
        }
        for plan in plans {
            var components = DateComponents()
            components.hour = plan.minutes / 60
            components.minute = plan.minutes % 60
            components.weekday = plan.weekday
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            content.userInfo = ["deep_link": plan.period == .morning ? "aiscend://routine/skincare/am" : "aiscend://routine/skincare/pm"]
            try? await center.add(UNNotificationRequest(
                identifier: plan.identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            ))
        }
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
        guard !pending.isEmpty else { return .notConfirmed }
        let next = pending.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min()
        return .scheduled(count: pending.count, next: next)
    }

    /// Re-applies saved reminders without asking for permission, e.g. after the night plan changed.
    @MainActor
    static func refreshIfEnabled(nightPlan: SkinCareNightPlan?, notificationManager: NotificationManager) async {
        let preferences = SkinCareReminderPreferences.load()
        guard preferences.morningEnabled || preferences.eveningEnabled,
              !notificationManager.cendiSettings.isPaused(at: .now) else { return }
        _ = await apply(preferences, nightPlan: nightPlan, appNotificationsEnabled: notificationManager.preferences.notificationsEnabled)
    }

    static func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

/// Morning and evening reminder times, opened from the session's settings menu.
struct SkinCareRemindersSheet: View {
    let nightPlan: SkinCareNightPlan?
    @ObservedObject var notificationManager: NotificationManager
    let onDone: () -> Void

    @State private var preferences = SkinCareReminderPreferences.load()
    @State private var status: SleepReminderScheduler.Status?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Morning reminder", isOn: $preferences.morningEnabled)
                        .accessibilityIdentifier("skin-reminder-am")
                    if preferences.morningEnabled {
                        DatePicker("Time", selection: minutesBinding(\.morningMinutes), displayedComponents: .hourAndMinute)
                    }
                    Toggle("Evening reminder", isOn: $preferences.eveningEnabled)
                        .accessibilityIdentifier("skin-reminder-pm")
                    if preferences.eveningEnabled {
                        DatePicker("Time", selection: minutesBinding(\.eveningMinutes), displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let nights = activeNightsText {
                            Text(nights)
                        }
                        statusLine
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Skin care reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task(id: preferences) {
            preferences.save()
            await apply(requestIfNeeded: preferences.morningEnabled || preferences.eveningEnabled)
        }
    }

    /// The night plan in words, e.g. "Evening reminders follow your night plan: retinol on Mon, Wed, Fri."
    private var activeNightsText: String? {
        guard preferences.eveningEnabled, let schedule = nightPlan?.activeByWeekday, !schedule.isEmpty else { return nil }
        let symbols = Calendar.current.shortWeekdaySymbols
        let grouped = Dictionary(grouping: schedule.keys.sorted()) { schedule[$0] ?? "" }
        let parts = grouped.keys.sorted().compactMap { raw -> String? in
            guard let active = SkinCareActive(rawValue: raw), let days = grouped[raw] else { return nil }
            return "\(active.shortName) on \(days.map { symbols[$0 - 1] }.joined(separator: ", "))"
        }
        return "Evening reminders follow your night plan: \(parts.joined(separator: "; ")). Other nights are recovery nights."
    }

    @ViewBuilder
    private var statusLine: some View {
        switch status {
        case .scheduled(let count, _):
            Label("\(count) reminder\(count == 1 ? "" : "s") scheduled", systemImage: "bell.fill")
        case .blockedInSettings:
            Label("Notifications are off for AIscend in iPhone Settings, so reminders can't be shown.", systemImage: "bell.slash.fill")
                .foregroundStyle(AIscendTheme.Colors.warning)
        case .offInApp:
            Label("All notifications are off in AIscend's notification settings.", systemImage: "bell.slash.fill")
                .foregroundStyle(AIscendTheme.Colors.warning)
        case .notConfirmed:
            Label("iOS didn't confirm the reminders. Try turning them off and on again.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(AIscendTheme.Colors.warning)
        case .off, nil:
            EmptyView()
        }
    }

    private func minutesBinding(_ keyPath: WritableKeyPath<SkinCareReminderPreferences, Int>) -> Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: preferences[keyPath: keyPath] / 60, minute: preferences[keyPath: keyPath] % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            preferences[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }

    private func apply(requestIfNeeded: Bool) async {
        // While "Pause all reminders" is on, nothing is scheduled; resuming re-applies them.
        guard !notificationManager.cendiSettings.isPaused(at: .now) else {
            await SkinCareReminderScheduler.cancelAll()
            status = nil
            return
        }
        if requestIfNeeded {
            _ = await notificationManager.requestPermission()
        }
        status = await SkinCareReminderScheduler.apply(
            preferences,
            nightPlan: nightPlan,
            appNotificationsEnabled: notificationManager.preferences.notificationsEnabled
        )
    }
}
