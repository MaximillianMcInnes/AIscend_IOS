//
//  GrowthAnalytics.swift
//  AIscend
//

import Foundation

enum GrowthAnalyticsEvent: String, CaseIterable, Sendable {
    case insightGenerated = "insight_generated"
    case insightRevealed = "insight_revealed"
    case insightDismissed = "insight_dismissed"
    case insightToNextAction = "insight_to_next_action"
    case newChapterOffered = "new_chapter_offered"
    case newChapterStarted = "new_chapter_started"
    case reactivatedUser = "reactivated_user"
    case reactivationActionCompleted = "reactivation_action_completed"
    case reactivationD7 = "reactivation_D7"
    case reactivationD30 = "reactivation_D30"
    case partnerInvited = "partner_invited"
    case partnerAccepted = "partner_accepted"
    case partnerActionShared = "partner_action_shared"
    case partnerEncouragementSent = "partner_encouragement_sent"
    case sharedChallengeStarted = "shared_challenge_started"
    case sharedChallengeCompleted = "shared_challenge_completed"
    case partnerRetentionLift = "partner_retention_lift"
    case homeCardImpression = "growth_home_card_impression"
    case homeCardStarted = "growth_home_card_started"
    case meaningfulActionCompleted = "growth_meaningful_action_completed"
    case contextAnchorSelected = "growth_context_anchor_selected"
    case routineCreated = "growth_routine_created"
    case recoveryRecorded = "growth_recovery_recorded"
    case experimentExposure = "growth_experiment_exposure"
    case retentionRiskCalculated = "retention_risk_calculated"
    case retentionInterventionSelected = "retention_intervention_selected"
    case retentionInterventionSuccess = "retention_intervention_success"
    case journeyReconciled = "growth_journey_reconciled"
}

struct GrowthAnalyticsEnvelope: Hashable, Sendable {
    static let schemaVersion = 2

    var sourceSurface: String
    var localDate: String
    var timeZoneIdentifier: String
    var promptAttribution: String?
    var experimentAssignment: String?
    var idempotencyKey: String?
    var attributes: [String: String]

    init(
        sourceSurface: String,
        timestamp: Date = .now,
        timeZoneIdentifier: String = TimeZone.current.identifier,
        promptAttribution: String? = nil,
        experimentAssignment: String? = nil,
        idempotencyKey: String? = nil,
        attributes: [String: String] = [:]
    ) {
        let zone = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.sourceSurface = sourceSurface
        self.localDate = GrowthCalendar(timeZoneIdentifier: zone).dateKey(for: timestamp)
        self.timeZoneIdentifier = zone
        self.promptAttribution = promptAttribution
        self.experimentAssignment = experimentAssignment
        self.idempotencyKey = idempotencyKey
        self.attributes = attributes
    }
}

@MainActor
enum GrowthAnalytics {
    static func log(_ event: GrowthAnalyticsEvent, envelope: GrowthAnalyticsEnvelope) {
        var values: [String: Any] = [
            "app_area": "growth_system",
            "growth_analytics_schema_version": GrowthAnalyticsEnvelope.schemaVersion,
            "source_surface": envelope.sourceSurface,
            "local_date": envelope.localDate,
            "time_zone_identifier": envelope.timeZoneIdentifier
        ]
        values["prompt_attribution"] = envelope.promptAttribution
        values["experiment_assignment"] = envelope.experimentAssignment
        values["idempotency_key"] = envelope.idempotencyKey
        for (key, value) in redactedAttributes(envelope.attributes) { values[key] = value }
        AnalyticsManager.logRaw(event.rawValue, parameters: values)
    }

    static func log(_ event: GrowthAnalyticsEvent, _ parameters: [String: Any] = [:]) {
        let attributes = parameters.reduce(into: [String: String]()) { result, pair in
            if let value = pair.value as? String { result[pair.key] = value }
            else if let value = pair.value as? Int { result[pair.key] = String(value) }
            else if let value = pair.value as? Double { result[pair.key] = String(value) }
            else if let value = pair.value as? Bool { result[pair.key] = String(value) }
        }
        log(event, envelope: GrowthAnalyticsEnvelope(sourceSurface: "legacy_growth_surface", attributes: attributes))
    }

    private static func redactedAttributes(_ values: [String: String]) -> [String: String] {
        let forbiddenFragments = ["custom", "text", "description", "photo", "scan_payload", "partner_content", "replacement_text"]
        return values.filter { key, _ in
            !forbiddenFragments.contains { key.lowercased().contains($0) }
        }
    }
}

struct GrowthRetentionMetrics: Hashable, Sendable {
    let meaningfulActionsPerWeek: Double
    let meaningfulDaysPerWeek: Double
    let sameContextRepetitionRate: Double?
    let unpromptedMeaningfulActionRatio: Double?
    let medianRepeatIntervalHours: Double?
    let medianRestartLatencyHours: Double?

    static func calculate(
        completions: [GrowthActionCompletion],
        recoveryLatenciesHours: [Double] = [],
        timeZoneIdentifier: String = "UTC"
    ) -> GrowthRetentionMetrics {
        let meaningful = completions.filter { $0.outcomeMetadata["meaningful"] != "false" }
        let calendar = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier)
        let weekKeys = Set(meaningful.compactMap { completion -> String? in
            guard let date = calendar.date(from: completion.dateKey) else { return nil }
            let components = calendar.calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            guard let year = components.yearForWeekOfYear, let week = components.weekOfYear else { return nil }
            return String(format: "%04d-W%02d", year, week)
        })
        let weeks = max(weekKeys.count, 1)
        let days = Set(meaningful.map(\.dateKey)).count
        let unprompted = meaningful.filter(\.initiatedUnprompted).count
        let anchored = meaningful.filter { $0.outcomeMetadata["context_anchor_id"] != nil }
        let sameContextRate: Double? = anchored.isEmpty ? nil : {
            let counts = Dictionary(grouping: anchored) { $0.outcomeMetadata["context_anchor_id"] ?? "" }
                .mapValues(\.count)
            return Double(counts.values.max() ?? 0) / Double(anchored.count)
        }()
        let intervals = zip(meaningful.sorted { $0.timestamp < $1.timestamp }, meaningful.sorted { $0.timestamp < $1.timestamp }.dropFirst())
            .map { max($1.timestamp.timeIntervalSince($0.timestamp) / 3600, 0) }
        return GrowthRetentionMetrics(
            meaningfulActionsPerWeek: Double(meaningful.count) / Double(weeks),
            meaningfulDaysPerWeek: Double(days) / Double(weeks),
            sameContextRepetitionRate: sameContextRate,
            unpromptedMeaningfulActionRatio: meaningful.isEmpty ? nil : Double(unprompted) / Double(meaningful.count),
            medianRepeatIntervalHours: median(intervals),
            medianRestartLatencyHours: median(recoveryLatenciesHours.filter { $0.isFinite && $0 >= 0 })
        )
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? (sorted[middle - 1] + sorted[middle]) / 2
            : sorted[middle]
    }
}
