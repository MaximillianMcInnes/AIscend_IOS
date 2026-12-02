//
//  ConnectedSources.swift
//  AIscend
//
//  Merges Apple Health with Fitbit (read through Google Health) so the same walk,
//  meal or night is never counted twice, and lists the apps that reach AIscend
//  through Apple Health. Pure logic, unit tested in ConnectedSourcesTests.
//

import Foundation

enum FitnessDataSource: String, Sendable {
    case appleHealth
    case fitbit

    var title: String {
        switch self {
        case .appleHealth: "Apple Health"
        case .fitbit: "Fitbit"
        }
    }
}

enum FitnessMetric: String, CaseIterable, Sendable {
    case steps, activeMinutes, caloriesEaten, sleep, restingHeartRate
}

/// Calories and macros eaten on one day, as one app logged them.
struct NutritionDay: Equatable, Sendable {
    var kcal: Double
    var proteinGrams: Double?
    var carbsGrams: Double?
    var fatGrams: Double?
}

/// One metric per day comes from one source only.
enum FitnessMerge {
    /// Steps and active minutes measure the same movement on every device, so the larger
    /// reading wins: a phone left on a desk undercounts, it never adds the wrist's steps.
    static func larger(health: Double?, fitbit: Double?) -> (value: Double, source: FitnessDataSource)? {
        switch (health, fitbit) {
        case let (h?, f?): f > h ? (f, .fitbit) : (h, .appleHealth)
        case let (h?, nil): (h, .appleHealth)
        case let (nil, f?): (f, .fitbit)
        case (nil, nil): nil
        }
    }

    /// Logged food, sleep and heart rate: Apple Health first, Fitbit only fills a gap.
    static func healthFirst<T>(health: T?, fitbit: T?) -> (value: T, source: FitnessDataSource)? {
        if let health { return (health, .appleHealth) }
        if let fitbit { return (fitbit, .fitbit) }
        return nil
    }

    static func stepDays(health: [Date: Int], fitbit: [Date: Int]) -> [Date: Int] {
        health.merging(fitbit, uniquingKeysWith: max)
    }

    /// Health nights with measured sleep stay; empty ones are filled from Fitbit for the
    /// same wake day. Most recent first, like `HealthDataManager.sleepNights`.
    static func sleepNights(health: [HealthSleepNight], fitbit: [HealthSleepNight]) -> [HealthSleepNight] {
        var byDay = Dictionary(fitbit.map { ($0.wakeDay, $0) }, uniquingKeysWith: { $1 })
        for night in health where night.asleepSeconds > 0 || byDay[night.wakeDay] == nil {
            byDay[night.wakeDay] = night
        }
        return byDay.values.sorted { $0.wakeDay > $1.wakeDay }
    }

    /// Groups Fitbit sleep sessions into nights using Health's 18:00 → 18:00 window, so a
    /// nap and the night before it land on the same wake day as they would from Health.
    static func nights(
        fromSessions sessions: [(start: Date, end: Date, asleepSeconds: TimeInterval)],
        calendar: Calendar = .current
    ) -> [HealthSleepNight] {
        var grouped: [Date: (asleep: TimeInterval, intervals: [DateInterval])] = [:]
        for session in sessions where session.end > session.start {
            let endDay = calendar.startOfDay(for: session.end)
            let wakeDay = calendar.component(.hour, from: session.end) < 18
                ? endDay
                : (calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay)
            var entry = grouped[wakeDay] ?? (0, [])
            entry.asleep += session.asleepSeconds
            entry.intervals.append(DateInterval(start: session.start, end: session.end))
            grouped[wakeDay] = entry
        }
        return grouped
            .map { HealthSleepNight(wakeDay: $0.key, asleepSeconds: $0.value.asleep, inBedOrAsleep: $0.value.intervals) }
            .sorted { $0.wakeDay > $1.wakeDay }
    }
}

/// An app that writes into Apple Health (HKSource), seen in the last 30 days.
struct HealthSourceInfo: Hashable, Sendable {
    let name: String
    let bundleIdentifier: String
}

/// How to switch on Apple Health sharing in another app. Paths come from each app's own
/// help pages (checked 2026-12-02); menus move, so the copy says where, not every tap.
struct ConnectedAppGuide: Identifiable, Sendable {
    enum Kind: Sendable { case food, fitness }

    let id: String
    let name: String
    let symbol: String
    let kind: Kind
    let howTo: String
    /// Lowercased fragments matched against an HKSource's bundle ID or name.
    let matchFragments: [String]

    func matches(_ source: HealthSourceInfo) -> Bool {
        let haystack = (source.bundleIdentifier + " " + source.name).lowercased()
        return matchFragments.contains { haystack.contains($0) }
    }

    static let all: [ConnectedAppGuide] = [
        ConnectedAppGuide(id: "myfitnesspal", name: "MyFitnessPal", symbol: "fork.knife", kind: .food,
                          howTo: "In MyFitnessPal go to More › Apps & Devices › Apple Health and tap Connect. Allow nutrition.",
                          matchFragments: ["myfitnesspal"]),
        ConnectedAppGuide(id: "loseit", name: "Lose It!", symbol: "fork.knife", kind: .food,
                          howTo: "In Lose It! go to Profile › Automatic Tracking › Apple Health and turn on what to share.",
                          matchFragments: ["loseit", "lose it", "fitnow"]),
        ConnectedAppGuide(id: "cronometer", name: "Cronometer", symbol: "fork.knife", kind: .food,
                          howTo: "In Cronometer go to More › Connect Apps & Devices › Apple Health. Allow nutrition.",
                          matchFragments: ["cronometer"]),
        ConnectedAppGuide(id: "macrofactor", name: "MacroFactor", symbol: "fork.knife", kind: .food,
                          howTo: "In MacroFactor go to More › Integrations › Apple Health and let it write nutrition.",
                          matchFragments: ["macrofactor"]),
        ConnectedAppGuide(id: "yazio", name: "YAZIO", symbol: "fork.knife", kind: .food,
                          howTo: "In YAZIO go to Profile › Automatic tracking › Apple Health and tap Connect.",
                          matchFragments: ["yazio"]),
        ConnectedAppGuide(id: "garmin", name: "Garmin Connect", symbol: "applewatch", kind: .fitness,
                          howTo: "In Garmin Connect open Settings, find Apple Health under connected apps, and turn on steps and sleep.",
                          matchFragments: ["garmin"]),
        ConnectedAppGuide(id: "oura", name: "Oura", symbol: "circle.circle", kind: .fitness,
                          howTo: "In Oura go to Settings › Data sharing › Apple Health and turn on Connect to Health.",
                          matchFragments: ["ouraring", "com.oura"]),
        ConnectedAppGuide(id: "whoop", name: "WHOOP", symbol: "waveform.path.ecg", kind: .fitness,
                          howTo: "In WHOOP go to More › App Settings › Integrations › Apple Health and tap Connect.",
                          matchFragments: ["whoop"]),
        ConnectedAppGuide(id: "strava", name: "Strava", symbol: "figure.run", kind: .fitness,
                          howTo: "In Strava go to You › Settings › Manage Apps and Devices › Health and tap Connect.",
                          matchFragments: ["strava"])
    ]
}
