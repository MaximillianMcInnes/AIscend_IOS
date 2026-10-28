//
//  RatioBattleModels.swift
//  AIscend
//

import Foundation

enum RatioWinner: String, Codable, Equatable, Sendable {
    case personA
    case personB
    case tie
    case inconclusive
    case unsupported
}

enum RatioComparisonStrategy: String, Codable, Equatable, Sendable {
    case higherPointsWins
    case lowerDistanceFromIdealWins
    case higherValueWins
    case lowerValueWins
    case backendDeclaredWinner
    case notComparable
}

enum RatioScoringDirection: String, Codable, Equatable, Sendable {
    case backendPoints
    case closestToIdeal
    case higherIsBetter
    case lowerIsBetter
    case backendDeclared
    case unknown
}

enum RatioScoringMethod: String, Codable, Equatable, Sendable {
    case backendPoints
    case idealTarget
    case idealRange
    case explicitHigherValue
    case explicitLowerValue
    case backendDeclaredWinner
    case excluded
}

enum RatioScoringConfidence: String, Codable, Equatable, Sendable {
    case high
    case medium
    case low
    case none
}

enum RatioMarginStrength: String, Codable, Equatable, Sendable {
    case negligible
    case narrow
    case clear
    case dominant
}

enum RatioMetricWeight: Double, Codable, Equatable, Sendable {
    case lowImportance = 0.75
    case standard = 1.0
    case highImportance = 1.25
}

enum RatioOverallScoringMethod: String, Codable, Equatable, Sendable {
    case weightedRatioWins
    case totalBackendPoints
    case clearOrDominantWins
    case landmarkOverallScore
    case finalTie
    case noComparableRatios
}

enum RatioCategoryScoringMethod: String, Codable, Equatable, Sendable {
    case weightedRatioWins
    case totalBackendPoints
    case finalTie
    case noComparableRatios
}

enum RatioCategory: String, Codable, CaseIterable, Identifiable, Equatable, Sendable {
    case eyesAndBrows = "Eyes & Brows"
    case jawAndLowerFace = "Jaw & Lower Face"
    case facialStructure = "Facial Structure"
    case midfaceAndNose = "Midface & Nose"
    case lipsAndMouth = "Lips & Mouth"
    case facialProportions = "Facial Proportions"
    case sideProfile = "Side Profile"
    case symmetry = "Symmetry"
    case unsupported = "Unsupported"

    var id: String { rawValue }
}

enum RatioMeasurementSource: String, Codable, Equatable, Sendable {
    case dataRatioRankings
    case landmarkRatioRankings
    case dataRatios
    case rootRatios
    case legacyMetricGroups
    case missing
}

struct RatioIdealReference: Codable, Equatable, Sendable {
    let target: Double?
    let lowerBound: Double?
    let upperBound: Double?
    let compareInsideRangeByMidpoint: Bool
    let sourceDescription: String?

    init?(
        target: Double? = nil,
        lowerBound: Double? = nil,
        upperBound: Double? = nil,
        compareInsideRangeByMidpoint: Bool = false,
        sourceDescription: String? = nil
    ) {
        let finiteTarget = target.flatMap { $0.isFinite ? $0 : nil }
        let finiteLower = lowerBound.flatMap { $0.isFinite ? $0 : nil }
        let finiteUpper = upperBound.flatMap { $0.isFinite ? $0 : nil }

        if finiteTarget == nil {
            guard let finiteLower, let finiteUpper, finiteLower <= finiteUpper else { return nil }
        }

        self.target = finiteTarget
        self.lowerBound = finiteTarget == nil ? finiteLower : nil
        self.upperBound = finiteTarget == nil ? finiteUpper : nil
        self.compareInsideRangeByMidpoint = compareInsideRangeByMidpoint
        self.sourceDescription = sourceDescription
    }

    var midpoint: Double? {
        guard let lowerBound, let upperBound else { return target }
        return (lowerBound + upperBound) / 2
    }

    var isRange: Bool { lowerBound != nil && upperBound != nil }
}

struct RatioMeasurement: Codable, Equatable, Sendable {
    let value: Double?
    let unit: String?
    let points: Double?
    let rank: Int?
    let supported: Bool
    let unsupportedReason: String?
    let details: [String: MogBattleJSONValue]
    let source: RatioMeasurementSource
    let wasReturned: Bool

    static func missing(reason: String = "Measurement not returned for this participant.") -> RatioMeasurement {
        RatioMeasurement(
            value: nil,
            unit: nil,
            points: nil,
            rank: nil,
            supported: false,
            unsupportedReason: reason,
            details: [:],
            source: .missing,
            wasReturned: false
        )
    }
}

struct RatioCompetitor: Identifiable, Codable, Equatable, Sendable {
    enum Slot: String, Codable, Equatable, Sendable {
        case personA
        case personB
    }

    let id: String
    let slot: Slot
    let displayName: String
    let genderProfile: String?
    let measurements: [RatioCompetitorMeasurement]
}

struct RatioCompetitorMeasurement: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let backendMetricKey: String
    let displayName: String
    let category: RatioCategory
    let displayOrder: Int
    let measurement: RatioMeasurement
}

struct RatioMetricConfiguration: Codable, Equatable, Sendable {
    let metricID: String
    let category: RatioCategory
    let strategy: RatioComparisonStrategy
    let idealReference: RatioIdealReference?
    let weight: RatioMetricWeight
    let countsTowardTotal: Bool

    init(
        metricID: String,
        category: RatioCategory,
        strategy: RatioComparisonStrategy = .notComparable,
        idealReference: RatioIdealReference? = nil,
        weight: RatioMetricWeight = .standard,
        countsTowardTotal: Bool = true
    ) {
        self.metricID = RatioMetricRegistry.stableID(for: metricID)
        self.category = category
        self.strategy = strategy
        self.idealReference = idealReference
        self.weight = weight
        self.countsTowardTotal = countsTowardTotal
    }
}

struct RatioScoringResult: Codable, Equatable, Sendable {
    let winner: RatioWinner
    let methodUsed: RatioScoringMethod
    let strategy: RatioComparisonStrategy
    let personAScore: Double?
    let personBScore: Double?
    let rawMargin: Double?
    let normalizedMargin: Double?
    let marginStrength: RatioMarginStrength?
    let confidence: RatioScoringConfidence
    let countsTowardTotal: Bool
    let userFacingExplanation: String
    let debugExplanation: String
    let exclusionReason: String?
}

struct RatioOutcome: Codable, Equatable, Sendable {
    let scoringResult: RatioScoringResult
    let backendConfidence: Double?

