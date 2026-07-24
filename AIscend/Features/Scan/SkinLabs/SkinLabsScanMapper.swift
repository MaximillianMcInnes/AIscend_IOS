//
//  SkinLabsScanMapper.swift
//  AIscend
//
//  Created by Codex on 7/3/26.
//

import Foundation

enum SkinLabsScanMapper {
    static func snapshot(from record: PersistedScanRecord?) -> SkinLabsSnapshot {
        guard let record else {
            return .placeholder
        }

        return snapshot(from: record)
    }

    static func snapshot(from record: PersistedScanRecord) -> SkinLabsSnapshot {
        let source = SkinLabsScanSource(record: record)
        let overallScore = formattedScore(
            source.score(
                for: .overallSkin,
                fallback: record.payload.scores.skin ?? record.payload.scores.overall
            )
        )
        let metrics = SkinLabsMetricKind.allCases.map { metric in
            metricModel(for: metric, source: source, overallScore: overallScore)
        }
        let isPartial = metrics.contains { $0.usesFallback }
        let skinFeatures = source.skinFeatures
        let acneLevel = source.string(for: .acne, keys: ["acne_level", "Acne_level", "acneLevel", "severity"])
        let comparison = comparison(from: metrics)

        return SkinLabsSnapshot(
            overallScore: overallScore,
            scanStatus: isPartial ? "Latest scan, partial skin data" : "Latest scan analysis",
            scanDetail: isPartial
                ? "AIScend found a saved scan and filled missing skin signals with safe defaults."
                : "AIScend mapped the saved scan JSON into the Skin Labs dashboard.",
            metrics: metrics.map(\.metric),
            comparison: comparison,
            recommendationGroups: recommendationGroups(
                metrics: metrics.map(\.metric),
                skinFeatures: skinFeatures,
                acneLevel: acneLevel
            )
        )
    }

    static func formattedScore(_ score: Double?) -> Int {
        guard let score, score.isFinite else {
            return 70
        }

        let normalized: Double
        if score <= 1 {
            normalized = score * 100
        } else if score <= 10 {
            normalized = score * 10
        } else {
            normalized = score
        }

        return Int(min(max(normalized.rounded(), 0), 100))
    }

    static func severityLabel(for score: Int) -> String {
        switch score {
        case 85...:
            "excellent"
        case 72..<85:
            "good"
        case 55..<72:
            "moderate"
        default:
            "needs improvement"
        }
    }

    static func score(fromSeverityLabel label: String?) -> Double? {
        guard let label else {
            return nil
        }

        let normalized = label.normalizedSkinLabsKey
        if normalized.contains("excellent")
            || normalized.contains("clear")
            || normalized.contains("low")
            || normalized.contains("minimal")
            || normalized.contains("none")
        {
            return 88
        }

        if normalized.contains("good")
            || normalized.contains("balanced")
            || normalized.contains("mild")
        {
            return 76
        }

        if normalized.contains("moderate")
            || normalized.contains("visible")
            || normalized.contains("medium")
        {
            return 64
        }

        if normalized.contains("severe")
            || normalized.contains("high")
            || normalized.contains("poor")
            || normalized.contains("needs")
        {
            return 44
        }

        return nil
    }

