//
//  ScanResultPagePresentation.swift
//  AIscend
//

import Foundation

struct PageOwnedMetric: Identifiable, Hashable, Sendable {
    let id: String
    let section: String
    let title: String
    let value: String
    let technicalValue: String?
    let explanation: String
    let measurementExplanation: String
    let supported: Bool
    let unsupportedReason: String?
    let details: [NormalizedScanMetric]
    let technicalNumber: Double?

    var ratioReference: MetricRatioReference? {
        MetricRatioReference.reference(for: id)
    }
}

struct MetricDistributionCurve: Hashable, Sendable {
    let mean: Double
    let standardDeviation: Double
}

struct MetricPlacementBands: Hashable, Sendable {
    let domain: ClosedRange<Double>
    let idealRange: ClosedRange<Double>
    let warningRanges: [ClosedRange<Double>]
}

struct MetricRatioReference: Hashable, Sendable {
    let curve: MetricDistributionCurve
    let placement: MetricPlacementBands

    // Compatibility accessors keep call sites readable while the stored
    // configuration remains explicitly split between curve and placement.
    var mean: Double { curve.mean }
    var standardDeviation: Double { curve.standardDeviation }
    var domain: ClosedRange<Double> { placement.domain }
    var idealRange: ClosedRange<Double> { placement.idealRange }
    var warningRanges: [ClosedRange<Double>] { placement.warningRanges }

    static func reference(for metricID: String) -> MetricRatioReference? {
        let key = ScanResultPagePresentation.normalizedKey(metricID)
        guard let reference = configuredReferences[key] else { return nil }
        #if DEBUG
        assert(reference.isValid, "Invalid metric reference configuration: \(key)")
        #endif
        return reference
    }

