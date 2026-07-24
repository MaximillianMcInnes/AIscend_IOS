//
//  ProtocolScheduler.swift
//  AIscend
//

import Foundation

enum ProtocolScheduler {
    static func nextScheduledDate(for protocolItem: AIScendProtocol, after date: Date = .now) -> Date? {
        guard protocolItem.status == .active else {
            return nil
        }

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: max(date, protocolItem.startDate))

        switch protocolItem.frequencyType {
        case .daily:
            return start
        case .weekly:
            return calendar.nextDate(after: date, matching: DateComponents(weekday: protocolItem.frequencyDays.first ?? 2), matchingPolicy: .nextTime)
        case .customDays:
            return protocolItem.frequencyDays
                .compactMap { weekday in
                    calendar.nextDate(after: date, matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime)
                }
                .min()
        case .asNeeded:
            return nil
        }
    }

    static func upcomingLogs(protocols: [AIScendProtocol], userId: String, after date: Date = .now) -> [DoseLog] {
        protocols.compactMap { protocolItem in
            guard let scheduledFor = nextScheduledDate(for: protocolItem, after: date) else {
                return nil
            }

            return DoseLog(
                id: "upcoming-\(protocolItem.id)",
                userId: userId,
                protocolId: protocolItem.id,
                doseAmount: protocolItem.doseAmount,
                doseUnit: protocolItem.doseUnit,
                takenAt: nil,
                scheduledFor: scheduledFor,
                status: .upcoming,
                injectionSite: nil,
                notes: "",
                sideEffects: [],
                createdAt: date
            )
        }
    }

    static func scheduledDates(
        for protocolItem: AIScendProtocol,
        from startDate: Date,
        through endDate: Date
    ) -> [Date] {
        guard protocolItem.status == .active, startDate <= endDate, protocolItem.doseAmount > 0 else {
            return []
        }

        let calendar = Calendar.current
        let start = max(startDate, protocolItem.startDate)

        switch protocolItem.frequencyType {
        case .daily:
            return strideDates(from: start, through: endDate, component: .day, value: 1)
        case .weekly:
            return weeklyDates(for: protocolItem.frequencyDays.first, from: start, through: endDate, calendar: calendar)
        case .customDays:
            return protocolItem.frequencyDays
                .flatMap { weeklyDates(for: $0, from: start, through: endDate, calendar: calendar) }
                .sorted()
        case .asNeeded:
            return []
        }
    }

    private static func weeklyDates(for weekday: Int?, from startDate: Date, through endDate: Date, calendar: Calendar) -> [Date] {
        guard let weekday else { return [] }
        var dates: [Date] = []
        var cursor = calendar.nextDate(
            after: calendar.date(byAdding: .second, value: -1, to: startDate) ?? startDate,
            matching: DateComponents(weekday: weekday),
            matchingPolicy: .nextTime
        )

        while let date = cursor, date <= endDate {
            dates.append(date)
            cursor = calendar.date(byAdding: .day, value: 7, to: date)
        }

        return dates
    }

    private static func strideDates(from startDate: Date, through endDate: Date, component: Calendar.Component, value: Int) -> [Date] {
        var dates: [Date] = []
        var cursor = startDate
        while cursor <= endDate {
            dates.append(cursor)
            guard let next = Calendar.current.date(byAdding: component, value: value, to: cursor), next > cursor else {
                break
            }
            cursor = next
        }
        return dates
    }
}