    static func recommendations(
        for metric: SkinLabsMetricKind,
        score: Int,
        skinFeatures: [String],
        acneLevel: String?
    ) -> [String] {
        let label = severityLabel(for: score)
        let features = skinFeatures.map(\.normalizedSkinLabsKey)
        let acne = acneLevel?.normalizedSkinLabsKey ?? ""

        switch metric {
        case .acne:
            if label == "excellent" || acne.contains("clear") {
                return ["Maintain a gentle cleanse, moisturiser, and SPF baseline."]
            }
            return ["Use salicylic acid sparingly and avoid stacking harsh actives on irritated areas."]
        case .redness:
            if features.contains(where: { $0.contains("redness") }) || score < 72 {
                return ["Prioritize barrier repair with centella, panthenol, and fragrance-free moisturiser."]
            }
            return ["Keep actives steady and avoid heat-heavy routines after shaving or training."]
        case .texture, .pores:
            return score < 72
                ? ["Add a low-frequency retinoid or BHA night, then protect the barrier the next day."]
                : ["Keep exfoliation conservative so texture gains do not come with irritation."]
        case .pigmentation:
            return score < 72 || features.contains(where: { $0.contains("dark spots") })
                ? ["Use daily SPF and consider azelaic acid or vitamin C for uneven tone."]
                : ["Keep sun protection consistent to preserve tone."]
        case .oiliness:
            return score < 72 || features.contains(where: { $0.contains("oily") })
                ? ["Use a light gel moisturiser and keep heavy hair products off the forehead."]
                : ["Maintain oil control with a non-stripping cleanser."]
        case .hydration:
            return score < 72 || features.contains(where: { $0.contains("dry") })
                ? ["Add hyaluronic acid or glycerin under moisturiser and check hydration intake."]
                : ["Keep the barrier hydrated before using stronger actives."]
        case .eyeArea:
            return score < 72 || features.contains(where: { $0.contains("eye") || $0.contains("circles") })
                ? ["Support sleep consistency and use a light caffeine or hydrating eye product."]
                : ["Maintain sleep and hydration habits for the eye area."]
        case .overallSkin:
            return ["Use the lowest-scoring Skin Labs signal as the next routine priority."]
        }
    }
}

enum SkinLabsMetricKind: String, CaseIterable, Hashable {
    case acne
    case redness
    case texture
    case pores
    case pigmentation
    case oiliness
    case hydration
    case eyeArea
    case overallSkin

    var title: String {
        switch self {
        case .acne:
            "Acne"
        case .redness:
            "Redness"
        case .texture:
            "Texture"
        case .pores:
            "Pores"
        case .pigmentation:
            "Pigmentation"
        case .oiliness:
            "Oiliness"
        case .hydration:
            "Hydration"
        case .eyeArea:
            "Eye area"
        case .overallSkin:
            "Overall skin"
        }
    }

    var symbol: String {
        switch self {
        case .acne:
            "circle.grid.2x2.fill"
        case .redness:
            "thermometer.medium"
        case .texture:
            "waveform.path.ecg"
        case .pores:
            "scope"
        case .pigmentation:
            "sun.max.fill"
        case .oiliness:
            "drop.fill"
        case .hydration:
            "drop.degreesign.fill"
        case .eyeArea:
            "eye.fill"
        case .overallSkin:
            "sparkles"
        }
    }

    var accent: RoutineAccent {
        switch self {
        case .acne, .oiliness, .hydration:
            .mint
        case .redness, .pigmentation, .overallSkin:
            .dawn
        case .texture, .pores, .eyeArea:
            .sky
        }
    }

    var scoreKeys: [String] {
        switch self {
        case .acne:
            ["acne_score", "acneScore", "acne", "blemish_score", "blemishes"]
        case .redness:
            ["redness_score", "rednessScore", "redness", "face_redness", "erythema"]
        case .texture:
            ["texture_score", "textureScore", "texture", "skin_texture", "smoothness"]
        case .pores:
            ["pores_score", "pore_score", "poresScore", "pores", "large_pores"]
        case .pigmentation:
            ["pigmentation_score", "pigmentationScore", "pigmentation", "dark_spots", "hyperpigmentation", "tone_score"]
        case .oiliness:
            ["oiliness_score", "oilinessScore", "oiliness", "oily_skin", "sebum", "shine"]
        case .hydration:
            ["hydration_score", "hydrationScore", "hydration", "dryness", "dry_skin", "moisture"]
        case .eyeArea:
            ["eye_area_score", "eyeAreaScore", "eye_area", "eyeArea", "dark_circles", "eye_bags"]
        case .overallSkin:
            ["overall_skin_score", "overallSkinScore", "skin_score", "skinScore", "skin", "overall"]
        }
    }

