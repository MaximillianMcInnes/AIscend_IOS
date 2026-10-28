//
//  AIscendDayKey.swift
//  AIscend
//
//  "yyyy-MM-dd" day keys in the user's calendar and time zone. These are built and
//  parsed in tight loops (streaks, week summaries, every routine row), so they use
//  Calendar components instead of creating a DateFormatter on each call.
//

import Foundation

enum AIscendDayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return format(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    /// Start of that day in `calendar`, or nil when the key is not a valid date.
    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let pieces = key.split(separator: "-", omittingEmptySubsequences: false)
        guard pieces.count == 3,
              let year = Int(pieces[0]), let month = Int(pieces[1]), let day = Int(pieces[2]),
              (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components),
              calendar.component(.day, from: date) == day else { return nil }
        return date
    }

    private static func format(year: Int, month: Int, day: Int) -> String {
        let y = String(year)
        let paddedYear = y.count >= 4 ? y : String(repeating: "0", count: 4 - y.count) + y
        return "\(paddedYear)-\(month < 10 ? "0" : "")\(month)-\(day < 10 ? "0" : "")\(day)"
    }
}
