//
//  GrowthCalendar.swift
//  AIscend
//

import Foundation

/// Owns all Growth System local-day boundaries. Historical documents keep both
/// this date key and the IANA timezone used to create it so travel never silently
/// re-buckets old actions.
struct GrowthCalendar: Hashable, Sendable {
    let timeZoneIdentifier: String

    init(timeZoneIdentifier: String) {
        self.timeZoneIdentifier = Self.validatedTimeZoneIdentifier(timeZoneIdentifier)
    }

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 0)!
    }

    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = timeZone
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }

    func dateKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    func date(from dateKey: String) -> Date? {
        let values = dateKey.split(separator: "-").compactMap { Int($0) }
        guard values.count == 3 else { return nil }
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = timeZone
        components.year = values[0]
        components.month = values[1]
        components.day = values[2]
        components.hour = 12
        return calendar.date(from: components)
    }

    func addingDays(_ value: Int, to dateKey: String) -> String? {
        guard
            let date = date(from: dateKey),
            let adjusted = calendar.date(byAdding: .day, value: value, to: date)
        else {
            return nil
        }
        return self.dateKey(for: adjusted)
    }

    func dayGap(from startDateKey: String, to endDateKey: String) -> Int? {
        guard let start = date(from: startDateKey), let end = date(from: endDateKey) else {
            return nil
        }
        return calendar.dateComponents([.day], from: start, to: end).day
    }

    func trailingDateKeys(endingAt endDateKey: String, count: Int) -> [String] {
        guard count > 0 else { return [] }
        return (0..<count).compactMap { offset in
            addingDays(-(count - 1 - offset), to: endDateKey)
        }
    }

    static func validatedTimeZoneIdentifier(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return TimeZone(identifier: trimmed)?.identifier ?? "UTC"
    }
}
