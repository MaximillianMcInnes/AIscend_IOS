//
//  FacialScoringPresentation.swift
//  AIscend
//

import Foundation

enum ScoringBand: String, CaseIterable, Hashable, Sendable {
    case exceptional = "Exceptional"
    case strong = "Strong"
    case moderate = "Moderate"
    case developing = "Developing"
    case low = "Low"

    static func band(for score: Double) -> ScoringBand {
        switch score {
        case 85...: .exceptional
        case 70...: .strong
        case 55...: .moderate
        case 40...: .developing
        default: .low
        }
    }

    var accessibilityDescription: String {
        "Qualitative score band: \(rawValue)"
    }
}

struct LandmarkScoreMetric: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let score: Double
    let explanation: String

    var band: ScoringBand { ScoringBand.band(for: score) }
}

struct DimorphismMetric: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let score: Double

    var formattedScore: String { ScanResultValueFormatter.score(score) }
}

struct HarmonySummaryItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let value: String
    let accessibilityExplanation: String
}

enum RatioDisplayCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case eyesBrows
    case jawLowerFace
    case facialProportions
    case noseMidface
    case lipsMouth
    case faceWidthStructure
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eyesBrows: "Eyes & Brows"
        case .jawLowerFace: "Jaw & Lower Face"
        case .facialProportions: "Facial Proportions"
        case .noseMidface: "Nose & Midface"
        case .lipsMouth: "Lips & Mouth"
        case .faceWidthStructure: "Face Width & Structure"
        case .other: "Other"
        }
    }

    static func category(for metricID: String) -> RatioDisplayCategory {
        let key = metricID.lowercased()
        if containsAny(key, ["eye", "brow", "canthal", "intercanthal", "palpebral"]) {
            return .eyesBrows
        }
        if containsAny(key, ["lip", "mouth", "cupid", "philtrum"]) {
            return .lipsMouth
        }
        if containsAny(key, ["nose", "nasal", "midface", "alar", "cheekbone"]) {
            return .noseMidface
        }
        if containsAny(key, ["fwhr", "face_width", "width_height", "bitemporal", "bizygomatic"]) {
            return .faceWidthStructure
        }
        if containsAny(key, ["jaw", "chin", "gonial", "bigonial", "lower_third"]) {
            return .jawLowerFace
        }
        if containsAny(key, ["facial_thirds", "face_length", "proportion", "deviation", "ratio"]) {
            return .facialProportions
        }
        return .other
    }

    private static func containsAny(_ value: String, _ terms: [String]) -> Bool {
        terms.contains(where: value.contains)
    }
}

enum RatioSortOption: String, CaseIterable, Identifiable, Hashable, Sendable {
    case rank
    case points

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum RatioSectionKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case strongest
    case middle
    case opportunities
    case unsupported

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strongest: "Strongest Ratios"
        case .middle: "Neutral & Middle Ratios"
        case .opportunities: "Improvement Opportunities"
        case .unsupported: "Unsupported Measurements"
        }
    }

    var explanation: String {
        switch self {
        case .strongest:
            "Positive contributors to the computed landmark score."
        case .middle:
            "Supported measurements with a neutral or unweighted contribution."
        case .opportunities:
            "Measurements with a negative points contribution. Negative points describe the scoring calculation, not personal worth."
        case .unsupported:
            "Measurements the available scan geometry could not calculate reliably."
        }
    }
}

struct RatioRankingDisplay: Identifiable, Hashable, Sendable {
    let ranking: RatioRanking
    let category: RatioDisplayCategory

    var id: String { ranking.id }

    var section: RatioSectionKind {
        guard ranking.supported else { return .unsupported }
        guard let points = ranking.points else { return .middle }
        if points > 0 { return .strongest }
        if points < 0 { return .opportunities }
        return .middle
    }