    /// Single edit point for all scan result curves and placement bands.
    ///
    /// `curve` controls only the bell curve and percentile.
    /// `placement` independently controls the graph domain and green/yellow/red zones.
    static let configuredReferences: [String: MetricRatioReference] = [
        "cheekbonesetness": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 60, standardDeviation: 15),
            placement: MetricPlacementBands(
                domain: 0...100,
                idealRange: 60...100,
                warningRanges: [50...60]
            )
        ),
        "fwhr": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 1.8, standardDeviation: 0.2),
            placement: MetricPlacementBands(
                domain: 1.5...2.5,
                idealRange: 1.8...2.2,
                warningRanges: [1.6...1.8, 2.2...2.4]
            )
        ),
        "facelength": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 1.4, standardDeviation: 0.2),
            placement: MetricPlacementBands(
                domain: 1.0...1.8,
                idealRange: 1.2...1.6,
                warningRanges: [1.1...1.2, 1.6...1.7]
            )
        ),
        "canthaltilt": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 2, standardDeviation: 2),
            placement: MetricPlacementBands(
                domain: -2...7,
                idealRange: 1...4,
                warningRanges: [-0.5...1, 4...5.5]
            )
        ),
        "eyeseparationratio": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 46, standardDeviation: 1),
            placement: MetricPlacementBands(
                domain: 43...49,
                idealRange: 45...47,
                warningRanges: [44...45, 47...48]
            )
        ),
        "eyebrowtilt": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 2, standardDeviation: 1.5),
            placement: MetricPlacementBands(
                domain: 0...8,
                idealRange: 3...5,
                warningRanges: [1.5...3, 5...6.5]
            )
        ),
        "eyeaspectratio": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 3, standardDeviation: 0.5),
            placement: MetricPlacementBands(
                domain: 2.2...5,
                idealRange: 3.2...4,
                warningRanges: [2.7...3.2, 4...4.5]
            )
        ),
        "cupidsbow": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 132.5, standardDeviation: 7.5),
            placement: MetricPlacementBands(
                domain: 100...160,
                idealRange: 125...140,
                warningRanges: [115...125, 140...150]
            )
        ),
        "lowerliptoupperlipratio": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 1.6, standardDeviation: 0.2),
            placement: MetricPlacementBands(
                domain: 1.0...2.4,
                idealRange: 1.25...2.0,
                warningRanges: [1.1...1.25, 2.0...2.2]
            )
        ),
        "mouthtonosewidth": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 1.5, standardDeviation: 0.15),
            placement: MetricPlacementBands(
                domain: 1.0...1.9,
                idealRange: 1.33...1.62,
                warningRanges: [1.2...1.33, 1.62...1.75]
            )
        ),
        "chinroundness": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 0.22, standardDeviation: 0.07),
            placement: MetricPlacementBands(
                domain: 0.05...0.45,
                idealRange: 0.14...0.25,
                warningRanges: [0.1...0.14, 0.25...0.3]
            )
        ),
        "chinlength": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 2.2, standardDeviation: 0.2),
            placement: MetricPlacementBands(
                domain: 1.6...2.8,
                idealRange: 2.0...2.4,
                warningRanges: [1.9...2.0, 2.4...2.5]
            )
        ),
        "facialconvexityangle": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 165, standardDeviation: 5),
            placement: MetricPlacementBands(
                domain: 150...180,
                idealRange: 160...170,
                warningRanges: [155...160, 170...175]
            )
        ),
        "gonialangle": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 135, standardDeviation: 15),
            placement: MetricPlacementBands(
                domain: 105...155,
                idealRange: 125...135,
                warningRanges: [115...125, 135...145]
            )
        ),
        "ramusfaceheightratio": MetricRatioReference(
            curve: MetricDistributionCurve(mean: 0.65, standardDeviation: 0.075),
            placement: MetricPlacementBands(
                domain: 0.48...0.85,
                idealRange: 0.58...0.75,
                warningRanges: [0.53...0.58, 0.75...0.8]
            )
        )
    ]

    var isValid: Bool {
        guard curve.mean.isFinite,
              curve.standardDeviation.isFinite,
              curve.standardDeviation > 0,
              placement.domain.lowerBound.isFinite,
              placement.domain.upperBound.isFinite,
              placement.domain.lowerBound < placement.domain.upperBound,
              placement.domain.contains(placement.idealRange.lowerBound),
              placement.domain.contains(placement.idealRange.upperBound) else {
            return false
        }

        return placement.warningRanges.allSatisfy { range in
            range.lowerBound <= range.upperBound
                && placement.domain.contains(range.lowerBound)
                && placement.domain.contains(range.upperBound)
        }
    }

    func percentile(for value: Double) -> Double {
        guard value.isFinite, curve.standardDeviation > 0 else { return 50 }
        let z = (value - curve.mean) / curve.standardDeviation
        let cdf = 0.5 * (1 + Self.erfApproximation(z / sqrt(2)))
        return min(max(cdf * 100, 0), 100)
    }

    var idealPercentileRange: ClosedRange<Double> {
        percentile(for: placement.idealRange.lowerBound)...percentile(for: placement.idealRange.upperBound)
    }

    private static func erfApproximation(_ x: Double) -> Double {
        let sign = x < 0 ? -1.0 : 1.0
        let ax = abs(x)
        let coefficients = (0.254829592, -0.284496736, 1.421413741, -1.453152027, 1.061405429)
        let t = 1 / (1 + 0.3275911 * ax)
        let y = 1 - (((((coefficients.4 * t + coefficients.3) * t + coefficients.2) * t + coefficients.1) * t + coefficients.0) * t) * exp(-ax * ax)
        return sign * y
    }
}

private struct PageMetricSpec: Hashable, Sendable {
    let id: String
    let section: String
    let title: String
    let aliases: [String]
    let explanation: String
    let measurement: String
}

enum ScanResultPagePresentation {
    static func metrics(for page: ScanResultsPageID, result: ScanResult?) -> [PageOwnedMetric] {
        guard let result else { return [] }
        return specs(for: page).compactMap { makeMetric(from: $0, page: page, result: result) }
    }

    static func sections(for page: ScanResultsPageID, result: ScanResult?) -> [(title: String, metrics: [PageOwnedMetric])] {
        let metrics = metrics(for: page, result: result)
        var orderedSections: [String] = []
        for metric in metrics where !orderedSections.contains(metric.section) {
            orderedSections.append(metric.section)
        }
        return orderedSections.map { section in
            (section, metrics.filter { $0.section == section })
        }
    }

