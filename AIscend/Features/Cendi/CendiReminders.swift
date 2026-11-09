//
//  CendiReminders.swift
//  AIscend
//
//  Accountability in Cendi's voice, with the user's limits applied to every
//  reminder system (smart nudges, the retention plan, routine reminders and
//  the sleep coach).
//
//  Rules the schedulers follow:
//  - Copy only states what the app knows: an open step, a logged streak, a
//    finished day. Cendi never "noticed" anything the app can't observe.
//  - No guilt, no threats about lost progress, no "Cendi misses you".
//  - Check-ins ("nudges") obey pause, quiet hours, the daily limit and a
//    45-minute spacing so trackers never stack. Reminders the user set for a
//    specific time (skin care, water slots, sleep) obey pause only, and push
//    nearby nudges out of the way instead of sitting next to them.
//  - Copy rotates by calendar day, so the same category never repeats the same
//    words on consecutive days.
//

import Foundation
import UserNotifications

// MARK: - Settings

enum CendiCelebrationLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case full
    case subtle
    case minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .full: "Full"
        case .subtle: "Subtle"
        case .minimal: "Minimal"
        }
    }

    var detail: String {
        switch self {
        case .full: "Cendi throws a proper party when you finish the day."
        case .subtle: "A small nod for every step, no big party."
        case .minimal: "No celebration animations. Progress still saves."
        }
    }
}

struct CendiReminderSettings: Codable, Equatable, Sendable {
    /// Nil when reminders aren't paused. `Date.distantFuture` means "until I turn them back on".
    var pausedUntil: Date?
    var quietHoursEnabled = true
    var quietStartMinutes = 22 * 60 + 30
    var quietEndMinutes = 7 * 60 + 30
    var celebration: CendiCelebrationLevel = .full

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pausedUntil = try container.decodeIfPresent(Date.self, forKey: .pausedUntil)
        quietHoursEnabled = try container.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? true
        quietStartMinutes = try container.decodeIfPresent(Int.self, forKey: .quietStartMinutes) ?? 22 * 60 + 30
        quietEndMinutes = try container.decodeIfPresent(Int.self, forKey: .quietEndMinutes) ?? 7 * 60 + 30
        celebration = (try? container.decodeIfPresent(CendiCelebrationLevel.self, forKey: .celebration)) ?? .full
    }

    func isPaused(at now: Date) -> Bool {
        guard let pausedUntil else { return false }
        return pausedUntil > now
    }

    func isQuiet(minutesOfDay minutes: Int) -> Bool {
        guard quietHoursEnabled, quietStartMinutes != quietEndMinutes else { return false }
        let start = quietStartMinutes
        let end = quietEndMinutes
        return start < end ? (minutes >= start && minutes < end) : (minutes >= start || minutes < end)
    }
}

enum CendiReminderSettingsStore {
    static let key = "aiscend.cendi.reminders.v1"

    static func load(defaults: UserDefaults = .standard) -> CendiReminderSettings {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(CendiReminderSettings.self, from: data)
        else { return CendiReminderSettings() }
        return decoded
    }

    static func save(_ settings: CendiReminderSettings, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }

    static var celebration: CendiCelebrationLevel { load().celebration }
}

// MARK: - Gate

enum CendiReminderKind: Sendable {
    /// Cendi decided to check in. Every limit applies.
    case nudge
    /// The user chose this time (skin care, water slots, sleep). Only pause applies.
    case scheduled
}

enum CendiReminderGate {
    /// Two reminders closer than this read as a pile-up.
    static let spacing: TimeInterval = 45 * 60

    /// Identifier prefixes of reminders Cendi schedules on its own; these count
    /// toward the daily limit and give way to reminders the user scheduled.
    static let nudgePrefixes = [
        "aiscend.notifications.smart.",
        "aiscend.retention.",
        "aiscend.intelligent.",
        "aiscend.growth.later."
    ]

    static func isNudge(_ identifier: String) -> Bool {
        nudgePrefixes.contains { identifier.hasPrefix($0) }
    }