    var winner: RatioWinner { scoringResult.winner }
    var strategy: RatioComparisonStrategy { scoringResult.strategy }
    var margin: Double? { scoringResult.rawMargin }
    var confidence: Double? { backendConfidence }
    var explanation: String { scoringResult.userFacingExplanation }
    var countsTowardTotal: Bool { scoringResult.countsTowardTotal }
}

struct RatioComparison: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let backendMetricKey: String
    let displayName: String
    let shortExplanation: String
    let category: RatioCategory
    let personA: RatioMeasurement
    let personB: RatioMeasurement
    let unit: String?
    let scoringDirection: RatioScoringDirection
    let idealReference: RatioIdealReference?
    let metricConfiguration: RatioMetricConfiguration
    let outcome: RatioOutcome
    let displayOrder: Int

    var personAPoints: Double? { personA.points }
    var personBPoints: Double? { personB.points }
    var personARank: Int? { personA.rank }
    var personBRank: Int? { personB.rank }
    var personASupported: Bool { personA.supported }
    var personBSupported: Bool { personB.supported }
    var personAUnsupportedReason: String? { personA.unsupportedReason }
    var personBUnsupportedReason: String? { personB.unsupportedReason }
    var personADetails: [String: MogBattleJSONValue] { personA.details }
    var personBDetails: [String: MogBattleJSONValue] { personB.details }
    var winner: RatioWinner { outcome.winner }
    var margin: Double? { outcome.margin }
    var confidence: Double? { outcome.confidence }
    var explanation: String { outcome.explanation }
    var countsTowardTotal: Bool { outcome.countsTowardTotal }
    var scoringMethod: RatioScoringMethod { outcome.scoringResult.methodUsed }
    var personAScoringValue: Double? { outcome.scoringResult.personAScore }
    var personBScoringValue: Double? { outcome.scoringResult.personBScore }
    var normalizedMargin: Double? { outcome.scoringResult.normalizedMargin }
    var marginStrength: RatioMarginStrength? { outcome.scoringResult.marginStrength }
    var scoringConfidence: RatioScoringConfidence { outcome.scoringResult.confidence }
    var debugExplanation: String { outcome.scoringResult.debugExplanation }
    var metricWeight: RatioMetricWeight { metricConfiguration.weight }
}

struct CategoryBattleScore: Identifiable, Codable, Equatable, Sendable {
    var id: String { category.id }
    let category: RatioCategory
    let personAWins: Int
    let personBWins: Int
    let ties: Int
    let excluded: Int
    let personAWeightedScore: Double
    let personBWeightedScore: Double
    let personATotalBackendPoints: Double?
    let personBTotalBackendPoints: Double?
    let winner: RatioWinner
    let method: RatioCategoryScoringMethod
    let strongestPersonAMetricID: String?
    let strongestPersonBMetricID: String?
    let closestMetricID: String?
    let completedMetricIDs: [String]
}

typealias RatioCategoryScore = CategoryBattleScore

struct RatioComparisonSummary: Codable, Equatable, Sendable {
    let personATotalPoints: Double?
    let personBTotalPoints: Double?
    let personAWins: Int
    let personBWins: Int
    let ties: Int
    let inconclusive: Int
    let unsupported: Int
    let countedComparisons: Int
    let totalComparisons: Int
    let personALosses: Int
    let personBLosses: Int
    let totalExcluded: Int
    let personAUnweightedWinScore: Double
    let personBUnweightedWinScore: Double
    let personAWeightedWinScore: Double
    let personBWeightedWinScore: Double
    let personAClearOrDominantWins: Int
    let personBClearOrDominantWins: Int
    let personACategoryWins: Int
    let personBCategoryWins: Int
    let tiedCategories: Int
    let categoryScores: [CategoryBattleScore]
    let personALandmarkOverall: Double?
    let personBLandmarkOverall: Double?
    let overallWinner: RatioWinner
    let overallMethod: RatioOverallScoringMethod
    let overallExplanation: String
    let overallDebugExplanation: String

    var totalWins: Int { personAWins + personBWins }
    var totalLosses: Int { personALosses + personBLosses }
    var totalTies: Int { ties }
}

struct RatioBattleAttributeScores: Codable, Equatable, Sendable {
    let overall: Double?
    let dimorphism: Double?
    let symmetry: Double?
    let angularity: Double?
    let harmony: Double?

    init(scores: BattleScoresDTO?) {
        overall = scores?.overall
        dimorphism = scores?.dimorphism
        symmetry = scores?.symmetry
        angularity = scores?.angularity
        harmony = scores?.harmony
    }

    /// Both faces pinned to the same end of the 0–100 scale (0/0, 100/100)
    /// means the category did not separate them. In practice that is the
    /// backend failing to score it (e.g. dimorphism without a gender profile),
    /// so it is shown as unavailable rather than as a real result.
    static func isSaturatedPair(_ first: Double?, _ second: Double?) -> Bool {
        guard let first, let second else { return false }
        return (first <= 0 && second <= 0) || (first >= 100 && second >= 100)
    }
}

struct RatioBattleResult: Codable, Equatable, Sendable {
    let personA: RatioCompetitor
    let personB: RatioCompetitor
    let comparisons: [RatioComparison]
    let summary: RatioComparisonSummary
    let confidence: Double?
    let personAAttributeScores: RatioBattleAttributeScores?
    let personBAttributeScores: RatioBattleAttributeScores?

    init(
        personA: RatioCompetitor,
        personB: RatioCompetitor,
        comparisons: [RatioComparison],
        summary: RatioComparisonSummary,
        confidence: Double?,
        personAAttributeScores: RatioBattleAttributeScores? = nil,
        personBAttributeScores: RatioBattleAttributeScores? = nil
    ) {
        self.personA = personA
        self.personB = personB
        self.comparisons = comparisons
        self.summary = summary
        self.confidence = confidence
        self.personAAttributeScores = personAAttributeScores
        self.personBAttributeScores = personBAttributeScores
    }
}

struct RatioComparisonTolerances: Equatable, Sendable {
    var points: Double
    var ratios: Double
    var percentages: Double
    var degrees: Double
    var normalizedValues: Double

    static let `default` = RatioComparisonTolerances(
        points: 0.01,
        ratios: 0.001,
        percentages: 0.05,
        degrees: 0.05,
        normalizedValues: 0.001
    )

    func valueTolerance(for unit: String?) -> Double {
        switch RatioScoringUnit.normalize(unit) {
        case .percentagePoints: percentages
        case .degrees: degrees
        case .normalizedValue: normalizedValues
        case .ratio: ratios
        case .unspecified: normalizedValues
        case .none: normalizedValues
        }
    }
}

struct RatioParticipantPayloadDTO: Decodable, Equatable {
    let ratioRankings: [String: MogBattleJSONValue]?
    let ratios: [String: MogBattleJSONValue]?

