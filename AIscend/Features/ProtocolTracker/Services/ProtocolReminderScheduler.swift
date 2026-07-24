//
//  ProtocolReminderScheduler.swift
//  AIscend
//

import Foundation
import UserNotifications

enum ProtocolReminderScheduler {
    static func scheduleIfConfigured(_ protocolItem: AIScendProtocol) async {
        guard let hour = protocolItem.reminderHour,
              let minute = protocolItem.reminderMinute,
              protocolItem.frequencyType != .asNeeded else { return }

        let center = UNUserNotificationCenter.current()
        let prefix = "aiscend.protocol.\(protocolItem.id)."
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })

        let weekdays: [Int]
        switch protocolItem.frequencyType {
        case .daily: weekdays = Array(1...7)
        case .weekly: weekdays = [protocolItem.frequencyDays.first ?? Calendar.current.component(.weekday, from: protocolItem.startDate)]
        case .customDays: weekdays = protocolItem.frequencyDays
        case .asNeeded: weekdays = []
        }

        for weekday in weekdays {
            let content = UNMutableNotificationContent()
            content.title = "Tracker reminder"
            content.body = "A scheduled tracker entry is ready to review."
            content.sound = .default
            content.userInfo = ["protocolId": protocolItem.id]
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday),
                repeats: true
            )
            let request = UNNotificationRequest(identifier: "\(prefix)\(weekday)", content: content, trigger: trigger)
            try? await center.add(request)
        }
        PeptideCatalogueLogger.event("reminder_scheduled", id: protocolItem.id)
    }
}
