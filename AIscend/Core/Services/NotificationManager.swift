//
//  NotificationManager.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import SwiftUI
import UserNotifications

enum AIScendReminderKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case dailyCheckIn
    case streakProtection
    case routine
    case waterTracking
    case electrolyteTracking

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dailyCheckIn:
            "Daily check-in"
        case .streakProtection:
            "Streak protection"
        case .routine:
            "Routine reminder"
        case .waterTracking:
            "Water tracking"
        case .electrolyteTracking:
            "Electrolyte tracking"
        }
    }

    var subtitle: String {
        switch self {
        case .dailyCheckIn:
            "A clean nightly nudge to close the day."
        case .streakProtection:
            "A stronger reminder before the chain is exposed."
        case .routine:
            "A lighter prompt to move the plan forward early."
        case .waterTracking:
            "A midday nudge to log water before the gap gets big."
        case .electrolyteTracking:
            "A practical prompt to check sodium, potassium, and balance."
        }
    }

    fileprivate var legacyIdentifier: String {
        switch self {
        case .dailyCheckIn:
            "aiscend.notifications.dailyCheckIn"
        case .streakProtection:
            "aiscend.notifications.streakProtection"
        case .routine:
            "aiscend.notifications.routine"
        case .waterTracking:
            "aiscend.notifications.waterTracking"
        case .electrolyteTracking:
            "aiscend.notifications.electrolyteTracking"
        }
    }
}

enum AIScendNotificationCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case routineReminder
    case streakRisk
    case hydrationNudge
    case dailyPhoto
    case scanProgress
    case comebackReminder
    case protocolTracking

    var id: String { rawValue }

    var title: String {
        switch self {
        case .routineReminder:
            "Routine reminders"
        case .streakRisk:
            "Streak reminders"
        case .hydrationNudge:
            "Hydration reminders"
        case .dailyPhoto:
            "Daily photo reminders"
        case .scanProgress:
            "Scan progress reminders"
        case .comebackReminder:
            "Comeback reminders"
        case .protocolTracking:
            "Protocol tracking"
        }
    }

    fileprivate var identifier: String {
        "aiscend.notifications.smart.\(rawValue)"
    }
}

enum AIScendNotificationTone: String, CaseIterable, Identifiable, Codable, Sendable {
    case calm
    case motivational
    case playful
    case strict

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calm:
            "Calm"
        case .motivational:
            "Motivational"
        case .playful:
            "Playful"
        case .strict:
            "Strict"
        }
    }
}

struct AIScendNotificationContext: Hashable, Sendable {
    var currentStreak: Int
    var hasCompletedTodayRoutine: Bool
    var hasLoggedWaterToday: Bool
    var hasTakenDailyPhoto: Bool
    var daysSinceLastScan: Int?
    var bestOverallScore: Int?
    var latestOverallScore: Int?
    var routineCompletionRate: Double
    var userGoal: String?
    var missedYesterday: Bool
    var inactiveDayCount: Int
    var oftenCompletesAtNight: Bool
    var openProtocolActionCount: Int
    var primaryProtocolActionTitle: String?
    var followedStackTitles: [String]
    var hasCompletedProtocolChecklistToday: Bool

    init(
        currentStreak: Int,
        hasCompletedTodayRoutine: Bool,
        hasLoggedWaterToday: Bool,
        hasTakenDailyPhoto: Bool,
        daysSinceLastScan: Int?,
        bestOverallScore: Int?,
        latestOverallScore: Int?,
        routineCompletionRate: Double,
        userGoal: String?,
        missedYesterday: Bool,
        inactiveDayCount: Int,
        oftenCompletesAtNight: Bool,
        openProtocolActionCount: Int = 0,
        primaryProtocolActionTitle: String? = nil,
        followedStackTitles: [String] = [],
        hasCompletedProtocolChecklistToday: Bool = false
    ) {
        self.currentStreak = currentStreak
        self.hasCompletedTodayRoutine = hasCompletedTodayRoutine
        self.hasLoggedWaterToday = hasLoggedWaterToday
        self.hasTakenDailyPhoto = hasTakenDailyPhoto
        self.daysSinceLastScan = daysSinceLastScan
        self.bestOverallScore = bestOverallScore
        self.latestOverallScore = latestOverallScore
        self.routineCompletionRate = routineCompletionRate
        self.userGoal = userGoal
        self.missedYesterday = missedYesterday
        self.inactiveDayCount = inactiveDayCount
        self.oftenCompletesAtNight = oftenCompletesAtNight
        self.openProtocolActionCount = openProtocolActionCount
        self.primaryProtocolActionTitle = primaryProtocolActionTitle
        self.followedStackTitles = followedStackTitles
        self.hasCompletedProtocolChecklistToday = hasCompletedProtocolChecklistToday
    }

