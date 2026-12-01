//
//  WakeUpMovement.swift
//  AIscend
//
//  Morning wake-up: preferences, scheduling and rep counting.
//
//  Delivery, from what iOS actually supports:
//  - iOS 26+: a real system alarm through AlarmKit. It sounds through silent mode
//    and Focus, and iOS shows its own Stop button, so dismissing never depends on
//    the app, a permission or the movement. "Start" opens the wake-up session.
//  - Older iOS, or alarms turned off for AIscend: a local notification, labelled
//    as a reminder. It follows silent mode and Focus and plays one short sound.
//  Neither can force the movement; the session is an invitation.
//
//  Counting: the motion sensor (CoreMotion device motion) counts landing impacts
//  while the phone is held or in a pocket. It needs no permission, runs only while
//  the session is open, and nothing is stored or sent. It's an estimate, so the
//  screen says so and offers +/- and tap counting.
//

import ActivityKit
import AlarmKit
import AppIntents
import CoreMotion
import SwiftUI
import UserNotifications

// MARK: - Preferences

enum WakeUpTask: String, Codable, CaseIterable, Identifiable, Sendable {
    case jumps
    case jumpingJacks
    case seated
    case noMovement

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jumps: "15 jumps on the spot"
        case .jumpingJacks: "15 jumping jacks"
        case .seated: "Seated stretches"
        case .noMovement: "No-movement wake-up"
        }
    }

    var detail: String {
        switch self {
        case .jumps: "Small jumps, phone in your hand or a zipped pocket. The motion sensor estimates the count."
        case .jumpingJacks: "Feet out, feet in is one. The motion sensor estimates the count."
        case .seated: "15 movements from the NHS sitting exercises: 5 chest stretches and 5 upper-body twists each side. You tap after each one."
        case .noMovement: "Sit up, feet on the floor, open the curtains, then tap I'm up."
        }
    }

    var symbol: String {
        switch self {
        case .jumps: "figure.jumprope"
        case .jumpingJacks: "figure.mixed.cardio"
        case .seated: "figure.seated.side"
        case .noMovement: "sun.horizon"
        }
    }

    var target: Int { self == .noMovement ? 1 : 15 }
    var usesMotion: Bool { self == .jumps || self == .jumpingJacks }
}

struct WakeUpPreferences: Codable, Equatable, Sendable {
    var enabled = false
    var minutes = 7 * 60
    /// Calendar weekdays, 1 = Sunday.
    var weekdays: [Int] = [2, 3, 4, 5, 6]
    var task: WakeUpTask = .jumps
    /// Notification reminders only. System alarms always sound.
    var soundOn = true
    /// AlarmKit alarm ids this app scheduled, so they can be cancelled.
    var alarmIDs: [UUID] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WakeUpPreferences()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes)) ?? d.minutes
        weekdays = (try? c.decodeIfPresent([Int].self, forKey: .weekdays)) ?? d.weekdays
        task = (try? c.decodeIfPresent(WakeUpTask.self, forKey: .task)) ?? d.task
        soundOn = (try? c.decodeIfPresent(Bool.self, forKey: .soundOn)) ?? d.soundOn
        alarmIDs = (try? c.decodeIfPresent([UUID].self, forKey: .alarmIDs)) ?? []
    }

    func isScheduled(on date: Date, calendar: Calendar = .current) -> Bool {
        enabled && weekdays.contains(calendar.component(.weekday, from: date))
    }

    var timeLabel: String {
        var components = DateComponents()
        components.hour = minutes / 60
        components.minute = minutes % 60
        let date = Calendar.current.date(from: components) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// Alarms belong to the device, so these settings are device-wide, not per account.
@MainActor
final class WakeUpStore: ObservableObject {
    static let shared = WakeUpStore()
    private static let key = "aiscend.wakeup.v1"

    @Published private(set) var preferences: WakeUpPreferences
    @Published private(set) var status: WakeUpScheduler.Status = .off

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(WakeUpPreferences.self, from: $0) } ?? WakeUpPreferences()
    }

    /// Saves, then replaces whatever was scheduled with the new plan.
    func apply(_ next: WakeUpPreferences, appNotificationsEnabled: Bool) async {
        var next = next
        let result = await WakeUpScheduler.apply(next, appNotificationsEnabled: appNotificationsEnabled)
        next.alarmIDs = result.alarmIDs
        preferences = next
        status = result.status
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.key) }
    }

    func setTask(_ task: WakeUpTask) {
        guard task != preferences.task else { return }
        preferences.task = task
        if let data = try? JSONEncoder().encode(preferences) { defaults.set(data, forKey: Self.key) }
    }

    func refreshStatus() async {
        status = await WakeUpScheduler.currentStatus(preferences)
    }
}

