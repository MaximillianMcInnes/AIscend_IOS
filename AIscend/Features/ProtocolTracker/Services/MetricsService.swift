//
//  MetricsService.swift
//  AIscend
//

import Foundation

struct MetricTrendSummary: Identifiable, Equatable, Sendable {
    let id = UUID()
    let type: MetricType
    let summary: String
}

struct MetricsService {
    func fetchMetrics(userID: String?) async -> [Metric] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .metrics)
                    .order(by: "loggedAt", descending: true)
            )
            let metrics = snapshot.documents.compactMap { Metric(firestoreID: $0.documentID, data: $0.data()) }
            return metrics
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func addMetric(_ metric: Metric, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                metric.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .metrics).document(metric.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    func metric(_ metric: Metric, linkedTo protocolID: String?) -> Metric {
        var updated = metric
        updated.protocolId = protocolID
        return updated
    }

    func generateTrendSummaries(from metrics: [Metric]) -> [MetricTrendSummary] {
        Dictionary(grouping: metrics, by: \.type).compactMap { type, values in
            let sorted = values.sorted { $0.loggedAt < $1.loggedAt }
            guard let first = sorted.first, let last = sorted.last, first.id != last.id else {
                return MetricTrendSummary(type: type, summary: "\(type.title) has \(values.count) recent log\(values.count == 1 ? "" : "s").")
            }

            let delta = last.value - first.value
            let direction = delta > 0 ? "up" : delta < 0 ? "down" : "flat"
            return MetricTrendSummary(
                type: type,
                summary: "\(type.title) is \(direction) \(abs(delta).formatted(.number.precision(.fractionLength(0...1)))) \(last.unit) over the current history window."
            )
        }
        .sorted { $0.type.title < $1.type.title }
    }
}
