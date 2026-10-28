//
//  AnalysisToActionPipeline.swift
//  AIscend
//

import Foundation

struct AnalysisToActionPipeline: Sendable {
    func skinLabsResult(
        scan: SavedSkinScan,
        previousScan: SavedSkinScan?,
        catalog: [SkinCareCatalogItem],
        now: Date = .now,
        reassessmentDays: Int = 14
    ) -> AnalysisToActionResult {
        let analysis = snapshot(from: scan)
        let previous = previousScan.map(snapshot(from:))
        let scoreChange = comparableScoreChange(current: scan, previous: previousScan)
        let opportunity = SkinConcernRankingService().topConcerns(for: scan, maximumCount: 1).first
        let actionRecommendation: AnalysisActionRecommendation? = opportunity.map { metric in
            makeRecommendation(
                scan: scan,
                metric: metric,
                catalog: catalog,
                now: now,
                reassessmentDays: max(reassessmentDays, 1)
            )
        }

        return AnalysisToActionResult(
            analysis: analysis,
            previousAnalysis: previous,
            scoreChange: scoreChange,
            recommendation: actionRecommendation
        )
    }

    private func snapshot(from scan: SavedSkinScan) -> AnalysisSnapshot {
        AnalysisSnapshot(
            id: scan.scanID,
            userID: scan.userUID,
            kind: .skinLabs,
            occurredAt: scan.createdAt,
            overallScore: SkinOverallScoreService().overallPositivePercentage(for: scan),
            metrics: scan.metrics.compactMap { metric in
                guard let value = metric.rawSeverityScore, value.isFinite else { return nil }
                return AnalysisMetricSnapshot(
                    id: metric.type.backendKey,
                    name: SkinMetricCatalog.configuration(for: metric.type).displayName,
                    value: value,
                    unit: "severity_0_10",
                    direction: direction(metric.scoreDirection),
                    isReliable: metric.isReliable
                )
            },
            privateMediaStoragePaths: [scan.originalImageURL, scan.improvedImageURL]
                .compactMap { url in
                    guard let url, !url.isFileURL else { return nil }
                    return url.absoluteString
                }
        )
    }

    private func comparableScoreChange(current: SavedSkinScan, previous: SavedSkinScan?) -> Double? {
        guard let previous,
              let currentScore = SkinOverallScoreService().overallPositivePercentage(for: current),
              let previousScore = SkinOverallScoreService().overallPositivePercentage(for: previous)
        else { return nil }
        return currentScore - previousScore
    }

