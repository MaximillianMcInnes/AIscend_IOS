//
//  ScanWidgetPublisher.swift
//  AIscend
//
//  Turns the local scan archive into the widget's scan snapshot: % of potential,
//  deltas vs the previous scan, next rescan date, history and 30-day projection.
//

import Foundation

@MainActor
enum ScanWidgetPublisher {
    /// Matches the 14-day `scanIsDue` cadence used on the home screen.
    static let rescanIntervalDays = 14
    static let historyLimit = 8

    /// Share of the last 14 days with a completed routine. Kept up to date by the tab
    /// container (which owns the check-in store) so scan screens can publish without it.
    static var routineCompletionRate = 0.5

    /// Reads the cached (local-only) archive, so it is cheap enough for every foreground.
    @discardableResult
    static func publishFromCache(
        repository: any ScanResultsRepositoryProtocol = ScanResultsRepository(),
        completionRate: Double? = nil
    ) async -> WidgetScanSnapshot? {
        let archive = await repository.loadCachedPersistedArchive()
        return publish(archive: archive, completionRate: completionRate)
    }

    @discardableResult
    static func publish(archive: [PersistedScanRecord], completionRate: Double? = nil) -> WidgetScanSnapshot? {
        let snapshot = makeSnapshot(
            archive: archive,
            completionRate: completionRate ?? routineCompletionRate,
            lifestyleFactor: HealthDataManager.shared.lifestyleFactor
        )
        WidgetBridge.shared.updateScan(snapshot)
        return snapshot
    }

    static func makeSnapshot(
        archive: [PersistedScanRecord],
        completionRate: Double,
        lifestyleFactor: Double?,
        now: Date = .now
    ) -> WidgetScanSnapshot? {
        let scans = archive
            .filter { $0.isDisplayable && $0.overallScoreValue != nil && $0.savedAt != nil }
            .sorted { ($0.savedAt ?? .distantPast) < ($1.savedAt ?? .distantPast) }
        guard let latest = scans.last,
              let latestDate = latest.savedAt,
              let overall = latest.overallScoreValue else { return nil }

        let previous = scans.dropLast().last
        let potential = max(latest.potentialScoreValue ?? overall, overall)
        let points = scans.suffix(historyLimit).compactMap { scan -> WidgetScorePoint? in
            guard let date = scan.savedAt, let score = scan.overallScoreValue else { return nil }
            return WidgetScorePoint(date: date, score: score)
        }
        let projection = ScanProjectionEngine.project(
            points: scans.compactMap { scan in
                guard let date = scan.savedAt, let score = scan.overallScoreValue else { return nil }
                return (date, score)
            },
            potential: potential,
            completionRate: completionRate,
            lifestyleFactor: lifestyleFactor,
            now: now
        )

        return WidgetScanSnapshot(
            overall: overall,
            potential: potential,
            tier: latest.tierTitle,
            lastScanDate: latestDate,
            nextScanDate: Calendar.current.date(byAdding: .day, value: rescanIntervalDays, to: latestDate) ?? latestDate,
            overallDelta: previous?.overallScoreValue.map { overall - $0 },
            deltas: previous.map { metricDeltas(latest: latest, previous: $0) } ?? [],
            history: points,
            projectedScore: projection?.projectedScore,
            projectedDate: projection?.projectedDate,
            projectionConfidence: projection?.confidence.rawValue
        )
    }

    private static func metricDeltas(latest: PersistedScanRecord, previous: PersistedScanRecord) -> [WidgetMetricDelta] {
        let metrics: [(String, (PersistedScanRecord) -> Double?)] = [
            ("Jaw", { $0.payload.scores.jaw ?? $0.payload.result.scores.jaw }),
            ("Skin", { $0.payload.scores.skin ?? $0.payload.result.scores.skin }),
            ("Eyes", { $0.payload.scores.eyes ?? $0.payload.result.scores.eyes })
        ]
        return metrics.compactMap { name, value in
            guard let now = value(latest), let before = value(previous) else { return nil }
            return WidgetMetricDelta(name: name, delta: ((now - before) * 10).rounded() / 10)
        }
    }
}
