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
    case sleepAccountability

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
        case .sleepAccountability:
            "Sleep accountability"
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
    var sleepAccountabilityRemindersEnabled: Bool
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
        case sleepAccountabilityRemindersEnabled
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
        sleepAccountabilityRemindersEnabled: Bool = true,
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
        self.sleepAccountabilityRemindersEnabled = sleepAccountabilityRemindersEnabled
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
        sleepAccountabilityRemindersEnabled = try container.decodeIfPresent(Bool.self, forKey: .sleepAccountabilityRemindersEnabled) ?? true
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
        try container.encode(sleepAccountabilityRemindersEnabled, forKey: .sleepAccountabilityRemindersEnabled)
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
        case .sleepAccountability:
            return sleepAccountabilityRemindersEnabled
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
        case .sleepAccountability:
            sleepAccountabilityRemindersEnabled = enabled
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
            protocolTrackingRemindersEnabled,
            sleepAccountabilityRemindersEnabled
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
    @Published private(set) var effectivenessEvents: [NotificationEffectivenessEvent]
    /// Pause, quiet hours and celebration level. Applies to every reminder system.
    @Published private(set) var cendiSettings: CendiReminderSettings
    /// Latest real streak state. Kept separately from the per-call context because
    /// several callers reschedule with `.empty`, which would reset streak-aware copy.
    private var streakStatus: StreakSnapshot?

    private enum Keys {
        static let preferences = "aiscend.notifications.preferences"
        static let effectivenessEvents = "aiscend.notifications.effectiveness.v1"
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

        self.effectivenessEvents = Self.loadEffectivenessEvents(defaults: defaults, decoder: decoder)
        self.cendiSettings = CendiReminderSettingsStore.load(defaults: defaults)

        super.init()
        UNUserNotificationCenter.current().delegate = self
        configureNotificationCategories()
    }

    /// The app-wide "notifications on" switch as saved, for code that runs before any
    /// manager exists (a background HealthKit wake).
    static func storedNotificationsEnabled(defaults: UserDefaults = .standard) -> Bool {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return defaults.data(forKey: Keys.preferences)
            .flatMap { try? decoder.decode(AIScendNotificationPreferences.self, from: $0) }?
            .notificationsEnabled ?? AIScendNotificationPreferences().notificationsEnabled
    }

    static var allAIScendNotificationIdentifiers: [String] {
        AIScendNotificationCategory.allCases.map(\.identifier)
            + AIScendReminderKind.allCases.map(\.legacyIdentifier)
            + (1...7).map { "aiscend.voice.training.\($0)" }
            + RetentionNotificationPlanner.allIdentifiers
            + SleepReminderScheduler.allIdentifiers
            + CareReminderScheduler.identifiers
            + [WeeklyCheckInStore.reminderID]
            + WakeUpScheduler.notificationIdentifiers
            + FacialTrainingReminderScheduler.identifiers
    }

    /// Everything `rescheduleSmartNotifications` rebuilds. The sleep coach's reminders are
    /// left alone: they're user-set and only re-applied by the coach (or after a pause).
    static var smartRebuildIdentifiers: [String] {
        let sleepCoach = Set(SleepReminderScheduler.allIdentifiers + FacialTrainingReminderScheduler.identifiers)
        return allAIScendNotificationIdentifiers.filter { !sleepCoach.contains($0) }
    }

    func updateStreakStatus(_ snapshot: StreakSnapshot) {
        streakStatus = snapshot
    }

    func candidateCategoriesForTesting(context: AIScendNotificationContext) -> [AIScendNotificationCategory] {
        smartCandidates(for: context).map(\.category)
    }

    func recordMeaningfulActionCompleted(
        category: AIScendNotificationCategory = .routineReminder,
        wasPrompted: Bool
    ) {
        recordEffectiveness(
            category: category,
            outcome: wasPrompted ? .completedAfterOpen : .completedWithoutPrompt
        )
    }

    func wasRecentlyPrompted(
        category: AIScendNotificationCategory,
        now: Date = .now,
        lookbackHours: Double = 12
    ) -> Bool {
        let cutoff = now.addingTimeInterval(-max(lookbackHours, 0) * 3_600)
        return effectivenessEvents.contains {
            $0.category == category.rawValue
                && $0.outcome == .opened
                && $0.occurredAt >= cutoff
        }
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

    /// Immediate "your scan finished" alert for people who left the app mid-scan.
    func postScanFinishedNotification(succeeded: Bool) {
        guard authorizationState == .enabled else { return }

        let content = UNMutableNotificationContent()
        content.title = succeeded ? "Your scan is ready" : "Your scan needs attention"
        content.body = succeeded
            ? "Your AIscend analysis is complete. Tap to see your results."
            : "The analysis couldn't finish. Tap to retry. Your photos are saved."
        content.sound = .default
        content.categoryIdentifier = AIScendNotificationCategory.scanProgress.rawValue
        // Opens the scan flow at its results (or the retry screen), not just the app.
        content.userInfo = ["deep_link": ScanFlowResumeLink.faceScan]

        let request = UNNotificationRequest(
            identifier: "aiscend.notifications.scanProgress.finished",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
        trackNotificationEvent("notification_scan_finished_sent", category: .scanProgress)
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

    @discardableResult
    func scheduleIntelligentNotification(
        input: NotificationDecisionInput
    ) async -> IntelligentNotificationDecision {
        let decision = NotificationDecisionEngine().decision(for: input)
        guard decision.isEligible,
              let title = decision.title,
              let body = decision.body,
              let deepLink = decision.deepLink
        else {
            AnalyticsManager.logRaw(
                "notification_ignored",
                parameters: [
                    "opportunity_id": input.opportunity.id,
                    "category": input.opportunity.category.rawValue,
                    "reason": decision.suppressionReason?.rawValue ?? "ineligible",
                    "experiment_variant": decision.experimentVariant
                ]
            )
            return decision
        }

        await refreshAuthorizationStatus()
        guard authorizationState == .enabled else { return decision }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = input.opportunity.category.rawValue
        content.userInfo = [
            "notification_type": input.opportunity.category.rawValue,
            "notification_cue": decision.cue?.rawValue ?? "context",
            "opportunity_id": input.opportunity.id,
            "deep_link": deepLink,
            "experiment_variant": decision.experimentVariant
        ]

        let preferred = input.opportunity.preferredTime
        let trigger: UNNotificationTrigger
        if let scheduledAt = input.opportunity.scheduledAt {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: input.timeZoneIdentifier) ?? .current
            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: scheduledAt)
            components.timeZone = calendar.timeZone
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        } else if let preferred {
            var components = DateComponents()
            components.timeZone = TimeZone(identifier: input.timeZoneIdentifier)
            components.hour = preferred.hour
            components.minute = preferred.minute
            trigger = UNCalendarNotificationTrigger(
                dateMatching: components,
                repeats: false
            )
        } else {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
        }

        let identifier = "aiscend.intelligent.\(input.opportunity.id)"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        let scheduled = await addReminder(
            UNNotificationRequest(identifier: identifier, content: content, trigger: trigger),
            kind: .nudge,
            throwing: true
        )
        if scheduled {
            AnalyticsManager.logRaw(
                "notification_scheduled",
                parameters: [
                    "opportunity_id": input.opportunity.id,
                    "category": input.opportunity.category.rawValue,
                    "cue": decision.cue?.rawValue ?? "context",
                    "has_specific_deep_link": true,
                    "experiment_variant": decision.experimentVariant
                ]
            )
        } else {
            AnalyticsManager.logRaw(
                "notification_ignored",
                parameters: [
                    "opportunity_id": input.opportunity.id,
                    "category": input.opportunity.category.rawValue,
                    "reason": "cendi_limits_or_failed"
                ]
            )
        }
        return decision
    }

    func cancelAllAIscendNotifications() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Self.allAIScendNotificationIdentifiers)
        // Supplement reminder ids are per supplement, so they're cleared by prefix.
        Task { await SupplementReminderScheduler.cancelAll() }
        // Step reminders (aiscend.motion.) are dated per day, so also by prefix.
        Task { await MotionReminders.cancelAll() }
        // Skin care reminders (aiscend.skincare.) are per weekday on retinoid plans, so by prefix.
        Task { await SkinCareReminderScheduler.cancelAll() }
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

    func cancelIntelligentNotification(opportunityID: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["aiscend.intelligent.\(opportunityID)", "aiscend.growth.later.\(opportunityID)"]
        )
    }

    /// Task-specific postponement used by Growth surfaces. It carries the same
    /// specific destination and is cancelled when the opportunity completes,
    /// is skipped, or expires.
    func scheduleGrowthReminderLater(
        opportunityID: String,
        title: String,
        body: String,
        deepLink: String,
        after delay: TimeInterval = 3_600
    ) async throws {
        await refreshAuthorizationStatus()
        guard authorizationState == .enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = IntelligentNotificationCategory.routine.rawValue
        content.userInfo = [
            "notification_type": "growth_remind_later",
            "opportunity_id": opportunityID,
            "deep_link": deepLink
        ]
        let identifier = "aiscend.growth.later.\(opportunityID)"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        await addReminder(
            UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(delay, 60), repeats: false)
            ),
            kind: .nudge
        )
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

        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Self.smartRebuildIdentifiers)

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

        await scheduleSleepAccountabilityIfNeeded()
        await scheduleRetentionPlan(context: context)

        preferences.lastSyncedAt = .now
        persist()
    }

    // MARK: - Retention plan

    private func scheduleRetentionPlan(context: AIScendNotificationContext) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: RetentionNotificationPlanner.allIdentifiers)

        let today = DailyCheckInStore.ymd(for: .now)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now).map(DailyCheckInStore.ymd(for:))
        let currentStreak = streakStatus?.currentStreak ?? context.currentStreak
        let coveredThrough = streakStatus.map(\.lastCompletedDateKey)
            ?? (context.hasCompletedTodayRoutine ? today : (context.currentStreak > 0 ? yesterday : nil))

        let plan = RetentionNotificationPlanner.plan(
            currentStreak: currentStreak,
            bestStreak: streakStatus?.bestStreak ?? currentStreak,
            freezesRemaining: streakStatus?.freezesRemaining ?? 0,
            streakCoveredThrough: coveredThrough,
            reminderHour: preferences.preferredReminderHour,
            reminderMinute: preferences.preferredReminderMinute,
            includeDailyNudges: preferences.isEnabled(.routineReminder) || preferences.isEnabled(.streakRisk),
            includeEveningStreakCheck: preferences.isEnabled(.streakRisk) && preferences.maxNotificationsPerDay >= 2,
            includeComebacks: preferences.isEnabled(.comebackReminder),
            finishedToday: context.hasCompletedTodayRoutine
        )

        for item in plan {
            let category: AIScendNotificationCategory = switch item.kind {
            case .dailyNudge: currentStreak > 0 ? .streakRisk : .routineReminder
            case .streakEvening: .streakRisk
            case .comeback: .comebackReminder
            }

            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.categoryIdentifier = category.rawValue
            content.userInfo = [
                "notification_type": category.rawValue,
                "retention_kind": item.kind.rawValue,
                "streak_count": currentStreak
            ]

            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.fireDate)
            content.threadIdentifier = "aiscend.cendi"
            let request = UNNotificationRequest(
                identifier: item.identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            if await addReminder(request, kind: .nudge) {
                trackNotificationEvent("notification_scheduled", category: category, context: context, scheduledHour: components.hour)
            }
        }
    }

    // MARK: - Sleep accountability

    private static let sleepWakeMinutesKey = "aiscend.notifications.sleep.wakeMinutes"
    private static let sleepBedMinutesKey = "aiscend.notifications.sleep.bedMinutes"

    private var storedSleepAccountability: SleepAccountability? {
        let defaults = UserDefaults.standard
        guard
            let wake = defaults.object(forKey: Self.sleepWakeMinutesKey) as? Int,
            let bed = defaults.object(forKey: Self.sleepBedMinutesKey) as? Int
        else {
            return nil
        }
        return SleepAccountabilityEngine.evaluate(wakeMinutes: wake, bedMinutes: bed)
    }

    /// Stores the user's sleep window and (re)schedules the pre-bedtime roast.
    /// The roast fires daily 60 minutes before bed while planned sleep is under 8h 30m.
    func updateSleepAccountability(
        for lifestyle: RoutineLifestyleProfile,
        requestsPermission: Bool = true
    ) async {
        let defaults = UserDefaults.standard
        if let wake = lifestyle.wakeMinutes, let bed = lifestyle.bedMinutes {
            defaults.set(wake, forKey: Self.sleepWakeMinutesKey)
            defaults.set(bed, forKey: Self.sleepBedMinutesKey)
        } else {
            defaults.removeObject(forKey: Self.sleepWakeMinutesKey)
            defaults.removeObject(forKey: Self.sleepBedMinutesKey)
        }

        if requestsPermission, storedSleepAccountability?.needsNudge == true {
            _ = await requestPermission()
        }
        await scheduleSleepAccountabilityIfNeeded()
    }

    private func scheduleSleepAccountabilityIfNeeded() async {
        let identifier = AIScendNotificationCategory.sleepAccountability.identifier
        guard
            let accountability = storedSleepAccountability,
            accountability.needsNudge,
            let bed = UserDefaults.standard.object(forKey: Self.sleepBedMinutesKey) as? Int
        else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }

        let fireMinutes = SleepAccountabilityEngine.normalized(bed - 60)
        await scheduleSmartNotification(
            category: .sleepAccountability,
            context: .empty,
            hour: fireMinutes / 60,
            minute: fireMinutes % 60,
            repeats: true,
            delayDays: 0
        )
    }

    func setNotificationsEnabled(_ enabled: Bool) async {
        preferences.notificationsEnabled = enabled
        persist()

        if enabled {
            _ = await requestPermission()
            await rescheduleSmartNotifications()
        } else {
            cancelAllAIscendNotifications()
            await clearRoutineReminders()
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

    /// Billing heads-up 2 days before an Apple renewal, only while auto-renew is on.
    /// `.scheduled` kind: a promise we made, so quiet hours and the nudge cap don't drop it; pause still does.
    func syncRenewalReminder(isAppleSubscriber: Bool) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [SubscriptionRenewalReminder.identifier])
        guard isAppleSubscriber,
              let snapshot = await AppleSubscriptionSnapshot.current(),
              let renewal = snapshot.renewalDate,
              let fire = SubscriptionRenewalReminder.fireDate(renewalDate: renewal, willAutoRenew: snapshot.willAutoRenew)
        else { return }
        await addReminder(SubscriptionRenewalReminder.request(renewalDate: renewal, fireDate: fire), kind: .scheduled, throwing: true)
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

    /// Scan and Skin Labs results should still surface as a banner while the app
    /// is open (e.g. after closing the Skin Labs flow mid-analysis); other
    /// reminders stay silent in the foreground as before.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // The Skin Labs ETA fallback is only for people away from the app; in
        // the app the live progress (and the real "ready" alert) covers it.
        guard notification.request.identifier != SkinLabsCompletionNotifier.estimatedID else { return [] }
        return notification.request.content.categoryIdentifier == AIScendNotificationCategory.scanProgress.rawValue
            ? [.banner, .sound, .list]
            : []
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        let deepLink = response.notification.request.content.userInfo["deep_link"] as? String
        let categoryIdentifier = response.notification.request.content.categoryIdentifier
        // "Skip" on the sleep morning prompt just dismisses; it must not open a screen later.
        let opensDeepLink = response.actionIdentifier != SleepReminderScheduler.skipActionID
        Task { @MainActor in
            let category = AIScendNotificationCategory(rawValue: categoryIdentifier)
                ?? AIScendNotificationCategory.allCases.first { identifier.contains($0.rawValue) }
            self.trackNotificationEvent("notification_opened", category: category)
            if let category {
                self.recordEffectiveness(category: category, outcome: .opened)
            }
            if opensDeepLink, let deepLink, let url = URL(string: deepLink) {
                // Kept until handled, in case the tab shell isn't listening yet.
                PendingNotificationDeepLink.hold(url)
                NotificationCenter.default.post(name: .aiscendDeepLinkRequested, object: url)
            }
        }
    }

    private func smartCandidates(for context: AIScendNotificationContext) -> [AIScendSmartNotificationCandidate] {
        var candidates: [AIScendSmartNotificationCandidate] = []

        // Routine and streak reminders cover today only. Future days, including
        // comeback pings, come from the retention plan so they still fire after
        // the user completes today and never reopens the app.
        if !context.hasCompletedTodayRoutine, context.inactiveDayCount < 2 {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .routineReminder,
                    priority: context.currentStreak > 0 ? 90 : 72,
                    hour: context.oftenCompletesAtNight ? preferences.preferredReminderHour : min(preferences.preferredReminderHour, 18),
                    minute: preferences.preferredReminderMinute,
                    repeats: false,
                    delayDays: 0,
                    context: context
                )
            )
        }

        let streakLockedToday = streakStatus?.lastCompletedDateKey == DailyCheckInStore.ymd(for: .now)
        if !context.hasCompletedTodayRoutine, !streakLockedToday, context.currentStreak > 0, context.inactiveDayCount < 2 {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .streakRisk,
                    priority: context.currentStreak >= 7 ? 88 : 76,
                    hour: 21,
                    minute: 10,
                    repeats: false,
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

        // Today only: water can be logged from the widget without opening the app, so a
        // repeating nudge could fire after the glass is already logged.
        if !context.hasLoggedWaterToday {
            candidates.append(
                AIScendSmartNotificationCandidate(
                    category: .hydrationNudge,
                    priority: 62,
                    hour: 13,
                    minute: 15,
                    repeats: false,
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

        return candidates.filter { candidate in
            let shouldSchedule = AdaptiveNotificationService().shouldSchedule(
                category: candidate.category.rawValue,
                events: effectivenessEvents
            )
            if !shouldSchedule {
                AnalyticsManager.log(.notificationSuppressed, parameters: [
                    "notification_type": candidate.category.rawValue,
                    "reason": "low_incremental_value"
                ])
            }
            return shouldSchedule
        }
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

        content.threadIdentifier = "aiscend.cendi"

        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [category.identifier])

        let trigger: UNNotificationTrigger
        if repeats {
            trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: min(max(hour, 0), 23), minute: min(max(minute, 0), 59)),
                repeats: true
            )
        } else if delayDays == 0 {
            let calendar = Calendar.current
            guard let fireDate = calendar.date(
                bySettingHour: min(max(hour, 0), 23),
                minute: min(max(minute, 0), 59),
                second: 0,
                of: .now
            ), fireDate > .now else {
                return
            }
            trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
                repeats: false
            )
        } else {
            trigger = UNCalendarNotificationTrigger(
                dateMatching: futureDateComponents(hour: hour, minute: minute, delayDays: delayDays),
                repeats: false
            )
        }

        let request = UNNotificationRequest(identifier: category.identifier, content: content, trigger: trigger)
        guard await addReminder(request, kind: .nudge) else { return }
        recordEffectiveness(category: category, outcome: .scheduled)
        trackNotificationEvent("notification_scheduled", category: category, context: context, scheduledHour: hour)
        trackNotificationEvent(sentAnalyticsName(for: category), category: category, context: context, scheduledHour: hour)
    }

    // MARK: - Cendi limits

    /// Adds a reminder only if pause, quiet hours, spacing and the daily limit allow it.
    /// User-scheduled reminders win over nearby nudges, which are removed instead.
    @discardableResult
    func addReminder(
        _ request: UNNotificationRequest,
        kind: CendiReminderKind,
        throwing: Bool = false,
        now: Date = .now
    ) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let repeats = (request.trigger as? UNCalendarNotificationTrigger)?.repeats == true
            || (request.trigger as? UNTimeIntervalNotificationTrigger)?.repeats == true
        let fireDate = CendiReminderGate.nextFireDate(of: request.trigger)
        let minutes = fireDate.map { RoutineReminderClock.minutes(from: $0) } ?? 0

        guard CendiReminderGate.allows(
            kind: kind,
            fireDate: repeats ? nil : fireDate,
            minutesOfDay: minutes,
            settings: cendiSettings,
            now: now
        ) else {
            logSuppressed(request, reason: cendiSettings.isPaused(at: now) ? "paused" : "quiet_hours")
            return false
        }

        var pending = await CendiReminderGate.pendingFireDates(center: center)
        pending.removeValue(forKey: request.identifier)
        if let fireDate {
            switch kind {
            case .nudge:
                if CendiReminderGate.isCrowded(fireDate: fireDate, pending: pending, dailyLimit: preferences.maxNotificationsPerDay) {
                    logSuppressed(request, reason: "crowded")
                    return false
                }
            case .scheduled:
                let crowding = pending
                    .filter { CendiReminderGate.isNudge($0.key) && abs($0.value.timeIntervalSince(fireDate)) < CendiReminderGate.spacing }
                    .map(\.key)
                center.removePendingNotificationRequests(withIdentifiers: crowding)
            }
        }

        do {
            try await center.add(request)
            return true
        } catch {
            if !throwing {
                assertionFailure("Failed to schedule AIscend notification: \(error.localizedDescription)")
            }
            return false
        }
    }

    private func logSuppressed(_ request: UNNotificationRequest, reason: String) {
        AnalyticsManager.log(.notificationSuppressed, parameters: [
            "notification_type": request.content.categoryIdentifier.isEmpty ? request.identifier : request.content.categoryIdentifier,
            "reason": reason
        ])
    }

    func pauseReminders(until date: Date) async {
        cendiSettings.pausedUntil = date
        persistCendiSettings()
        cancelAllAIscendNotifications()
        await clearRoutineReminders()
        // Dated reminders after the pause (tomorrow's plan, comebacks) are re-added
        // so reminders come back on their own even if the app isn't opened.
        await rescheduleSmartNotifications()
        NotificationCenter.default.post(name: .aiscendReminderSettingsChanged, object: nil)
    }

    func resumeReminders() async {
        cendiSettings.pausedUntil = nil
        persistCendiSettings()
        await rescheduleSmartNotifications()
        NotificationCenter.default.post(name: .aiscendReminderSettingsChanged, object: nil)
    }

    func updateCendiSettings(_ change: (inout CendiReminderSettings) -> Void) async {
        change(&cendiSettings)
        persistCendiSettings()
        await rescheduleSmartNotifications()
        NotificationCenter.default.post(name: .aiscendReminderSettingsChanged, object: nil)
    }

    private func persistCendiSettings() {
        CendiReminderSettingsStore.save(cendiSettings, defaults: defaults)
    }

    private func notificationCopy(
        for category: AIScendNotificationCategory,
        context: AIScendNotificationContext,
        on date: Date = .now
    ) -> AIScendNotificationCopy {
        let copy: CendiReminderCopy
        switch category {
        case .routineReminder:
            // The same Today plan the Routine tab and widgets show, when it's from today.
            let today = AIscendWidgetStore.readSnapshot().todayPlan
            copy = CendiReminderVoice.routine(
                nextStep: today?.nextTitle,
                remaining: today.map { $0.totalCount - $0.doneCount },
                streak: context.currentStreak,
                on: date
            )
        case .streakRisk:
            copy = context.currentStreak > 0
                ? CendiReminderVoice.streakEvening(streak: context.currentStreak, on: date)
                : CendiReminderVoice.routine(nextStep: nil, remaining: nil, streak: 0, on: date)
        case .hydrationNudge:
            copy = CendiReminderVoice.hydration(on: date)
        case .dailyPhoto:
            copy = CendiReminderVoice.dailyPhoto(on: date)
        case .scanProgress:
            copy = CendiReminderVoice.scanProgress(daysSinceScan: max(context.daysSinceLastScan ?? 14, 14), on: date)
        case .protocolTracking:
            copy = CendiReminderVoice.protocolCheck(
                stackTitle: context.followedStackTitles.first,
                action: context.primaryProtocolActionTitle,
                openCount: max(context.openProtocolActionCount, 1),
                on: date
            )
        case .sleepAccountability:
            copy = storedSleepAccountability.map { CendiReminderCopy(title: $0.pushTitle, body: $0.pushBody) }
                ?? CendiReminderCopy(title: "Wind-down time 🌙", body: "Screens down soon. Sleep is the easiest glow-up step there is.")
        case .comebackReminder:
            copy = CendiReminderVoice.comeback(daysAway: 5, kickstartActive: false)
        }
        return AIScendNotificationCopy(title: copy.title, body: copy.body)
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
        case .sleepAccountability:
            "sleep_accountability_notification_sent"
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
        ).union([SleepReminderScheduler.morningCategory])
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

    private func recordEffectiveness(
        category: AIScendNotificationCategory,
        outcome: NotificationEffectivenessOutcome,
        now: Date = .now
    ) {
        effectivenessEvents.append(
            NotificationEffectivenessEvent(
                id: "\(category.rawValue)|\(outcome.rawValue)|\(now.timeIntervalSince1970)",
                category: category.rawValue,
                outcome: outcome,
                occurredAt: now
            )
        )
        effectivenessEvents = Array(effectivenessEvents.sorted { $0.occurredAt > $1.occurredAt }.prefix(240))
        if let data = try? encoder.encode(effectivenessEvents) {
            defaults.set(data, forKey: Keys.effectivenessEvents)
        }
        AnalyticsManager.log(.notificationEffectivenessRecorded, parameters: [
            "notification_type": category.rawValue,
            "outcome": outcome.rawValue
        ])
    }

    private static func loadEffectivenessEvents(
        defaults: UserDefaults,
        decoder: JSONDecoder
    ) -> [NotificationEffectivenessEvent] {
        guard let data = defaults.data(forKey: Keys.effectivenessEvents),
              let events = try? decoder.decode([NotificationEffectivenessEvent].self, from: data) else {
            return []
        }
        return events
    }
}

extension Notification.Name {
    static let aiscendRoutineStateChanged = Notification.Name("aiscendRoutineStateChanged")
    static let aiscendHydrationLogged = Notification.Name("aiscendHydrationLogged")
    static let aiscendDailyPhotoTaken = Notification.Name("aiscendDailyPhotoTaken")
    static let aiscendScanCompleted = Notification.Name("aiscendScanCompleted")
    static let aiscendDeepLinkRequested = Notification.Name("aiscendDeepLinkRequested")
    /// Pause, quiet hours or celebration changed; reminder owners outside NotificationManager re-apply.
    static let aiscendReminderSettingsChanged = Notification.Name("aiscendReminderSettingsChanged")
}
