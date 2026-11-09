//
//  CendiWidgets.swift
//  AIscendWidgets
//
//  Cendi (free, configurable card) and Cendi's Day (Premium summary).
//  Views live in AIscendShared/WidgetUI/CendiWidgetViews.swift.
//

import AppIntents
import SwiftUI
import WidgetKit

enum CendiWidgetModeOption: String, AppEnum {
    case nextStep
    case water
    case bedtime
    case daily

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Cendi shows"

    static var caseDisplayRepresentations: [CendiWidgetModeOption: DisplayRepresentation] = [
        .nextStep: DisplayRepresentation(title: "Next step", image: .init(systemName: "checklist")),
        .water: DisplayRepresentation(title: "Water", image: .init(systemName: "drop.fill")),
        .bedtime: DisplayRepresentation(title: "Bedtime", image: .init(systemName: "moon.zzz.fill")),
        .daily: DisplayRepresentation(title: "Today's progress", image: .init(systemName: "circle.dotted.circle"))
    ]

    var mode: CendiWidgetMode {
        CendiWidgetMode(rawValue: rawValue) ?? .nextStep
    }
}

struct CendiWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Cendi"
    static var description = IntentDescription("Choose what Cendi keeps an eye on.")

    @Parameter(title: "Show", default: .nextStep)
    var show: CendiWidgetModeOption

    init() {}
}

struct CendiWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: AIscendWidgetSnapshot
    let mode: CendiWidgetMode
}

struct CendiWidgetTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CendiWidgetEntry {
        CendiWidgetEntry(date: .now, snapshot: .preview(), mode: .nextStep)
    }

    func snapshot(for configuration: CendiWidgetIntent, in context: Context) async -> CendiWidgetEntry {
        let entry = AIscendWidgetStore.entry(isPreview: context.isPreview)
        return CendiWidgetEntry(date: entry.date, snapshot: entry.snapshot, mode: configuration.show.mode)
    }

    func timeline(for configuration: CendiWidgetIntent, in context: Context) async -> Timeline<CendiWidgetEntry> {
        Self.timeline(mode: configuration.show.mode)
    }

    /// The shared 30-minute / midnight refresh, plus entries at tonight's wind-down and
    /// bedtime so the bedtime card flips on time without the app running.
    static func timeline(mode: CendiWidgetMode?) -> Timeline<CendiWidgetEntry> {
        let base = AIscendWidgetStore.timeline()
        guard let first = base.entries.first else {
            return Timeline(entries: [], policy: base.policy)
        }
        var dates = [first.date]
        if mode == .bedtime || mode == nil, let upcoming = first.snapshot.bedtime?.upcoming(after: first.date) {
            let horizon = first.date.addingTimeInterval(1800)
            dates += [upcoming.windDown, upcoming.bed].filter { $0 > first.date && $0 < horizon }
        }
        let entries = dates.sorted().map { CendiWidgetEntry(date: $0, snapshot: first.snapshot, mode: mode ?? .nextStep) }
        return Timeline(entries: entries, policy: base.policy)
    }
}

struct CendiWidget: Widget {
    let kind = "CendiWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CendiWidgetIntent.self, provider: CendiWidgetTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                CendiWidgetView(
                    content: CendiWidgetContent.make(mode: entry.mode, snapshot: entry.snapshot, now: entry.date),
                    family: family
                )
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Cendi")
        .description("Your next step, water, bedtime or today's progress, with Cendi dressed for it.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct CendiDayTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CendiWidgetEntry {
        CendiWidgetEntry(date: .now, snapshot: .preview(), mode: .nextStep)
    }

    func getSnapshot(in context: Context, completion: @escaping (CendiWidgetEntry) -> Void) {
        let entry = AIscendWidgetStore.entry(isPreview: context.isPreview)
        completion(CendiWidgetEntry(date: entry.date, snapshot: entry.snapshot, mode: .nextStep))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CendiWidgetEntry>) -> Void) {
        completion(CendiWidgetTimelineProvider.timeline(mode: nil))
    }
}

struct CendiDayWidget: Widget {
    let kind = "CendiDayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CendiDayTimelineProvider()) { entry in
            WidgetFamilyReader { family in
                CendiDayWidgetView(snapshot: entry.snapshot, family: family, now: entry.date)
            }
            .aiscendWidgetBackground()
        }
        .configurationDisplayName("Cendi's Day")
        .description("Next step, today's progress, water and bedtime in one summary.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
