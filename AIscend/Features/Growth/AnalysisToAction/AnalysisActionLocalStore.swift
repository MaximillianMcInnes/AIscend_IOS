//
//  AnalysisActionLocalStore.swift
//  AIscend
//

import Foundation

actor AnalysisActionLocalStore {
    static let shared = AnalysisActionLocalStore()

    private let fileURL: URL
    private var state: AnalysisToActionPersistedState?

    init(directoryURL: URL? = nil) {
        let base = directoryURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("AIscend", isDirectory: true)
        fileURL = base.appendingPathComponent("analysis-actions-v1.json")
    }

    func add(_ recommendation: AnalysisActionRecommendation, userID: String, now: Date = .now) throws -> InterventionTracking {
        guard recommendation.action.userID == userID,
              recommendation.intervention.userID == userID,
              !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw AnalysisActionStoreError.accountMismatch }

        var value = try loadState()
        var actions = value.actionsByUser[userID] ?? []
        actions.removeAll { $0.id == recommendation.action.id }
        actions.append(recommendation.action)
        value.actionsByUser[userID] = actions

        var interventions = value.interventionsByUser[userID] ?? []
        var intervention = recommendation.intervention
        if let existing = interventions.first(where: { $0.id == intervention.id }) {
            return existing
        }
        intervention.startedAt = now
        intervention.status = .active
        intervention.updatedAt = now
        interventions.append(intervention)
        value.interventionsByUser[userID] = interventions
        try persist(value)
        return intervention
    }

    func interventions(userID: String) throws -> [InterventionTracking] {
        try loadState().interventionsByUser[userID, default: []]
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func activeActions(userID: String) throws -> [GrowthAction] {
        let value = try loadState()
        let activeIDs = Set(value.interventionsByUser[userID, default: []]
            .filter { [.planned, .active, .awaitingRecheck].contains($0.status) }
            .map(\.actionID))
        return value.actionsByUser[userID, default: []].filter { activeIDs.contains($0.id) && $0.isActive }
    }

    func scheduleReassessment(interventionID: String, userID: String, date: Date, now: Date = .now) throws {
        var value = try loadState()
        guard var interventions = value.interventionsByUser[userID],
              let index = interventions.firstIndex(where: { $0.id == interventionID })
        else { throw AnalysisActionStoreError.notFound }
        interventions[index].intendedReassessmentAt = date
        interventions[index].status = .awaitingRecheck
        interventions[index].updatedAt = now
        value.interventionsByUser[userID] = interventions
        try persist(value)
    }

    func recordCompletion(
        interventionID: String,
        userID: String,
        completion: GrowthActionCompletion
    ) throws {
        guard completion.userID == userID else { throw AnalysisActionStoreError.accountMismatch }
        var value = try loadState()
        guard var interventions = value.interventionsByUser[userID],
              let index = interventions.firstIndex(where: { $0.id == interventionID })
        else { throw AnalysisActionStoreError.notFound }
        let entry = InterventionAdherenceEntry(
            id: completion.id,
            actionID: completion.actionID,
            dateKey: completion.dateKey,
            completedAt: completion.timestamp,
            completionMode: completion.completionMode
        )
        interventions[index].adherenceHistory.removeAll { $0.id == entry.id }
        interventions[index].adherenceHistory.append(entry)
        interventions[index].updatedAt = completion.timestamp
        value.interventionsByUser[userID] = interventions
        try persist(value)
    }

    func recordReassessment(
        interventionID: String,
        userID: String,
        metrics: [AnalysisMetricSnapshot],
        measuredAt: Date,
        significantChangeThreshold: Double = 0.15
    ) throws -> GrowthProgressEvent? {
        var value = try loadState()
        guard var interventions = value.interventionsByUser[userID],
              let index = interventions.firstIndex(where: { $0.id == interventionID })
        else { throw AnalysisActionStoreError.notFound }
        var intervention = interventions[index]
        intervention.latestMetrics = metrics.filter(\.isReliable)
        intervention.status = .completed
        intervention.updatedAt = measuredAt

        let latestByID = Dictionary(uniqueKeysWithValues: intervention.latestMetrics.map { ($0.id, $0) })
        let candidate = intervention.baselineMetrics.compactMap { baseline -> (AnalysisMetricSnapshot, AnalysisMetricSnapshot, Double)? in
            guard baseline.isReliable, let latest = latestByID[baseline.id], latest.unit == baseline.unit else { return nil }
            return (baseline, latest, latest.value - baseline.value)
        }
        .max { abs($0.2) < abs($1.2) }

        guard let candidate else {
            interventions[index] = intervention
            value.interventionsByUser[userID] = interventions
            try persist(value)
            return nil
        }
        let summary = "\(candidate.0.name) changed from \(format(candidate.0.value)) to \(format(candidate.1.value)) while following this intervention."
        intervention.outcome = InterventionOutcome(
            metricID: candidate.0.id,
            baselineValue: candidate.0.value,
            latestValue: candidate.1.value,
            absoluteChange: candidate.2,
            measuredAt: measuredAt,
            observationalSummary: summary
        )
        interventions[index] = intervention
        value.interventionsByUser[userID] = interventions
        try persist(value)
        guard abs(candidate.2) >= max(significantChangeThreshold, 0) else { return nil }
        return GrowthProgressEvent(
            id: "intervention|\(intervention.id)|\(Int(measuredAt.timeIntervalSince1970))",
            userID: userID,
            type: .skinImprovement,
            domain: .skin,
            title: "\(candidate.0.name) changed",
            summary: summary,
            occurredAt: measuredAt,
            sourceID: intervention.id,
            sourceCollection: "analysisInterventions",
            previousValue: candidate.0.value,
            currentValue: candidate.1.value,
            unit: candidate.0.unit,
            metadata: [
                "observational": "true",
                "metricID": candidate.0.id,
                "originatingAnalysisID": intervention.originatingAnalysisID,
                "actionID": intervention.actionID
            ]
        )
    }

    private func loadState() throws -> AnalysisToActionPersistedState {
        if let state { return state }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let empty = AnalysisToActionPersistedState()
            state = empty
            return empty
        }
        let data = try Data(contentsOf: fileURL)
        let decoded = try JSONDecoder.aiscendISO8601.decode(AnalysisToActionPersistedState.self, from: data)
        state = decoded
        return decoded
    }

    private func persist(_ value: AnalysisToActionPersistedState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder.aiscendISO8601.encode(value)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        state = value
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }
}

enum AnalysisActionStoreError: LocalizedError, Equatable {
    case accountMismatch
    case notFound

    var errorDescription: String? {
        switch self {
        case .accountMismatch: "This intervention does not belong to the active account."
        case .notFound: "The intervention could not be found."
        }
    }
}

private extension JSONEncoder {
    static var aiscendISO8601: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var aiscendISO8601: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
