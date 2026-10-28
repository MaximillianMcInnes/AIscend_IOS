//
//  PremiumWidgets.swift
//  AIscendWidgets
//
//  Premium widgets. Free users get a blurred, locked preview that opens the paywall
//  (see `premiumGated` in AIscendShared/WidgetUI/WidgetDesign.swift).
//

import SwiftUI
import WidgetKit

struct ScanProgressWidget: Widget {
    let kind = "ScanProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                ScanProgressWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Scan Progress")
        .description("How close you are to your potential, what changed since your last scan, and when to rescan.")
        .supportedFamilies([.systemMedium, .systemSmall, .accessoryRectangular])
    }
}

struct ScanTrendWidget: Widget {
    let kind = "ScanTrendWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                ScanTrendWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Score Trend")
        .description("Your scan history with a projected score 30 days out.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct StepsStreakWidget: Widget {
    let kind = "StepsStreakWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                StepsStreakWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Steps & Streak")
        .description("Your streak, this week's check-ins and today's steps from Apple Health.")
        .supportedFamilies([.systemMedium])
    }
}

struct HealthStatWidget: Widget {
    let kind = "HealthStatWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HealthMetricIntent.self, provider: HealthStatTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                HealthStatWidgetView(snapshot: entry.snapshot, family: family, metric: entry.metric)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Health Stat")
        .description("One Apple Health metric at a glance: steps, sleep, active energy or weight.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct DailyStackWidget: Widget {
    let kind = "DailyStackWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                DailyStackWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Daily Stack")
        .description("Routine, water and steps rings, plus sleep, scan progress and your week in the large size.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct ConsistencyGridWidget: Widget {
    let kind = "ConsistencyGridWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                ConsistencyGridWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Consistency Grid")
        .description("Every check-in from the last 20 weeks as a heatmap.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - Health Stat provider

struct HealthStatEntry: TimelineEntry {
    let date: Date
    let snapshot: AIscendWidgetSnapshot
    let metric: WidgetHealthMetric
}

struct HealthStatTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HealthStatEntry {
        HealthStatEntry(date: .now, snapshot: .preview(), metric: .steps)
    }

    func snapshot(for configuration: HealthMetricIntent, in context: Context) async -> HealthStatEntry {
        let entry = AIscendWidgetStore.entry(isPreview: context.isPreview)
        return HealthStatEntry(date: entry.date, snapshot: entry.snapshot, metric: configuration.metric.metric)
    }

    func timeline(for configuration: HealthMetricIntent, in context: Context) async -> Timeline<HealthStatEntry> {
        let base = AIscendWidgetStore.timeline()
        let entries = base.entries.map {
            HealthStatEntry(date: $0.date, snapshot: $0.snapshot, metric: configuration.metric.metric)
        }
        return Timeline(entries: entries, policy: base.policy)
    }
}

// MARK: - Previews

#Preview("Scan Progress", as: .systemMedium) {
    ScanProgressWidget()
} timeline: {
    AIscendWidgetEntry(date: .now, snapshot: .preview())
    AIscendWidgetEntry(date: .now, snapshot: .preview(isPremium: false))
}

#Preview("Score Trend", as: .systemLarge) {
    ScanTrendWidget()
} timeline: {
    AIscendWidgetEntry(date: .now, snapshot: .preview())
}

#Preview("Steps & Streak", as: .systemMedium) {
    StepsStreakWidget()
} timeline: {
    AIscendWidgetEntry(date: .now, snapshot: .preview())
}

#Preview("Daily Stack", as: .systemLarge) {
    DailyStackWidget()
} timeline: {
    AIscendWidgetEntry(date: .now, snapshot: .preview())
}

#Preview("Consistency", as: .systemMedium) {
    ConsistencyGridWidget()
} timeline: {
    AIscendWidgetEntry(date: .now, snapshot: .preview())
}
