//
//  HealthMetricIntent.swift
//  AIscendWidgets
//
//  Lets people pick which Apple Health metric a Health Stat widget shows.
//

import AppIntents
import WidgetKit

enum HealthMetricOption: String, AppEnum {
    case steps
    case sleep
    case activeEnergy
    case weight

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Health metric"

    static var caseDisplayRepresentations: [HealthMetricOption: DisplayRepresentation] = [
        .steps: DisplayRepresentation(title: "Steps", image: .init(systemName: "shoeprints.fill")),
        .sleep: DisplayRepresentation(title: "Sleep", image: .init(systemName: "bed.double.fill")),
        .activeEnergy: DisplayRepresentation(title: "Active energy", image: .init(systemName: "flame.fill")),
        .weight: DisplayRepresentation(title: "Weight", image: .init(systemName: "scalemass.fill"))
    ]

    var metric: WidgetHealthMetric {
        WidgetHealthMetric(rawValue: rawValue) ?? .steps
    }
}

struct HealthMetricIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Health metric"
    static var description = IntentDescription("Choose which Apple Health metric to show.")

    @Parameter(title: "Metric", default: .steps)
    var metric: HealthMetricOption

    init() {}

    init(metric: HealthMetricOption) {
        self.metric = metric
    }
}