    var explanation: String {
        if let interpretation = ranking.interpretation, !interpretation.isEmpty {
            return interpretation
        }
        guard ranking.supported else {
            return ranking.unsupportedReason ?? "This measurement was not supported by the available landmarks."
        }
        guard let points = ranking.points else {
            return "This supported measurement is available without a points contribution."
        }
        if points < 0 {
            return "This measurement reduced the composite score by \(ScanResultValueFormatter.raw(abs(points))) points. It is a computational contribution, not a personal judgment."
        }
        if points > 0 {
            return "This measurement added \(ScanResultValueFormatter.raw(points)) points to the composite landmark score."
        }
        return "This measurement had a neutral contribution to the composite landmark score."
    }
}

struct RawRatioDisplay: Identifiable, Hashable, Sendable {
    let ratio: FacialRatio
    let category: RatioDisplayCategory

    var id: String { ratio.id }
}

struct FacialScoringPresentation: Hashable, Sendable {
    let overallScore: Double?
    let coreScores: [LandmarkScoreMetric]
    let dimorphismMetrics: [DimorphismMetric]
    let harmonySummary: [HarmonySummaryItem]
    let ratioRankings: [RatioRankingDisplay]
    let unrankedRawRatios: [RawRatioDisplay]

    init(result: ScanResult?) {
        guard let result else {
            overallScore = nil
            coreScores = []
            dimorphismMetrics = []
            harmonySummary = []
            ratioRankings = []
            unrankedRawRatios = []
            return
        }

        overallScore = result.landmarkScores.overall
        coreScores = Self.scoreDefinitions.compactMap { definition in
            guard let score = definition.value(result.landmarkScores) else { return nil }
            return LandmarkScoreMetric(
                id: definition.id,
                title: definition.title,
                score: score,
                explanation: definition.explanation
            )
        }

        dimorphismMetrics = result.dimorphismSubscores.metrics.compactMap { metric in
            guard let score = metric.value?.numberValue else { return nil }
            return DimorphismMetric(id: metric.id, title: metric.displayName, score: score)
        }

        harmonySummary = Self.makeHarmonySummary(result.harmonyMetadata)
        ratioRankings = result.ratioRankings.map {
            RatioRankingDisplay(ranking: $0, category: .category(for: $0.id))
        }

        let rankedIDs = Set(result.ratioRankings.map { Self.canonicalMetricID($0.id) })
        var seenRawIDs = Set<String>()
        unrankedRawRatios = result.facialRatios.compactMap { ratio in
            let identity = Self.canonicalMetricID(ratio.id)
            guard !rankedIDs.contains(identity), seenRawIDs.insert(identity).inserted else { return nil }
            return RawRatioDisplay(ratio: ratio, category: .category(for: ratio.id))
        }
    }

    var topPositiveContributors: [RatioRankingDisplay] {
        Array(
            ratioRankings
                .filter { $0.ranking.supported && ($0.ranking.points ?? 0) > 0 }
                .sorted(by: Self.pointsDescending)
                .prefix(3)
        )
    }

    var weakestContributors: [RatioRankingDisplay] {
        Array(
            ratioRankings
                .filter { $0.ranking.supported && $0.ranking.points != nil }
                .sorted(by: Self.pointsAscending)
                .prefix(3)
        )
    }

