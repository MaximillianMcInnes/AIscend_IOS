//
//  SleepImport.swift
//  AIscend
//
//  Sleep from trackers. WHOOP, Oura, Garmin, Apple Watch, Eight Sleep and other apps
//  write their nights to Apple Health; AIscend reads them back here and shows them as
//  nights in the sleep coach next to the user's own logs.
//
//  Two rules:
//  - One source per night. When several apps wrote the same night, the one with the
//    most measured sleep is used on its own, never added to another. A night the user
//    logged themselves always wins over an imported one.
//  - Imported nights stay on this iPhone. They're rebuilt from Apple Health every time
//    and never saved in SleepLogStore, so they're never uploaded or backed up. Editing
//    or rating one saves a normal log, which is backed up like any other.
//
//  Reading Health one source per night is HealthSleepImport (Core/Health, shared with
//  the widget). Pure logic, unit tested in SleepImportTests.
//

import Foundation

enum SleepNightMerge {
    /// The user's logs plus Apple Health nights for mornings they didn't log: one night
    /// per morning, newest first. Imported nights use the tracker's main block (in bed or
    /// asleep, gaps under an hour joined) as bed and wake times, and are never rated.
    static func nights(
        entries: [SleepLogEntry],
        health: [HealthSleepNight],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [SleepLogEntry] {
        let logged = Set(entries.map(\.wakeDayKey))
        var imported: [String: SleepLogEntry] = [:]
        for night in health {
            guard let block = SleepCoach.mainBlock(of: night), block.end <= now.addingTimeInterval(300) else { continue }
            let entry = SleepLogEntry(
                id: "health-\(PlanDay.key(for: block.end, calendar: calendar))",
                bedtime: block.start,
                wakeTime: block.end,
                timeZoneIdentifier: calendar.timeZone.identifier,
                source: .appleHealth,
                createdAt: block.end,
                sourceName: night.sourceName
            )
            guard !logged.contains(entry.wakeDayKey), imported[entry.wakeDayKey] == nil else { continue }
            imported[entry.wakeDayKey] = entry
        }
        return (entries + imported.values).sorted { $0.wakeTime > $1.wakeTime }
    }

    /// Last night among `nights`: the one whose wake morning is today in the current zone,
    /// or in the zone it was logged in when travelling (as `SleepLogStore.lastNight`).
    static func lastNight(in nights: [SleepLogEntry], now: Date = .now, calendar: Calendar = .current) -> SleepLogEntry? {
        let today = PlanDay.key(for: now, calendar: calendar)
        return nights.first { $0.wakeDayKey == today || PlanDay.key(for: $0.wakeTime, calendar: calendar) == today }
    }

    /// Distinct apps behind the imported nights, most nights first.
    static func importedSources(_ nights: [SleepLogEntry]) -> [String] {
        var counts: [String: Int] = [:]
        for night in nights where night.isImported {
            counts[night.sourceName ?? "Apple Health", default: 0] += 1
        }
        return counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }
}