    static let empty = AIScendNotificationContext(
        currentStreak: 0,
        hasCompletedTodayRoutine: false,
        hasLoggedWaterToday: false,
        hasTakenDailyPhoto: false,
        daysSinceLastScan: nil,
        bestOverallScore: nil,
        latestOverallScore: nil,
        routineCompletionRate: 0,
        userGoal: nil,
        missedYesterday: false,
        inactiveDayCount: 0,
        oftenCompletesAtNight: true
    )
}

struct AIScendNotificationCopy: Hashable, Sendable {
    var title: String
    var body: String
}

struct AIScendNotificationPreferences: Codable, Hashable, Sendable {
    var notificationsEnabled: Bool
    var routineRemindersEnabled: Bool
    var streakRemindersEnabled: Bool
    var hydrationRemindersEnabled: Bool
    var dailyPhotoRemindersEnabled: Bool
    var scanProgressRemindersEnabled: Bool
    var comebackRemindersEnabled: Bool
    var protocolTrackingRemindersEnabled: Bool
    var preferredReminderHour: Int
    var preferredReminderMinute: Int
    var maxNotificationsPerDay: Int
    var notificationTone: AIScendNotificationTone
    var hasRequestedPermissionAfterFirstAction: Bool
    var routineReminderTitle: String?
    var routineReminderBody: String?
    var lastSyncedAt: Date?

    private enum CodingKeys: String, CodingKey {
        case notificationsEnabled
        case routineRemindersEnabled
        case streakRemindersEnabled
        case hydrationRemindersEnabled
        case dailyPhotoRemindersEnabled
        case scanProgressRemindersEnabled
        case comebackRemindersEnabled
        case protocolTrackingRemindersEnabled
        case preferredReminderHour
        case preferredReminderMinute
        case maxNotificationsPerDay
        case notificationTone
        case hasRequestedPermissionAfterFirstAction
        case routineReminderTitle
        case routineReminderBody
        case lastSyncedAt
        case dailyCheckInEnabled
        case streakProtectionEnabled
        case routineEnabled
        case waterTrackingEnabled
        case electrolyteTrackingEnabled
        case routineReminderHour
        case routineReminderMinute
    }

