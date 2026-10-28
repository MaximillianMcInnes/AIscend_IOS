//
//  ProgressService.swift
//  AIscend
//

import Foundation

struct PersonalProgressPoint: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let date: Date
    let overallScore: Double?
    let metrics: [String: Double]
}

struct PersonalProgressComparison: Hashable, Sendable {
    let window: PersonalBaselineWindow
    let latest: PersonalProgressPoint
    let baseline: PersonalProgressPoint
    let bestOverallScore: Double?
    let averageOverallScore: Double?
    let overallDelta: Double?
    let metricDeltas: [String: Double]
}

struct ProgressService: Sendable {
    func comparison(
        points: [PersonalProgressPoint],
        window: PersonalBaselineWindow,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PersonalProgressComparison? {
        let valid = points.sorted { $0.date > $1.date }
        guard let latest = valid.first else { return nil }
        let eligible: [PersonalProgressPoint]
        if let lookbackDays = window.lookbackDays,
           let cutoff = calendar.date(byAdding: .day, value: -lookbackDays, to: latest.date) {
            let inWindow = valid.filter { $0.date >= cutoff }
            eligible = inWindow.count >= 2 ? inWindow : valid
        } else {
            eligible = valid
        }
        guard eligible.count >= 2, let baseline = eligible.last else { return nil }

        let overallValues = eligible.compactMap(\.overallScore).filter(\.isFinite)
        let sharedMetricKeys = Set(latest.metrics.keys).intersection(baseline.metrics.keys)
        let deltaPairs: [(String, Double)] = sharedMetricKeys.compactMap { key -> (String, Double)? in
            guard let current = latest.metrics[key], let previous = baseline.metrics[key],
                  current.isFinite, previous.isFinite else { return nil }
            return (key, current - previous)
        }
        let deltas = Dictionary(uniqueKeysWithValues: deltaPairs)
        let overallDelta: Double?
        if let current = latest.overallScore, let previous = baseline.overallScore,
           current.isFinite, previous.isFinite {
            overallDelta = current - previous
        } else {
            overallDelta = nil
        }

        return PersonalProgressComparison(
            window: window,
            latest: latest,
            baseline: baseline,
            bestOverallScore: overallValues.max(),
            averageOverallScore: overallValues.isEmpty ? nil : overallValues.reduce(0, +) / Double(overallValues.count),
            overallDelta: overallDelta,
            metricDeltas: deltas
        )
    }

    func points(from records: [PersistedScanRecord]) -> [PersonalProgressPoint] {
        GlowUpComparisonEngine.timeline(from: records).map { scan in
            var metrics: [String: Double] = [:]
            let result = scan.record.payload.result.scores
            let legacy = scan.record.payload.scores
            if let value = result.skin ?? legacy.skin { metrics["skin"] = value }
            if let value = result.eyes ?? legacy.eyes { metrics["eyes"] = value }
            if let value = result.jaw ?? legacy.jaw { metrics["jaw"] = value }
            if let value = result.sideProfile ?? legacy.side { metrics["side_profile"] = value }
            return PersonalProgressPoint(
                id: scan.id,
                date: scan.date,
                overallScore: scan.score,
                metrics: metrics
            )
        }
    }
}

struct ScanPlanUpdateProposal: Hashable, Sendable {
    let comparison: GlowUpComparison
    let currentPlan: AscensionPlanSnapshot?
    let proposedPlan: AscensionPlanSnapshot
    let adaptationProposals: [RoutineAdaptationProposal]
    let nextTask: AscensionRoutineTask?
}

struct ScanToAscensionPlanService: Sendable {
    func proposal(
        records: [PersistedScanRecord],
        currentPlan: AscensionPlanSnapshot?,
        userID: String,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> ScanPlanUpdateProposal? {
        guard let comparison = GlowUpComparisonEngine.comparison(
            from: records,
            range: .latestPrevious,
            calendar: calendar
        ) else { return nil }

        var proposed = AscensionScanAdapter.makeSnapshot(
            from: comparison.latest.record,
            userID: userID,
            now: now
        )
        proposed.selectedGoalID = currentPlan?.selectedGoalID ?? proposed.recommendedGoalID
        proposed.tasks = AscensionPlanGenerator.tasks(for: proposed, now: now)
        proposed.onboardingStage = .completed
        proposed.firstActionCompleted = currentPlan?.firstActionCompleted ?? false
        proposed.journeyDay = max((currentPlan?.journeyDay ?? 1) + 1, 1)
        proposed.completedAt = now
        proposed.updatedAt = now
        proposed.recordedAnalyticsEvents = currentPlan?.recordedAnalyticsEvents ?? []

        let adaptations = RoutineAdaptationService().proposals(
            records: [],
            scanComparison: comparison,
            now: now,
            calendar: calendar
        )
        return ScanPlanUpdateProposal(
            comparison: comparison,
            currentPlan: currentPlan,
            proposedPlan: proposed,
            adaptationProposals: adaptations,
            nextTask: proposed.tasks.first { !$0.isCompleted }
        )
    }
}
