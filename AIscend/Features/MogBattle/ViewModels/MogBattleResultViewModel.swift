//
//  MogBattleResultViewModel.swift
//  AIscend
//

import Foundation

enum MogBattleResultState: Equatable {
    case loading
    case success
    case partiallyDecoded
    case invalidResult
    case missingImage(participant: Int)
    case retryableNetworkError(String)
    case nonRetryableError(String)
}

enum BattleComparisonWinner: Equatable, Sendable {
    case participant1
    case participant2
    case draw
    case unavailable

    init(_ first: Double?, _ second: Double?, tolerance: Double = 0) {
        guard let first, let second else {
            self = .unavailable
            return
        }
        if abs(first - second) <= tolerance {
            self = .draw
            return
        }
        if first > second { self = .participant1 }
        else if second > first { self = .participant2 }
        else { self = .draw }
    }

    var participantIndex: Int? {
        switch self {
        case .participant1: 1
        case .participant2: 2
        case .draw, .unavailable: nil
        }
    }
}

struct BattleScoreComparison: Identifiable, Equatable {
    enum Kind: Equatable {
        case standardScore
        case totalPoints
    }

    let id: String
    let title: String
    let participant1: Double?
    let participant2: Double?
    let winner: BattleComparisonWinner
    let difference: Double?
    let kind: Kind
    let note: String?
}

struct BattleMetricComparison: Identifiable, Equatable {
    let id: String
    let key: String
    let title: String
    let participant1: BattleMetric?
    let participant2: BattleMetric?
    let participant1Assessment: MogBattleMetricAssessment?
    let participant2Assessment: MogBattleMetricAssessment?
    let winner: BattleComparisonWinner
}

struct BattleCategorySummary: Identifiable, Equatable {
    let id: String
    let key: String
    let title: String
    let participant1Points: Double
    let participant2Points: Double
    let participant1MetricWins: Int
    let participant2MetricWins: Int
    let tiedMetrics: Int
    let participant1ReferenceScore: Double?
    let participant2ReferenceScore: Double?
    let scoredMetricCount: Int
    let winner: BattleComparisonWinner
    let metrics: [BattleMetricComparison]
    let hasParticipant1Data: Bool
    let hasParticipant2Data: Bool
}

struct BattleSymmetryComparison: Identifiable, Equatable {
    let id: String
    let key: String
    let title: String
    let participant1Score: Double?
    let participant2Score: Double?
    let winner: BattleComparisonWinner
    let difference: Double?
    let participant1Details: [String: MogBattleJSONValue]
    let participant2Details: [String: MogBattleJSONValue]
}

struct BattleInsight: Identifiable, Equatable {
    let id: String
    let symbol: String
    let text: String
    let isWarning: Bool
}

struct MogBattleConfidencePresentation: Equatable {
    let label: String
    let detail: String
    let isCautionary: Bool

    static func make(for confidence: Double?) -> MogBattleConfidencePresentation {
        guard let confidence else {
            return MogBattleConfidencePresentation(
                label: "Confidence unavailable",
                detail: "The service did not provide a reliability estimate.",
                isCautionary: true
            )
        }
        switch confidence {
        case 0.80...:
            return .init(label: "High confidence", detail: "The comparison signal is consistent.", isCautionary: false)
        case 0.60..<0.80:
            return .init(label: "Moderate confidence", detail: "The comparison is reasonably stable.", isCautionary: false)
        case 0.40..<0.60:
            return .init(label: "Limited confidence", detail: "Small differences should not be treated as decisive.", isCautionary: true)
        default:
            return .init(label: "Low confidence", detail: "Treat this result as provisional and try clearer photos.", isCautionary: true)
        }
    }
}

enum MogBattleTierConfiguration {
    static var labels: [Int: String] = [
        1: "Exceptional",
        2: "Strong",
        3: "Above Average",
        4: "Average",
        5: "Below Average",
        6: "Weak"
    ]

    static func label(for tier: Int?) -> String {
        guard let tier else { return "Tier unavailable" }
        return labels[tier].map { "Tier \(tier) · \($0)" } ?? "Tier \(tier)"
    }
}

enum MogBattleDisplayName {
    private static let specialistNames: [String: String] = [
        "fwhr": "Facial Width-to-Height Ratio",
        "eye_spacing_one_eye_test": "One-Eye Spacing Test",
        "deviation_iaa_to_jfa": "IAA to JFA Deviation",
        "iaa": "Inner Alar Angle",
        "jfa": "Jaw Frontal Angle",
        "ipd": "Interpupillary Distance",
        "esr": "Eye Separation Ratio",
        "pfl": "Palpebral Fissure Length",
        "canthal_tilt": "Canthal Tilt",
        "global_bilateral_symmetry": "Global Bilateral Symmetry",
        "midline_deviation": "Midline Deviation",
        "jaw_area": "Jaw Area"
    ]