    var severityKeys: [String] {
        switch self {
        case .acne:
            ["acne_level", "Acne_level", "acneLevel", "acne_severity", "severity"]
        case .redness:
            ["redness_level", "rednessSeverity", "redness_severity", "face_redness"]
        case .texture:
            ["texture_level", "textureSeverity", "texture_severity", "skin_texture"]
        case .pores:
            ["pores_level", "poreSeverity", "pores_severity", "large_pores"]
        case .pigmentation:
            ["pigmentation_level", "pigmentationSeverity", "dark_spots", "hyperpigmentation"]
        case .oiliness:
            ["oiliness_level", "oilinessSeverity", "oily_skin"]
        case .hydration:
            ["hydration_level", "hydrationSeverity", "dry_skin", "dryness"]
        case .eyeArea:
            ["eye_area_level", "eyeAreaSeverity", "dark_circles", "eye_bags"]
        case .overallSkin:
            ["overall_skin_level", "skin_level", "skin_quality", "clarity"]
        }
    }

    var fallbackScore: Double {
        switch self {
        case .overallSkin:
            70
        case .hydration:
            66
        case .texture, .oiliness:
            68
        default:
            72
        }
    }

    var fallbackDetail: String {
        switch self {
        case .acne:
            "No acne-specific scan field was available."
        case .redness:
            "No redness-specific scan field was available."
        case .texture:
            "No texture-specific scan field was available."
        case .pores:
            "No pore-specific scan field was available."
        case .pigmentation:
            "No pigmentation-specific scan field was available."
        case .oiliness:
            "No oiliness-specific scan field was available."
        case .hydration:
            "No hydration-specific scan field was available."
        case .eyeArea:
            "No eye-area skin field was available."
        case .overallSkin:
            "Overall skin score is estimated from the saved scan."
        }
    }
}

private struct SkinLabsMappedMetric {
    let metric: SkinLabsMetric
    let usesFallback: Bool
}

private struct SkinLabsScanSource {
    let record: PersistedScanRecord
    let skinObjects: [[String: ScanJSONValue]]

    init(record: PersistedScanRecord) {
        self.record = record
        self.skinObjects = Self.resolveSkinObjects(from: record.payload)
    }

