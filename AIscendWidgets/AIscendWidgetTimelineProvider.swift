//
//  AIscendWidgetTimelineProvider.swift
//  AIscendWidgets
//

import WidgetKit

struct AIscendWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: AIscendWidgetSnapshot
}

struct AIscendWidgetTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> AIscendWidgetEntry {
        AIscendWidgetEntry(date: .now, snapshot: .preview())
    }

    func getSnapshot(in context: Context, completion: @escaping (AIscendWidgetEntry) -> Void) {
        completion(AIscendWidgetStore.entry(isPreview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AIscendWidgetEntry>) -> Void) {
        completion(AIscendWidgetStore.timeline())
    }
}

extension AIscendWidgetStore {
    /// The widget-gallery preview shows sample data (unlocked) until the app has written
    /// a real snapshot, so people can see what they're adding.
    static func entry(isPreview: Bool) -> AIscendWidgetEntry {
        let snapshot = snapshotIncludingPendingActions()
        if isPreview && snapshot.updatedAt == .distantPast {
            return AIscendWidgetEntry(date: .now, snapshot: .preview())
        }
        return AIscendWidgetEntry(date: .now, snapshot: snapshot)
    }

    /// Refreshes every 30 minutes and again just after midnight so day-scoped values
    /// (routine, water, steps, week dots, next-scan countdown) roll over on time.
    static func timeline() -> Timeline<AIscendWidgetEntry> {
        let now = Date.now
        let entry = AIscendWidgetEntry(date: now, snapshot: snapshotIncludingPendingActions())
        let halfHour = now.addingTimeInterval(1800)
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .minute, value: 1, to: calendar.startOfDay(for: now.addingTimeInterval(86_400))) ?? halfHour
        return Timeline(entries: [entry], policy: .after(min(halfHour, midnight)))
    }
}