    private static let acronyms: [String: String] = [
        "iaa": "IAA", "jfa": "JFA", "ipd": "IPD", "esr": "ESR", "pfl": "PFL", "fwhr": "FWHR"
    ]

    static func title(for key: String) -> String {
        let normalized = key.mogBattleNormalizedKey
        if let mapped = specialistNames[normalized] { return mapped }

        return normalized
            .split(separator: "_")
            .map { token in
                let value = String(token)
                return acronyms[value] ?? value.prefix(1).uppercased() + value.dropFirst().lowercased()
            }
            .joined(separator: " ")
    }
}

enum MogBattleValueFormatter {
    static func score(_ value: Double?) -> String {
        guard let value else { return "—" }
        return decimal(value, maximumFractionDigits: 1)
    }

    static func rawValue(_ value: Double?, unit: String) -> String {
        guard let value else { return "—" }
        let normalizedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalizedUnit {
        case "%", "percent", "percentage":
            return "\(decimal(value, maximumFractionDigits: 1))%"
        case "degree", "degrees", "°":
            return "\(decimal(value, maximumFractionDigits: 1))°"
        default:
            let digits = value != 0 && abs(value) < 0.01 ? 3 : 2
            let suffix = unit.trimmingCharacters(in: .whitespacesAndNewlines)
            return decimal(value, maximumFractionDigits: digits) + (suffix.isEmpty ? "" : " \(suffix)")
        }
    }

    static func points(_ value: Double?) -> String {
        guard let value else { return "—" }
        let formatted = decimal(abs(value), maximumFractionDigits: 2)
        if value > 0 { return "+\(formatted)" }
        if value < 0 { return "−\(formatted)" }
        return formatted
    }

    static func percent(_ confidence: Double?) -> String {
        guard let confidence else { return "—" }
        let normalized = confidence <= 1 ? confidence * 100 : confidence
        return "\(decimal(normalized, maximumFractionDigits: 0))%"
    }