    enum CodingKeys: String, CodingKey {
        case ratioRankings = "ratio_rankings"
        case ratioRankingsCamel = "ratioRankings"
        case ratios
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ratioRankings = (try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .ratioRankings))
            ?? (try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .ratioRankingsCamel))
        ratios = try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .ratios)
    }
}

struct RatioLandmarkRatingsDTO: Decodable, Equatable {
    let ratioRankings: [String: MogBattleJSONValue]?
    let overall: Double?

    enum CodingKeys: String, CodingKey {
        case ratioRankings = "ratio_rankings"
        case ratioRankingsCamel = "ratioRankings"
        case overall
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ratioRankings = (try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .ratioRankings))
            ?? (try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .ratioRankingsCamel))
        overall = (try? container.decodeIfPresent(Double.self, forKey: .overall))
            ?? (try? container.decodeIfPresent(Int.self, forKey: .overall).map(Double.init))
            ?? (try? container.decodeIfPresent(String.self, forKey: .overall).flatMap(Double.init))
    }
}

enum RatioBattleResultNormalizer {
    static func normalize(
        personA: BattleParticipantDTO?,
        personB: BattleParticipantDTO?,
        confidence: Double?,
        fallbackGenderProfiles: (String?, String?) = (nil, nil),
        tolerances: RatioComparisonTolerances = .default
    ) -> RatioBattleResult? {
        let sourceA = canonicalMeasurements(from: personA)
        let sourceB = canonicalMeasurements(from: personB)
        guard !sourceA.metrics.isEmpty || !sourceB.metrics.isEmpty else { return nil }

        let keys: Set<String> = Set(sourceA.metrics.keys).union(sourceB.metrics.keys)
        let genderProfileA = normalizedGenderProfile(personA?.genderProfile)
            ?? normalizedGenderProfile(fallbackGenderProfiles.0)
        let genderProfileB = normalizedGenderProfile(personB?.genderProfile)
            ?? normalizedGenderProfile(fallbackGenderProfiles.1)
        // One reference band per comparison: mixed or unknown pairs use the averaged band.
        let genderProfile = genderProfileA == genderProfileB ? genderProfileA : nil
        let unsortedComparisons: [RatioComparison] = keys.map { id -> RatioComparison in
            makeComparison(
                id: id,
                personA: sourceA.metrics[id],
                personB: sourceB.metrics[id],
                rootConfidence: confidence,
                genderProfile: genderProfile,
                tolerances: tolerances
            )
        }
        let comparisons = unsortedComparisons.sorted { first, second in
            if first.displayOrder == second.displayOrder {
                return first.displayName.localizedCaseInsensitiveCompare(second.displayName) == .orderedAscending
            }
            return first.displayOrder < second.displayOrder
        }

        let competitorA = makeCompetitor(
            slot: .personA,
            displayName: "Person A",
            genderProfile: genderProfileA,
            source: sourceA
        )
        let competitorB = makeCompetitor(
            slot: .personB,
            displayName: "Person B",
            genderProfile: genderProfileB,
            source: sourceB
        )

        return RatioBattleResult(
            personA: competitorA,
            personB: competitorB,
            comparisons: comparisons,
            summary: RatioBattleScoringEngine(tolerances: tolerances).overallScore(
                comparisons: comparisons,
                personALandmarkOverall: personA?.landmarkRatings?.overall ?? personA?.scores?.overall,
                personBLandmarkOverall: personB?.landmarkRatings?.overall ?? personB?.scores?.overall
            ),
            confidence: confidence,
            personAAttributeScores: RatioBattleAttributeScores(scores: personA?.scores),
            personBAttributeScores: RatioBattleAttributeScores(scores: personB?.scores)
        )
    }
}

private extension RatioBattleResultNormalizer {
    struct CanonicalSource {
        let source: RatioMeasurementSource
        let metrics: [String: BackendRatioMetric]
    }

    struct BackendRatioMetric {
        let stableID: String
        let backendKey: String
        let value: Double?
        let unit: String?
        let points: Double?
        let rank: Int?
        let supported: Bool
        let unsupportedReason: String?
        let details: [String: MogBattleJSONValue]
        let idealReference: RatioIdealReference?
        let declaredStrategy: RatioComparisonStrategy?
        let declaredDirection: RatioScoringDirection?
        let declaredWinner: RatioWinner?
        let confidence: Double?
        let explanation: String?
        let countsTowardTotal: Bool?
        let displayOrder: Int?
        let source: RatioMeasurementSource

        var measurement: RatioMeasurement {
            RatioMeasurement(
                value: supported ? value : nil,
                unit: unit,
                points: supported ? points : nil,
                rank: supported ? rank : nil,
                supported: supported,
                unsupportedReason: unsupportedReason,
                details: details,
                source: source,
                wasReturned: true
            )
        }
    }

    static func canonicalMeasurements(from participant: BattleParticipantDTO?) -> CanonicalSource {
        guard let participant else {
            return CanonicalSource(source: .missing, metrics: [:])
        }

        if let rankings = participant.data?.ratioRankings {
            return CanonicalSource(
                source: .dataRatioRankings,
                metrics: normalizeRankings(rankings, source: .dataRatioRankings)
            )
        }
        if let rankings = participant.landmarkRatings?.ratioRankings {
            return CanonicalSource(
                source: .landmarkRatioRankings,
                metrics: normalizeRankings(rankings, source: .landmarkRatioRankings)
            )
        }
        if let ratios = participant.data?.ratios {
            return CanonicalSource(
                source: .dataRatios,
                metrics: normalizeRawRatios(ratios, source: .dataRatios)
            )
        }
        if let ratios = participant.ratios {
            return CanonicalSource(
                source: .rootRatios,
                metrics: normalizeRawRatios(ratios, source: .rootRatios)
            )
        }

        return CanonicalSource(
            source: .legacyMetricGroups,
            metrics: normalizeLegacyGroups(participant.metricGroups)
        )
    }

    static func normalizeRankings(
        _ rankings: [String: MogBattleJSONValue],
        source: RatioMeasurementSource
    ) -> [String: BackendRatioMetric] {
        rankings.keys.sorted().reduce(into: [:]) { result, key in
            guard case .object(let object) = rankings[key] else {
                RatioBattleDiagnostics.malformedMetric(key: key, expected: "object")
                return
            }
            let metric = rankedMetric(key: key, object: object, source: source)
            insert(metric, into: &result)
        }
    }

