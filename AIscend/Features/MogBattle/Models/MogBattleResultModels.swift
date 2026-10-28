//
//  MogBattleResultModels.swift
//  AIscend
//

import Foundation

struct MogBattleAPIResponse: Decodable, Equatable {
    let success: Bool?
    let winner: String?
    let scores: [String: MogBattleJSONValue]?
    let overallScores: [String: MogBattleJSONValue]?
    let scoreDifference: Double?
    let confidence: Double?
    let breakdown: BattleBreakdown?
    let image1: BattleParticipantDTO?
    let image2: BattleParticipantDTO?
    let comparisonBreakdown: BattleBreakdown?
    let data: NestedBattleData?

    enum CodingKeys: String, CodingKey {
        case success
        case winner
        case scores
        case overallScores = "overall_scores"
        case scoreDifference = "score_difference"
        case confidence
        case breakdown
        case image1 = "image_1"
        case image2 = "image_2"
        case comparisonBreakdown = "comparison_breakdown"
        case data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try? container.decodeIfPresent(Bool.self, forKey: .success)
        winner = try? container.decodeIfPresent(String.self, forKey: .winner)
        scores = try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .scores)
        overallScores = try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .overallScores)
        scoreDifference = container.flexibleDouble(forKey: .scoreDifference)
        confidence = container.flexibleDouble(forKey: .confidence)
        breakdown = try? container.decodeIfPresent(BattleBreakdown.self, forKey: .breakdown)
        image1 = try? container.decodeIfPresent(BattleParticipantDTO.self, forKey: .image1)
        image2 = try? container.decodeIfPresent(BattleParticipantDTO.self, forKey: .image2)
        comparisonBreakdown = try? container.decodeIfPresent(BattleBreakdown.self, forKey: .comparisonBreakdown)
        data = try? container.decodeIfPresent(NestedBattleData.self, forKey: .data)
    }
}

struct NestedBattleData: Decodable, Equatable {
    let breakdown: BattleBreakdown?
}

struct BattleBreakdown: Decodable, Equatable {
    let image1: BattleParticipantDTO?
    let image2: BattleParticipantDTO?

    enum CodingKeys: String, CodingKey {
        case image1 = "image_1"
        case image2 = "image_2"
    }

    init(image1: BattleParticipantDTO?, image2: BattleParticipantDTO?) {
        self.image1 = image1
        self.image2 = image2
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        image1 = try? container.decodeIfPresent(BattleParticipantDTO.self, forKey: .image1)
        image2 = try? container.decodeIfPresent(BattleParticipantDTO.self, forKey: .image2)
    }

    var hasAnyParticipant: Bool {
        image1 != nil || image2 != nil
    }
}

struct BattleParticipantDTO: Decodable, Equatable {
    let genderProfile: String?
    let metricGroups: [String: [String: BattleMetricDTO]]
    let scores: BattleScoresDTO?
    let symmetryBreakdown: MogBattleJSONValue?
    let data: RatioParticipantPayloadDTO?
    let landmarkRatings: RatioLandmarkRatingsDTO?
    let ratios: [String: MogBattleJSONValue]?

    enum CodingKeys: String, CodingKey {
        case genderProfile = "gender_profile"
        case metricGroups = "metric_groups"
        case scores
        case upperScores = "Scores"
        case symmetryBreakdown = "symmetry_breakdown"
        case data
        case landmarkRatings = "landmark_ratings"
        case landmarkRatingsCamel = "landmarkRatings"
        case ratios
        case analysis
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Top-level `image_N` wraps the participant in `analysis`.
        if !container.contains(.metricGroups),
           let analysis = try? container.decode(BattleParticipantDTO.self, forKey: .analysis) {
            self = analysis
            return
        }
        genderProfile = try? container.decodeIfPresent(String.self, forKey: .genderProfile)
        scores = (try? container.decodeIfPresent(BattleScoresDTO.self, forKey: .scores))
            ?? (try? container.decodeIfPresent(BattleScoresDTO.self, forKey: .upperScores))
        symmetryBreakdown = try? container.decodeIfPresent(MogBattleJSONValue.self, forKey: .symmetryBreakdown)
        data = try? container.decodeIfPresent(RatioParticipantPayloadDTO.self, forKey: .data)
        landmarkRatings = (try? container.decodeIfPresent(RatioLandmarkRatingsDTO.self, forKey: .landmarkRatings))
            ?? (try? container.decodeIfPresent(RatioLandmarkRatingsDTO.self, forKey: .landmarkRatingsCamel))
        ratios = try? container.decodeIfPresent([String: MogBattleJSONValue].self, forKey: .ratios)

