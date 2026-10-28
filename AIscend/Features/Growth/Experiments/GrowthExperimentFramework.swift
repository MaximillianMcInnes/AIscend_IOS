//
//  GrowthExperimentFramework.swift
//  AIscend
//

import Foundation

enum GrowthExperimentID: String, CaseIterable, Codable, Sendable {
    case actionFirstHome = "ACTION_FIRST_HOME"
    case minimumMode = "MINIMUM_MODE"
    case streakDisplay = "STREAK_DISPLAY"
    case streakGrace = "STREAK_GRACE"
    case recoveryCopy = "RECOVERY_COPY"
    case notificationTiming = "NOTIFICATION_TIMING"
    case weeklyReport = "WEEKLY_REPORT"
    case outcomeVsXP = "OUTCOME_VS_XP"
    case nextMovePersonalization = "NEXT_MOVE_PERSONALIZATION"
}

struct GrowthExperimentDefinition: Hashable, Sendable {
    let id: GrowthExperimentID
    let variants: [String]
    let safeDefaultVariant: String
    let activationDate: Date
    let minimumMeaningfulActions: Int
    let primaryMetric: String
    let secondaryMetrics: [String]
    let guardrails: [String]
    let minimumObservationDays: Int
}

struct GrowthExperimentContext: Sendable {
    let userID: String
    let now: Date
    let meaningfulActionCount: Int
    let remotelyEnabledExperimentIDs: Set<GrowthExperimentID>
}

struct GrowthExperimentAssignment: Hashable, Sendable {
    let experimentID: GrowthExperimentID
    let variant: String
    let isEligible: Bool
    let assignmentBucket: Int
}

struct GrowthExperimentFramework: Sendable {
    let definitions: [GrowthExperimentDefinition]

    init(definitions: [GrowthExperimentDefinition] = .growthDefaults) {
        self.definitions = definitions
    }

    func assignment(
        experimentID: GrowthExperimentID,
        context: GrowthExperimentContext
    ) -> GrowthExperimentAssignment {
        guard let definition = definitions.first(where: { $0.id == experimentID }) else {
            return GrowthExperimentAssignment(experimentID: experimentID, variant: "control", isEligible: false, assignmentBucket: 0)
        }
        let bucket = stableBucket("\(context.userID)|\(experimentID.rawValue)")
        let eligible = !context.userID.isEmpty
            && context.now >= definition.activationDate
            && context.meaningfulActionCount >= definition.minimumMeaningfulActions
            && context.remotelyEnabledExperimentIDs.contains(experimentID)
        guard eligible, !definition.variants.isEmpty else {
            return GrowthExperimentAssignment(
                experimentID: experimentID,
                variant: definition.safeDefaultVariant,
                isEligible: false,
                assignmentBucket: bucket
            )
        }
        return GrowthExperimentAssignment(
            experimentID: experimentID,
            variant: definition.variants[bucket % definition.variants.count],
            isEligible: true,
            assignmentBucket: bucket
        )
    }

    private func stableBucket(_ value: String) -> Int {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return Int(hash % 10_000)
    }
}

extension Array where Element == GrowthExperimentDefinition {
    static let growthDefaults: [GrowthExperimentDefinition] = {
        let activation = Date(timeIntervalSince1970: 1_787_875_200) // 2026-08-28 UTC
        let guardrails = ["D30 retention", "notification opt-out", "minimum-only behaviour", "recovery health", "meaningful action quality"]
        func definition(
            _ id: GrowthExperimentID,
            _ variants: [String],
            primary: String,
            secondary: [String]
        ) -> GrowthExperimentDefinition {
            GrowthExperimentDefinition(
                id: id,
                variants: variants,
                safeDefaultVariant: variants[0],
                activationDate: activation,
                minimumMeaningfulActions: 0,
                primaryMetric: primary,
                secondaryMetrics: secondary,
                guardrails: guardrails,
                minimumObservationDays: 30
            )
        }
        return [
            definition(.actionFirstHome, ["traditional_home", "next_move_dominant"], primary: "meaningful actions per active user", secondary: ["time to first action"]),
            definition(.minimumMode, ["normal_plan", "keep_momentum"], primary: "recovery completion", secondary: ["minimum-only rate"]),
            definition(.streakDisplay, ["consecutive_days", "consistency_28_of_30"], primary: "meaningful days", secondary: ["post-break return"]),
            definition(.streakGrace, ["hard_miss", "recovery_reserve"], primary: "72h recovery", secondary: ["second-lapse rate"]),
            definition(.recoveryCopy, ["neutral", "constructive_tiny_restart"], primary: "restart conversion", secondary: ["restart latency"]),
            definition(.notificationTiming, ["fixed", "chosen_context", "adaptive"], primary: "incremental meaningful-action conversion", secondary: ["mute rate"]),
            definition(.weeklyReport, ["no_report", "weekly_report"], primary: "next-week meaningful days", secondary: ["report engagement"]),
            definition(.outcomeVsXP, ["xp_focused", "real_progress_plus_xp"], primary: "measured-progress engagement", secondary: ["meaningful actions"]),
            definition(.nextMovePersonalization, ["static_priority", "adaptive_ranking"], primary: "next-move completion", secondary: ["time to start"])
        ]
    }()
}

@MainActor
enum GrowthExperimentAnalytics {
    static func recordExposure(_ assignment: GrowthExperimentAssignment) {
        GrowthAnalytics.log(.experimentExposure, [
            "experiment_id": assignment.experimentID.rawValue,
            "variant": assignment.variant,
            "eligible": assignment.isEligible,
            "bucket": assignment.assignmentBucket
        ])
    }
}
