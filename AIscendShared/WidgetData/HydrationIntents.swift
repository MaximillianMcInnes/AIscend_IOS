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