    var skinFeatures: [String] {
        let arrays = [
            arrayStrings(for: ["features", "skin_features", "Skin_features", "skinFeatures"]),
            arrayStrings(in: [record.payload.raw], for: ["Skin_features", "skin_features", "skinFeatures"]),
            arrayStrings(in: [record.payload.frontProfile["skin"]?.objectValue ?? [:]], for: ["features"])
        ]

        return Array(
            Set(arrays.flatMap { $0 }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        )
        .filter { !$0.isEmpty }
        .sorted()
    }

    func score(for metric: SkinLabsMetricKind, fallback: Double? = nil) -> Double? {
        number(for: metric, keys: metric.scoreKeys)
        ?? SkinLabsScanMapper.score(fromSeverityLabel: string(for: metric, keys: metric.severityKeys))
        ?? fallback
    }

    func string(for metric: SkinLabsMetricKind, keys: [String]) -> String? {
        string(in: skinObjects, for: keys)
        ?? nestedString(in: skinObjects, metric: metric, keys: keys)
        ?? string(in: [record.payload.raw], for: keys)
        ?? string(in: [record.payload.frontProfile["skin"]?.objectValue ?? [:]], for: keys)
    }

    func detail(for metric: SkinLabsMetricKind, score: Int, usesFallback: Bool) -> String {
        if let recommendation = string(for: metric, keys: ["detail", "description", "note", "summary", "reason"]) {
            return recommendation
        }

        if usesFallback {
            return metric.fallbackDetail
        }

        return "\(metric.title) is reading \(SkinLabsScanMapper.severityLabel(for: score)) in this saved scan."
    }

    private func number(for metric: SkinLabsMetricKind, keys: [String]) -> Double? {
        number(in: skinObjects, for: keys)
        ?? nestedNumber(in: skinObjects, metric: metric, keys: keys)
        ?? number(in: [record.payload.raw], for: keys)
        ?? number(in: [record.payload.frontProfile["skin"]?.objectValue ?? [:]], for: keys)
    }

    private func arrayStrings(for keys: [String]) -> [String] {
        arrayStrings(in: skinObjects, for: keys)
    }

    private func number(in objects: [[String: ScanJSONValue]], for keys: [String]) -> Double? {
        for object in objects {
            for key in keys {
                if let direct = object[key]?.numberValue {
                    return direct
                }

                if let nested = object[key]?.objectValue,
                   let value = firstNumber(in: nested, keys: ["score", "value", "rating", "severity_score"])
                {
                    return value
                }
            }
        }

        return nil
    }

    private func nestedNumber(
        in objects: [[String: ScanJSONValue]],
        metric: SkinLabsMetricKind,
        keys: [String]
    ) -> Double? {
        let metricKeys = [metric.rawValue, metric.title, metric.title.normalizedSkinLabsKey]
        for object in objects {
            for metricKey in metricKeys {
                if let nested = object[metricKey]?.objectValue,
                   let value = firstNumber(in: nested, keys: keys + ["score", "value", "rating"])
                {
                    return value
                }
            }
        }

        return nil
    }

    private func string(in objects: [[String: ScanJSONValue]], for keys: [String]) -> String? {
        for object in objects {
            for key in keys {
                if let direct = object[key]?.stringValue {
                    return direct
                }

                if let nested = object[key]?.objectValue,
                   let value = firstString(in: nested, keys: ["label", "severity", "value", "status", "description"])
                {
                    return value
                }
            }
        }

        return nil
    }

    private func nestedString(
        in objects: [[String: ScanJSONValue]],
        metric: SkinLabsMetricKind,
        keys: [String]
    ) -> String? {
        let metricKeys = [metric.rawValue, metric.title, metric.title.normalizedSkinLabsKey]
        for object in objects {
            for metricKey in metricKeys {
                if let nested = object[metricKey]?.objectValue,
                   let value = firstString(in: nested, keys: keys + ["label", "severity", "value", "status", "description"])
                {
                    return value
                }
            }
        }

        return nil
    }

    private func arrayStrings(in objects: [[String: ScanJSONValue]], for keys: [String]) -> [String] {
        for object in objects {
            for key in keys {
                if let values = object[key]?.arrayValue {
                    return values.compactMap(\.stringValue)
                }

                if let value = object[key]?.stringValue {
                    return [value]
                }
            }
        }

        return []
    }

    private func firstNumber(in object: [String: ScanJSONValue], keys: [String]) -> Double? {
        for key in keys {
            if let value = object[key]?.numberValue {
                return value
            }
        }

        return nil
    }

    private func firstString(in object: [String: ScanJSONValue], keys: [String]) -> String? {
        for key in keys {
            if let value = object[key]?.stringValue {
                return value
            }
        }

        return nil
    }

    private static func resolveSkinObjects(from payload: ScanPayload) -> [[String: ScanJSONValue]] {
        let raw = payload.raw
        let jsonData = raw["json_data"]?.objectValue
            ?? raw["jsonData"]?.objectValue
            ?? raw

        let candidates = [
            jsonData["skin"]?.objectValue,
            jsonData["SkinAttributes"]?.objectValue,
            raw["skin"]?.objectValue,
            raw["SkinAttributes"]?.objectValue,
            payload.frontProfile["skin"]?.objectValue
        ]

        return candidates.compactMap { object in
            guard let object, !object.isEmpty else {
                return nil
            }

            return object
        }
    }
}

private extension SkinLabsScanMapper {
    static func metricModel(
        for metric: SkinLabsMetricKind,
        source: SkinLabsScanSource,
        overallScore: Int
    ) -> SkinLabsMappedMetric {
        let rawScore = source.score(
            for: metric,
            fallback: metric == .overallSkin ? Double(overallScore) : nil
        )
        let usesFallback = rawScore == nil
        let score = formattedScore(rawScore ?? metric.fallbackScore)
        let label = severityLabel(for: score)
        let detail = source.detail(for: metric, score: score, usesFallback: usesFallback)

        return SkinLabsMappedMetric(
            metric: SkinLabsMetric(
                title: metric.title,
                score: score,
                state: label,
                detail: detail,
                symbol: metric.symbol,
                accent: metric.accent
            ),
            usesFallback: usesFallback
        )
    }