        guard let groups = try? container.nestedContainer(
            keyedBy: MogBattleDynamicCodingKey.self,
            forKey: .metricGroups
        ) else {
            metricGroups = [:]
            return
        }

        var decodedGroups: [String: [String: BattleMetricDTO]] = [:]
        for groupKey in groups.allKeys {
            guard let metrics = try? groups.nestedContainer(
                keyedBy: MogBattleDynamicCodingKey.self,
                forKey: groupKey
            ) else {
                continue
            }

            var decodedMetrics: [String: BattleMetricDTO] = [:]
            for metricKey in metrics.allKeys {
                // A malformed metric is dropped without sacrificing the participant.
                if let metric = try? metrics.decode(BattleMetricDTO.self, forKey: metricKey) {
                    decodedMetrics[metricKey.stringValue] = metric
                }
            }
            decodedGroups[groupKey.stringValue] = decodedMetrics
        }
        metricGroups = decodedGroups
    }
}

struct BattleScoresDTO: Decodable, Equatable {
    let angularity: Double?
    let dimorphism: Double?
    let harmony: Double?
    let maxPoints: Double?
    let overall: Double?
    let symmetry: Double?
    let totalPoints: Double?

    enum CodingKeys: String, CodingKey {
        case angularity
        case dimorphism
        case harmony
        case maxPoints = "max_points"
        case overall
        case symmetry
        case totalPoints = "total_points"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        angularity = container.flexibleDouble(forKey: .angularity)
        dimorphism = container.flexibleDouble(forKey: .dimorphism)
        harmony = container.flexibleDouble(forKey: .harmony)
        maxPoints = container.flexibleDouble(forKey: .maxPoints)
        overall = container.flexibleDouble(forKey: .overall)
        symmetry = container.flexibleDouble(forKey: .symmetry)
        totalPoints = container.flexibleDouble(forKey: .totalPoints)
    }
}

struct BattleMetricDTO: Decodable, Equatable {
    let points: Double?
    let supported: Bool?
    let tier: Int?
    let unit: String?
    let value: Double?
    let details: MogBattleJSONValue?
    /// The full metric object, so optional scoring metadata (`ideal_range`,
    /// `scoring_direction`, …) reaches the ratio normalizer.
    let rawFields: [String: MogBattleJSONValue]

    enum CodingKeys: String, CodingKey {
        case points
        case supported
        case tier
        case unit
        case value
        case details
    }

    init(from decoder: Decoder) throws {
        if case .object(let object)? = try? MogBattleJSONValue(from: decoder) {
            rawFields = object
        } else {
            rawFields = [:]
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        points = container.flexibleDouble(forKey: .points)
        supported = container.flexibleBool(forKey: .supported)
        tier = container.flexibleInt(forKey: .tier)
        unit = try? container.decodeIfPresent(String.self, forKey: .unit)
        value = container.flexibleDouble(forKey: .value)
        details = try? container.decodeIfPresent(MogBattleJSONValue.self, forKey: .details)
    }
}

struct BattleScores: Equatable, Sendable {
    let angularity: Double?
    let dimorphism: Double?
    let harmony: Double?
    let maxPoints: Double?
    let overall: Double?
    let symmetry: Double?
    let totalPoints: Double?

    static let empty = BattleScores(
        angularity: nil,
        dimorphism: nil,
        harmony: nil,
        maxPoints: nil,
        overall: nil,
        symmetry: nil,
        totalPoints: nil
    )
}

struct BattleMetric: Equatable, Sendable {
    let points: Double?
    let supported: Bool
    let tier: Int?
    let unit: String
    let value: Double?
    let details: MogBattleJSONValue?
}

struct BattleSymmetryComponent: Equatable, Sendable {
    let score: Double?
    let details: [String: MogBattleJSONValue]
}

struct BattleParticipant: Equatable, Sendable {
    let genderProfile: String?
    let metricGroups: [String: [String: BattleMetric]]
    let scores: BattleScores
    let symmetryBreakdown: [String: BattleSymmetryComponent]

