//
//  DailyPlanInputLoader.swift
//  AIscend
//
//  Collects the real inputs for the plan from what's already on device: the
//  latest saved face scan, the latest Skin Labs scan, onboarding goals, the
//  sleep schedule, sleep logs and the water goal. Nothing is invented: a missing
//  input stays nil and the plan says so.
//

import Foundation

enum DailyPlanInputLoader {
    @MainActor
    static func load(
        model: AppModel,
        userID: String?,
        sleepStore: SleepLogStore,
        hydrationStore: HydrationTrackingStore,
        faceRepository: any ScanResultsRepositoryProtocol = ScanResultsRepository(),
        now: Date = .now
    ) async -> PlanInputs {
        async let faceRecord = faceRepository.loadLatestPersistedResult()
        async let skinScan = latestSkinScan(userID: userID)
        let (face, skin) = await (faceRecord, skinScan)

        let lifestyle = model.profile.lifestyle
        sleepStore.seedGoalIfNeeded(plannedBedMinutes: lifestyle.bedMinutes, plannedWakeMinutes: lifestyle.wakeMinutes)
        let stats = sleepStore.recentStats(nights: 7, now: now)

        return PlanInputs(
            faceScan: face.map(faceInput(from:)),
            skinScan: skin.map(skinInput(from:)),
            goals: model.analysisGoals,
            plannedBedMinutes: lifestyle.bedMinutes,
            plannedWakeMinutes: lifestyle.wakeMinutes,
            sleepGoalMinutes: sleepStore.goalMinutes,
            recentSleepAverageMinutes: stats.averageMinutes,
            recentSleepNights: stats.count,
            wakeTimeSpreadMinutes: stats.wakeSpreadMinutes,
            waterGoalMl: hydrationStore.target(for: now)
        )
    }

    private static func latestSkinScan(userID: String?) async -> SavedSkinScan? {
        guard let userID, !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return try? await SkinScanLocalStore.shared.history(userUID: userID, limit: 1).first
    }

    // MARK: - Face scan

    static func faceInput(from record: PersistedScanRecord) -> FaceScanPlanInput {
        let payload = record.payload
        var labels: [String: String] = [:]
        for field in PlanFaceField.all {
            if let value = label(in: payload, path: field) {
                labels[field] = value
            }
        }
        let quality = payload.result.landmarkAnalysis.quality
        // Must be stable across launches, or the plan would regenerate on every open.
        let fallbackID = record.savedAt.map { "saved-\(Int($0.timeIntervalSince1970))" }
            ?? "scan-" + labels.sorted { $0.key < $1.key }.map { "\($0.value.scanGlowupKey)" }.joined(separator: "-")
        return FaceScanPlanInput(
            scanID: record.meta.scanId ?? fallbackID,
            capturedAt: record.savedAt,
            labels: labels,
            skinScore: payload.result.scores.skin,
            yawDegrees: quality.yawDegrees,
            pitchDegrees: quality.pitchDegrees,
            rollDegrees: quality.rollDegrees,
            faceVisibility: quality.faceVisibility,
            qualityWarnings: quality.warnings
        )
    }

    /// Reads a backend label like `front_profile.eyes.eyebrow_tilt`, matching keys
    /// loosely the same way the glow-up rules do.
    static func label(in payload: ScanPayload, path: String) -> String? {
        var components = path.split(separator: ".").map(String.init)
        guard let first = components.first else { return nil }
        var current: [String: ScanJSONValue]
        switch first.scanGlowupKey {
        case "frontprofile":
            current = payload.frontProfile
            components.removeFirst()
        case "sideprofile":
            current = payload.sideProfile
            components.removeFirst()
        default:
            current = payload.raw
        }
        for (index, component) in components.enumerated() {
            let value = current[component] ?? current.first { $0.key.scanGlowupKey == component.scanGlowupKey }?.value
            guard let value else { return nil }
            if index == components.count - 1 {
                guard !value.isScanPlaceholder, let text = value.stringValue,
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { return nil }
                return text
            }
            guard let object = value.objectValue else { return nil }
            current = object
        }
        return nil
    }

    // MARK: - Skin scan

    static func skinInput(from scan: SavedSkinScan) -> SkinScanPlanInput {
        let metrics = scan.metrics.compactMap { metric -> SkinMetricPlanInput? in
            let name = SkinMetricCatalog.configuration(for: metric.type).displayName
            if case .unknown = metric.type { return nil }
            // Oil balance is centred at 5 (0 dry, 10 oily), so split it by side.
            if metric.type == .oiliness, let raw = metric.rawSeverityScore {
                let oily = raw >= 5
                return SkinMetricPlanInput(
                    key: oily ? "oiliness" : "oiliness_dry",
                    displayName: oily ? "Oil balance (oily side)" : "Oil balance (dry side)",
                    concernScore: min(abs(raw - 5) * 2, 10),
                    severity: metric.severity.rawValue,
                    confidence: metric.confidence,
                    isReliable: metric.isReliable
                )
            }
            return SkinMetricPlanInput(
                key: metric.type.backendKey,
                displayName: name,
                concernScore: metric.concernDisplayScore,
                severity: metric.severity.rawValue,
                confidence: metric.confidence,
                isReliable: metric.isReliable
            )
        }
        return SkinScanPlanInput(
            scanID: scan.scanID,
            capturedAt: scan.createdAt,
            metrics: metrics,
            warnings: scan.warnings.map(\.message)
        )
    }
}
