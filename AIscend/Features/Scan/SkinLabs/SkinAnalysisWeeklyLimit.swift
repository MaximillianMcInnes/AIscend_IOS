//
//  SkinAnalysisWeeklyLimit.swift
//  AIscend
//

import Foundation

struct SkinAnalysisWeeklyAllowance: Hashable, Sendable {
    let used: Int
    let maximum: Int
    let resetsAt: Date

    var remaining: Int { max(0, maximum - used) }
    var canStartAnalysis: Bool { remaining > 0 }

    var usageLabel: String {
        "\(min(used, maximum)) of \(maximum) used this week"
    }

    var availabilityMessage: String {
        if canStartAnalysis {
            return remaining == 1
                ? "1 skin analysis remaining this week"
                : "\(remaining) skin analyses remaining this week"
        }
        return "Weekly limit reached. Available again \(resetsAt.formatted(date: .abbreviated, time: .omitted))."
    }
}

struct SkinAnalysisWeeklyLimitPolicy: Sendable {
    static let maximumAnalyses = 2

    static var appDefault: SkinAnalysisWeeklyLimitPolicy {
        SkinAnalysisWeeklyLimitPolicy()
    }

    private let calendar: Calendar
    private let maximumAnalyses: Int

    init(
        calendar: Calendar = .autoupdatingCurrent,
        maximumAnalyses: Int = SkinAnalysisWeeklyLimitPolicy.maximumAnalyses
    ) {
        self.calendar = calendar
        self.maximumAnalyses = max(1, maximumAnalyses)
    }

    func allowance(for scans: [SavedSkinScan], now: Date = .now) -> SkinAnalysisWeeklyAllowance {
        allowance(for: scans.map(\.createdAt), now: now)
    }

    func allowance(for dates: [Date], now: Date = .now) -> SkinAnalysisWeeklyAllowance {
        let week = calendar.dateInterval(of: .weekOfYear, for: now)
            ?? DateInterval(start: now, duration: 7 * 24 * 60 * 60)
        let used = dates.filter { week.contains($0) }.count
        return SkinAnalysisWeeklyAllowance(
            used: used,
            maximum: maximumAnalyses,
            resetsAt: week.end
        )
    }
}