    static func normalizeRawRatios(
        _ ratios: [String: MogBattleJSONValue],
        source: RatioMeasurementSource,
        prefix: String = ""
    ) -> [String: BackendRatioMetric] {
        ratios.keys.sorted().reduce(into: [:]) { result, key in
            guard let rawValue = ratios[key] else { return }
            let backendKey = prefix.isEmpty ? key : "\(prefix).\(key)"
            if case .object(let nested) = rawValue {
                for metric in normalizeRawRatios(nested, source: source, prefix: backendKey).values {
                    insert(metric, into: &result)
                }
                return
            }
            guard let value = rawValue.doubleValue, value.isFinite else {
                if rawValue != .null {
                    RatioBattleDiagnostics.typeFailure(path: "ratios.\(backendKey)", expected: "number")
                }
                return
            }
            let id = RatioMetricRegistry.stableID(for: backendKey)
            insert(
                BackendRatioMetric(
                    stableID: id,
                    backendKey: backendKey,
                    value: value,
                    unit: nil,
                    points: nil,
                    rank: nil,
                    supported: true,
                    unsupportedReason: nil,
                    details: [:],
                    idealReference: nil,
                    declaredStrategy: nil,
                    declaredDirection: nil,
                    declaredWinner: nil,
                    confidence: nil,
                    explanation: nil,
                    countsTowardTotal: nil,
                    displayOrder: nil,
                    source: source
                ),
                into: &result
            )
        }
    }

    /// Geometry responses repeat shared measurements across groups (e.g. `fwhr`
    /// in both `dimorphism` and `harmony`, `jaw_frontal_angle` with a different
    /// definition in each). Harmony values are the ones the ideal reference
    /// bands describe, so that group wins any overlap.
    static let legacyGroupPriority = ["harmony", "eyes", "angularity", "dimorphism"]

    static func normalizeLegacyGroups(
        _ groups: [String: [String: BattleMetricDTO]]
    ) -> [String: BackendRatioMetric] {
        let orderedGroupKeys = groups.keys.sorted { first, second in
            let firstRank = legacyGroupPriority.firstIndex(of: RatioMetricRegistry.stableID(for: first)) ?? legacyGroupPriority.count
            let secondRank = legacyGroupPriority.firstIndex(of: RatioMetricRegistry.stableID(for: second)) ?? legacyGroupPriority.count
            return firstRank == secondRank ? first < second : firstRank < secondRank
        }
        return orderedGroupKeys.reduce(into: [:]) { result, groupKey in
            guard let metrics = groups[groupKey] else { return }
            // Symmetry entries are left/right deviation indices, not the
            // same-named proportions in other groups, so they get their own IDs.
            let isSymmetryGroup = RatioMetricRegistry.stableID(for: groupKey) == "symmetry"
            for key in metrics.keys.sorted() {
                guard let value = metrics[key] else { continue }
                let backendKey = isSymmetryGroup ? "symmetry.\(key)" : key
                let id = RatioMetricRegistry.stableID(for: backendKey)
                // Expected cross-group overlap; keep the higher-priority group's value.
                guard result[id] == nil else { continue }
                let supported = value.supported ?? (value.value != nil || value.points != nil)
                // Optional per-metric scoring metadata uses the same keys as `ratio_rankings`.
                let fields = RatioObjectFields(value.rawFields)
                insert(
                    BackendRatioMetric(
                        stableID: id,
                        backendKey: backendKey,
                        value: value.value,
                        unit: value.unit,
                        points: value.points,
                        // Legacy `tier` is deliberately not treated as canonical `rank`.
                        rank: nil,
                        supported: supported,
                        unsupportedReason: fields.string(["reason", "unsupported_reason", "unsupportedReason"]),
                        details: value.details?.objectValue ?? [:],
                        idealReference: idealReference(fields),
                        declaredStrategy: RatioComparisonStrategy.backendValue(
                            fields.string(["comparison_strategy", "comparisonStrategy", "strategy"])
                        ),
                        declaredDirection: RatioScoringDirection.backendValue(
                            fields.string(["scoring_direction", "scoringDirection", "direction"])
                        ),
                        declaredWinner: nil,
                        confidence: nil,
                        explanation: fields.string(["explanation", "interpretation"]),
                        countsTowardTotal: fields.bool(["counts_toward_total", "countsTowardTotal"]),
                        displayOrder: nil,
                        source: .legacyMetricGroups
                    ),
                    into: &result
                )
            }
        }
    }

    static func rankedMetric(
        key: String,
        object: [String: MogBattleJSONValue],
        source: RatioMeasurementSource
    ) -> BackendRatioMetric {
        let fields = RatioObjectFields(object)
        let value = fields.number(["value", "metric_value", "metricValue"])
        let points = fields.number(["points", "score_points", "scorePoints"])
        let explicitSupported = fields.bool(["supported", "is_supported", "isSupported"])
        let supported = explicitSupported ?? (value != nil || points != nil)
        let details = fields.object(["details", "detail"])
        let ideal = idealReference(fields)

        return BackendRatioMetric(
            stableID: RatioMetricRegistry.stableID(for: key),
            backendKey: key,
            value: value,
            unit: fields.string(["unit", "units"]),
            points: points,
            rank: fields.integer(["rank", "ranking"]),
            supported: supported,
            unsupportedReason: fields.string(["reason", "unsupported_reason", "unsupportedReason"]),
            details: details,
            idealReference: ideal,
            declaredStrategy: RatioComparisonStrategy.backendValue(
                fields.string(["comparison_strategy", "comparisonStrategy", "strategy"])
            ),
            declaredDirection: RatioScoringDirection.backendValue(
                fields.string(["scoring_direction", "scoringDirection", "direction"])
            ),
            declaredWinner: RatioWinner.backendValue(
                fields.string(["winner", "declared_winner", "declaredWinner"])
            ),
            confidence: fields.number(["confidence"]),
            explanation: fields.string(["explanation", "interpretation"]),
            countsTowardTotal: fields.bool(["counts_toward_total", "countsTowardTotal"]),
            displayOrder: fields.integer(["display_order", "displayOrder"]),
            source: source
        )
    }

    static func idealReference(_ fields: RatioObjectFields) -> RatioIdealReference? {
        let directTarget = fields.number(["ideal_target", "idealTarget", "target"])
        let directRange = fields.value(["ideal_range", "idealRange", "target_range", "targetRange"])
        let idealObject = fields.object(["ideal"])
        let idealFields = RatioObjectFields(idealObject)
        let target = directTarget ?? idealFields.number(["target", "value"])
        let range = rangeBounds(directRange)
            ?? rangeBounds(idealObject.isEmpty ? nil : .object(idealObject))
        let compareMidpoint = fields.bool([
            "compare_inside_range_by_midpoint",
            "compareInsideRangeByMidpoint",
            "scientifically_compare_inside_range"
        ]) ?? idealFields.bool(["compare_inside_range_by_midpoint", "compareInsideRangeByMidpoint"]) ?? false
        let sourceDescription = fields.string(["ideal_source", "idealSource"])
            ?? idealFields.string(["source", "reference"])

        if let target {
            return RatioIdealReference(
                target: target,
                compareInsideRangeByMidpoint: false,
                sourceDescription: sourceDescription ?? "Backend-provided target"
            )
        }
        if let range {
            return RatioIdealReference(
                lowerBound: range.lower,
                upperBound: range.upper,
                compareInsideRangeByMidpoint: compareMidpoint,
                sourceDescription: sourceDescription ?? "Backend-provided range"
            )
        }
        return nil
    }

