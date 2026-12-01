//
//  StepDayLog.swift
//  AIscend
//
//  Daily step totals kept on this iPhone, whichever source read them (Apple Health or
//  the iPhone motion sensor), so disconnecting Health or the motion coprocessor's
//  7-day limit no longer wipes step history. A day's total only grows, so saving
//  keeps the larger total per day.
//
//  Steps stay on this iPhone only (user's decision, 2026-12-01). Every read and write
//  goes through this store, as plain Codable per-day records.
//
//  Also: active minutes from CoreMotion activity samples, as a pure function.
//

import Foundation

enum StepDayLog {
    /// One saved day.
    struct Day: Codable, Equatable {
        /// "yyyy-MM-dd" in the user's calendar.
        let day: String
        let steps: Int
    }

    // An upload would also need the 3 privacy lines (CendiIntroView, HealthConnectView, NSMotionUsageDescription) and the App Store privacy label changed.
    static let storageKey = "aiscend.health.stepDays.v1"
    /// Over a year of days.
    static let maxDays = 400

    /// The saved records, newest first.
    static func records(defaults: UserDefaults) -> [Day] {
        defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode([Day].self, from: $0) } ?? []
    }

    /// "yyyy-MM-dd" → steps, for lookups.
    static func load(defaults: UserDefaults) -> [String: Int] {
        Dictionary(records(defaults: defaults).map { ($0.day, $0.steps) }, uniquingKeysWith: max)
    }

    /// Saves the days, keeping the larger total per day, and returns what's saved.
    @discardableResult
    static func record(_ days: [String: Int], defaults: UserDefaults) -> [String: Int] {
        let stored = load(defaults: defaults)
        let next = merged(stored, days.filter { $0.value > 0 })
        if next != stored,
           let data = try? JSONEncoder().encode(next.map { Day(day: $0.key, steps: $0.value) }.sorted { $0.day > $1.day }) {
            defaults.set(data, forKey: storageKey)
        }
        return next
    }

    static func merged(_ a: [String: Int], _ b: [String: Int]) -> [String: Int] {
        let all = a.merging(b, uniquingKeysWith: max)
        guard all.count > maxDays else { return all }
        // "yyyy-MM-dd" sorts by date, so the newest days are kept.
        return Dictionary(uniqueKeysWithValues: all.sorted { $0.key > $1.key }.prefix(maxDays).map { ($0.key, $0.value) })
    }
}

/// Minutes spent walking or running, from CoreMotion activity samples.
enum ActiveMinutes {
    /// One activity sample: when it began and whether it was walking or running
    /// (with more than low confidence).
    struct Sample: Equatable {
        let start: Date
        let isActive: Bool
    }

    /// A walking stretch with no newer sample for longer than this is cut here, so a
    /// gap in the record never turns into hours of "walking".
    static let maxSegment: TimeInterval = 30 * 60

    /// Each active sample lasts until the next sample (or `end`), capped at `maxSegment`.
    static func minutes(_ samples: [Sample], end: Date) -> Int {
        let sorted = samples.sorted { $0.start < $1.start }
        var seconds: TimeInterval = 0
        for (index, sample) in sorted.enumerated() where sample.isActive {
            let next = index + 1 < sorted.count ? sorted[index + 1].start : end
            seconds += min(max(next.timeIntervalSince(sample.start), 0), maxSegment)
        }
        return Int(seconds / 60)
    }
}
