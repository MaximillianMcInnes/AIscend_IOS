//
//  HealthSleepImport.swift
//  AIscend
//
//  Turns Apple Health sleep samples into nights, one source per night: when WHOOP and
//  an Apple Watch both wrote the same night, the one with the most measured sleep is
//  used on its own, never added to the other. Shared with the widget target, like the
//  rest of Core/Health. Pure logic, unit tested in SleepImportTests.
//

import Foundation

/// One Apple Health sleep sample, reduced to what the import needs.
struct HealthSleepSample: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case asleep, inBed, awake }

    let interval: DateInterval
    let kind: Kind
    /// Who wrote it, as shown to the user ("WHOOP", "Apple Watch").
    let sourceName: String
}

enum HealthSleepImport {
    /// Builds one night from every sample that touches its window, using a single source.
    static func night(wakeDay: Date, window: DateInterval, samples: [HealthSleepSample]) -> HealthSleepNight {
        func clip(_ interval: DateInterval) -> DateInterval? {
            let start = max(interval.start, window.start)
            let end = min(interval.end, window.end)
            return end > start ? DateInterval(start: start, end: end) : nil
        }
        var bySource: [String: (asleep: [DateInterval], inBedOrAsleep: [DateInterval])] = [:]
        for sample in samples where sample.kind != .awake {
            guard let clipped = clip(sample.interval) else { continue }
            var entry = bySource[sample.sourceName] ?? ([], [])
            if sample.kind == .asleep { entry.asleep.append(clipped) }
            entry.inBedOrAsleep.append(clipped)
            bySource[sample.sourceName] = entry
        }
        // Most measured sleep wins, then most time covered, then name, so the pick is stable.
        let ranked = bySource.map { name, value in
            (name: name,
             asleep: HealthDataManager.mergedDuration(of: value.asleep),
             covered: HealthDataManager.mergedDuration(of: value.inBedOrAsleep),
             intervals: value.inBedOrAsleep)
        }
        .sorted { ($0.asleep, $0.covered, $1.name) > ($1.asleep, $1.covered, $0.name) }

        guard let primary = ranked.first else {
            return HealthSleepNight(wakeDay: wakeDay, asleepSeconds: 0, inBedOrAsleep: [])
        }
        return HealthSleepNight(
            wakeDay: wakeDay,
            asleepSeconds: primary.asleep,
            inBedOrAsleep: primary.intervals.sorted { $0.start < $1.start },
            sourceName: primary.name
        )
    }

    /// Apple's own sources carry the device's personal name ("Max's Apple Watch"), so
    /// they're shown by device type; every other app by its own name.
    static func displayName(sourceName: String, bundleIdentifier: String, productType: String?) -> String {
        guard bundleIdentifier.lowercased().hasPrefix("com.apple") else { return sourceName }
        if productType?.hasPrefix("Watch") == true { return "Apple Watch" }
        if productType?.hasPrefix("iPhone") == true { return "iPhone" }
        return "Apple Health"
    }

    /// "From WHOOP via Apple Health", or "From Apple Health" when Health is the source itself.
    static func sourceLine(_ sourceName: String?) -> String {
        guard let sourceName, sourceName != "Apple Health" else { return "From Apple Health" }
        return "From \(sourceName) via Apple Health"
    }
}