    static func rangeBounds(_ value: MogBattleJSONValue?) -> (lower: Double, upper: Double)? {
        switch value {
        case .object(let object):
            let fields = RatioObjectFields(object)
            guard let lower = fields.number(["min", "minimum", "lower", "lower_bound", "lowerBound"]),
                  let upper = fields.number(["max", "maximum", "upper", "upper_bound", "upperBound"]),
                  lower.isFinite, upper.isFinite, lower <= upper else { return nil }
            return (lower, upper)
        case .array(let values):
            guard values.count >= 2,
                  let lower = values[0].doubleValue,
                  let upper = values[1].doubleValue,
                  lower.isFinite, upper.isFinite, lower <= upper else { return nil }
            return (lower, upper)
        default:
            return nil
        }
    }

    static func insert(_ metric: BackendRatioMetric, into result: inout [String: BackendRatioMetric]) {
        if result[metric.stableID] == nil {
            result[metric.stableID] = metric
        } else {
            RatioBattleDiagnostics.duplicateMetric(id: metric.stableID, discardedKey: metric.backendKey)
        }
    }

    static func makeCompetitor(
        slot: RatioCompetitor.Slot,
        displayName: String,
        genderProfile: String?,
        source: CanonicalSource
    ) -> RatioCompetitor {
        let unsortedMeasurements: [RatioCompetitorMeasurement] = source.metrics.values.map { metric -> RatioCompetitorMeasurement in
            RatioCompetitorMeasurement(
                id: metric.stableID,
                backendMetricKey: metric.backendKey,
                displayName: RatioMetricRegistry.displayName(for: metric.stableID),
                category: metric.supported ? RatioMetricRegistry.category(for: metric.stableID) : .unsupported,
                displayOrder: metric.displayOrder ?? RatioMetricRegistry.displayOrder(for: metric.stableID),
                measurement: metric.measurement
            )
        }
        let measurements = unsortedMeasurements.sorted { first, second in
            if first.displayOrder == second.displayOrder {
                return first.displayName.localizedCaseInsensitiveCompare(second.displayName) == .orderedAscending
            }
            return first.displayOrder < second.displayOrder
        }

        return RatioCompetitor(
            id: slot.rawValue,
            slot: slot,
            displayName: displayName,
            genderProfile: genderProfile,
            measurements: measurements
        )
    }

    static func makeComparison(
        id: String,
        personA: BackendRatioMetric?,
        personB: BackendRatioMetric?,
        rootConfidence: Double?,
        genderProfile: String?,
        tolerances: RatioComparisonTolerances
    ) -> RatioComparison {
        let measurementA = personA?.measurement ?? .missing()
        let measurementB = personB?.measurement ?? .missing()
        let backendKey = personA?.backendKey ?? personB?.backendKey ?? id
        let confidence = conservativeConfidence(personA?.confidence, personB?.confidence) ?? rootConfidence
        let backendIdeal = compatibleIdeal(personA?.idealReference, personB?.idealReference)
        let declaredDirection = compatibleValue(personA?.declaredDirection, personB?.declaredDirection)
        // A bare `scoring_direction` is enough to make a metric scorable.
        let declaredStrategy = compatibleValue(personA?.declaredStrategy, personB?.declaredStrategy)
            ?? declaredDirection.flatMap(strategy(forDirection:))
        // Backend-declared rules always win; the built-in rule only fills the
        // gap for geometry responses that return bare values.
        let builtInRule = declaredStrategy == nil && backendIdeal == nil
            ? RatioMetricScoringRules.rule(for: id, genderProfile: genderProfile)
            : nil
        let ideal = backendIdeal ?? builtInRule?.idealReference
        let declaredWinner = compatibleValue(personA?.declaredWinner, personB?.declaredWinner)
        let declaredCounts = compatibleValue(personA?.countsTowardTotal, personB?.countsTowardTotal)
        let unit = preferredUnit(measurementA.unit, measurementB.unit)

        let effectiveStrategy = declaredStrategy
            ?? builtInRule?.strategy
            ?? (ideal == nil ? RatioComparisonStrategy.notComparable : .lowerDistanceFromIdealWins)
        let configuration = RatioMetricConfiguration(
            metricID: id,
            category: RatioMetricRegistry.category(for: id),
            strategy: effectiveStrategy,
            idealReference: ideal,
            weight: .standard,
            countsTowardTotal: declaredCounts ?? true
        )
        let scoringResult = RatioBattleScoringEngine(tolerances: tolerances).score(
            personA: measurementA,
            personB: measurementB,
            configuration: configuration,
            comparisonStrategy: effectiveStrategy,
            backendDeclaredWinner: declaredWinner,
            backendCountsTowardTotal: declaredCounts
        )
        let outcome = RatioOutcome(
            scoringResult: scoringResult,
            backendConfidence: confidence
        )
        let category = outcome.winner == .unsupported
            ? RatioCategory.unsupported
            : RatioMetricRegistry.category(for: id)
        let direction = resolvedDirection(
            declaredDirection: declaredDirection,
            strategy: outcome.strategy
        )

        return RatioComparison(
            id: id,
            backendMetricKey: backendKey,
            displayName: RatioMetricRegistry.displayName(for: id),
            shortExplanation: RatioMetricRegistry.explanation(for: id),
            category: category,
            personA: measurementA,
            personB: measurementB,
            unit: unit,
            scoringDirection: direction,
            idealReference: ideal,
            metricConfiguration: configuration,
            outcome: outcome,
            displayOrder: personA?.displayOrder
                ?? personB?.displayOrder
                ?? RatioMetricRegistry.displayOrder(for: id)
        )
    }

    static func strategy(forDirection direction: RatioScoringDirection) -> RatioComparisonStrategy? {
        switch direction {
        case .higherIsBetter: .higherValueWins
        case .lowerIsBetter: .lowerValueWins
        case .backendPoints, .closestToIdeal, .backendDeclared, .unknown: nil
        }
    }

