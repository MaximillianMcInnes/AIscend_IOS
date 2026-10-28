//
//  CoreWidgets.swift
//  AIscendWidgets
//
//  Free widgets. Views live in AIscendShared/WidgetUI so the app can render them too.
//

import SwiftUI
import WidgetKit

struct RoutineProgressWidget: Widget {
    let kind = "RoutineProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                RoutineProgressWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Routine Progress")
        .description("Today's routine completion and streak.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct HydrationWidget: Widget {
    let kind = "HydrationWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                HydrationWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Water & Electrolytes")
        .description("Track today's hydration and log water or electrolytes right from the widget.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct StreakCheckInWidget: Widget {
    let kind = "StreakCheckInWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIscendWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                StreakCheckInWidgetView(snapshot: entry.snapshot, family: family)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Streak")
        .description("Your streak, with a nudge if today's check-in photo is still missing.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}
