//
//  GrowthTimelineServices.swift
//  AIscend
//

import Foundation

enum GrowthTimelinePeriod: String, CaseIterable, Identifiable, Sendable {
    case dayOne = "day_1"
    case thirtyDays = "30_days"
    case ninetyDays = "90_days"
    case sixMonths = "6_months"
    case oneYear = "1_year"
    case allTime = "all_time"

    var id: String { rawValue }

    func startDate(now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .dayOne, .allTime: nil
        case .thirtyDays: calendar.date(byAdding: .day, value: -30, to: now)
        case .ninetyDays: calendar.date(byAdding: .day, value: -90, to: now)
        case .sixMonths: calendar.date(byAdding: .month, value: -6, to: now)
        case .oneYear: calendar.date(byAdding: .year, value: -1, to: now)
        }
    }
}

struct GrowthTimelineCursor: Codable, Hashable, Sendable {
    let occurredAt: Date
    let eventID: String
}

struct GrowthTimelinePage: Sendable {
    let events: [GrowthProgressEvent]
    let nextCursor: GrowthTimelineCursor?
    let hasMore: Bool
}

struct SinceJoiningSummary: Hashable, Sendable {
    let meaningfulDays: Int
    let scanCount: Int
    let completedActionCount: Int
    let measurableImprovementCount: Int
    let lastThirtyDayConsistency: Double
}

struct GrowthTimelineService: Sendable {
    func page(
        from events: [GrowthProgressEvent],
        period: GrowthTimelinePeriod,
        cursor: GrowthTimelineCursor? = nil,
        limit: Int = 40,
        now: Date = .now
    ) -> GrowthTimelinePage {
        let safeLimit = min(max(limit, 1), 100)
        let start = period.startDate(now: now)
        let periodEvents: [GrowthProgressEvent]
        if period == .dayOne, let firstDate = events.map(\.occurredAt).min() {
            let calendar = Calendar.current
            let dayStart = calendar.startOfDay(for: firstDate)
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? firstDate.addingTimeInterval(86_400)
            periodEvents = events.filter { $0.occurredAt >= dayStart && $0.occurredAt < dayEnd }
        } else {
            periodEvents = events.filter { start == nil || $0.occurredAt >= start! }
        }
        let sorted = periodEvents
            .filter { event in
                guard let cursor else { return true }
                if event.occurredAt != cursor.occurredAt { return event.occurredAt < cursor.occurredAt }
                return event.id < cursor.eventID
            }
            .sorted {
                if $0.occurredAt != $1.occurredAt { return $0.occurredAt > $1.occurredAt }
                return $0.id > $1.id
            }
        let values = Array(sorted.prefix(safeLimit))
        let hasMore = sorted.count > values.count
        let next = hasMore ? values.last.map { GrowthTimelineCursor(occurredAt: $0.occurredAt, eventID: $0.id) } : nil
        return GrowthTimelinePage(events: values, nextCursor: next, hasMore: hasMore)
    }

    func sinceJoiningSummary(
        profile: UserGrowthProfile,
        scanCount: Int,
        completedActionCount: Int,
        events: [GrowthProgressEvent]
    ) -> SinceJoiningSummary {
        let measurable = events.filter {
            $0.previousValue != nil
                && $0.currentValue != nil
                && $0.previousValue != $0.currentValue
                && $0.metadata["observational"] != "invalid"
        }.count
        return SinceJoiningSummary(
            meaningfulDays: max(profile.currentConsistency.lifetimeQualifiedDays, 0),
            scanCount: max(scanCount, 0),
            completedActionCount: max(completedActionCount, 0),
            measurableImprovementCount: measurable,
            lastThirtyDayConsistency: min(max(profile.currentConsistency.thirtyDayRate, 0), 1)
        )
    }
}

struct ProgressMetricComparison: Hashable, Sendable {
    let metricID: String
    let title: String
    let previousValue: Double
    let currentValue: Double
    let unit: String
    let absoluteChange: Double
    let percentageChange: Double?
    let previousDate: Date
    let currentDate: Date
    let observational: Bool
}

struct ProgressComparisonService: Sendable {
    func comparison(
        metricID: String,
        events: [GrowthProgressEvent]
    ) -> ProgressMetricComparison? {
        let measured = events
            .filter { event in
                event.metadata["metricID"] == metricID
                    && event.currentValue?.isFinite == true
                    && !(event.unit?.isEmpty ?? true)
            }
            .sorted { $0.occurredAt < $1.occurredAt }
        guard let first = measured.first,
              let last = measured.last,
              first.id != last.id,
              first.unit == last.unit,
              let previous = first.currentValue,
              let current = last.currentValue,
              let unit = currentUnit(first.unit)
        else { return nil }
        let supportsPercentage = first.metadata["supportsPercentageChange"] == "true"
            && last.metadata["supportsPercentageChange"] == "true"
            && previous != 0
        return ProgressMetricComparison(
            metricID: metricID,
            title: last.title,
            previousValue: previous,
            currentValue: current,
            unit: unit,
            absoluteChange: current - previous,
            percentageChange: supportsPercentage ? ((current - previous) / abs(previous)) * 100 : nil,
            previousDate: first.occurredAt,
            currentDate: last.occurredAt,
            observational: true
        )
    }

    private func currentUnit(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
