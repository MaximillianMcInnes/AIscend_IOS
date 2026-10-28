//
//  AnalysisToActionModels.swift
//  AIscend
//

import Foundation

enum AnalysisKind: String, Codable, Hashable, Sendable {
    case skinLabs = "skin_labs"
    case faceScan = "face_scan"
    case body = "body"
    case custom
}

enum AnalysisMetricDirection: String, Codable, Hashable, Sendable {
    case lowerIsBetter = "lower_is_better"
    case higherIsBetter = "higher_is_better"
    case balanced
    case informational
}

struct AnalysisMetricSnapshot: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let value: Double
    let unit: String
    let direction: AnalysisMetricDirection
    let isReliable: Bool
}

struct AnalysisSnapshot: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let userID: String
    let kind: AnalysisKind
    let occurredAt: Date
    let overallScore: Double?
    let metrics: [AnalysisMetricSnapshot]
    let privateMediaStoragePaths: [String]
}

enum InterventionStatus: String, Codable, Hashable, Sendable {
    case planned
    case active
    case awaitingRecheck = "awaiting_recheck"
    case completed
    case stopped
}

struct InterventionAdherenceEntry: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let actionID: String
    let dateKey: String
    let completedAt: Date
    let completionMode: GrowthActionCompletionMode
}

struct InterventionOutcome: Codable, Hashable, Sendable {
    let metricID: String
    let baselineValue: Double
    let latestValue: Double
    let absoluteChange: Double
    let measuredAt: Date
    let observationalSummary: String
}

struct InterventionTracking: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 1

    let id: String
    let userID: String
    let originatingAnalysisID: String
    let analysisKind: AnalysisKind
    let actionID: String
    let title: String
    let rationale: String
    let baselineMetrics: [AnalysisMetricSnapshot]
    var startedAt: Date?
    var intendedReassessmentAt: Date
    var adherenceHistory: [InterventionAdherenceEntry]
    var latestMetrics: [AnalysisMetricSnapshot]
    var outcome: InterventionOutcome?
    var status: InterventionStatus
    var updatedAt: Date
    let schemaVersion: Int

    var adherenceRate: Double? {
        guard let startedAt else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        let elapsedDays = max(calendar.dateComponents([.day], from: calendar.startOfDay(for: startedAt), to: calendar.startOfDay(for: updatedAt)).day ?? 0, 0) + 1
        let completedDays = Set(adherenceHistory.map(\.dateKey)).count
        return min(max(Double(completedDays) / Double(elapsedDays), 0), 1)
    }
}

struct AnalysisActionRecommendation: Codable, Hashable, Identifiable, Sendable {
    var id: String { action.id }
    let action: GrowthAction
    let intervention: InterventionTracking
    let biggestOpportunity: AnalysisMetricSnapshot
    let nextMeasurementDays: Int
}

struct AnalysisToActionResult: Hashable, Sendable {
    let analysis: AnalysisSnapshot
    let previousAnalysis: AnalysisSnapshot?
    let scoreChange: Double?
    let recommendation: AnalysisActionRecommendation?
}

struct AnalysisToActionPersistedState: Codable, Sendable {
    static let schemaVersion = 1

    var interventionsByUser: [String: [InterventionTracking]] = [:]
    var actionsByUser: [String: [GrowthAction]] = [:]
    var schemaVersion = schemaVersion
}