    static func technical(_ value: MogBattleJSONValue) -> String? {
        switch value {
        case .string(let string): return string.trimmingCharacters(in: .whitespacesAndNewlines)
        case .number(let number): return decimal(number, maximumFractionDigits: abs(number) < 0.01 ? 4 : 2)
        case .bool(let bool): return bool ? "Yes" : "No"
        case .array(let array): return "\(array.count) values"
        case .object(let object): return "\(object.count) fields"
        case .null: return nil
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

@MainActor
final class MogBattleResultViewModel: ObservableObject {
    let result: MogBattleResult
    @Published private(set) var state: MogBattleResultState

    init(result: MogBattleResult, hasParticipant1Image: Bool = true, hasParticipant2Image: Bool = true) {
        self.result = result
        if !hasParticipant1Image {
            state = .missingImage(participant: 1)
        } else if !hasParticipant2Image {
            state = .missingImage(participant: 2)
        } else if result.participant1.isEmpty && result.participant2.isEmpty {
            state = .invalidResult
        } else if result.participant1.isEmpty || result.participant2.isEmpty {
            state = .partiallyDecoded
        } else {
            state = .success
        }
    }

    var outcome: MogBattleOutcome {
        switch BattleComparisonWinner(battleScores.participant1, battleScores.participant2, tolerance: 0.5) {
        case .participant1: .participant1
        case .participant2: .participant2
        case .draw, .unavailable: .draw
        }
    }
    var confidence: MogBattleConfidencePresentation { .make(for: result.confidence) }

    var battleScores: (participant1: Double?, participant2: Double?) {
        (
            weightedBattleScore(
                participant: result.participant1,
                referenceHarmony: referenceFitScores.participant1
            ),
            weightedBattleScore(
                participant: result.participant2,
                referenceHarmony: referenceFitScores.participant2
            )
        )
    }

    var referenceFitScores: (participant1: Double?, participant2: Double?) {
        let scoredCategories = categories.filter {
            $0.participant1ReferenceScore != nil || $0.participant2ReferenceScore != nil
        }
        return (
            mean(scoredCategories.compactMap(\.participant1ReferenceScore)),
            mean(scoredCategories.compactMap(\.participant2ReferenceScore))
        )
    }

    var winnerTitle: String {
        let isLowConfidence = (result.confidence ?? 0) < 0.40
        switch outcome {
        case .participant1: return isLowConfidence ? "Provisional edge: Image 1" : "Image 1 wins"
        case .participant2: return isLowConfidence ? "Provisional edge: Image 2" : "Image 2 wins"
        case .draw: return "Battle drawn"
        }
    }

    var winnerSubtitle: String {
        guard outcome != .draw,
              let first = battleScores.participant1,
              let second = battleScores.participant2 else {
            return outcome == .draw
                ? "Scores are within the 0.5-point tie range."
                : "The available measurements could not establish a margin."
        }
        return "Won by \(MogBattleValueFormatter.score(abs(first - second))) weighted points · closer to the reference center"
    }

    var scoreComparisons: [BattleScoreComparison] {
        let first = result.participant1.scores
        let second = result.participant2.scores
        return [
            score(
                id: "weighted_battle",
                title: "Weighted Battle Score",
                battleScores.participant1,
                battleScores.participant2,
                note: "40% reference fit · 30% symmetry · 15% angularity · 15% dimorphism"
            ),
            score(id: "overall", title: "Overall", first.overall, second.overall),
            score(id: "dimorphism", title: "Dimorphism", first.dimorphism, second.dimorphism),
            score(id: "symmetry", title: "Symmetry", first.symmetry, second.symmetry),
            score(id: "angularity", title: "Angularity", first.angularity, second.angularity),
            score(
                id: "harmony",
                title: "Reference Fit",
                referenceFitScores.participant1,
                referenceFitScores.participant2,
                note: "Equal-weight mean of anatomical areas"
            ),
            score(id: "total_points", title: "Total Points", first.totalPoints, second.totalPoints, kind: .totalPoints)
        ]
    }

    var categories: [BattleCategorySummary] {
        let definitions: [(key: String, title: String, metricKeys: Set<String>)] = [
            (
                "eyes",
                "Eyes & Brows",
                [
                    "eye_separation_ratio", "canthal_tilt", "eyebrow_setness",
                    "eye_aspect_ratio", "eyebrow_tilt", "eyebrow_low_setedness"
                ]
            ),
            (
                "face",
                "Facial Proportions",
                [
                    "facial_thirds", "fwhr", "face_length", "midface_ratio",
                    "lower_third_proportion", "bitemporal_width", "cheekbone_setness"
                ]
            ),
            (
                "midface",
                "Nose & Midface",
                [
                    "mouth_to_nose_width", "intercanthal_nasal_width_ratio",
                    "nose_tip_position"
                ]
            ),
            (
                "jaw_area",
                "Jaw & Chin",
                [
                    "jaw_frontal_angle", "bigonial_width", "chin_to_philtrum_ratio",
                    "deviation_iaa_to_jfa", "jaw_slope"
                ]
            ),
            (
                "lips",
                "Lips & Mouth",
                [
                    "lower_lip_to_upper_lip_ratio", "mouth_corner_position",
                    "cupids_bow_depth", "mouth_width_ratio"
                ]
            )
        ]
        return definitions
            .map { category(key: $0.key, title: $0.title, metricKeys: $0.metricKeys) }
            .filter { $0.hasParticipant1Data || $0.hasParticipant2Data }
    }

    var symmetryComparisons: [BattleSymmetryComparison] {
        let order = [
            "eye_symmetry", "eyebrow_symmetry", "global_bilateral_symmetry", "jaw_symmetry",
            "midline_deviation", "mouth_symmetry", "nose_symmetry"
        ]
        let first = result.participant1.symmetryBreakdown.normalizedKeys
        let second = result.participant2.symmetryBreakdown.normalizedKeys
        guard !first.isEmpty || !second.isEmpty else { return [] }
        let unknown = Set(first.keys).union(second.keys).subtracting(order).sorted()

        return (order + unknown).map { key in
            let component1 = first[key]
            let component2 = second[key]
            let difference: Double?
            if let one = component1?.score, let two = component2?.score { difference = abs(one - two) }
            else { difference = nil }
            return BattleSymmetryComparison(
                id: key,
                key: key,
                title: MogBattleDisplayName.title(for: key),
                participant1Score: component1?.score,
                participant2Score: component2?.score,
                winner: BattleComparisonWinner(component1?.score, component2?.score),
                difference: difference,
                participant1Details: component1?.details ?? [:],
                participant2Details: component2?.details ?? [:]
            )
        }
    }

    var insights: [BattleInsight] {
        var insights: [BattleInsight] = []
        let populatedCategories = categories.filter { $0.hasParticipant1Data || $0.hasParticipant2Data }

        if let strongest1 = populatedCategories.compactMap({ category -> (BattleCategorySummary, Double)? in
            guard let score = category.participant1ReferenceScore else { return nil }
            return (category, score)
        }).max(by: { $0.1 < $1.1 })?.0 {
            insights.append(.init(id: "strongest-1", symbol: "sparkles", text: "Image 1's strongest category was \(strongest1.title.lowercased()).", isWarning: false))
        }
        if let strongest2 = populatedCategories.compactMap({ category -> (BattleCategorySummary, Double)? in
            guard let score = category.participant2ReferenceScore else { return nil }
            return (category, score)
        }).max(by: { $0.1 < $1.1 })?.0 {
            insights.append(.init(id: "strongest-2", symbol: "sparkles", text: "Image 2's strongest category was \(strongest2.title.lowercased()).", isWarning: false))
        }

        let comparable = populatedCategories.compactMap { category -> (BattleCategorySummary, Double, Double)? in
            guard let first = category.participant1ReferenceScore,
                  let second = category.participant2ReferenceScore else { return nil }
            return (category, first, second)
        }
        if let largest = comparable.max(by: { abs($0.1 - $0.2) < abs($1.1 - $1.2) }),
           largest.1 != largest.2 {
            let leader = largest.1 > largest.2 ? "Image 1's" : "Image 2's"
            insights.append(.init(id: "largest", symbol: "arrow.up.right", text: "\(leader) largest advantage was in \(largest.0.title.lowercased()).", isWarning: false))
        }
        if let closest = comparable.min(by: { abs($0.1 - $0.2) < abs($1.1 - $1.2) }) {
            insights.append(.init(id: "closest", symbol: "equal.circle", text: "The closest category was \(closest.0.title.lowercased()).", isWarning: false))
        }

        let symmetry = symmetryComparisons
        if let strongest = symmetry.compactMap({ item -> (BattleSymmetryComparison, Double)? in
            guard let score = item.participant1Score else { return nil }
            return (item, score)
        }).max(by: { $0.1 < $1.1 }) {
            insights.append(.init(id: "symmetry-1", symbol: "circle.grid.cross", text: "Image 1 performed best in \(strongest.0.title.lowercased()).", isWarning: false))
        }
        if let strongest = symmetry.compactMap({ item -> (BattleSymmetryComparison, Double)? in
            guard let score = item.participant2Score else { return nil }
            return (item, score)
        }).max(by: { $0.1 < $1.1 }) {
            insights.append(.init(id: "symmetry-2", symbol: "circle.grid.cross", text: "Image 2 performed best in \(strongest.0.title.lowercased()).", isWarning: false))
        }

        let metricWinners = populatedCategories.flatMap(\.metrics).map(\.winner)
        let firstWins = metricWinners.filter { $0 == .participant1 }.count
        let secondWins = metricWinners.filter { $0 == .participant2 }.count
        let ties = metricWinners.filter { $0 == .draw }.count
        if !metricWinners.isEmpty {
            insights.append(.init(id: "wins", symbol: "list.number", text: "Across supported metrics, Image 1 won \(firstWins), Image 2 won \(secondWins), and \(ties) were tied.", isWarning: false))
        }

        if confidence.isCautionary {
            insights.append(.init(
                id: "confidence",
                symbol: "exclamationmark.triangle.fill",
                text: confidence.label == "Limited confidence"
                    ? "This result has limited confidence, so small differences should not be treated as decisive."
                    : confidence.detail,
                isWarning: true
            ))
        }
        return insights
    }

    private func score(
        id: String,
        title: String,
        _ first: Double?,
        _ second: Double?,
        kind: BattleScoreComparison.Kind = .standardScore,
        note: String? = nil
    ) -> BattleScoreComparison {
        let difference: Double? = if let first, let second { abs(first - second) } else { nil }
        return BattleScoreComparison(
            id: id,
            title: title,
            participant1: first,
            participant2: second,
            winner: BattleComparisonWinner(first, second),
            difference: difference,
            kind: kind,
            note: note
        )
    }

    private func category(key: String, title: String, metricKeys: Set<String>) -> BattleCategorySummary {
        let metrics1 = metrics(in: result.participant1, metricKeys: metricKeys)
        let metrics2 = metrics(in: result.participant2, metricKeys: metricKeys)
        let keys = Set(metrics1.keys).union(metrics2.keys).sorted {
            MogBattleDisplayName.title(for: $0) < MogBattleDisplayName.title(for: $1)
        }
        let comparisons = keys.compactMap { metricKey -> BattleMetricComparison? in
            let first = metrics1[metricKey]
            let second = metrics2[metricKey]
            guard first?.supported == true || second?.supported == true else { return nil }
            let firstAssessment = MogBattleHarmonyReferenceCatalog.assessment(
                for: first,
                key: metricKey,
                genderProfile: nil
            )
            let secondAssessment = MogBattleHarmonyReferenceCatalog.assessment(
                for: second,
                key: metricKey,
                genderProfile: nil
            )
            let winner: BattleComparisonWinner
            if firstAssessment != nil, secondAssessment != nil {
                winner = BattleComparisonWinner(
                    firstAssessment?.fitScore,
                    secondAssessment?.fitScore,
                    tolerance: 0.5
                )
            } else {
                winner = .unavailable
            }
            return BattleMetricComparison(
                id: "\(key)-\(metricKey)",
                key: metricKey,
                title: MogBattleDisplayName.title(for: metricKey),
                participant1: first,
                participant2: second,
                participant1Assessment: firstAssessment,
                participant2Assessment: secondAssessment,
                winner: winner
            )
        }

        let valid1 = metrics1.values.filter { $0.supported && $0.points != nil }
        let valid2 = metrics2.values.filter { $0.supported && $0.points != nil }
        let points1 = valid1.compactMap(\.points).reduce(0, +)
        let points2 = valid2.compactMap(\.points).reduce(0, +)
        let score1 = mean(comparisons.compactMap(\.participant1Assessment?.fitScore))
        let score2 = mean(comparisons.compactMap(\.participant2Assessment?.fitScore))
        let categoryWinner = BattleComparisonWinner(score1, score2, tolerance: 0.5)

        return BattleCategorySummary(
            id: key,
            key: key,
            title: title,
            participant1Points: points1,
            participant2Points: points2,
            participant1MetricWins: comparisons.filter { $0.winner == .participant1 }.count,
            participant2MetricWins: comparisons.filter { $0.winner == .participant2 }.count,
            tiedMetrics: comparisons.filter { $0.winner == .draw }.count,
            participant1ReferenceScore: score1,
            participant2ReferenceScore: score2,
            scoredMetricCount: comparisons.filter {
                $0.participant1Assessment != nil || $0.participant2Assessment != nil
            }.count,
            winner: categoryWinner,
            metrics: comparisons,
            hasParticipant1Data: !metrics1.values.filter(\.supported).isEmpty,
            hasParticipant2Data: !metrics2.values.filter(\.supported).isEmpty
        )
    }

    private func metrics(
        in participant: BattleParticipant,
        metricKeys: Set<String>
    ) -> [String: BattleMetric] {
        participant.metricGroups.reduce(into: [:]) { result, entry in
            for (key, metric) in entry.value {
                let normalizedKey = key.mogBattleNormalizedKey
                if metricKeys.contains(normalizedKey) {
                    result[normalizedKey] = metric
                }
            }
        }
    }

    private func weightedBattleScore(
        participant: BattleParticipant,
        referenceHarmony: Double?
    ) -> Double? {
        let components: [(value: Double?, weight: Double)] = [
            (referenceHarmony, 0.40),
            (participant.scores.symmetry, 0.30),
            (participant.scores.angularity, 0.15),
            (participant.scores.dimorphism, 0.15)
        ]
        let available = components.compactMap { component -> (Double, Double)? in
            guard let value = component.value, value.isFinite else { return nil }
            return (min(max(value, 0), 100), component.weight)
        }
        guard !available.isEmpty else { return participant.scores.overall }
        let availableWeight = available.reduce(0) { $0 + $1.1 }
        guard availableWeight > 0 else { return participant.scores.overall }
        return available.reduce(0) { $0 + ($1.0 * $1.1) } / availableWeight
    }

    private func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}

private extension BattleParticipant {
    var isEmpty: Bool {
        scores == .empty && metricGroups.values.allSatisfy(\.isEmpty) && symmetryBreakdown.isEmpty
    }
}

private extension Dictionary where Key == String, Value == BattleSymmetryComponent {
    var normalizedKeys: [String: BattleSymmetryComponent] {
        reduce(into: [:]) { result, entry in
            result[entry.key.mogBattleNormalizedKey] = entry.value
        }
    }
}