    init(
        notificationsEnabled: Bool = true,
        routineRemindersEnabled: Bool = true,
        streakRemindersEnabled: Bool = true,
        hydrationRemindersEnabled: Bool = true,
        dailyPhotoRemindersEnabled: Bool = true,
        scanProgressRemindersEnabled: Bool = true,
        comebackRemindersEnabled: Bool = true,
        protocolTrackingRemindersEnabled: Bool = true,
        preferredReminderHour: Int = 20,
        preferredReminderMinute: Int = 30,
        maxNotificationsPerDay: Int = 2,
        notificationTone: AIScendNotificationTone = .motivational,
        hasRequestedPermissionAfterFirstAction: Bool = false,
        routineReminderTitle: String? = nil,
        routineReminderBody: String? = nil,
        lastSyncedAt: Date? = nil
    ) {
        self.notificationsEnabled = notificationsEnabled
        self.routineRemindersEnabled = routineRemindersEnabled
        self.streakRemindersEnabled = streakRemindersEnabled
        self.hydrationRemindersEnabled = hydrationRemindersEnabled
        self.dailyPhotoRemindersEnabled = dailyPhotoRemindersEnabled
        self.scanProgressRemindersEnabled = scanProgressRemindersEnabled
        self.comebackRemindersEnabled = comebackRemindersEnabled
        self.protocolTrackingRemindersEnabled = protocolTrackingRemindersEnabled
        self.preferredReminderHour = min(max(preferredReminderHour, 0), 23)
        self.preferredReminderMinute = min(max(preferredReminderMinute, 0), 59)
        self.maxNotificationsPerDay = min(max(maxNotificationsPerDay, 1), 4)
        self.notificationTone = notificationTone
        self.hasRequestedPermissionAfterFirstAction = hasRequestedPermissionAfterFirstAction
        self.routineReminderTitle = routineReminderTitle
        self.routineReminderBody = routineReminderBody
        self.lastSyncedAt = lastSyncedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacyRoutine = try container.decodeIfPresent(Bool.self, forKey: .routineEnabled)
        let legacyDailyCheckIn = try container.decodeIfPresent(Bool.self, forKey: .dailyCheckInEnabled)
        let legacyStreak = try container.decodeIfPresent(Bool.self, forKey: .streakProtectionEnabled)
        let legacyWater = try container.decodeIfPresent(Bool.self, forKey: .waterTrackingEnabled)
        let legacyElectrolyte = try container.decodeIfPresent(Bool.self, forKey: .electrolyteTrackingEnabled)

        notificationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        routineRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .routineRemindersEnabled) ?? legacyRoutine ?? legacyDailyCheckIn ?? true
        streakRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .streakRemindersEnabled) ?? legacyStreak ?? true
        hydrationRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .hydrationRemindersEnabled) ?? legacyWater ?? legacyElectrolyte ?? true
        dailyPhotoRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .dailyPhotoRemindersEnabled) ?? true
        scanProgressRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .scanProgressRemindersEnabled) ?? true
        comebackRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .comebackRemindersEnabled) ?? true
        protocolTrackingRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .protocolTrackingRemindersEnabled) ?? true
        preferredReminderHour = try container.decodeIfPresent(Int.self, forKey: .preferredReminderHour)
            ?? container.decodeIfPresent(Int.self, forKey: .routineReminderHour)
            ?? 20
        preferredReminderMinute = try container.decodeIfPresent(Int.self, forKey: .preferredReminderMinute)
            ?? container.decodeIfPresent(Int.self, forKey: .routineReminderMinute)
            ?? 30
        maxNotificationsPerDay = try container.decodeIfPresent(Int.self, forKey: .maxNotificationsPerDay) ?? 2
        notificationTone = try container.decodeIfPresent(AIScendNotificationTone.self, forKey: .notificationTone) ?? .motivational
        hasRequestedPermissionAfterFirstAction = try container.decodeIfPresent(Bool.self, forKey: .hasRequestedPermissionAfterFirstAction) ?? false
        routineReminderTitle = try container.decodeIfPresent(String.self, forKey: .routineReminderTitle)
        routineReminderBody = try container.decodeIfPresent(String.self, forKey: .routineReminderBody)
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)

        preferredReminderHour = min(max(preferredReminderHour, 0), 23)
        preferredReminderMinute = min(max(preferredReminderMinute, 0), 59)
        maxNotificationsPerDay = min(max(maxNotificationsPerDay, 1), 4)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(notificationsEnabled, forKey: .notificationsEnabled)
        try container.encode(routineRemindersEnabled, forKey: .routineRemindersEnabled)
        try container.encode(streakRemindersEnabled, forKey: .streakRemindersEnabled)
        try container.encode(hydrationRemindersEnabled, forKey: .hydrationRemindersEnabled)
        try container.encode(dailyPhotoRemindersEnabled, forKey: .dailyPhotoRemindersEnabled)
        try container.encode(scanProgressRemindersEnabled, forKey: .scanProgressRemindersEnabled)
        try container.encode(comebackRemindersEnabled, forKey: .comebackRemindersEnabled)
        try container.encode(protocolTrackingRemindersEnabled, forKey: .protocolTrackingRemindersEnabled)
        try container.encode(preferredReminderHour, forKey: .preferredReminderHour)
        try container.encode(preferredReminderMinute, forKey: .preferredReminderMinute)
        try container.encode(maxNotificationsPerDay, forKey: .maxNotificationsPerDay)
        try container.encode(notificationTone, forKey: .notificationTone)
        try container.encode(hasRequestedPermissionAfterFirstAction, forKey: .hasRequestedPermissionAfterFirstAction)
        try container.encodeIfPresent(routineReminderTitle, forKey: .routineReminderTitle)
        try container.encodeIfPresent(routineReminderBody, forKey: .routineReminderBody)
        try container.encodeIfPresent(lastSyncedAt, forKey: .lastSyncedAt)
    }

    func isEnabled(_ kind: AIScendReminderKind) -> Bool {
        switch kind {
        case .dailyCheckIn, .routine:
            return routineRemindersEnabled
        case .streakProtection:
            return streakRemindersEnabled
        case .waterTracking, .electrolyteTracking:
            return hydrationRemindersEnabled
        }
    }

    func isEnabled(_ category: AIScendNotificationCategory) -> Bool {
        guard notificationsEnabled else {
            return false
        }

        switch category {
        case .routineReminder:
            return routineRemindersEnabled
        case .streakRisk:
            return streakRemindersEnabled
        case .hydrationNudge:
            return hydrationRemindersEnabled
        case .dailyPhoto:
            return dailyPhotoRemindersEnabled
        case .scanProgress:
            return scanProgressRemindersEnabled
        case .comebackReminder:
            return comebackRemindersEnabled
        case .protocolTracking:
            return protocolTrackingRemindersEnabled
        }
    }

    mutating func setEnabled(_ enabled: Bool, for kind: AIScendReminderKind) {
        switch kind {
        case .dailyCheckIn, .routine:
            routineRemindersEnabled = enabled
        case .streakProtection:
            streakRemindersEnabled = enabled
        case .waterTracking, .electrolyteTracking:
            hydrationRemindersEnabled = enabled
        }
    }

    mutating func setEnabled(_ enabled: Bool, for category: AIScendNotificationCategory) {
        switch category {
        case .routineReminder:
            routineRemindersEnabled = enabled
        case .streakRisk:
            streakRemindersEnabled = enabled
        case .hydrationNudge:
            hydrationRemindersEnabled = enabled
        case .dailyPhoto:
            dailyPhotoRemindersEnabled = enabled
        case .scanProgress:
            scanProgressRemindersEnabled = enabled
        case .comebackReminder:
            comebackRemindersEnabled = enabled
        case .protocolTracking:
            protocolTrackingRemindersEnabled = enabled
        }
    }

    var enabledCount: Int {
        [
            routineRemindersEnabled,
            streakRemindersEnabled,
            hydrationRemindersEnabled,
            dailyPhotoRemindersEnabled,
            scanProgressRemindersEnabled,
            comebackRemindersEnabled,
            protocolTrackingRemindersEnabled
        ]
        .filter { $0 }
        .count
    }

    var anyEnabled: Bool {
        notificationsEnabled && enabledCount > 0
    }

    mutating func setRoutineReminderSchedule(
        hour: Int,
        minute: Int,
        title: String,
        body: String
    ) {
        routineRemindersEnabled = true
        preferredReminderHour = min(max(hour, 0), 23)
        preferredReminderMinute = min(max(minute, 0), 59)
        routineReminderTitle = title
        routineReminderBody = body
    }
}