    private func makeRecommendation(
        scan: SavedSkinScan,
        metric: SkinMetric,
        catalog: [SkinCareCatalogItem],
        now: Date,
        reassessmentDays: Int
    ) -> AnalysisActionRecommendation {
        let configuration = SkinMetricCatalog.configuration(for: metric.type)
        let built = SkinCareRoutineGenerator(catalog: catalog).build(
            metrics: [metric],
            preferences: SkinCareRoutinePreferences(
                depth: .essential,
                priceFocus: .balanced,
                ingredientFocus: .standard
            )
        )
        let matched = built.recommendations.first { recommendation in
            recommendation.matchedConcern.localizedCaseInsensitiveContains(configuration.displayName)
                || configuration.displayName.localizedCaseInsensitiveContains(recommendation.matchedConcern)
        } ?? built.recommendations.first
        let actionTitle = matched?.item.product
            ?? metric.recommendation
            ?? "Build a focused \(configuration.displayName.lowercased()) routine"
        let actionDescription = matched.map { value in
            [value.item.keyIngredients, value.item.frequency, value.item.notes]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: " · ")
        } ?? metric.recommendation ?? configuration.explanationFallback
        let actionID = "analysis|skin_labs|\(scan.scanID)|\(metric.type.backendKey)"
        let recheck = Calendar(identifier: .gregorian).date(byAdding: .day, value: reassessmentDays, to: now)
            ?? now.addingTimeInterval(Double(reassessmentDays) * 86_400)
        let window = scheduledWindow(for: matched?.schedule, timeZoneIdentifier: TimeZone.current.identifier)
        let recurrence: GrowthRecurrence = matched?.schedule == .weekly
            ? GrowthRecurrence(kind: .weekly, interval: 1, weekdayNumbers: [], endDateKey: nil)
            : .daily
        let criteria = GrowthCompletionCriteria(kind: .acknowledgement)
        let seconds = max((matched?.schedule == .weekly ? 8 : 3) * 60, 60)
        let action = GrowthAction(
            id: actionID,
            userID: scan.userUID,
            domain: .skin,
            title: actionTitle,
            description: actionDescription,
            estimatedDurationSeconds: seconds,
            priority: .core,
            difficulty: .adaptive,
            actionType: .grooming,
            completionCriteria: criteria,
            source: "analysis_to_action.skin_labs",
            reason: "Recommended for the strongest reliable Skin Labs opportunity: \(configuration.displayName).",
            linkedAnalysis: GrowthLinkedAnalysis(
                analysisID: scan.scanID,
                analysisType: AnalysisKind.skinLabs.rawValue,
                collectionPath: "Users/\(scan.userUID)/skinScans/\(scan.scanID)",
                metricIDs: [metric.type.backendKey]
            ),
            recurrence: recurrence,
            scheduledWindow: window,
            minimumVersion: GrowthActionVariant(
                description: "Complete the smallest safe version of \(actionTitle.lowercased()).",
                estimatedDurationSeconds: min(seconds, 60),
                completionCriteria: criteria
            ),
            lightVersion: GrowthActionVariant(
                description: "Complete the essential version of \(actionTitle.lowercased()).",
                estimatedDurationSeconds: max(min(seconds, 120), 60),
                completionCriteria: criteria
            ),
            fullVersion: GrowthActionVariant(
                description: actionDescription,
                estimatedDurationSeconds: seconds,
                completionCriteria: criteria
            ),
            xpReward: 12,
            countsTowardDailyContinuity: true,
            isMeaningfulGrowthAction: true,
            extensionData: [
                "originatingAnalysisID": scan.scanID,
                "baselineMetricID": metric.type.backendKey,
                "intendedReassessmentAt": ISO8601DateFormatter().string(from: recheck)
            ]
        )
        let baseline = AnalysisMetricSnapshot(
            id: metric.type.backendKey,
            name: configuration.displayName,
            value: metric.rawSeverityScore ?? 0,
            unit: "severity_0_10",
            direction: direction(metric.scoreDirection),
            isReliable: metric.isReliable
        )
        let intervention = InterventionTracking(
            id: "intervention|\(actionID)",
            userID: scan.userUID,
            originatingAnalysisID: scan.scanID,
            analysisKind: .skinLabs,
            actionID: actionID,
            title: actionTitle,
            rationale: action.reason,
            baselineMetrics: [baseline],
            startedAt: nil,
            intendedReassessmentAt: recheck,
            adherenceHistory: [],
            latestMetrics: [],
            outcome: nil,
            status: .planned,
            updatedAt: now,
            schemaVersion: InterventionTracking.schemaVersion
        )
        return AnalysisActionRecommendation(
            action: action,
            intervention: intervention,
            biggestOpportunity: baseline,
            nextMeasurementDays: reassessmentDays
        )
    }

    private func direction(_ value: SkinScoreDirection) -> AnalysisMetricDirection {
        switch value {
        case .lowerIsBetter: .lowerIsBetter
        case .higherIsBetter: .higherIsBetter
        case .balancedAtFive: .balanced
        }
    }

    private func scheduledWindow(
        for schedule: SkinCareRoutineSchedule?,
        timeZoneIdentifier: String
    ) -> GrowthScheduledWindow? {
        switch schedule {
        case .morning:
            GrowthScheduledWindow(start: GrowthClockTime(hour: 6, minute: 0), end: GrowthClockTime(hour: 11, minute: 30), timeZoneIdentifier: timeZoneIdentifier)
        case .morningAndEvening:
            GrowthScheduledWindow(start: GrowthClockTime(hour: 6, minute: 0), end: GrowthClockTime(hour: 22, minute: 30), timeZoneIdentifier: timeZoneIdentifier)
        case .evening:
            GrowthScheduledWindow(start: GrowthClockTime(hour: 17, minute: 30), end: GrowthClockTime(hour: 23, minute: 30), timeZoneIdentifier: timeZoneIdentifier)
        case .weekly, nil:
            nil
        }
    }
}

@MainActor
enum AnalysisToActionAnalytics {
    static func log(_ name: String, recommendation: AnalysisActionRecommendation?, extra: [String: Any] = [:]) {
        var values: [String: Any] = [
            "analysis_type": AnalysisKind.skinLabs.rawValue,
            "app_area": "analysis_to_action"
        ]
        if let recommendation {
            values["analysis_id"] = recommendation.intervention.originatingAnalysisID
            values["action_id"] = recommendation.action.id
            values["metric_id"] = recommendation.biggestOpportunity.id
        }
        values.merge(extra) { _, new in new }
        AnalyticsManager.logRaw(name, parameters: values)
    }
}