    /// Pause and quiet-hours check for one reminder.
    /// - Parameter fireDate: nil for a repeating trigger (it has no end, so it can't
    ///   be "after" a pause and is skipped while paused).
    static func allows(
        kind: CendiReminderKind,
        fireDate: Date?,
        minutesOfDay: Int,
        settings: CendiReminderSettings,
        now: Date = .now
    ) -> Bool {
        if settings.isPaused(at: now) {
            guard let fireDate, let until = settings.pausedUntil, fireDate >= until else { return false }
        }
        if kind == .nudge, settings.isQuiet(minutesOfDay: minutesOfDay) {
            return false
        }
        return true
    }

    /// Whether a nudge at `fireDate` would crowd an existing reminder or go over the day's limit.
    /// - Parameter pending: next fire date of every other pending AIscend reminder, by identifier.
    static func isCrowded(
        fireDate: Date,
        pending: [String: Date],
        dailyLimit: Int,
        calendar: Calendar = .current
    ) -> Bool {
        if pending.values.contains(where: { abs($0.timeIntervalSince(fireDate)) < spacing }) {
            return true
        }
        let sameDayNudges = pending.filter { isNudge($0.key) && calendar.isDate($0.value, inSameDayAs: fireDate) }
        return sameDayNudges.count >= max(dailyLimit, 1)
    }

    static func nextFireDate(of trigger: UNNotificationTrigger?) -> Date? {
        switch trigger {
        case let calendar as UNCalendarNotificationTrigger: calendar.nextTriggerDate()
        case let interval as UNTimeIntervalNotificationTrigger: interval.nextTriggerDate()
        default: nil
        }
    }

    static func pendingFireDates(center: UNUserNotificationCenter = .current()) async -> [String: Date] {
        var result: [String: Date] = [:]
        for request in await center.pendingNotificationRequests() where request.identifier.hasPrefix("aiscend.") {
            if let date = nextFireDate(of: request.trigger) {
                result[request.identifier] = date
            }
        }
        return result
    }
}

// MARK: - Voice

struct CendiReminderCopy: Equatable, Sendable {
    let title: String
    let body: String
}