    static func normalizedGenderProfile(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    static func compatibleIdeal(
        _ first: RatioIdealReference?,
        _ second: RatioIdealReference?
    ) -> RatioIdealReference? {
        switch (first, second) {
        case (let first?, let second?): first == second ? first : nil
        case (let first?, nil): first
        case (nil, let second?): second
        case (nil, nil): nil
        }
    }

    static func compatibleValue<T: Equatable>(_ first: T?, _ second: T?) -> T? {
        switch (first, second) {
        case (let first?, let second?): first == second ? first : nil
        case (let first?, nil): first
        case (nil, let second?): second
        case (nil, nil): nil
        }
    }

    static func conservativeConfidence(_ first: Double?, _ second: Double?) -> Double? {
        switch (first, second) {
        case (let first?, let second?): min(first, second)
        case (let first?, nil): first
        case (nil, let second?): second
        case (nil, nil): nil
        }
    }

    static func preferredUnit(_ first: String?, _ second: String?) -> String? {
        if let first { return first }
        return second
    }

    static func resolvedDirection(
        declaredDirection: RatioScoringDirection?,
        strategy: RatioComparisonStrategy
    ) -> RatioScoringDirection {
        if let declaredDirection { return declaredDirection }
        switch strategy {
        case .higherPointsWins: return RatioScoringDirection.backendPoints
        case .lowerDistanceFromIdealWins: return RatioScoringDirection.closestToIdeal
        case .higherValueWins: return RatioScoringDirection.higherIsBetter
        case .lowerValueWins: return RatioScoringDirection.lowerIsBetter
        case .backendDeclaredWinner: return RatioScoringDirection.backendDeclared
        case .notComparable: return RatioScoringDirection.unknown
        }
    }
}

enum RatioMetricRegistry {
    private static let displayNames: [String: String] = [
        "bigonial_width": "Bigonial Width",
        "bigonial_width_percent": "Bigonial Width Percentage",
        "bitemporal_width": "Bitemporal Width",
        "brow_height_eye_distance": "Brow-to-Eye Distance",
        "cheekbone_projection": "Cheekbone Projection",
        "chin_angle": "Chin Angle",
        "chin_height": "Chin Height",
        "chin_width": "Chin Width",
        "eye_height_width": "Eye Height-to-Width",
        "eyebrow_thickness_tilt": "Eyebrow Thickness Tilt",
        "facial_thirds_lower": "Lower Facial Third",
        "facial_thirds_middle": "Middle Facial Third",
        "facial_thirds_upper": "Upper Facial Third",
        "frontal_gonial_angle": "Frontal Gonial Angle",
        "ipd": "Interpupillary Distance",
        "jaw_taper": "Jaw Taper",
        "mandibular_straightness": "Mandibular Straightness",
        "nose_length": "Nose Length",
        "nose_width": "Nose Width",
        "nose_width_ratio": "Nose Width Ratio",
        "palpebral_fissure_ratio": "Palpebral Fissure Ratio",
        "zygomatic_angle": "Zygomatic Angle",
        "canthal_tilt": "Canthal Tilt",
        "cheekbone_setness": "Cheekbone Setness",
        "chin_to_philtrum_ratio": "Chin-to-Philtrum Ratio",
        "cupids_bow_depth": "Cupid’s Bow Depth",
        "deviation_iaa_to_jfa": "IAA-to-Jaw Angle Deviation",
        "eye_aspect_ratio": "Eye Aspect Ratio",
        "eye_separation_ratio": "Eye Separation Ratio",
        "eyebrow_low_setedness": "Eyebrow Low-Setness",
        "eyebrow_setness": "Eyebrow Setness",
        "eyebrow_tilt": "Eyebrow Tilt",
        "face_length": "Face Length-to-Width",
        "facial_thirds": "Facial Thirds",
        "fwhr": "Facial Width-to-Height Ratio",
        "intercanthal_nasal_width_ratio": "Intercanthal-to-Nasal-Width Ratio",
        "jaw_frontal_angle": "Jaw Frontal Angle",
        "jaw_slope": "Jaw Slope",
        "lower_lip_to_upper_lip_ratio": "Lower-to-Upper Lip Ratio",
        "lower_third_proportion": "Lower-Third Proportion",
        "midface_ratio": "Midface Ratio",
        "mouth_corner_position": "Mouth-Corner Position",
        "mouth_to_nose_width": "Mouth-to-Nose Width",
        "neck_width": "Neck Width",
        "nose_tip_position": "Nose-Tip Position"
    ]

    private static let explanations: [String: String] = [
        "bigonial_width_percent": "Compares jaw-angle width with the selected facial-width reference.",
        "bitemporal_width": "Measures temple width relative to the broader facial frame.",
        "canthal_tilt": "Measures the eye-corner line relative to horizontal.",
        "cheekbone_setness": "Describes cheekbone placement relative to facial height.",
        "chin_to_philtrum_ratio": "Compares chin-region height with philtrum length.",
        "cupids_bow_depth": "Measures the central depth of the upper-lip contour.",
        "deviation_iaa_to_jfa": "Compares the inner alar angle with the jaw frontal angle.",
        "eye_aspect_ratio": "Compares visible eye width with eye height.",
        "eye_separation_ratio": "Measures eye separation relative to facial width.",
        "eyebrow_low_setedness": "Quantifies how closely the brow sits to the eye region.",
        "eyebrow_setness": "Describes the brow’s vertical placement above the eye.",
        "eyebrow_tilt": "Measures the brow line relative to horizontal.",
        "face_length": "Compares facial height with facial width.",
        "facial_thirds": "Compares the upper, middle and lower vertical regions of the face.",
        "fwhr": "Compares bizygomatic width with upper-face height.",
        "intercanthal_nasal_width_ratio": "Compares inner-eye spacing with nose width.",
        "jaw_frontal_angle": "Measures the frontal angle formed by jaw landmarks.",
        "jaw_slope": "Measures the jawline incline relative to horizontal.",
        "lower_lip_to_upper_lip_ratio": "Compares lower-lip height with upper-lip height.",
        "lower_third_proportion": "Measures the lower third as a share of facial height.",
        "midface_ratio": "Measures the midface relative to the selected facial-height reference.",
        "mouth_corner_position": "Measures mouth-corner position relative to the central lip line.",
        "mouth_to_nose_width": "Compares mouth width with alar nose width.",
        "neck_width": "Measures neck width when the required landmarks are available.",
        "nose_tip_position": "Measures nose-tip position within the profile reference."
    ]

    private static let orderedIDs = [
        "canthal_tilt", "eye_aspect_ratio", "eye_separation_ratio", "eyebrow_tilt",
        "eyebrow_setness", "eyebrow_low_setedness", "intercanthal_nasal_width_ratio",
        "jaw_frontal_angle", "jaw_slope", "bigonial_width_percent", "lower_third_proportion",
        "bitemporal_width", "cheekbone_setness", "fwhr", "face_length",
        "midface_ratio", "nose_tip_position", "deviation_iaa_to_jfa", "facial_thirds",
        "cupids_bow_depth", "lower_lip_to_upper_lip_ratio", "mouth_corner_position",
        "mouth_to_nose_width", "chin_to_philtrum_ratio", "neck_width"
    ]