// MARK: - Scheduling

enum WakeUpScheduler {
    static let deepLink = "aiscend://wakeup"
    static let testIdentifier = "aiscend.wakeup.test"
    static var notificationIdentifiers: [String] { (1...7).map { "aiscend.wakeup.\($0)" } + [testIdentifier] }

    enum Status: Equatable {
        case off
        /// A system alarm iOS confirmed.
        case alarm(count: Int)
        /// A notification reminder iOS confirmed.
        case reminder(count: Int, alarmsDenied: Bool)
        case blockedInSettings
        case offInApp
        case failed
    }

    static var alarmKitAvailable: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    @MainActor
    static func apply(_ preferences: WakeUpPreferences, appNotificationsEnabled: Bool) async -> (status: Status, alarmIDs: [UUID]) {
        await cancelAll()
        guard preferences.enabled, !preferences.weekdays.isEmpty else { return (.off, []) }

        if #available(iOS 26.0, *) {
            var state = AlarmManager.shared.authorizationState
            if state == .notDetermined {
                state = (try? await AlarmManager.shared.requestAuthorization()) ?? .denied
            }
            if state == .authorized {
                do {
                    let id = UUID()
                    _ = try await AlarmManager.shared.schedule(id: id, configuration: alarmConfiguration(
                        schedule: .relative(.init(
                            time: .init(hour: preferences.minutes / 60, minute: preferences.minutes % 60),
                            repeats: .weekly(preferences.weekdays.compactMap(localeWeekday))
                        ))
                    ))
                    let confirmed = ((try? AlarmManager.shared.alarms) ?? []).filter { $0.id == id }.count
                    return (confirmed > 0 ? .alarm(count: confirmed) : .failed, [id])
                } catch {
                    return (.failed, [])
                }
            }
            return (await scheduleReminders(preferences, appNotificationsEnabled: appNotificationsEnabled, alarmsDenied: true), [])
        }
        return (await scheduleReminders(preferences, appNotificationsEnabled: appNotificationsEnabled, alarmsDenied: false), [])
    }

    /// One alert a minute from now, so the whole flow can be tried without waiting for morning.
    @MainActor
    static func scheduleTest(_ preferences: WakeUpPreferences, appNotificationsEnabled: Bool) async -> Bool {
        let fire = Date.now.addingTimeInterval(60)
        if #available(iOS 26.0, *) {
            var state = AlarmManager.shared.authorizationState
            if state == .notDetermined {
                state = (try? await AlarmManager.shared.requestAuthorization()) ?? .denied
            }
            if state == .authorized {
                return (try? await AlarmManager.shared.schedule(id: UUID(), configuration: alarmConfiguration(schedule: .fixed(fire)))) != nil
            }
        }
        guard appNotificationsEnabled, await notificationsAllowed() else { return false }
        let request = UNNotificationRequest(
            identifier: testIdentifier,
            content: reminderContent(preferences, isTest: true),
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
        )
        return (try? await UNUserNotificationCenter.current().add(request)) != nil
    }

    @MainActor
    static func currentStatus(_ preferences: WakeUpPreferences) async -> Status {
        guard preferences.enabled else { return .off }
        if #available(iOS 26.0, *), !preferences.alarmIDs.isEmpty {
            let ids = Set(preferences.alarmIDs)
            let count = ((try? AlarmManager.shared.alarms) ?? []).filter { ids.contains($0.id) }.count
            return count > 0 ? .alarm(count: count) : .failed
        }
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix("aiscend.wakeup.") && $0.identifier != testIdentifier }
        return pending.isEmpty ? .failed : .reminder(count: pending.count, alarmsDenied: alarmKitAvailable)
    }

    @MainActor
    static func cancelAll() async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: notificationIdentifiers)
        if #available(iOS 26.0, *) {
            // AIscend schedules no other AlarmKit alarms, so every one of ours goes.
            for alarm in (try? AlarmManager.shared.alarms) ?? [] {
                try? AlarmManager.shared.cancel(id: alarm.id)
            }
        }
    }

    // MARK: Notification reminder

    @MainActor
    private static func scheduleReminders(_ preferences: WakeUpPreferences, appNotificationsEnabled: Bool, alarmsDenied: Bool) async -> Status {
        guard appNotificationsEnabled else { return .offInApp }
        guard await notificationsAllowed() else { return .blockedInSettings }
        let center = UNUserNotificationCenter.current()
        for weekday in preferences.weekdays {
            var components = DateComponents()
            components.weekday = weekday
            components.hour = preferences.minutes / 60
            components.minute = preferences.minutes % 60
            try? await center.add(UNNotificationRequest(
                identifier: "aiscend.wakeup.\(weekday)",
                content: reminderContent(preferences, isTest: false),
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            ))
        }
        let pending = await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix("aiscend.wakeup.") && $0.identifier != testIdentifier }
        return pending.isEmpty ? .failed : .reminder(count: pending.count, alarmsDenied: alarmsDenied)
    }

    private static func reminderContent(_ preferences: WakeUpPreferences, isTest: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = isTest ? "Wake-up test" : "Good morning"
        content.body = preferences.task == .noMovement
            ? "Sit up, open the curtains, then tap I'm up."
            : "Tap to start: \(preferences.task.title.lowercased())."
        content.sound = preferences.soundOn ? .default : nil
        content.userInfo = ["deep_link": deepLink]
        return content
    }

    private static func notificationsAllowed() async -> Bool {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    // MARK: AlarmKit

    @available(iOS 26.0, *)
    private static func alarmConfiguration(schedule: Alarm.Schedule) -> AlarmManager.AlarmConfiguration<WakeUpAlarmMetadata> {
        let start = AlarmButton(text: "Start", textColor: .white, systemImageName: "figure.jumprope")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: "Time to wake up", secondaryButton: start, secondaryButtonBehavior: .custom)
        } else {
            alert = AlarmPresentation.Alert(
                title: "Time to wake up",
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
                secondaryButton: start,
                secondaryButtonBehavior: .custom
            )
        }
        return .alarm(
            schedule: schedule,
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: WakeUpAlarmMetadata(), tintColor: AIscendTheme.Colors.accentGlow),
            secondaryIntent: OpenWakeUpSessionIntent()
        )
    }

    @available(iOS 26.0, *)
    private static func localeWeekday(_ weekday: Int) -> Locale.Weekday? {
        switch weekday {
        case 1: .sunday
        case 2: .monday
        case 3: .tuesday
        case 4: .wednesday
        case 5: .thursday
        case 6: .friday
        case 7: .saturday
        default: nil
        }
    }
}