    static func canonicalOwnership() -> [String: ScanResultsPageID] {
        let entries = ownershipEntries()
        #if DEBUG
        let duplicateIDs = Dictionary(grouping: entries, by: \.id)
            .filter { $0.value.count > 1 }
            .keys
        assert(duplicateIDs.isEmpty, "Metrics have multiple primary pages: \(duplicateIDs.sorted())")
        #endif
        return Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0.page) })
    }

    static func ownershipEntries() -> [(id: String, page: ScanResultsPageID)] {
        [ScanResultsPageID.harmony, .eyes, .lips, .jaw, .sideProfile].flatMap { page in
            specs(for: page).map { (id: $0.id, page: page) }
        }
    }

    private static func makeMetric(
        from spec: PageMetricSpec,
        page: ScanResultsPageID,
        result: ScanResult
    ) -> PageOwnedMetric? {
        if spec.id == "jaw_score", let value = result.scores.jaw {
            return PageOwnedMetric(
                id: spec.id,
                section: spec.section,
                title: spec.title,
                value: ScanResultValueFormatter.score(value),
                technicalValue: nil,
                explanation: spec.explanation,
                measurementExplanation: spec.measurement,
                supported: true,
                unsupportedReason: nil,
                details: [],
                technicalNumber: nil
            )
        }

        let aliases = Set(spec.aliases.map(normalizedKey))
        let descriptiveMatches = descriptiveMetrics(for: page, result: result)
            .filter { aliases.contains(normalizedKey($0.id)) }
        let descriptive = descriptiveMatches.first
        let ranking = result.ratioRankings
            .first { aliases.contains(normalizedKey($0.id)) }
        let rawRatio = result.facialRatios
            .first { aliases.contains(normalizedKey($0.id.components(separatedBy: ".").last ?? $0.id)) }

        guard descriptive != nil || ranking != nil || rawRatio != nil else { return nil }

        if let ranking, !ranking.supported, descriptive == nil, rawRatio == nil {
            return PageOwnedMetric(
                id: spec.id,
                section: spec.section,
                title: spec.title,
                value: "Unavailable",
                technicalValue: nil,
                explanation: spec.explanation,
                measurementExplanation: spec.measurement,
                supported: false,
                unsupportedReason: ranking.unsupportedReason,
                details: ranking.details,
                technicalNumber: nil
            )
        }

        let descriptiveValue = descriptive.flatMap(displayValue)
        let measuredValue = ranking.flatMap { $0.supported ? $0.formattedValue : nil }
            ?? rawRatio?.formattedValue
            ?? descriptiveMatches.dropFirst().compactMap(displayValue).first
        let primaryValue = descriptiveValue ?? measuredValue
        guard let primaryValue, !primaryValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let technicalValue: String?
        if descriptiveValue != nil, let measuredValue, measuredValue != descriptiveValue {
            technicalValue = measuredValue
        } else {
            technicalValue = nil
        }
        let technicalNumber = ranking.flatMap { $0.supported ? $0.value : nil }
            ?? rawRatio?.value
            ?? descriptiveMatches.compactMap { $0.value?.numberValue }.first
        let details: [NormalizedScanMetric]
        if spec.id == "facial_thirds" {
            details = facialThirdDetails(ranking: ranking, result: result)
        } else {
            details = ranking?.details ?? descriptive?.details ?? []
        }

        return PageOwnedMetric(
            id: spec.id,
            section: spec.section,
            title: spec.title,
            value: primaryValue,
            technicalValue: technicalValue,
            explanation: descriptive?.interpretation ?? spec.explanation,
            measurementExplanation: spec.measurement,
            supported: true,
            unsupportedReason: nil,
            details: details,
            technicalNumber: technicalNumber
        )
    }

    private static func facialThirdDetails(ranking: RatioRanking?, result: ScanResult) -> [NormalizedScanMetric] {
        if let ranking, !ranking.details.isEmpty {
            return ranking.details
        }

        return result.facialRatios
            .filter { normalizedKey($0.id).contains("facialthirdsproportions") }
            .map(\.metric)
    }

    private static func descriptiveMetrics(for page: ScanResultsPageID, result: ScanResult) -> [NormalizedScanMetric] {
        switch page {
        case .harmony:
            result.frontProfile.face
        case .eyes:
            result.frontProfile.eyes
        case .lips:
            result.frontProfile.lips
                + result.frontProfile.face.filter { normalizedKey($0.id) == "philtrum" }
        case .jaw:
            result.frontProfile.jawArea
                + result.classifications
                + result.frontProfile.face.filter { normalizedKey($0.id) == "cheekboneprominence" }
        case .sideProfile:
            result.sideProfile.allMetrics
                + result.frontProfile.face.filter { normalizedKey($0.id) == "noselength" }
        default:
            []
        }
    }

    private static func displayValue(_ metric: NormalizedScanMetric) -> String? {
        let value = metric.formattedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.lowercased() != "null" else { return nil }
        return value
    }

    static func normalizedKey(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func specs(for page: ScanResultsPageID) -> [PageMetricSpec] {
        switch page {
        case .harmony: harmonySpecs
        case .eyes: eyeSpecs
        case .lips: lipSpecs
        case .jaw: jawSpecs
        case .sideProfile: sideProfileSpecs
        default: []
        }
    }

    private static func spec(
        _ id: String,
        _ section: String,
        _ title: String,
        aliases: [String] = [],
        explanation: String,
        measurement: String
    ) -> PageMetricSpec {
        PageMetricSpec(
            id: id,
            section: section,
            title: title,
            aliases: aliases.isEmpty ? [id] : aliases,
            explanation: explanation,
            measurement: measurement
        )
    }

    private static let harmonySpecs: [PageMetricSpec] = [
        spec("face_shape", "Face overview", "Face shape", explanation: "Summarizes the observed outline formed by facial length, widths, and jaw taper.", measurement: "The analysis compares landmark widths at the temple, cheekbone, and jaw with facial height."),
        spec("facial_symmetry", "Face overview", "Facial symmetry", explanation: "Provides the model’s descriptive read of left-to-right facial balance.", measurement: "Corresponding visible landmarks are mirrored and compared; the numerical symmetry score remains on The 4 Pillars."),
        spec("facial_thirds", "Vertical balance", "Facial thirds", aliases: ["facial_thirds", "facial_thirds_proportions"], explanation: "Compares the upper, middle, and lower vertical regions of the face.", measurement: "Landmark distances are converted into each region’s percentage of total facial height."),
        spec("cheekbone_prominence", "Cheekbones", "Cheekbone prominence", explanation: "Describes how strongly the cheekbone region projects within the facial frame.", measurement: "Cheekbone width and contour landmarks are compared with adjacent face widths."),
        spec("cheekbone_setness", "Cheekbones", "Cheekbone setness", aliases: ["cheekbone_setness", "cheekbone_setness_percent", "cheekbones"], explanation: "Describes the vertical placement of the cheekbone region.", measurement: "Cheekbone landmarks are positioned relative to total facial height."),
        spec("fwhr", "Core ratios", "Facial width-to-height ratio", aliases: ["fwhr", "FWHR", "FWHR_"], explanation: "Compares bizygomatic width with upper-face height.", measurement: "Bizygomatic width is divided by the mid-brow-to-upper-lip height."),
        spec("face_length", "Core ratios", "Face height-to-width ratio", aliases: ["face_length", "face_height_width", "width_height", "face_width_height"], explanation: "Describes how facial height relates to facial width.", measurement: "Facial height is divided by the selected facial-width landmark distance."),
        spec("nose_length_ratio", "Nose and philtrum", "Nose length", aliases: ["nose_length_ratio", "nose_length"], explanation: "Pairs the nose-length interpretation with its facial-height ratio when available.", measurement: "Nasal root-to-tip length is divided by the reference facial height."),
        spec("nose_width", "Nose and philtrum", "Nose width", explanation: "Describes nose width within the frontal midface.", measurement: "Alar width is normalized against the selected facial-width reference."),
        spec("nose_symmetry", "Nose and philtrum", "Nose symmetry", aliases: ["nose_symmetry", "nose_symmetry_score"], explanation: "Pairs the model’s qualitative nose-symmetry interpretation with its available measured score.", measurement: "Corresponding left and right nose landmarks are mirrored and compared."),
        spec("philtrum", "Nose and philtrum", "Philtrum length", explanation: "Describes the visible philtrum length within the perioral region.", measurement: "The base-of-nose to upper-lip landmark distance is normalized against the lower face.")
    ]

    private static let eyeSpecs: [PageMetricSpec] = [
        spec("canthal_tilt", "Eye geometry", "Canthal tilt", aliases: ["canthal_tilt", "canthal_tilt_slope"], explanation: "Describes the angle between the inner and outer eye corners.", measurement: "The inner-to-outer canthus line is measured against the horizontal axis."),
        spec("eye_spacing", "Eye geometry", "Eye spacing", explanation: "Describes the spacing between the eyes relative to facial width.", measurement: "Inter-eye landmark distance is normalized against the selected facial-width reference."),
        spec("eye_aspect_ratio", "Eye geometry", "Eye aspect ratio", explanation: "Compares visible eye width with eye height.", measurement: "Palpebral width is divided by the vertical eyelid opening."),
        spec("eye_separation_ratio", "Eye geometry", "Eye separation ratio", explanation: "Shows the separation between the eyes as a proportion of face width.", measurement: "Intercanthal distance is divided by facial width and expressed in the backend unit."),
        spec("eyebrow_type", "Eyebrows", "Eyebrow type", explanation: "Describes the observed brow shape.", measurement: "The brow landmark curve and direction are classified by the analysis model."),
        spec("eyebrow_tilt", "Eyebrows", "Eyebrow tilt", aliases: ["eyebrow_tilt", "eyebrow_tilt_deg"], explanation: "Describes the brow line’s angle relative to horizontal.", measurement: "Inner and outer brow landmarks define the measured angle."),
        spec("eyebrow_setness", "Eyebrows", "Eyebrow setness", aliases: ["eyebrow_setness", "eyebrow_setness_face_height_ratio"], explanation: "Describes the brow’s vertical placement above the eye.", measurement: "Brow-to-eye distance is normalized against eye or face height."),
        spec("eyebrow_low_setedness", "Eyebrows", "Eyebrow low-setness", explanation: "Quantifies how closely the brow sits to the eye region.", measurement: "The brow-to-eye landmark gap is normalized against the analysis reference."),
        spec("eyebrow_symmetry", "Eyebrows", "Eyebrow symmetry", explanation: "Compares the left and right eyebrow shapes and positions.", measurement: "Corresponding brow landmarks are mirrored and compared."),
        spec("eyebrows_colour", "Eyebrows", "Eyebrow colour", aliases: ["eyebrows_colour", "eyebrow_colour", "eyebrow_color"], explanation: "Reports the brow colour observed in the scan image.", measurement: "A sampled brow region is summarized under the scan’s lighting conditions."),
        spec("intercanthal_nasal_width_ratio", "Eye and nose balance", "Intercanthal-to-nasal-width ratio", explanation: "Compares inner-eye spacing with nose width.", measurement: "Intercanthal distance is divided by alar nose width.")
    ]

    private static let lipSpecs: [PageMetricSpec] = [
        spec("colour", "Appearance", "Lip colour", aliases: ["colour", "color", "lip_colour", "lip_color"], explanation: "Reports the lip colour observed in the captured image.", measurement: "The visible lip region is sampled under the scan’s lighting conditions."),
        spec("cupids_bow", "Cupid’s bow", "Cupid’s bow", aliases: ["cupids_bow", "cupids_bow_angle", "cupids_bow_angle_deg", "central_cupids_bow_angle"], explanation: "Describes whether the central upper-lip contour is visibly defined and pairs it with the measured angle when available.", measurement: "Upper-lip landmarks classify the central contour; the two peaks and central dip define the optional angle."),
        spec("cupids_bow_depth", "Cupid’s bow", "Cupid’s bow depth", explanation: "Quantifies the depth of the central upper-lip contour.", measurement: "The vertical difference between the Cupid’s bow peaks and centre is normalized."),
        spec("fullness", "Lip proportions", "Fullness", explanation: "Describes the observed volume of the lips.", measurement: "Visible upper and lower lip heights are evaluated together."),
        spec("lower_lip_to_upper_lip_ratio", "Lip proportions", "Lower-to-upper lip ratio", aliases: ["lower_lip_to_upper_lip_ratio", "lip_ratio", "size"], explanation: "Pairs the upper-versus-lower lip interpretation with the measured vermilion-height ratio.", measurement: "Lower visible vermilion height is divided by upper visible vermilion height."),
        spec("mouth_to_nose_width", "Lip proportions", "Mouth-to-nose width", aliases: ["mouth_to_nose_width", "width", "lip_width"], explanation: "Pairs the lip-width interpretation with mouth width relative to the nose.", measurement: "Mouth-corner distance is divided by alar nose width.")
    ]

    private static let jawSpecs: [PageMetricSpec] = [
        spec("chin_roundness", "Chin proportions", "Chin roundness", aliases: ["chin_roundness", "chin"], explanation: "Pairs the chin-shape interpretation with the measured contour-roundness value.", measurement: "Contour curvature around the chin landmarks is summarized as a normalized roundness value."),
        spec("chin_length", "Chin proportions", "Chin length", explanation: "Pairs the chin-length interpretation with the measured lower-face value.", measurement: "The lower-lip-to-chin landmark distance is normalized against the backend reference."),
        spec("chin_width", "Chin proportions", "Chin width", explanation: "Describes chin width within the lower face.", measurement: "Chin-side landmarks define the qualitative width classification."),
        spec("jaw_to_bigonial_classification", "Jaw outline", "Jaw shape", aliases: ["jaw_to_bigonial_classification", "jaw_to_bigonial"], explanation: "Describes whether the jaw outline appears tapered, balanced, or broad.", measurement: "The backend classifies the relationship between the jaw and bigonial landmark widths without displaying the raw ratio."),
        spec("front_jaw_visibility", "Jaw outline", "Jaw visibility", aliases: ["visibility", "jaw_visibility"], explanation: "Describes how clearly the jawline is visible in the frontal capture.", measurement: "The model evaluates jaw-edge contrast and landmark definition in the front image.")
    ]

    private static let sideProfileSpecs: [PageMetricSpec] = [
        spec("chin_projection", "Harmony", "Chin projection", explanation: "Describes how the chin projects within the profile line.", measurement: "The chin landmark is compared with the nose-to-lip profile reference."),
        spec("facial_convexity_angle", "Harmony", "Facial convexity", aliases: ["facial_convexity_angle", "facialConvexityAngle", "facial_convexity"], explanation: "Pairs the profile classification with the measured soft-tissue convexity angle.", measurement: "Glabella, subnasale, and soft-tissue pogonion landmarks form the reported angle."),
        spec("gonial_angle", "Harmony", "Gonial angle", explanation: "Pairs the gonial interpretation with the measured angle at the back corner of the jaw.", measurement: "Ramus and mandibular-body landmark lines form the angle."),
        spec("side_jaw_visibility", "Harmony", "Jaw visibility", aliases: ["jaw_visibility"], explanation: "Describes how clearly the jawline is visible from the side.", measurement: "The model evaluates the side-view jaw edge under the captured lighting."),
        spec("mandible", "Harmony", "Mandible", explanation: "Describes the observed position of the lower jaw.", measurement: "Mandibular landmarks are compared with the surrounding profile reference."),
        spec("over_under_bite", "Harmony", "Bite balance", aliases: ["over / under bite", "over_under_bite", "bite_balance"], explanation: "Describes the visible upper-to-lower jaw relationship in profile.", measurement: "Lip and jaw landmarks provide a visual alignment estimate; this is not a dental diagnosis."),
        spec("ramus_faceheight_ratio", "Harmony", "Ramus height", aliases: ["ramus_faceheight_ratio", "ramus_to_face_height_ratio", "ramus"], explanation: "Pairs the ramus-height interpretation with its measured proportion of facial height.", measurement: "Measured ramus height is divided by measured facial height."),
        spec("brow_ridge_prominence", "Nose", "Brow-ridge prominence", explanation: "Describes the visible projection of the brow ridge.", measurement: "The brow-ridge contour is evaluated against the forehead and nose bridge."),
        spec("nose_bump", "Nose", "Nose bump", explanation: "Reports whether a raised bridge contour is visible.", measurement: "The nasal bridge profile line is checked for a localized convex contour."),
        spec("nose_shape", "Nose", "Nose shape", explanation: "Summarizes the nose’s side-profile silhouette.", measurement: "The bridge and tip contour are classified together.")
    ]
}
