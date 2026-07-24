//
//  ProtocolNotificationTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ProtocolNotificationTests {
    @Test func oldPreferencesDecodeProtocolTrackingEnabledByDefault() throws {
        let oldPayload = """
        {
          "notificationsEnabled": true,
          "routineRemindersEnabled": true,
          "streakRemindersEnabled": true,
          "hydrationRemindersEnabled": true,
          "dailyPhotoRemindersEnabled": true,
          "scanProgressRemindersEnabled": true,
          "comebackRemindersEnabled": true,
          "preferredReminderHour": 20,
          "preferredReminderMinute": 30,
          "maxNotificationsPerDay": 2,
          "notificationTone": "motivational",
          "hasRequestedPermissionAfterFirstAction": false
        }
        """.data(using: .utf8)!

        let preferences = try JSONDecoder().decode(AIScendNotificationPreferences.self, from: oldPayload)

        #expect(preferences.protocolTrackingRemindersEnabled)
    }

    @MainActor
    @Test func cancelAllIdentifiersIncludeProtocolTracking() {
        #expect(NotificationManager.allAIScendNotificationIdentifiers.contains("aiscend.notifications.smart.protocolTracking"))
    }

    @MainActor
    @Test func protocolReminderCandidateAppearsOnlyWhenActionsAreOpen() {
        let suiteName = "ProtocolNotificationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let manager = NotificationManager(defaults: defaults)

        var openContext = AIScendNotificationContext.empty
        openContext.openProtocolActionCount = 2
        openContext.primaryProtocolActionTitle = "Rate focus"
        openContext.followedStackTitles = ["Cognitive Performance Tracker"]

        var completedContext = openContext
        completedContext.hasCompletedProtocolChecklistToday = true

        #expect(manager.candidateCategoriesForTesting(context: openContext).contains(.protocolTracking))
        #expect(!manager.candidateCategoriesForTesting(context: completedContext).contains(.protocolTracking))
        #expect(!manager.candidateCategoriesForTesting(context: .empty).contains(.protocolTracking))
    }
}