    private static let aliases: [String: String] = [
        "fwh_r": "fwhr",
        "eyebrow_tilt_deg": "eyebrow_tilt",
        "lip_ratio": "lower_lip_to_upper_lip_ratio",
        "cheekbone_setness_percent": "cheekbone_setness",
        "facialconvexityangle": "facial_convexity_angle",
        "facial_convexityangle": "facial_convexity_angle",
        "ramus_faceheight_ratio": "ramus_to_face_height_ratio",
        "eyebrow_low_setness": "eyebrow_low_setedness",
        // Mog Battle geometry (`metric_groups`) naming.
        "chin_to_philtrum": "chin_to_philtrum_ratio",
        "lower_upper_lip_ratio": "lower_lip_to_upper_lip_ratio",
        "width_height": "face_length",
        "mandibular_slope": "jaw_slope"
    ]

    private static let symmetryDisplayNames: [String: String] = [
        "global": "Overall Symmetry",
        "eyes": "Eye Symmetry",
        "eyebrows": "Eyebrow Symmetry",
        "nose": "Nose Symmetry",
        "mouth": "Mouth Symmetry",
        "jaw": "Jaw Symmetry",
        "chin": "Chin Symmetry",
        "gonion": "Jaw-Angle Symmetry",
        "temple": "Temple Symmetry"
    ]

    static func stableID(for backendKey: String) -> String {
        let raw = backendKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.caseInsensitiveCompare("FWHR") == .orderedSame { return "fwhr" }
        let snake = raw
            .replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1_$2", options: .regularExpression)
            .replacingOccurrences(of: "[^A-Za-z0-9]+", with: "_", options: .regularExpression)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let collapsed = snake.replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
        return aliases[collapsed] ?? collapsed
    }

    static func displayName(for id: String) -> String {
        let stable = stableID(for: id)
        if let value = displayNames[stable] { return value }
        if let region = symmetryRegion(of: stable) {
            return symmetryDisplayNames[region] ?? "\(displayName(for: region)) Symmetry"
        }
        return stable.split(separator: "_").map { token in
            let value = String(token)
            if ["iaa", "jfa", "fwhr"].contains(value) { return value.uppercased() }
            return value.prefix(1).uppercased() + value.dropFirst()
        }.joined(separator: " ")
    }

    static func explanation(for id: String) -> String {
        let stable = stableID(for: id)
        if let value = explanations[stable] { return value }
        if symmetryRegion(of: stable) != nil {
            return "Left-to-right deviation for this region. A lower value is more symmetrical."
        }
        return "A backend-provided facial measurement used in the ratio comparison."
    }

    /// `symmetry_eyes` → `eyes`; nil for non-symmetry metrics.
    static func symmetryRegion(of stableID: String) -> String? {
        let prefix = "symmetry_"
        guard stableID.hasPrefix(prefix), stableID.count > prefix.count else { return nil }
        return String(stableID.dropFirst(prefix.count))
    }

    static func category(for id: String) -> RatioCategory {
        let stable = stableID(for: id)
        if symmetryRegion(of: stable) != nil { return .symmetry }
        return switch stable {
        case "canthal_tilt", "eye_aspect_ratio", "eye_separation_ratio", "eyebrow_low_setedness",
             "eyebrow_setness", "eyebrow_tilt", "intercanthal_nasal_width_ratio",
             "palpebral_fissure_ratio", "eye_height_width", "brow_height_eye_distance",
             "eyebrow_thickness_tilt", "ipd":
            .eyesAndBrows
        case "bigonial_width", "bigonial_width_percent", "jaw_frontal_angle", "jaw_slope",
             "chin_angle", "chin_height", "chin_width", "frontal_gonial_angle", "jaw_taper",
             "mandibular_straightness":
            .jawAndLowerFace
        case "bitemporal_width", "cheekbone_setness", "fwhr", "cheekbone_projection", "zygomatic_angle":
            .facialStructure
        case "midface_ratio", "nose_length", "nose_width", "nose_width_ratio":
            .midfaceAndNose
        case "chin_to_philtrum_ratio", "cupids_bow_depth", "lower_lip_to_upper_lip_ratio",
             "mouth_corner_position", "mouth_to_nose_width":
            .lipsAndMouth
        case "deviation_iaa_to_jfa", "face_length", "facial_thirds", "lower_third_proportion",
             "facial_thirds_upper", "facial_thirds_middle", "facial_thirds_lower":
            .facialProportions
        case "nose_tip_position":
            .sideProfile
        case "neck_width":
            .unsupported
        default:
            .facialStructure
        }
    }

    static func displayOrder(for id: String) -> Int {
        orderedIDs.firstIndex(of: stableID(for: id)) ?? 10_000
    }
}

/// Built-in comparison rules for metrics the backend returns as bare values
/// (the Mog Battle geometry response carries no points, ideals or directions).
/// Backend-declared strategies and ideals always take precedence.
enum RatioMetricScoringRules {
    struct Rule {
        let strategy: RatioComparisonStrategy
        let idealReference: RatioIdealReference?
    }

    /// Metrics whose geometry value is on the same scale as the harmony
    /// reference band. `midface_ratio` is deliberately absent: the geometry
    /// value (~0.52) uses a different definition from the 0.93–1.05 band.
    private static let idealReferenceMetricIDs: Set<String> = [
        "bigonial_width", "bitemporal_width", "canthal_tilt", "chin_to_philtrum_ratio",
        "cupids_bow_depth", "deviation_iaa_to_jfa", "eye_aspect_ratio", "eye_separation_ratio",
        "eyebrow_low_setedness", "eyebrow_tilt", "face_length", "facial_thirds_lower",
        "facial_thirds_middle", "facial_thirds_upper", "fwhr", "intercanthal_nasal_width_ratio",
        "jaw_frontal_angle", "jaw_slope", "lower_lip_to_upper_lip_ratio", "lower_third_proportion",
        "mouth_corner_position", "mouth_to_nose_width", "nose_tip_position"
    ]

    static func rule(for id: String, genderProfile: String?) -> Rule? {
        let stable = RatioMetricRegistry.stableID(for: id)

        if RatioMetricRegistry.symmetryRegion(of: stable) != nil {
            return Rule(strategy: .lowerValueWins, idealReference: nil)
        }

        guard idealReferenceMetricIDs.contains(stable),
              let band = MogBattleHarmonyReferenceCatalog.idealReference(
                forMetricID: stable,
                genderProfile: genderProfile
              ),
              let reference = RatioIdealReference(
                lowerBound: band.lowerBound,
                upperBound: band.upperBound,
                sourceDescription: "AIscend harmony reference"
              ) else { return nil }
        return Rule(strategy: .lowerDistanceFromIdealWins, idealReference: reference)
    }
}

enum RatioBattleFormatter {
    static func percentage(_ value: Double?) -> String {
        value.map { "\(decimal($0, maximumFractionDigits: 2))%" } ?? "Unavailable"
    }