/// Cendi's reminder lines: warm, short, a little playful, and only about things the
/// app actually knows. Each function returns the line for one day; rotation by
/// calendar day keeps consecutive days from repeating.
enum CendiReminderVoice {
    /// Days since a fixed reference in the given calendar, so rotation follows local days.
    static func dayOrdinal(_ date: Date, calendar: Calendar = .current) -> Int {
        let reference = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1)) ?? .distantPast
        return calendar.dateComponents([.day], from: reference, to: calendar.startOfDay(for: date)).day ?? 0
    }

    static func pick(_ options: [CendiReminderCopy], on date: Date, salt: Int = 0, calendar: Calendar = .current) -> CendiReminderCopy {
        guard !options.isEmpty else { return CendiReminderCopy(title: "AIscend", body: "Your plan is ready.") }
        let index = ((dayOrdinal(date, calendar: calendar) + salt) % options.count + options.count) % options.count
        return options[index]
    }

    // MARK: Today

    /// Today's plan still has open steps. `nextStep` is the real next step when known.
    static func routine(nextStep: String?, remaining: Int?, streak: Int, on date: Date) -> CendiReminderCopy {
        if let nextStep {
            let left = remaining.map { $0 > 1 ? " \($0) steps left today." : "" } ?? ""
            return pick([
                CendiReminderCopy(title: "Next up: \(nextStep)", body: "A couple of minutes and it’s done.\(left)"),
                CendiReminderCopy(title: "Cendi here 👋", body: "\(nextStep) is next on your plan. Want to knock it out?"),
                CendiReminderCopy(title: "\(nextStep) is ready", body: "Small step, then the rest of your evening is yours.")
            ], on: date, salt: 1)
        }
        if streak > 0 {
            return pick([
                CendiReminderCopy(title: "Day \(streak + 1) is open", body: "One step from your plan keeps the run going."),
                CendiReminderCopy(title: "Cendi here 👋", body: "Your plan for today is ready. Start with the easiest step.")
            ], on: date, salt: 1)
        }
        return pick([
            CendiReminderCopy(title: "Your plan is ready", body: "Pick one step. Two minutes is plenty."),
            CendiReminderCopy(title: "Cendi here 👋", body: "Today’s plan is waiting whenever you are."),
            CendiReminderCopy(title: "One small step?", body: "Your routine is set up. Start with whatever feels easiest.")
        ], on: date, salt: 1)
    }

    /// Evening check when today's plan is open and a streak is running.
    static func streakEvening(streak: Int, on date: Date) -> CendiReminderCopy {
        pick([
            CendiReminderCopy(title: "\(streak) days and counting", body: "One step before midnight makes it \(streak + 1). Short version counts."),
            CendiReminderCopy(title: "Evening check-in", body: "Your \(streak)-day run is still open for today. One quick step does it."),
            CendiReminderCopy(title: "Cendi here 🌙", body: "Still time for one step today. Your \(streak)-day streak is ready for another.")
        ], on: date, salt: 2)
    }

    static func hydration(on date: Date) -> CendiReminderCopy {
        pick([
            CendiReminderCopy(title: "Water check 💧", body: "Nothing logged yet today. A glass now counts."),
            CendiReminderCopy(title: "Sip break?", body: "Log your first glass and your water ring starts filling."),
            CendiReminderCopy(title: "Cendi’s holding a glass", body: "No water logged today yet. One tap adds it.")
        ], on: date, salt: 3)
    }

    static func dailyPhoto(on date: Date) -> CendiReminderCopy {
        pick([
            CendiReminderCopy(title: "Progress photo time 📸", body: "Same light, same angle. Future you will want this one."),
            CendiReminderCopy(title: "Today’s photo", body: "Ten seconds keeps your timeline complete."),
            CendiReminderCopy(title: "Cendi here 📸", body: "Today’s progress photo is still open.")
        ], on: date, salt: 4)
    }

    static func scanProgress(daysSinceScan days: Int, on date: Date) -> CendiReminderCopy {
        pick([
            CendiReminderCopy(title: "\(days) days since your last scan", body: "Enough time to compare. Want to see what changed?"),
            CendiReminderCopy(title: "Rescan ready", body: "It’s been \(days) days. A fresh scan shows your trend.")
        ], on: date, salt: 5)
    }

    static func protocolCheck(stackTitle: String?, action: String?, openCount: Int, on date: Date) -> CendiReminderCopy {
        let title = stackTitle.map { "\($0) check-in" } ?? "Protocol check-in"
        let body = action.map { "\($0) is still open today." }
            ?? "\(openCount) tracking \(openCount == 1 ? "action is" : "actions are") still open today."
        return CendiReminderCopy(title: title, body: body)
    }

    // MARK: Ahead of time (retention plan)

    /// A day ahead, assuming the app isn't opened in between. Only says what will still be true.
    static func dailyNudge(
        streak: Int,
        freezesUsed: Int,
        freezesLeft: Int,
        hadStreak: Bool,
        kickstartDay: Int?,
        kickstartGoal: Int,
        finishedYesterday: Bool,
        on date: Date
    ) -> CendiReminderCopy {
        if streak > 0, freezesUsed > 0 {
            let left = freezesLeft > 0
                ? "\(freezesLeft) \(freezesLeft == 1 ? "freeze" : "freezes") still saved."
                : "One step today keeps it going."
            return CendiReminderCopy(title: "A freeze kept your \(streak)-day streak", body: "That’s what they’re for. \(left)")
        }

        if let kickstartDay {
            if kickstartDay >= kickstartGoal {
                return CendiReminderCopy(title: "Day \(kickstartGoal) of \(kickstartGoal)", body: "Finish the kickstart today and earn a streak freeze 🎉")
            }
            return pick([
                CendiReminderCopy(title: "Day \(kickstartDay) of \(kickstartGoal)", body: finishedYesterday
                    ? "Yesterday’s done ✓. Two minutes today and \(kickstartGoal - kickstartDay) to go."
                    : "Two minutes today. \(kickstartGoal - kickstartDay) to go after this one."),
                CendiReminderCopy(title: "Day \(kickstartDay) of \(kickstartGoal)", body: "Your kickstart is ready. One step is enough.")
            ], on: date, salt: 6)
        }

        if streak > 0 {
            let milestone = [7, 14, 30, 60, 100].first { $0 == streak + 1 }
            if let milestone {
                return CendiReminderCopy(title: "\(milestone) days is one step away", body: "One check-in today gets you there.")
            }
            return pick([
                CendiReminderCopy(title: "\(streak)-day streak", body: finishedYesterday
                    ? "Yesterday’s plan: done. Today’s is ready when you are."
                    : "One step today keeps it rolling."),
                CendiReminderCopy(title: "Cendi here 👋", body: "Day \(streak + 1) is open. Start with the easiest step.")
            ], on: date, salt: 6)
        }

        if hadStreak {
            return pick([
                CendiReminderCopy(title: "Fresh start today", body: "Everything you’ve done is still saved. Day 1 takes two minutes."),
                CendiReminderCopy(title: "Ready when you are", body: "Your history’s all here. One step starts a new run.")
            ], on: date, salt: 6)
        }

        return pick([
            CendiReminderCopy(title: "Your routine is ready", body: "One small step today starts a new streak."),
            CendiReminderCopy(title: "Cendi here 👋", body: "Your plan’s set. Pick one step and call it a win.")
        ], on: date, salt: 6)
    }

    /// After a break. Friendly, one easy action, no guilt.
    static func comeback(daysAway: Int, kickstartActive: Bool) -> CendiReminderCopy {
        switch daysAway {
        case ..<7:
            return kickstartActive
                ? CendiReminderCopy(title: "Your kickstart’s still here", body: "Plan and progress are saved. Day 1 is one step.")
                : CendiReminderCopy(title: "Hey, it’s Cendi 👋", body: "Your plan and history are saved. One step picks it back up.")
        case 7:
            return CendiReminderCopy(title: "Whenever you’re ready", body: "Your routine’s where you left it. Start with a quick check-in.")
        case 14:
            return CendiReminderCopy(title: "Two weeks is a good gap for a scan", body: "A fresh scan shows what changed. No prep needed.")
        default:
            return CendiReminderCopy(title: "A month of change to look at", body: "Take a fresh scan and compare. Your history is all still here.")
        }
    }

    // MARK: Scheduled by the user

    static func skinCare(isMorning: Bool, stepCount: Int, firstStep: String?, on date: Date) -> CendiReminderCopy {
        let minutes = max(2, stepCount + 1)
        let start = firstStep.map { " Start with \($0.lowercased())." } ?? ""
        let title = isMorning ? "Morning skin care" : "Evening skin care"
        return pick([
            CendiReminderCopy(title: title, body: "\(stepCount) steps · about \(minutes) min.\(start)"),
            CendiReminderCopy(title: isMorning ? "Spa band on ☀️" : "Spa band on 🌙", body: "Your \(isMorning ? "morning" : "evening") skin care is ready. About \(minutes) min."),
        ], on: date, salt: isMorning ? 7 : 8)
    }

    static func waterSlot(target: String, on date: Date, slot: Int) -> CendiReminderCopy {
        pick([
            CendiReminderCopy(title: "Water check 💧", body: "Time for a glass. Today’s target is \(target)."),
            CendiReminderCopy(title: "Sip break", body: "A glass now keeps you on pace for \(target)."),
            CendiReminderCopy(title: "Cendi’s holding a glass", body: "Small sips add up. Target today: \(target).")
        ], on: date, salt: 9 + slot)
    }

    static func remindLater(taskTitle: String) -> CendiReminderCopy {
        CendiReminderCopy(title: "Reminder: \(taskTitle)", body: "You asked me to bring this back. It only takes a minute.")
    }

    // MARK: Sleep

    /// Replaces the old pre-bed roast: a friendly heads-up with the real times.
    static func windDownCheck(planned: String, bedBy: String, isShort: Bool, on date: Date) -> CendiReminderCopy {
        if isShort {
            return pick([
                CendiReminderCopy(title: "Wind-down time 🌙", body: "You’ve planned \(planned) tonight. Bed by \(bedBy) gets you more."),
                CendiReminderCopy(title: "Cendi’s putting the night cap on", body: "Lights low soon. Bed by \(bedBy) is the plan.")
            ], on: date, salt: 10)
        }
        return CendiReminderCopy(title: "Wind-down time 🌙", body: "Screens down soon. Bed around \(bedBy).")
    }
}
