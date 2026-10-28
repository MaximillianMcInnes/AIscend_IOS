//
//  MogBattleLiveActivityAttributes.swift
//  AIscendShared
//
//  Live Activity model for an in-flight Mog Battle. Compiled into both the app
//  (which starts/updates/ends the activity) and the widget extension (which
//  renders it on the Lock Screen and in the Dynamic Island).
//

import ActivityKit
import Foundation

struct MogBattleLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Status: String, Codable, Hashable {
            case running
            case ready
            case failed
        }

        var status: Status
        /// Index into `MogBattleLiveActivityAttributes.stations`.
        var stageIndex: Int
    }

    /// When the battle was submitted; the elapsed timer counts from here.
    var startedAt: Date

    /// Short stop names under the track. Mirrors `MogBattleRunStage`.
    static let stations = ["Check", "Upload", "Compare", "Verdict"]

    /// Long-form line for each stop while it's running.
    static let headlines = [
        "Checking both faces",
        "Uploading the contenders",
        "Comparing the matchup",
        "Revealing the winner"
    ]
}

extension MogBattleLiveActivityAttributes.ContentState {
    var clampedStage: Int {
        min(max(stageIndex, 0), MogBattleLiveActivityAttributes.stations.count - 1)
    }

    var stepNumber: Int { clampedStage + 1 }

    var headline: String {
        switch status {
        case .ready: "The verdict is in"
        case .failed: "Battle needs attention"
        case .running: MogBattleLiveActivityAttributes.headlines[clampedStage]
        }
    }

    /// Overall 0...1 progress, for rings and compact views.
    var fraction: Double {
        status == .ready ? 1 : Double(clampedStage + 1) / Double(MogBattleLiveActivityAttributes.stations.count + 1)
    }
}
