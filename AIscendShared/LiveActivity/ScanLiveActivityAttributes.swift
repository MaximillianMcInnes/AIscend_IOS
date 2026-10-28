//
//  ScanLiveActivityAttributes.swift
//  AIscendShared
//
//  Live Activity model for an in-flight face scan. Compiled into both the app
//  (which starts/updates/ends the activity) and the widget extension (which
//  renders it on the Lock Screen and in the Dynamic Island).
//

import ActivityKit
import Foundation

struct ScanLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Status: String, Codable, Hashable {
            case running
            case ready
            case failed
        }

        var status: Status
        /// Index into `ScanLiveActivityAttributes.stageNames`.
        var stageIndex: Int
        /// Long-form title of the active stage, e.g. "Reading facial measurements".
        var headline: String
    }

    var startedAt: Date

    /// Short station names shown under the track. Mirrors `ScanAnalysisStep.journeySteps`.
    static let stageNames = ["Upload", "Measure", "Compare", "Insights", "Reveal"]

    /// Stations either side of the stage list, so the track always has a
    /// previous and next stop to show.
    static let startStation = "Photos"
    static let endStation = "Results"

    /// Every stop shown on the Lock Screen stepper: photos (already done when the
    /// activity starts) followed by each analysis stage.
    static let stations = [startStation] + stageNames
    static var stationCount: Int { stations.count }
}

extension ScanLiveActivityAttributes.ContentState {
    private var stations: [String] {
        [ScanLiveActivityAttributes.startStation]
            + ScanLiveActivityAttributes.stageNames
            + [ScanLiveActivityAttributes.endStation]
    }

    private var clampedStage: Int {
        min(max(stageIndex, 0), ScanLiveActivityAttributes.stageNames.count - 1)
    }

    /// Index into `ScanLiveActivityAttributes.stations` of the active stop.
    var currentStationIndex: Int {
        status == .ready ? ScanLiveActivityAttributes.stations.count - 1 : clampedStage + 1
    }

    var stepNumber: Int { currentStationIndex + 1 }

    var previousStation: String { stations[clampedStage] }
    var currentStation: String { stations[clampedStage + 1] }
    var nextStation: String { stations[clampedStage + 2] }

    /// Overall 0...1 progress through the scan, for rings and compact views.
    var fraction: Double {
        switch status {
        case .ready:
            return 1
        case .running, .failed:
            return Double(clampedStage + 1) / Double(ScanLiveActivityAttributes.stageNames.count + 1)
        }
    }
}