private struct AIScendSmartNotificationCandidate {
    var category: AIScendNotificationCategory
    var priority: Int
    var hour: Int
    var minute: Int
    var repeats: Bool
    var delayDays: Int
    var context: AIScendNotificationContext
}

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    enum AuthorizationState: Equatable {
        case unknown
        case enabled
        case denied
        case unavailable

        var badgeTitle: String {
            switch self {
            case .unknown:
                "Not Set"
            case .enabled:
                "Enabled"
            case .denied:
                "Denied"
            case .unavailable:
                "Unavailable"
            }
        }

        var detail: String {
            switch self {
            case .unknown:
                "AIscend asks after a meaningful action, then protects your routine gently."
            case .enabled:
                "Smart routine, hydration, photo, scan, and streak reminders are active."
            case .denied:
                "Notifications are currently off. You can re-enable them in Settings."
            case .unavailable:
                "Notifications are unavailable in this build."
            }
        }
    }

    @Published private(set) var authorizationState: AuthorizationState = .unknown
    @Published private(set) var preferences: AIScendNotificationPreferences

    private enum Keys {
        static let preferences = "aiscend.notifications.preferences"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder.dateDecodingStrategy = .iso8601

        if let data = defaults.data(forKey: Keys.preferences),
           let decoded = try? decoder.decode(AIScendNotificationPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = AIScendNotificationPreferences()
        }

        super.init()
        UNUserNotificationCenter.current().delegate = self
        configureNotificationCategories()
    }

    static var allAIScendNotificationIdentifiers: [String] {
        AIScendNotificationCategory.allCases.map(\.identifier)
            + AIScendReminderKind.allCases.map(\.legacyIdentifier)
            + (1...7).map { "aiscend.voice.training.\($0)" }
    }

    func candidateCategoriesForTesting(context: AIScendNotificationContext) -> [AIScendNotificationCategory] {
        smartCandidates(for: context).map(\.category)
    }

    func refreshAuthorizationStatus() async {
        let settings = await currentSettings()
        authorizationState = map(settings.authorizationStatus)
    }

    func requestPermission() async -> Bool {
        trackNotificationEvent("notification_permission_requested")

        let settings = await currentSettings()
        switch map(settings.authorizationStatus) {
        case .enabled:
            authorizationState = .enabled
            trackNotificationEvent("notification_permission_granted")
            return true
        case .denied:
            authorizationState = .denied
            trackNotificationEvent("notification_permission_denied")
            return false
        case .unavailable:
            authorizationState = .unavailable
            trackNotificationEvent("notification_permission_denied")
            return false
        case .unknown:
            let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
                    continuation.resume(returning: granted)
                }
            }

            authorizationState = granted ? .enabled : .denied
            trackNotificationEvent(granted ? "notification_permission_granted" : "notification_permission_denied")
            return granted
        }
    }

    func requestPermissionAfterMeaningfulActionIfNeeded(context: AIScendNotificationContext = .empty) async {
        guard !preferences.hasRequestedPermissionAfterFirstAction else {
            return
        }

        preferences.hasRequestedPermissionAfterFirstAction = true
        persist()

        guard await requestPermission() else {
            return
        }

        await rescheduleSmartNotifications(context: context)
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        await requestPermission()
    }

    func configureVoiceTrainingReminders(_ schedule: VoiceReminderSchedule?) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: (1...7).map { "aiscend.voice.training.\($0)" })
        guard let schedule else { return true }
        guard await requestPermission() else { return false }
        for weekday in Set(schedule.weekdays).filter({ (1...7).contains($0) }) {
            let content = UNMutableNotificationContent()
            content.title = "Comfortable voice practice"
            content.body = "A short, relaxed session is ready. Skip today if your voice feels sore or hoarse."
            content.sound = .default
            var components = DateComponents()
            components.weekday = weekday
            components.hour = min(max(schedule.hour, 0), 23)
            components.minute = min(max(schedule.minute, 0), 59)
            let request = UNNotificationRequest(identifier: "aiscend.voice.training.\(weekday)",
                content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true))
            do { try await center.add(request) }
            catch { return false }
        }
        return true
    }

    func scheduleDailyRoutineReminder(context: AIScendNotificationContext = .empty) async {
        let hour = context.oftenCompletesAtNight ? preferences.preferredReminderHour : min(preferences.preferredReminderHour, 18)
        await scheduleSmartNotification(
            category: .routineReminder,
            context: context,
            hour: hour,
            minute: preferences.preferredReminderMinute,
            repeats: true,
            delayDays: 0
        )
    }

    func scheduleStreakReminder(context: AIScendNotificationContext = .empty) async {
        await scheduleSmartNotification(
            category: .streakRisk,
            context: context,
            hour: 21,
            minute: 10,
            repeats: true,
            delayDays: 0
        )
    }

    func scheduleHydrationReminder(context: AIScendNotificationContext = .empty) async {
        await scheduleSmartNotification(
            category: .hydrationNudge,
            context: context,
            hour: 13,
            minute: 15,
            repeats: true,
            delayDays: 0
        )
    }

    func scheduleDailyPhotoReminder(context: AIScendNotificationContext = .empty) async {
        await scheduleSmartNotification(
            category: .dailyPhoto,
            context: context,
            hour: preferences.preferredReminderHour,
            minute: preferences.preferredReminderMinute,
            repeats: true,
            delayDays: 0
        )
    }

    func scheduleScanProgressReminder(context: AIScendNotificationContext = .empty) async {
        await scheduleSmartNotification(
            category: .scanProgress,
            context: context,
            hour: 10,
            minute: 30,
            repeats: false,
            delayDays: max(0, context.daysSinceLastScan == 0 ? 14 : 1)
        )
    }

    func cancelAllAIscendNotifications() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Self.allAIScendNotificationIdentifiers)
        trackNotificationEvent("notification_cancelled")
    }

    func cancelSameDayRoutineAndStreakNotifications() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            AIScendNotificationCategory.routineReminder.identifier,
            AIScendNotificationCategory.streakRisk.identifier,
            AIScendReminderKind.dailyCheckIn.legacyIdentifier,
            AIScendReminderKind.routine.legacyIdentifier,
            AIScendReminderKind.streakProtection.legacyIdentifier
        ])
        trackNotificationEvent("notification_cancelled", category: .routineReminder)
        trackNotificationEvent("notification_cancelled", category: .streakRisk)
    }

    func cancelHydrationReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            AIScendNotificationCategory.hydrationNudge.identifier,
            AIScendReminderKind.waterTracking.legacyIdentifier,
            AIScendReminderKind.electrolyteTracking.legacyIdentifier
        ])
        trackNotificationEvent("notification_cancelled", category: .hydrationNudge)
    }

    func cancelDailyPhotoReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            AIScendNotificationCategory.dailyPhoto.identifier
        ])
        trackNotificationEvent("notification_cancelled", category: .dailyPhoto)
    }

    func rescheduleSmartNotifications(context: AIScendNotificationContext = .empty) async {
        configureNotificationCategories()
        await refreshAuthorizationStatus()

        guard preferences.anyEnabled, authorizationState == .enabled else {
            return
        }

        cancelAllAIscendNotifications()

        let candidates = smartCandidates(for: context)
            .filter { preferences.isEnabled($0.category) }
            .sorted { first, second in
                if first.priority == second.priority {
                    return first.category.rawValue < second.category.rawValue
                }
                return first.priority > second.priority
            }
            .prefix(preferences.maxNotificationsPerDay)

        for candidate in candidates {
            await scheduleSmartNotification(
                category: candidate.category,
                context: candidate.context,
                hour: candidate.hour,
                minute: candidate.minute,
                repeats: candidate.repeats,
                delayDays: candidate.delayDays
            )
        }

        preferences.lastSyncedAt = .now
        persist()
    }

    func setNotificationsEnabled(_ enabled: Bool) async {
        preferences.notificationsEnabled = enabled
        persist()

        if enabled {
            _ = await requestPermission()
            await rescheduleSmartNotifications()
        } else {
            cancelAllAIscendNotifications()
        }
    }

    func setCategoryEnabled(_ enabled: Bool, for category: AIScendNotificationCategory) async {
        preferences.setEnabled(enabled, for: category)
        persist()

        if enabled {
            _ = await requestPermission()
        }

        await rescheduleSmartNotifications()
    }

    func setPreferredReminderTime(hour: Int, minute: Int) async {
        preferences.preferredReminderHour = min(max(hour, 0), 23)
        preferences.preferredReminderMinute = min(max(minute, 0), 59)
        persist()
        await rescheduleSmartNotifications()
    }

    func setMaxNotificationsPerDay(_ count: Int) async {
        preferences.maxNotificationsPerDay = min(max(count, 1), 4)
        persist()
        await rescheduleSmartNotifications()
    }

    func setNotificationTone(_ tone: AIScendNotificationTone) async {
        preferences.notificationTone = tone
        persist()
        await rescheduleSmartNotifications()
    }

    func scheduleDefaultAIScendReminders() async {
        guard await requestPermission() else {
            return
        }

        await rescheduleSmartNotifications()
    }

    func removeAIScendReminders() {
        cancelAllAIscendNotifications()
    }

    func isEnabled(_ kind: AIScendReminderKind) -> Bool {
        preferences.isEnabled(kind)
    }

    func setReminderEnabled(_ enabled: Bool, for kind: AIScendReminderKind) async {
        preferences.setEnabled(enabled, for: kind)
        persist()

        if enabled {
            _ = await requestPermission()
        }

        await rescheduleSmartNotifications()
    }

    func setRoutineReminderSchedule(
        hour: Int,
        minute: Int,
        title: String,
        body: String
    ) async {
        preferences.setRoutineReminderSchedule(
            hour: hour,
            minute: minute,
            title: title,
            body: body
        )
        persist()
        _ = await requestPermission()
        await rescheduleSmartNotifications()
    }

    func enableAllReminders() async {
        preferences.notificationsEnabled = true
        for category in AIScendNotificationCategory.allCases {
            preferences.setEnabled(true, for: category)
        }
        persist()

        _ = await requestPermission()
        await rescheduleSmartNotifications()
    }

    func activateRemindersForSignedInUser() async {
        await refreshAuthorizationStatus()

        guard authorizationState == .enabled else {
            return
        }

        await rescheduleSmartNotifications()
    }

    func syncScheduledReminders(requestAuthorizationIfNeeded shouldRequestAuthorizationIfNeeded: Bool = true) async {
        if shouldRequestAuthorizationIfNeeded {
            guard await requestPermission() else {
                return
            }
        } else {
            await refreshAuthorizationStatus()
            guard authorizationState == .enabled else {
                return
            }
        }

        await rescheduleSmartNotifications()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        Task { @MainActor in
            let category = AIScendNotificationCategory.allCases.first { identifier.contains($0.rawValue) }
            self.trackNotificationEvent("notification_opened", category: category)
        }
    }

    private func smartCandidates(for context: AIScendNotificationContext) -> [AIScendSmartNotificationCandidate] {
        var candidates: [AIScendSmartNotificationCandidate] = []

        if context.inactiveDayCount >= 2 || context.missedYesterday {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .comebackReminder,
                    priority: 95,
                    hour: 10,
                    minute: 0,
                    repeats: false,
                    delayDays: min(max(context.inactiveDayCount, 2), 3),
                    context: context
                )
            )
        }

        if !context.hasCompletedTodayRoutine {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .routineReminder,
                    priority: context.currentStreak > 0 ? 90 : 72,
                    hour: context.oftenCompletesAtNight ? preferences.preferredReminderHour : min(preferences.preferredReminderHour, 18),
                    minute: preferences.preferredReminderMinute,
                    repeats: true,
                    delayDays: 0,
                    context: context
                )
            )
        }

        if !context.hasCompletedTodayRoutine, context.currentStreak > 0 {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .streakRisk,
                    priority: context.currentStreak >= 7 ? 88 : 76,
                    hour: 21,
                    minute: 10,
                    repeats: true,
                    delayDays: 0,
                    context: context
                )
            )
        }

        if context.openProtocolActionCount > 0 && !context.hasCompletedProtocolChecklistToday {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .protocolTracking,
                    priority: 70,
                    hour: min(max(preferences.preferredReminderHour, 12), 20),
                    minute: preferences.preferredReminderMinute,
                    repeats: true,
                    delayDays: 0,
                    context: context
                )
            )
        }

        if !context.hasLoggedWaterToday {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .hydrationNudge,
                    priority: 62,
                    hour: 13,
                    minute: 15,
                    repeats: true,
                    delayDays: 0,
                    context: context
                )
            )
        }

        if !context.hasTakenDailyPhoto {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .dailyPhoto,
                    priority: 58,
                    hour: preferences.preferredReminderHour,
                    minute: preferences.preferredReminderMinute,
                    repeats: true,
                    delayDays: 0,
                    context: context
                )
            )
        }

        if let daysSinceLastScan = context.daysSinceLastScan, daysSinceLastScan >= 14 {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .scanProgress,
                    priority: 66,
                    hour: 10,
                    minute: 30,
                    repeats: false,
                    delayDays: 1,
                    context: context
                )
            )
        }

        return candidates
    }

    private func scheduleSmartNotification(
        category: AIScendNotificationCategory,
        context: AIScendNotificationContext,
        hour: Int,
        minute: Int,
        repeats: Bool,
        delayDays: Int
    ) async {
        guard preferences.isEnabled(category), preferences.notificationsEnabled else {
            return
        }

        await refreshAuthorizationStatus()
        guard authorizationState == .enabled else {
            return
        }

        let copy = notificationCopy(for: category, context: context)
        let content = UNMutableNotificationContent()
        content.title = copy.title
        content.body = copy.body
        content.sound = .default
        content.categoryIdentifier = category.rawValue
        content.userInfo = [
            "notification_type": category.rawValue,
            "tone": preferences.notificationTone.rawValue,
            "streak_count": context.currentStreak,
            "days_since_last_scan": context.daysSinceLastScan ?? -1,
            "completion_status": context.hasCompletedTodayRoutine ? "completed" : "open",
            "protocol_action_count": context.openProtocolActionCount,
            "protocol_checklist_status": context.hasCompletedProtocolChecklistToday ? "completed" : "open",
            "scheduled_hour": hour
        ]

        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [category.identifier])

        let trigger: UNNotificationTrigger
        if repeats {
            trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: min(max(hour, 0), 23), minute: min(max(minute, 0), 59)),
                repeats: true
            )
        } else {
            trigger = UNCalendarNotificationTrigger(
                dateMatching: futureDateComponents(hour: hour, minute: minute, delayDays: delayDays),
                repeats: false
            )
        }

        let request = UNNotificationRequest(identifier: category.identifier, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
            trackNotificationEvent("notification_scheduled", category: category, context: context, scheduledHour: hour)
            trackNotificationEvent(sentAnalyticsName(for: category), category: category, context: context, scheduledHour: hour)
        } catch {
            assertionFailure("Failed to schedule AIscend notification: \(error.localizedDescription)")
        }
    }

    private func notificationCopy(
        for category: AIScendNotificationCategory,
        context: AIScendNotificationContext
    ) -> AIScendNotificationCopy {
        let tone = preferences.notificationTone

        switch category {
        case .routineReminder:
            if context.currentStreak >= 5 {
                return AIScendNotificationCopy(
                    title: "Your glow-up streak is alive.",
                    body: "2 minutes keeps the chain going."
                )
            }

            if context.routineCompletionRate < 0.45 {
                return AIScendNotificationCopy(
                    title: "Small step today.",
                    body: "Open one routine step and keep momentum."
                )
            }

            switch tone {
            case .calm:
                return AIScendNotificationCopy(title: "Your routine is waiting.", body: "Small step today. Big difference later.")
            case .motivational:
                return AIScendNotificationCopy(title: "Your routine is ready.", body: "Two focused minutes keeps progress moving.")
            case .playful:
                return AIScendNotificationCopy(title: "Your routine misses you.", body: "One small step before bed?")
            case .strict:
                return AIScendNotificationCopy(title: "Routine check.", body: "Finish the essentials before the day closes.")
            }

        case .streakRisk:
            if context.currentStreak > 0 {
                return AIScendNotificationCopy(
                    title: "Your \(context.currentStreak)-day streak is live.",
                    body: "Don’t let today break the chain."
                )
            }

            return AIScendNotificationCopy(
                title: tone == .playful ? "AIscend checked." : "Streak check.",
                body: tone == .playful ? "Your future face card depends on this." : "One step keeps today on track."
            )

        case .hydrationNudge:
            switch tone {
            case .playful:
                return AIScendNotificationCopy(title: "Hydration check.", body: "Log water before your routine score judges.")
            case .strict:
                return AIScendNotificationCopy(title: "Hydration check.", body: "Log your water before the afternoon slips.")
            default:
                return AIScendNotificationCopy(title: "Hydration check.", body: "Your skin will thank you.")
            }

        case .dailyPhoto:
            return AIScendNotificationCopy(
                title: "Progress photo time.",
                body: "Keep your transformation timeline clean."
            )

        case .scanProgress:
            let days = max(context.daysSinceLastScan ?? 14, 14)
            return AIScendNotificationCopy(
                title: "\(days) days since your last scan.",
                body: "Ready to see what changed?"
            )

        case .protocolTracking:
            let openCount = max(context.openProtocolActionCount, 1)
            let title = context.followedStackTitles.first.map { "\($0) check-in." } ?? "Protocol tracker check-in."
            if let primaryAction = context.primaryProtocolActionTitle {
                return AIScendNotificationCopy(
                    title: title,
                    body: "\(primaryAction) is still open."
                )
            }

            return AIScendNotificationCopy(
                title: title,
                body: "\(openCount) \(openCount == 1 ? "tracking action" : "tracking actions") still open today."
            )

        case .comebackReminder:
            if tone == .playful {
                return AIScendNotificationCopy(
                    title: "AIscend saved your spot.",
                    body: "No stress. Restart with one small step."
                )
            }

            return AIScendNotificationCopy(
                title: "Start again gently.",
                body: "Your progress isn’t gone. Rebuild today."
            )
        }
    }

    private func sentAnalyticsName(for category: AIScendNotificationCategory) -> String {
        switch category {
        case .routineReminder:
            "routine_notification_sent"
        case .streakRisk:
            "streak_notification_sent"
        case .hydrationNudge:
            "hydration_notification_sent"
        case .dailyPhoto:
            "daily_photo_notification_sent"
        case .scanProgress:
            "scan_progress_notification_sent"
        case .comebackReminder:
            "comeback_notification_sent"
        case .protocolTracking:
            "protocol_tracking_notification_sent"
        }
    }

    private func futureDateComponents(hour: Int, minute: Int, delayDays: Int) -> DateComponents {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        let baseDate = calendar.date(byAdding: .day, value: max(delayDays, 0), to: startOfToday) ?? .now
        let scheduledDate = calendar.date(
            bySettingHour: min(max(hour, 0), 23),
            minute: min(max(minute, 0), 59),
            second: 0,
            of: baseDate
        ) ?? baseDate
        let adjustedDate = scheduledDate <= .now
            ? (calendar.date(byAdding: .day, value: 1, to: scheduledDate) ?? scheduledDate)
            : scheduledDate

        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: adjustedDate)
    }

    private func configureNotificationCategories() {
        let categories = Set(
            AIScendNotificationCategory.allCases.map {
                UNNotificationCategory(identifier: $0.rawValue, actions: [], intentIdentifiers: [], options: [])
            }
        )
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    private func currentSettings() async -> UNNotificationSettings {
        await withCheckedContinuation { (continuation: CheckedContinuation<UNNotificationSettings, Never>) in
            UNUserNotificationCenter.current().getNotificationSettings { continuation.resume(returning: $0) }
        }
    }

    private func map(_ status: UNAuthorizationStatus) -> AuthorizationState {
        switch status {
        case .authorized, .provisional, .ephemeral:
            .enabled
        case .denied:
            .denied
        case .notDetermined:
            .unknown
        @unknown default:
            .unavailable
        }
    }

    private func trackNotificationEvent(
        _ name: String,
        category: AIScendNotificationCategory? = nil,
        context: AIScendNotificationContext = .empty,
        scheduledHour: Int? = nil
    ) {
        var params: [String: Any] = [
            "tone": preferences.notificationTone.rawValue,
            "streak_count": context.currentStreak,
            "completion_status": context.hasCompletedTodayRoutine ? "completed" : "open"
        ]

        if let category {
            params["notification_type"] = category.rawValue
        }

        if let scheduledHour {
            params["scheduled_hour"] = scheduledHour
        }

        if let daysSinceLastScan = context.daysSinceLastScan {
            params["days_since_last_scan"] = daysSinceLastScan
        }

        if context.openProtocolActionCount > 0 {
            params["protocol_action_count"] = context.openProtocolActionCount
            params["protocol_primary_action"] = context.primaryProtocolActionTitle ?? ""
            params["protocol_stack_count"] = context.followedStackTitles.count
        }

        AIScendPaywallAnalytics.track(name, params: params)
    }

    private func persist() {
        guard let data = try? encoder.encode(preferences) else {
            return
        }

        defaults.set(data, forKey: Keys.preferences)
    }
}

extension Notification.Name {
    static let aiscendRoutineStateChanged = Notification.Name("aiscendRoutineStateChanged")
    static let aiscendHydrationLogged = Notification.Name("aiscendHydrationLogged")
    static let aiscendDailyPhotoTaken = Notification.Name("aiscendDailyPhotoTaken")
    static let aiscendScanCompleted = Notification.Name("aiscendScanCompleted")
}