@available(iOS 26.0, *)
struct WakeUpAlarmMetadata: AlarmMetadata {}

/// The alarm's "Start" button: opens AIscend on the wake-up session.
@available(iOS 26.0, *)
struct OpenWakeUpSessionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Start wake-up movement"
    static var openAppWhenRun = true
    static var isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        if let url = URL(string: WakeUpScheduler.deepLink) {
            PendingNotificationDeepLink.hold(url)
            NotificationCenter.default.post(name: .aiscendDeepLinkRequested, object: url)
        }
        return .result()
    }
}

// MARK: - Counting

/// Turns a stream of acceleration magnitudes into landings. One spike above
/// `highThreshold` counts once; the signal has to settle below `rearmThreshold`
/// and `minInterval` must pass before the next one, so a single landing's
/// ringing never counts twice.
struct JumpDetector {
    /// Every number the counter depends on, in one place. Checked against synthetic
    /// jump, jack, walking and bump traces in WakeUpMovementTuningTests; the
    /// device-only checks are listed there too.
    struct Tuning: Equatable, Sendable {
        /// g of user acceleration (gravity removed) that counts as a landing.
        var highThreshold: Double
        /// g the signal must drop below (the take-off moment) before the next landing.
        var rearmThreshold: Double
        /// Shortest gap between two landings; quicker spikes are one landing's bounce.
        var minInterval: TimeInterval
        /// Device-motion samples per second.
        var sampleRate: Double
        /// Seconds with no landing before the screen says nothing is being detected.
        var noSignalAfter: TimeInterval

