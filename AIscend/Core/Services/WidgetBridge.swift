//
//  WidgetBridge.swift
//  AIscend
//

import Foundation
import UIKit
import WidgetKit

@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()

    /// Pending `reloadAllTimelines` call. Launch and foregrounding publish routine,
    /// hydration, check-in, scan, health and premium state back to back; reloading
    /// every widget once per field made WidgetKit re-render all of them several times
    /// over while the app was still drawing its first frames, which froze the launch.
    private var reloadTask: Task<Void, Never>?
    private static let reloadDelay: Duration = .milliseconds(600)

    private init() {
        // Leaving the app mid-debounce would hold the reload until the next launch.
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated { WidgetBridge.shared.flushPendingReload() }
        }
    }

    func updateRoutine(dateKey: String, completed: Int, total: Int, streakDays: Int) {
        update { snapshot in
            snapshot.routineDateKey = dateKey
            snapshot.routineCompletedCount = completed
            snapshot.routineTotalCount = total
            snapshot.routineStreakDays = streakDays
        }
    }

    func updateHydration(totalMl: Int, targetMl: Int, now: Date = .now) {
        update { snapshot in
            snapshot.hydrationDateKey = AIscendWidgetDateKey.value(for: now)
            snapshot.hydrationTotalMl = totalMl
            snapshot.hydrationTargetMl = targetMl
        }
    }

    func updateElectrolytes(
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        defaultPreset: ElectrolytePreset? = nil,
        now: Date = .now
    ) {
        update { snapshot in
            snapshot.electrolyteDateKey = AIscendWidgetDateKey.value(for: now)
            snapshot.electrolyteSodiumMg = sodiumMg
            snapshot.electrolytePotassiumMg = potassiumMg
            snapshot.electrolyteMagnesiumMg = magnesiumMg
            if let defaultPreset {
                snapshot.electrolyteDefaultSodiumMg = defaultPreset.sodiumMg
                snapshot.electrolyteDefaultPotassiumMg = defaultPreset.potassiumMg
                snapshot.electrolyteDefaultMagnesiumMg = defaultPreset.magnesiumMg
                snapshot.electrolyteDefaultFluidMl = defaultPreset.fluidMl
            }
        }
    }

    func updateCheckIn(streakDays: Int, checkedInToday: Bool) {
        update { snapshot in
            snapshot.checkInStreakDays = streakDays
            snapshot.checkedInToday = checkedInToday
        }
    }

    func updatePhoto(streakDays: Int, hasPhotoToday: Bool) {
        update { snapshot in
            snapshot.photoStreakDays = streakDays
            snapshot.hasPhotoToday = hasPhotoToday
        }
    }

    func updatePremium(_ isPremium: Bool) {
        update { $0.isPremium = isPremium }
    }

    func updateScan(_ scan: WidgetScanSnapshot?) {
        update { $0.scan = scan }
    }

    func updateHealth(_ health: WidgetHealthSnapshot?) {
        update { $0.health = health }
    }

    /// Today's unified plan, as the Routine tab shows it. Also read by reminders.
    func updateToday(_ summary: TodayPlanSummary, now: Date = .now) {
        let next = summary.nextItem
        // Step-based outfit only; the widget adds the night cap itself late in the evening.
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        let today = WidgetTodayPlanSnapshot(
            dateKey: AIscendWidgetDateKey.value(for: now),
            doneCount: summary.doneCount,
            totalCount: summary.countedCount,
            nextTitle: next?.title,
            nextKind: next?.kind.rawValue,
            nextIsEvening: next.map { $0.period == .evening },
            nextOutfit: next.map { AIscendMascot.Outfit.routine(for: $0, now: noon).rawValue }
        )
        update { $0.today = today }
    }

    /// Tonight's bedtime per weekday (Sunday first) from the sleep coach, or the routine schedule.
    func updateBedtime(bedMinutesByWeekday: [Int]?, windDownMinutes: Int) {
        update { snapshot in
            snapshot.bedtime = bedMinutesByWeekday.map {
                WidgetBedtimeSnapshot(bedMinutesByWeekday: $0, windDownMinutes: windDownMinutes)
            }
        }
    }

    func setHidesPersonalDetails(_ hides: Bool) {
        update { $0.hidesPersonalDetails = hides }
    }

    var hidesPersonalDetails: Bool {
        AIscendWidgetStore.readSnapshot().hidesPersonalDetails == true
    }

    func updateWeek(_ week: WidgetWeekSnapshot, consistency: [Bool]) {
        update { snapshot in
            snapshot.week = week
            snapshot.consistency = consistency
        }
    }

    /// Writes the change only when it alters the snapshot, then schedules one coalesced
    /// widget reload for the whole burst.
    private func update(_ change: (inout AIscendWidgetSnapshot) -> Void) {
        let current = AIscendWidgetStore.readSnapshot()
        var snapshot = current
        change(&snapshot)
        guard snapshot != current else { return }
        snapshot.updatedAt = .now
        AIscendWidgetStore.writeSnapshot(snapshot)
        scheduleReload()
    }

    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { [weak self] in
            try? await Task.sleep(for: Self.reloadDelay)
            guard !Task.isCancelled else { return }
            self?.flushPendingReload()
        }
    }

    private func flushPendingReload() {
        guard let reloadTask else { return }
        reloadTask.cancel()
        self.reloadTask = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Applies taps made on the widget (while the app wasn't running) to the live
    /// store so the UI, Firestore and Health pick them up, then republishes a fresh
    /// snapshot. Call this whenever the app becomes active.
    func drainPendingHydrationActions(hydrationStore: HydrationTrackingStore) {
        let actions = AIscendWidgetStore.readPendingActions()
        AIscendWidgetStore.clearPendingActions()

        for action in actions.sorted(by: { $0.loggedAt < $1.loggedAt }) {
            switch action.kind {
            case .water:
                hydrationStore.addWater(amountMl: action.amountMl, date: action.loggedAt)
            case .electrolytes:
                hydrationStore.electrolytes.addPreset(hydrationStore.electrolytes.defaultPreset, date: action.loggedAt)
            }
        }

        // Always republish so the widget rolls over at midnight and after account switches.
        hydrationStore.refreshWidgetSnapshot()
    }
}

/// Set by the `aiscend://routine/next` widget link; the Routine tab consumes it once
/// it's on screen (it may not exist yet when the link arrives).
@MainActor
enum PendingNextStepLaunch {
    private static var isPending = false

    static func request() {
        isPending = true
        NotificationCenter.default.post(name: .aiscendStartNextStepRequested, object: nil)
    }

    static func take() -> Bool {
        defer { isPending = false }
        return isPending
    }
}

extension Notification.Name {
    static let aiscendStartNextStepRequested = Notification.Name("aiscendStartNextStepRequested")
}