    static func degrees(_ value: Double?) -> String {
        value.map { "\(decimal($0, maximumFractionDigits: 2))°" } ?? "Unavailable"
    }

    static func decimalRatio(_ value: Double?) -> String {
        value.map { decimal($0, maximumFractionDigits: 3) } ?? "Unavailable"
    }

    static func normalizedRaw(_ value: Double?) -> String {
        value.map { decimal($0, maximumFractionDigits: abs($0) < 0.01 && $0 != 0 ? 4 : 3) } ?? "Unavailable"
    }

    static func points(_ value: Double?) -> String {
        guard let value else { return "Unavailable" }
        if value > 0 { return "+\(decimal(value, maximumFractionDigits: 2)) pts" }
        if value < 0 { return "−\(decimal(abs(value), maximumFractionDigits: 2)) pts" }
        return "0 pts"
    }

    static func rank(_ value: Int?) -> String {
        value.map { "Rank \($0)" } ?? "Rank unavailable"
    }

    static func measurement(_ measurement: RatioMeasurement) -> String {
        guard measurement.wasReturned, measurement.supported else { return "Unavailable" }
        switch RatioBattleUnit.normalized(measurement.unit) {
        case "percent": return percentage(measurement.value)
        case "degrees": return degrees(measurement.value)
        case "unitless": return decimalRatio(measurement.value)
        default: return normalizedRaw(measurement.value)
        }
    }

    static func comparisonMargin(_ comparison: RatioComparison) -> String {
        guard let margin = comparison.margin else { return "Margin unavailable" }
        switch comparison.outcome.strategy {
        case .higherPointsWins:
            return "\(decimal(margin, maximumFractionDigits: 2)) pts"
        default:
            switch RatioBattleUnit.normalized(comparison.unit) {
            case "percent": return percentage(margin)
            case "degrees": return degrees(margin)
            default: return decimalRatio(margin)
            }
        }
    }

    private static func decimal(_ value: Double, maximumFractionDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maximumFractionDigits
        formatter.usesGroupingSeparator = false
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

private enum RatioBattleUnit {
    static func normalized(_ unit: String?) -> String? {
        guard let unit else { return nil }
        let normalized = unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.isEmpty { return "unitless" }
        if ["%", "percent", "percentage"].contains(normalized) { return "percent" }
        if ["degree", "degrees", "°", "deg"].contains(normalized) { return "degrees" }
        if ["ratio", "unitless", "decimal"].contains(normalized) { return "unitless" }
        return normalized
    }

    static func areCompatible(_ first: String?, _ second: String?) -> Bool {
        guard let first = normalized(first), let second = normalized(second) else {
            // Missing unit metadata is not itself a reason to reject comparable backend points.
            return true
        }
        return first == second
    }
}

private struct RatioObjectFields {
    private let exact: [String: MogBattleJSONValue]
    private let normalized: [String: MogBattleJSONValue]

    init(_ object: [String: MogBattleJSONValue]) {
        exact = object
        normalized = object.reduce(into: [:]) { values, pair in
            values[RatioMetricRegistry.stableID(for: pair.key)] = pair.value
        }
    }

    func value(_ keys: [String]) -> MogBattleJSONValue? {
        for key in keys {
            if let value = exact[key] { return value }
            if let value = normalized[RatioMetricRegistry.stableID(for: key)] { return value }
        }
        return nil
    }

    func number(_ keys: [String]) -> Double? {
        guard let value = value(keys), let number = value.doubleValue, number.isFinite else { return nil }
        return number
    }

    func integer(_ keys: [String]) -> Int? {
        guard let value = number(keys), value.rounded() == value else { return nil }
        return Int(value)
    }

    func string(_ keys: [String]) -> String? {
        guard case .string(let value)? = value(keys) else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func bool(_ keys: [String]) -> Bool? {
        guard let value = value(keys) else { return nil }
        switch value {
        case .bool(let bool): return bool
        case .number(let number): return number != 0
        case .string(let string):
            switch string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        default: return nil
        }
    }

    func object(_ keys: [String]) -> [String: MogBattleJSONValue] {
        guard case .object(let object)? = value(keys) else { return [:] }
        return object
    }
}

private extension MogBattleJSONValue {
    var objectValue: [String: MogBattleJSONValue]? {
        guard case .object(let value) = self else { return nil }
        return value
    }
}

private extension RatioComparisonStrategy {
    static func backendValue(_ value: String?) -> RatioComparisonStrategy? {
        switch RatioMetricRegistry.stableID(for: value ?? "") {
        case "higher_points_wins", "points": .higherPointsWins
        case "lower_distance_from_ideal_wins", "closest_to_ideal", "ideal": .lowerDistanceFromIdealWins
        case "higher_value_wins", "higher": .higherValueWins
        case "lower_value_wins", "lower": .lowerValueWins
        case "backend_declared_winner", "backend": .backendDeclaredWinner
        case "not_comparable", "inconclusive", "none": .notComparable
        default: nil
        }
    }
}

private extension RatioScoringDirection {
    static func backendValue(_ value: String?) -> RatioScoringDirection? {
        switch RatioMetricRegistry.stableID(for: value ?? "") {
        case "backend_points", "points": .backendPoints
        case "closest_to_ideal", "ideal": .closestToIdeal
        case "higher_is_better", "higher": .higherIsBetter
        case "lower_is_better", "lower": .lowerIsBetter
        case "backend_declared", "backend": .backendDeclared
        case "unknown", "none": .unknown
        default: nil
        }
    }
}

private extension RatioWinner {
    static func backendValue(_ value: String?) -> RatioWinner? {
        switch RatioMetricRegistry.stableID(for: value ?? "") {
        case "person_a", "participant_a", "participant_1", "image_1", "a": .personA
        case "person_b", "participant_b", "participant_2", "image_2", "b": .personB
        case "tie", "draw", "equal": .tie
        case "inconclusive", "unavailable": .inconclusive
        case "unsupported": .unsupported
        default: nil
        }
    }
}

private enum RatioBattleDiagnostics {
    static func malformedMetric(key: String, expected: String) {
        #if DEBUG
        print("[RatioBattle] Dropped malformed metric \(key); expected \(expected).")
        #endif
    }

    static func typeFailure(path: String, expected: String) {
        #if DEBUG
        print("[RatioBattle] Type conversion failed at \(path); expected \(expected).")
        #endif
    }

    static func duplicateMetric(id: String, discardedKey: String) {
        #if DEBUG
        print("[RatioBattle] Duplicate canonical metric \(id); discarded \(discardedKey).")
        #endif
    }
}