        static let standard = Tuning(
            highThreshold: 1.2,
            rearmThreshold: 0.35,
            minInterval: 0.28,
            sampleRate: 50,
            noSignalAfter: 6
        )
    }

    let tuning: Tuning
    private(set) var landings = 0
    private var armed = true
    private var lastLanding: TimeInterval = -.greatestFiniteMagnitude

    init(tuning: Tuning = .standard) {
        self.tuning = tuning
    }

    /// `magnitude` is user acceleration (gravity removed), in g.
    @discardableResult
    mutating func process(time: TimeInterval, magnitude: Double) -> Bool {
        if magnitude < tuning.rearmThreshold { armed = true }
        guard armed, magnitude >= tuning.highThreshold, time - lastLanding >= tuning.minInterval else { return false }
        armed = false
        lastLanding = time
        landings += 1
        return true
    }

    /// A jumping jack lands twice (feet out, feet in), so it takes two landings.
    static func reps(landings: Int, task: WakeUpTask) -> Int {
        task == .jumpingJacks ? landings / 2 : landings
    }
}

@MainActor
final class MotionRepCounter: ObservableObject {
    enum Status: Equatable {
        case unavailable
        case idle
        case tracking
        /// Running but nothing detected for a while.
        case noSignal
    }

    @Published private(set) var landings = 0
    @Published private(set) var status: Status
    private let manager = CMMotionManager()
    private var detector = JumpDetector()
    /// Landings from before an interruption; the detector restarts at zero on resume.
    private var carried = 0
    private var lastSignal = Date.now
    private var watchdog: Task<Void, Never>?

    init() {
        status = CMMotionManager().isDeviceMotionAvailable ? .idle : .unavailable
    }

    /// Starts or resumes counting. The count so far is kept across interruptions.
    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        carried = landings
        detector = JumpDetector()
        lastSignal = .now
        status = .tracking
        manager.deviceMotionUpdateInterval = 1.0 / detector.tuning.sampleRate
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let a = motion.userAcceleration
            let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            if self.detector.process(time: motion.timestamp, magnitude: magnitude) {
                self.landings = self.carried + self.detector.landings
                self.lastSignal = .now
                if self.status == .noSignal { self.status = .tracking }
            }
        }
        watchdog?.cancel()
        watchdog = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, self.status == .tracking else { continue }
                if Date.now.timeIntervalSince(self.lastSignal) > self.detector.tuning.noSignalAfter { self.status = .noSignal }
            }
        }
    }

    /// Stops on interruptions (backgrounding, a call) and when the session closes.
    func stop() {
        manager.stopDeviceMotionUpdates()
        watchdog?.cancel()
        if status != .unavailable { status = .idle }
    }

    /// The user's +/- correction; the sensor keeps counting from the corrected total.
    func adjust(by delta: Int) {
        landings = max(landings + delta, 0)
        carried = landings - detector.landings
    }
}
