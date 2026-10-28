//
//  RetentionAnalyticsManager.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

struct RetentionAnalyticsSnapshot: Sendable {
    let installDate: Date
    let firstOpenDate: Date
    let lastOpenDate: Date
    let sessionCount: Int
    let activeDays: Set<String>
    let streakCount: Int
    let routineCompletions: Int
    let meaningfulActions: Int
    let scanCompletions: Int
    let premiumActionsAttempted: Int
    let pushOptIn: Bool
    let onboardingGoal: String

    var daysSinceInstall: Int {
        Calendar.current.dateComponents([.day], from: installDate.startOfDay, to: Date().startOfDay).day ?? 0
    }

    var installDateString: String {
        Self.dayFormatter.string(from: installDate)
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = .init(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

@MainActor
final class RetentionAnalyticsManager: ObservableObject {
    static let shared = RetentionAnalyticsManager()

    private let defaults = UserDefaults.standard
    private let prefix = "aiscend.retention."
    private let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = .init(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private init() {}

    var installDate: Date {
        getDate("install_date") ?? Date()
    }

    var firstOpenDate: Date {
        getDate("first_open_date") ?? installDate
    }

    var lastOpenDate: Date {
        getDate("last_open_date") ?? installDate
    }

    var sessionCount: Int {
        defaults.integer(forKey: key("session_count"))
    }

    var daysSinceInstall: Int {
        snapshot.daysSinceInstall
    }

    var activeDays: Set<String> {
        Set(defaults.stringArray(forKey: key("active_days")) ?? [])
    }

    var streakCount: Int {
        defaults.integer(forKey: key("streak_count"))
    }

    var routineCompletions: Int {
        defaults.integer(forKey: key("routine_completions"))
    }

    var meaningfulActions: Int {
        defaults.integer(forKey: key("meaningful_actions"))
    }

    var scanCompletions: Int {
        defaults.integer(forKey: key("scan_completions"))
    }

    var premiumActionsAttempted: Int {
        defaults.integer(forKey: key("premium_actions_attempted"))
    }

    var snapshot: RetentionAnalyticsSnapshot {
        RetentionAnalyticsSnapshot(
            installDate: installDate,
            firstOpenDate: firstOpenDate,
            lastOpenDate: lastOpenDate,
            sessionCount: sessionCount,
            activeDays: activeDays,
            streakCount: streakCount,
            routineCompletions: routineCompletions,
            meaningfulActions: meaningfulActions,
            scanCompletions: scanCompletions,
            premiumActionsAttempted: premiumActionsAttempted,
            pushOptIn: defaults.bool(forKey: key("push_opt_in")),
            onboardingGoal: defaults.string(forKey: key("onboarding_goal")) ?? "unknown"
        )
    }

    func handleAppLaunch() async {
        let now = Date()

        if getDate("install_date") == nil {
            setDate(now, "install_date")
            setDate(now, "first_open_date")
            AnalyticsManager.log(.appInstalledAttributed, parameters: [
                "acquisition_source": "unknown",
                AnalyticsPropertyKey.appVersion.rawValue: AnalyticsManager.appVersion,
                AnalyticsPropertyKey.countryBucket.rawValue: AnalyticsManager.countryBucket
            ])
        }

        setDate(now, "last_open_date")
        defaults.set(sessionCount + 1, forKey: key("session_count"))
        markActiveDay(now)

        let current = snapshot
        AnalyticsManager.logRetentionEvent(.sessionStarted, snapshot: current)
        AnalyticsManager.log(.appOpened, parameters: AnalyticsManager.retentionParameters(current))
        logRetentionMilestonesIfNeeded(current)
        logWeeklyActiveIfNeeded(current)
        await mirrorSummaryToFirestore()
    }

    func handleAppBackgrounded() {
        AnalyticsManager.log(.appBackgrounded, parameters: AnalyticsManager.retentionParameters(snapshot))
    }

    func recordScanCompleted() {
        defaults.set(scanCompletions + 1, forKey: key("scan_completions"))
        AnalyticsManager.log(.scanCompleted, parameters: AnalyticsManager.retentionParameters(snapshot))
        Task { await mirrorSummaryToFirestore() }
    }

    func recordRoutineGenerated() {
        AnalyticsManager.log(.routineGenerated, parameters: AnalyticsManager.retentionParameters(snapshot))
    }

    func recordRoutineCompleted() {
        defaults.set(routineCompletions + 1, forKey: key("routine_completions"))
        AnalyticsManager.log(.coreActionCompleted, parameters: AnalyticsManager.retentionParameters(snapshot))
        Task { await mirrorSummaryToFirestore() }
    }

    func recordMeaningfulAction(category: String, usedMinimumRoutine: Bool) {
        defaults.set(meaningfulActions + 1, forKey: key("meaningful_actions"))
        AnalyticsManager.log(.meaningfulActionCompleted, parameters: [
            "action_category": category,
            "minimum_routine": usedMinimumRoutine,
            "meaningful_actions_total": meaningfulActions
        ])
        Task { await mirrorSummaryToFirestore() }
    }

    func recordPaywallViewed() {
        defaults.set(defaults.integer(forKey: key("paywalls_viewed")) + 1, forKey: key("paywalls_viewed"))
        Task { await mirrorSummaryToFirestore() }
    }

    func recordPurchaseCompleted() {
        defaults.set(defaults.integer(forKey: key("purchases_completed")) + 1, forKey: key("purchases_completed"))
        Task { await mirrorSummaryToFirestore() }
    }

    func recordPremiumActionAttempted() {
        defaults.set(premiumActionsAttempted + 1, forKey: key("premium_actions_attempted"))
        Task { await mirrorSummaryToFirestore() }
    }

    func updateCurrentStreak(_ value: Int) {
        let previous = streakCount
        defaults.set(max(value, 0), forKey: key("streak_count"))

        if previous == 0, value > 0 {
            AnalyticsManager.logRetentionEvent(.streakStarted, snapshot: snapshot)
        } else if value > previous {
            AnalyticsManager.logRetentionEvent(.streakIncremented, snapshot: snapshot)
        } else if previous > 0, value == 0 {
            AnalyticsManager.logRetentionEvent(.streakLost, snapshot: snapshot)
        } else if previous == 0, value > 0 {
            AnalyticsManager.logRetentionEvent(.streakRecovered, snapshot: snapshot)
        }

        Task { await mirrorSummaryToFirestore() }
    }

    func setPushOptIn(_ value: Bool) {
        defaults.set(value, forKey: key("push_opt_in"))
        AnalyticsManager.setUserProperty(.pushOptIn, value: value ? "true" : "false")
    }

    func setOnboardingGoal(_ value: String) {
        defaults.set(value, forKey: key("onboarding_goal"))
        AnalyticsManager.setUserProperty(.onboardingGoal, value: value)
    }

    func markActivated() {
        defaults.set(true, forKey: key("activated"))
        Task { await mirrorSummaryToFirestore() }
    }

    func mirrorSummaryToFirestore(userID: String? = nil) async {
        guard let uid = resolvedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        let current = snapshot
        let data: [String: Any] = [
            "installDate": Timestamp(date: current.installDate),
            "firstOpenDate": Timestamp(date: current.firstOpenDate),
            "lastOpenDate": Timestamp(date: current.lastOpenDate),
            "sessionCount": current.sessionCount,
            "activeDaysCount": current.activeDays.count,
            "currentStreak": current.streakCount,
            "scansCompleted": current.scanCompletions,
            "routinesCompleted": current.routineCompletions,
            "meaningfulActionsCompleted": current.meaningfulActions,
            "paywallsViewed": defaults.integer(forKey: key("paywalls_viewed")),
            "purchasesCompleted": defaults.integer(forKey: key("purchases_completed")),
            "activated": defaults.bool(forKey: key("activated")),
            "d1Seen": defaults.bool(forKey: key("d1_seen")),
            "d3Seen": defaults.bool(forKey: key("d3_seen")),
            "d7Seen": defaults.bool(forKey: key("d7_seen")),
            "d14Seen": defaults.bool(forKey: key("d14_seen")),
            "d30Seen": defaults.bool(forKey: key("d30_seen")),
            "d60Seen": defaults.bool(forKey: key("d60_seen")),
            "d90Seen": defaults.bool(forKey: key("d90_seen")),
            "sixMonthSeen": defaults.bool(forKey: key("six_month_seen")),
            "oneYearSeen": defaults.bool(forKey: key("one_year_seen")),
            "updatedAt": FieldValue.serverTimestamp()
        ]

        do {
            try await setData(
                data,
                on: Firestore.firestore()
                    .collection("Users")
                    .document(uid)
                    .collection("analyticsSummary")
                    .document("main"),
                merge: true
            )
        } catch {
            #if DEBUG
            print("AIscend analytics summary mirror failed:", error.localizedDescription)
            #endif
        }
        #else
        _ = uid
        #endif
    }

    private func logRetentionMilestonesIfNeeded(_ snapshot: RetentionAnalyticsSnapshot) {
        let milestones: [(Int, String, AnalyticsEventName)] = [
            (1, "d1_seen", .d1RetentionSeen),
            (3, "d3_seen", .d3RetentionSeen),
            (7, "d7_seen", .d7RetentionSeen),
            (14, "d14_seen", .d14RetentionSeen),
            (30, "d30_seen", .d30RetentionSeen),
            (60, "d60_seen", .d60RetentionSeen),
            (90, "d90_seen", .d90RetentionSeen),
            (183, "six_month_seen", .sixMonthRetentionSeen),
            (365, "one_year_seen", .oneYearRetentionSeen)
        ]

        for milestone in milestones where snapshot.daysSinceInstall >= milestone.0 && !defaults.bool(forKey: key(milestone.1)) {
            defaults.set(true, forKey: key(milestone.1))
            AnalyticsManager.logRetentionEvent(milestone.2, snapshot: snapshot)
        }
    }

    private func logWeeklyActiveIfNeeded(_ snapshot: RetentionAnalyticsSnapshot) {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        let weekKey = "\(components.yearForWeekOfYear ?? 0)-\(components.weekOfYear ?? 0)"

        guard defaults.string(forKey: key("weekly_active_key")) != weekKey else {
            return
        }

        defaults.set(weekKey, forKey: key("weekly_active_key"))
        AnalyticsManager.logRetentionEvent(.weeklyActive, snapshot: snapshot)
    }

    private func markActiveDay(_ date: Date) {
        var days = activeDays
        days.insert(dayFormatter.string(from: date))
        defaults.set(Array(days).sorted(), forKey: key("active_days"))
    }

    private func resolvedUserID(_ explicit: String?) -> String? {
        if let explicit, !explicit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return explicit
        }

        #if canImport(FirebaseAuth)
        return Auth.auth().currentUser?.uid
        #else
        return nil
        #endif
    }

    private func key(_ name: String) -> String {
        prefix + name
    }

    private func getDate(_ name: String) -> Date? {
        defaults.object(forKey: key(name)) as? Date
    }

    private func setDate(_ date: Date, _ name: String) {
        defaults.set(date, forKey: key(name))
    }
}

private extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }
}

#if canImport(FirebaseFirestore)
private extension RetentionAnalyticsManager {
    func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
#endif