    static let empty = BattleParticipant(
        genderProfile: nil,
        metricGroups: [:],
        scores: .empty,
        symmetryBreakdown: [:]
    )
}

enum MogBattleOutcome: Equatable, Sendable {
    case participant1
    case participant2
    case draw

    var winnerIndex: Int? {
        switch self {
        case .participant1: 1
        case .participant2: 2
        case .draw: nil
        }
    }
}

struct MogBattleResult: Equatable, Sendable {
    let participant1: BattleParticipant
    let participant2: BattleParticipant
    let confidence: Double?
    let ratioBattleResult: RatioBattleResult?

    init(
        participant1: BattleParticipant,
        participant2: BattleParticipant,
        confidence: Double?,
        ratioBattleResult: RatioBattleResult? = nil
    ) {
        self.participant1 = participant1
        self.participant2 = participant2
        self.confidence = confidence
        self.ratioBattleResult = ratioBattleResult
    }

    // Compatibility initializer for the former summary-only API contract.
    init(
        winner: String,
        scores: [String: Double],
        overallScores: [String: Double],
        scoreDifference: Double?,
        confidence: Double?,
        comparisonBreakdown: MogBattleJSONValue?,
        data: MogBattleJSONValue?
    ) {
        let source = scores.isEmpty ? overallScores : scores
        participant1 = .legacy(overall: source.mogBattleValue(forParticipant: 1))
        participant2 = .legacy(overall: source.mogBattleValue(forParticipant: 2))
        self.confidence = confidence
        ratioBattleResult = nil
    }

    var outcome: MogBattleOutcome {
        for pair in [
            (participant1.scores.overall, participant2.scores.overall),
            (participant1.scores.totalPoints, participant2.scores.totalPoints),
            (participant1.scores.symmetry, participant2.scores.symmetry)
        ] {
            guard let left = pair.0, let right = pair.1 else { continue }
            if left > right { return .participant1 }
            if right > left { return .participant2 }
        }
        return .draw
    }

    var winner: String {
        switch outcome {
        case .participant1: "image_1"
        case .participant2: "image_2"
        case .draw: "draw"
        }
    }

    var scores: [String: Double] {
        var result: [String: Double] = [:]
        result["image_1"] = participant1.scores.overall
        result["image_2"] = participant2.scores.overall
        return result
    }

    var overallScores: [String: Double] { scores }
    var displayScores: [String: Double] { scores }

    var scoreDifference: Double? {
        guard let first = participant1.scores.overall,
              let second = participant2.scores.overall else { return nil }
        return abs(first - second)
    }

    // Kept so the retired result view remains source-compatible while the flow
    // now routes to MogBattleResultView. Normalized app state never stores these.
    var comparisonBreakdown: MogBattleJSONValue? { nil }
    var data: MogBattleJSONValue? { nil }
}

enum MogBattleResultNormalizer {
    /// `requestedGenderProfiles` are the genders sent with the request; they
    /// stand in when the backend does not echo `gender_profile`.
    static func normalize(
        _ response: MogBattleAPIResponse,
        requestedGenderProfiles: (String?, String?) = (nil, nil)
    ) -> MogBattleResult? {
        let chosenBreakdown = [
            response.breakdown,
            (response.image1 != nil || response.image2 != nil)
                ? BattleBreakdown(image1: response.image1, image2: response.image2)
                : nil,
            response.comparisonBreakdown,
            response.data?.breakdown
        ]
        .compactMap { $0 }
        .first(where: \.hasAnyParticipant)

        if let chosenBreakdown {
            let ratioBattleResult = RatioBattleResultNormalizer.normalize(
                personA: chosenBreakdown.image1,
                personB: chosenBreakdown.image2,
                confidence: response.confidence,
                fallbackGenderProfiles: requestedGenderProfiles
            )
            return MogBattleResult(
                participant1: normalize(chosenBreakdown.image1),
                participant2: normalize(chosenBreakdown.image2),
                confidence: response.confidence,
                ratioBattleResult: ratioBattleResult
            )
        }

        // Older deployments returned only a top-level two-value score dictionary.
        let legacyScores = MogBattleResultNormalizer.doubleMap(response.scores).isEmpty
            ? MogBattleResultNormalizer.doubleMap(response.overallScores)
            : MogBattleResultNormalizer.doubleMap(response.scores)
        guard !legacyScores.isEmpty else { return nil }

        return MogBattleResult(
            participant1: .legacy(overall: legacyScores.mogBattleValue(forParticipant: 1)),
            participant2: .legacy(overall: legacyScores.mogBattleValue(forParticipant: 2)),
            confidence: response.confidence
        )
    }

