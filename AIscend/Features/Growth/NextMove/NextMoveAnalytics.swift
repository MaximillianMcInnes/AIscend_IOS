//
//  NextMoveAnalytics.swift
//  AIscend
//

import Foundation
import OSLog

@MainActor
enum NextMoveAnalytics {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.AIscend",
        category: "NextMove"
    )

    static func impression(_ move: NextMove) {
        log("next_move_impression", move: move)
    }

    static func started(_ move: NextMove, timeToStart: TimeInterval) {
        log("next_move_started", move: move)
        log("next_move_time_to_start", move: move, extra: ["seconds": max(timeToStart, 0)])
    }

    static func completed(_ move: NextMove, completionTime: TimeInterval) {
        log("next_move_completed", move: move)
        log("next_move_completion_time", move: move, extra: ["seconds": max(completionTime, 0)])
    }

    static func skipped(_ move: NextMove) {
        log("next_move_skipped", move: move)
    }

    static func alternativeSelected(_ alternative: NextMoveAlternative) {
        logger.info("next_move_alternative_selected action=\(alternative.action.id, privacy: .public)")
        AnalyticsManager.logRaw(
            "next_move_alternative_selected",
            parameters: parameters(
                action: alternative.action,
                mode: alternative.mode,
                score: alternative.priorityScore
            )
        )
    }

    static func unprompted(action: GrowthAction, mode: GrowthPlanMode, score: Double? = nil) {
        logger.info("next_move_unprompted action=\(action.id, privacy: .public)")
        AnalyticsManager.logRaw(
            "next_move_unprompted",
            parameters: parameters(action: action, mode: mode, score: score)
        )
    }

    private static func log(_ name: String, move: NextMove, extra: [String: Any] = [:]) {
        logger.info("\(name, privacy: .public) action=\(move.action.id, privacy: .public) score=\(move.priorityScore)")
        AnalyticsManager.logRaw(
            name,
            parameters: parameters(
                action: move.action,
                mode: move.mode,
                score: move.priorityScore
            ).merging(extra) { _, new in new }
        )
    }

    private static func parameters(
        action: GrowthAction,
        mode: GrowthPlanMode,
        score: Double?
    ) -> [String: Any] {
        var values: [String: Any] = [
            "action_id": action.id,
            "domain": action.domain.rawValue,
            "mode": mode.rawValue,
            "source": action.source,
            "meaningful_growth_action": action.isMeaningfulGrowthAction,
            "app_area": "next_move"
        ]
        if let score { values["priority_score"] = score }
        return values
    }
}

