//
//  MiniCalendarDots.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerMiniCalendarDots: View {
    let logs: [DoseLog]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(weekDates, id: \.self) { date in
                VStack(spacing: 6) {
                    Text(date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)

                    Circle()
                        .fill(color(for: date))
                        .frame(width: 10, height: 10)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var weekDates: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (-3...3).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    private func color(for date: Date) -> Color {
        let calendar = Calendar.current
        guard let log = logs.first(where: { calendar.isDate($0.scheduledFor, inSameDayAs: date) }) else {
            return Color.white.opacity(0.12)
        }

        return ProtocolTrackerTheme.doseStatusColor(for: log.status)
    }
}