    private static func normalize(_ dto: BattleParticipantDTO?) -> BattleParticipant {
        guard let dto else { return .empty }

        let metricGroups = dto.metricGroups.mapValues { metrics in
            metrics.mapValues { metric in
                BattleMetric(
                    points: metric.points,
                    supported: metric.supported != false,
                    tier: metric.tier,
                    unit: metric.unit?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    value: metric.value,
                    details: metric.details
                )
            }
        }

        return BattleParticipant(
            genderProfile: dto.genderProfile,
            metricGroups: metricGroups,
            scores: BattleScores(
                angularity: dto.scores?.angularity,
                dimorphism: dto.scores?.dimorphism,
                harmony: dto.scores?.harmony,
                maxPoints: dto.scores?.maxPoints,
                overall: dto.scores?.overall,
                symmetry: dto.scores?.symmetry,
                totalPoints: dto.scores?.totalPoints
            ),
            symmetryBreakdown: normalizeSymmetry(dto.symmetryBreakdown)
        )
    }

    private static func normalizeSymmetry(
        _ value: MogBattleJSONValue?
    ) -> [String: BattleSymmetryComponent] {
        guard case .object(let sections) = value else { return [:] }
        var result: [String: BattleSymmetryComponent] = [:]

        for (key, sectionValue) in sections where key.mogBattleNormalizedKey != "score" {
            switch sectionValue {
            case .object(let values):
                var details = values
                let score = details.removeValue(forKey: "score")?.doubleValue
                    ?? details.first(where: { $0.key.mogBattleNormalizedKey == "score" })?.value.doubleValue
                details = details.filter { $0.key.mogBattleNormalizedKey != "score" }
                result[key] = BattleSymmetryComponent(score: score, details: details)
            case .number(let score):
                result[key] = BattleSymmetryComponent(score: score, details: [:])
            default:
                continue
            }
        }
        return result
    }

    private static func doubleMap(
        _ values: [String: MogBattleJSONValue]?
    ) -> [String: Double] {
        (values ?? [:]).reduce(into: [:]) { result, pair in
            result[pair.key] = pair.value.doubleValue
        }
    }
}

private struct MogBattleDynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init?(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init?(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }
}

private extension KeyedDecodingContainer {
    func flexibleDouble(forKey key: Key) -> Double? {
        if let value = try? decode(Double.self, forKey: key) { return value }
        if let value = try? decode(Int.self, forKey: key) { return Double(value) }
        if let value = try? decode(String.self, forKey: key) {
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    func flexibleInt(forKey key: Key) -> Int? {
        if let value = try? decode(Int.self, forKey: key) { return value }
        if let value = flexibleDouble(forKey: key) { return Int(value) }
        return nil
    }

    func flexibleBool(forKey key: Key) -> Bool? {
        if let value = try? decode(Bool.self, forKey: key) { return value }
        if let value = try? decode(String.self, forKey: key) {
            switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        }
        return nil
    }
}

private extension BattleParticipant {
    static func legacy(overall: Double?) -> BattleParticipant {
        BattleParticipant(
            genderProfile: nil,
            metricGroups: [:],
            scores: BattleScores(
                angularity: nil,
                dimorphism: nil,
                harmony: nil,
                maxPoints: nil,
                overall: overall,
                symmetry: nil,
                totalPoints: nil
            ),
            symmetryBreakdown: [:]
        )
    }
}

private extension Dictionary where Key == String, Value == Double {
    func mogBattleValue(forParticipant participant: Int) -> Double? {
        let aliases = participant == 1
            ? ["image_1", "image1", "person_1", "person1", "p1"]
            : ["image_2", "image2", "person_2", "person2", "p2"]
        let normalized = reduce(into: [String: Double]()) { values, entry in
            values[entry.key.mogBattleNormalizedKey] = entry.value
        }
        if let matched = aliases.compactMap({ normalized[$0] }).first {
            return matched
        }
        let ordered = sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
        guard ordered.count == 2 else { return nil }
        return participant == 1 ? ordered[0].value : ordered[1].value
    }
}

extension String {
    var mogBattleNormalizedKey: String {
        lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
    }
}
