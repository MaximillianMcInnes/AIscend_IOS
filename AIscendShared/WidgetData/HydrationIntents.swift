//
//  HydrationIntents.swift
//  AIscendShared
//
//  Compiled into the app and the widget extension. These intents only queue a pending action in the App Group; the host app
//  drains the queue into the real HydrationTrackingStore / ElectrolyteTrackingStore
//  (and Firestore sync) the next time it becomes active. See WidgetBridge in the
//  app target.
//

import AppIntents
import UserNotifications
import WidgetKit

struct LogWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Water"
    static var description = IntentDescription("Adds a quick water entry to your AIscend hydration log.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Amount (ml)")
    var amountMl: Int

    init() {
        amountMl = 250
    }

    init(amountMl: Int) {
        self.amountMl = amountMl
    }

    func perform() async throws -> some IntentResult {
        AIscendWidgetStore.appendPendingAction(
            AIscendWidgetPendingAction(kind: .water, amountMl: amountMl)
        )
        await WidgetWaterReminderCleanup.run()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct LogElectrolytesIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Electrolytes"
    static var description = IntentDescription("Adds a quick electrolyte serving to your AIscend log.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        AIscendWidgetStore.appendPendingAction(
            AIscendWidgetPendingAction(kind: .electrolytes, amountMl: 0)
        )
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// A widget tap logs water without opening the app, so the app can't re-plan its
/// reminders. Remove the ones this tap made untrue: "nothing logged yet" always,
/// and today's water-slot reminders once the goal is reached.
enum WidgetWaterReminderCleanup {
    // Must match NotificationManager / RoutineReminderScheduler identifiers in the app target.
    static let firstGlassNudge = "aiscend.notifications.smart.hydrationNudge"
    static let routineWaterPrefix = "aiscend.routineReminder.water."

    static func run(now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        var stale = [firstGlassNudge]
        let snapshot = AIscendWidgetStore.snapshotIncludingPendingActions()
        if snapshot.hydrationTargetMl > 0, snapshot.hydrationTotalMl >= snapshot.hydrationTargetMl {
            let todayPrefix = routineWaterPrefix + AIscendWidgetDateKey.value(for: now) + "."
            stale += await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(todayPrefix) }
        }
        center.removePendingNotificationRequests(withIdentifiers: stale)
    }
}