    func ratios(
        in section: RatioSectionKind,
        category: RatioDisplayCategory?,
        searchText: String,
        sort: RatioSortOption
    ) -> [RatioRankingDisplay] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = ratioRankings.filter { item in
            guard item.section == section else { return false }
            guard category == nil || item.category == category else { return false }
            guard !query.isEmpty else { return true }
            return item.ranking.displayName.lowercased().contains(query)
                || item.ranking.id.lowercased().contains(query)
                || item.category.title.lowercased().contains(query)
        }
        return filtered.sorted { lhs, rhs in
            switch sort {
            case .rank:
                let left = lhs.ranking.rank ?? Int.max
                let right = rhs.ranking.rank ?? Int.max
                return left == right ? lhs.ranking.displayName < rhs.ranking.displayName : left < right
            case .points:
                let left = lhs.ranking.points ?? -Double.greatestFiniteMagnitude
                let right = rhs.ranking.points ?? -Double.greatestFiniteMagnitude
                return left == right ? lhs.ranking.displayName < rhs.ranking.displayName : left > right
            }
        }
    }

    private static let scoreDefinitions: [ScoreDefinition] = [
        ScoreDefinition(
            id: "angularity",
            title: "Angularity",
            explanation: "Measures directional definition in landmark angles and structural transitions.",
            value: { $0.angularity }
        ),
        ScoreDefinition(
            id: "dimorphism",
            title: "Dimorphism",
            explanation: "Combines landmark patterns associated with the selected comparison profile.",
            value: { $0.dimorphism }
        ),
        ScoreDefinition(
            id: "harmony",
            title: "Harmony",
            explanation: "Measures how consistently the calculated proportions contribute together.",
            value: { $0.harmony }
        ),
        ScoreDefinition(
            id: "symmetry",
            title: "Symmetry",
            explanation: "Measures left-to-right agreement across corresponding facial landmarks.",
            value: { $0.symmetry }
        )
    ]

    private static func makeHarmonySummary(_ metadata: HarmonyMetadata) -> [HarmonySummaryItem] {
        var items: [HarmonySummaryItem] = []
        if let value = metadata.totalPoints {
            items.append(.init(id: "total", title: "Total contribution", value: points(value), accessibilityExplanation: "Total points contributed by ranked ratios"))
        }
        if let value = metadata.minPoints {
            items.append(.init(id: "minimum", title: "Scoring floor", value: points(value), accessibilityExplanation: "Minimum possible points in this scoring profile"))
        }
        if let value = metadata.maxPoints {
            items.append(.init(id: "maximum", title: "Scoring ceiling", value: points(value), accessibilityExplanation: "Maximum possible points in this scoring profile"))
        }
        if let value = metadata.rankedRatioCount {
            items.append(.init(id: "count", title: "Ratios evaluated", value: "\(value)", accessibilityExplanation: "Number of ranked ratios evaluated"))
        }
        if let value = metadata.geometryVersion, !value.isEmpty {
            items.append(.init(id: "geometry", title: "Geometry method", value: value, accessibilityExplanation: "Geometry calculation version \(value)"))
        }
        if let value = metadata.genderProfile, !value.isEmpty {
            let readable = ScanDisplayNameFormatter.displayName(for: value)
            items.append(.init(id: "profile", title: "Comparison profile", value: readable, accessibilityExplanation: "Comparison profile \(readable)"))
        }
        return items
    }

    private static func points(_ value: Double) -> String {
        let prefix = value > 0 ? "+" : ""
        return "\(prefix)\(ScanResultValueFormatter.raw(value)) pts"
    }

    private static func canonicalMetricID(_ id: String) -> String {
        let leaf = id.split(separator: ".").last.map(String.init) ?? id
        return String(leaf.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func pointsDescending(_ lhs: RatioRankingDisplay, _ rhs: RatioRankingDisplay) -> Bool {
        let left = lhs.ranking.points ?? -Double.greatestFiniteMagnitude
        let right = rhs.ranking.points ?? -Double.greatestFiniteMagnitude
        return left == right ? (lhs.ranking.rank ?? Int.max) < (rhs.ranking.rank ?? Int.max) : left > right
    }

    private static func pointsAscending(_ lhs: RatioRankingDisplay, _ rhs: RatioRankingDisplay) -> Bool {
        let left = lhs.ranking.points ?? Double.greatestFiniteMagnitude
        let right = rhs.ranking.points ?? Double.greatestFiniteMagnitude
        return left == right ? (lhs.ranking.rank ?? Int.max) > (rhs.ranking.rank ?? Int.max) : left < right
    }
}

private struct ScoreDefinition: Sendable {
    let id: String
    let title: String
    let explanation: String
    let value: @Sendable (LandmarkCategoryScores) -> Double?
}