    static func comparison(from metrics: [SkinLabsMappedMetric]) -> SkinLabsComparison {
        let weakest = metrics
            .map(\.metric)
            .filter { $0.title != SkinLabsMetricKind.overallSkin.title }
            .min { $0.score < $1.score }
        let focus = weakest?.title.lowercased() ?? "skin"

        return SkinLabsComparison(
            beforeTitle: "Original",
            beforeDetail: "Saved scan highlights \(focus) as the next skin-quality lever.",
            afterTitle: "Enhanced preview",
            afterDetail: "Preview balances tone, softens visible stress, and lifts perceived hydration."
        )
    }

    static func recommendationGroups(
        metrics: [SkinLabsMetric],
        skinFeatures: [String],
        acneLevel: String?
    ) -> [SkinLabsRecommendationGroup] {
        let skincareItems = priorityRecommendations(
            metrics: metrics,
            skinFeatures: skinFeatures,
            acneLevel: acneLevel
        )

        return [
            SkinLabsRecommendationGroup(
                title: "Skincare",
                symbol: "cross.case.fill",
                accent: .mint,
                items: skincareItems
            ),
            SkinLabsRecommendationGroup(
                title: "Grooming",
                symbol: "mustache.fill",
                accent: .sky,
                items: [
                    "Use a fresh blade or guarded trimmer on irritation-prone areas.",
                    "Apply fragrance-free balm after shaving.",
                    "Keep hair products away from forehead and temples."
                ]
            ),
            SkinLabsRecommendationGroup(
                title: "Diet & lifestyle",
                symbol: "leaf.fill",
                accent: .mint,
                items: [
                    "Prioritize steady hydration, especially on training days.",
                    "Keep high-glycemic snacks lower during breakout windows.",
                    "Sleep target: 7.5+ hours for eye area and barrier recovery."
                ]
            ),
            SkinLabsRecommendationGroup(
                title: "Cosmetic options",
                symbol: "wand.and.stars",
                accent: .dawn,
                items: [
                    "Optional LED red light for redness support.",
                    "Consider a licensed consultation for persistent texture or pigmentation.",
                    "Escalate painful, severe, or changing skin concerns to a qualified clinician."
                ]
            )
        ]
    }

    static func priorityRecommendations(
        metrics: [SkinLabsMetric],
        skinFeatures: [String],
        acneLevel: String?
    ) -> [String] {
        let lowestMetrics = metrics
            .filter { $0.title != SkinLabsMetricKind.overallSkin.title }
            .sorted { $0.score < $1.score }
            .prefix(3)

        let mapped = lowestMetrics.flatMap { metric -> [String] in
            guard let kind = SkinLabsMetricKind.allCases.first(where: { $0.title == metric.title }) else {
                return []
            }

            return recommendations(
                for: kind,
                score: metric.score,
                skinFeatures: skinFeatures,
                acneLevel: acneLevel
            )
        }

        let fallback = [
            "AM: gentle cleanse, moisturiser, SPF 50.",
            "PM: one targeted active, then barrier moisturiser.",
            "Keep actives low-frequency when redness or dryness appears."
        ]

        let unique = uniqueStrings(mapped)
        return Array((unique.isEmpty ? fallback : unique).prefix(4))
    }

    static func uniqueStrings(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []

        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                continue
            }

            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }

        return result
    }
}

private extension String {
    var normalizedSkinLabsKey: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .lowercased()
    }
}
