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
                details: []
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
                details: ranking.details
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
            details: ranking?.details ?? descriptive?.details ?? []
        )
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
        spec("facial_thirds", "Vertical balance", "Facial thirds", aliases: ["facial_thirds", "facial_thirds_proportions"], explanation: "Compares the upper, middle, and lower vertical regions of the face.", measurement: "Landmark distances are converted into each region’s percentage of total facial height."),
        spec("face_shape", "Overall proportions", "Face shape", explanation: "Summarizes the observed outline formed by facial length, widths, and jaw taper.", measurement: "The analysis compares landmark widths at the temple, cheekbone, and jaw with facial height."),
        spec("face_length", "Overall proportions", "Face length-to-width", aliases: ["face_length", "face_height_width", "width_height", "face_width_height"], explanation: "Describes how facial height relates to facial width.", measurement: "Facial height is divided by the selected facial-width landmark distance."),
        spec("fwhr", "Overall proportions", "Facial width-to-height ratio", aliases: ["fwhr", "FWHR", "FWHR_"], explanation: "Compares bizygomatic width with upper-face height.", measurement: "Bizygomatic width is divided by the mid-brow-to-upper-lip height."),
        spec("midface_ratio", "Vertical balance", "Midface ratio", explanation: "Shows the relative vertical share occupied by the midface.", measurement: "Midface landmark height is normalized against the reference facial height."),
        spec("lower_third_proportion", "Vertical balance", "Lower-third proportion", explanation: "Shows how much of facial height is occupied by the lower third.", measurement: "The lower-third landmark distance is divided by total facial height and expressed as a percentage."),
        spec("cheekbone_setness", "Width and structure", "Cheekbone setness", aliases: ["cheekbone_setness", "cheekbone_setness_percent", "cheekbones"], explanation: "Describes the vertical placement of the cheekbone region.", measurement: "Cheekbone landmarks are positioned relative to total facial height."),
        spec("bitemporal_width", "Width and structure", "Bitemporal width", explanation: "Describes upper-face width relative to the broader facial frame.", measurement: "Temple-to-temple width is normalized against the reference face width."),
        spec("facial_symmetry", "Balance interpretations", "Facial symmetry interpretation", explanation: "Provides the model’s descriptive read of left-to-right facial balance.", measurement: "Corresponding visible landmarks are mirrored and compared; the numerical symmetry score remains on Facial Scoring."),
        spec("nose_width", "Nose and midface", "Nose width", explanation: "Describes nose width within the frontal midface.", measurement: "Alar width is normalized against the selected facial-width reference."),
        spec("nose_symmetry", "Nose and midface", "Nose symmetry", aliases: ["nose_symmetry", "nose_symmetry_score"], explanation: "Pairs the model’s qualitative nose-symmetry interpretation with its available measured score.", measurement: "Corresponding left and right nose landmarks are mirrored and compared.")
    ]

    private static let eyeSpecs: [PageMetricSpec] = [
        spec("canthal_tilt", "Eye geometry", "Canthal tilt", aliases: ["canthal_tilt", "canthal_tilt_slope"], explanation: "Describes the angle between the inner and outer eye corners.", measurement: "The inner-to-outer canthus line is measured against the horizontal axis."),
        spec("eye_spacing", "Eye geometry", "Eye spacing", explanation: "Describes the spacing between the eyes relative to facial width.", measurement: "Inter-eye landmark distance is normalized against the selected facial-width reference."),
        spec("eye_aspect_ratio", "Eye geometry", "Eye aspect ratio", explanation: "Compares visible eye width with eye height.", measurement: "Palpebral width is divided by the vertical eyelid opening."),
        spec("eye_separation_ratio", "Eye geometry", "Eye separation ratio", explanation: "Shows the separation between the eyes as a proportion of face width.", measurement: "Intercanthal distance is divided by facial width and expressed in the backend unit."),
        spec("left_palpebral_fissure_ratio", "Palpebral fissure", "Left palpebral fissure ratio", explanation: "Describes the left eye opening’s width-to-height proportion.", measurement: "Left fissure width is divided by its vertical opening."),
        spec("right_palpebral_fissure_ratio", "Palpebral fissure", "Right palpebral fissure ratio", explanation: "Describes the right eye opening’s width-to-height proportion.", measurement: "Right fissure width is divided by its vertical opening."),
        spec("palpebral_fissure_ratio", "Palpebral fissure", "Average palpebral fissure ratio", explanation: "Summarizes the average width-to-height proportion across both eye openings.", measurement: "The left and right fissure ratios are averaged."),
        spec("palpebral_fissure_face_width_ratio", "Palpebral fissure", "Palpebral fissure-to-face-width ratio", explanation: "Relates average eye-opening width to overall facial width.", measurement: "Average palpebral fissure width is divided by the facial-width reference."),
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
        spec("cupids_bow", "Shape", "Cupid’s bow", explanation: "Describes whether the central upper-lip contour is visibly defined.", measurement: "Upper-lip contour landmarks are classified by their central shape."),
        spec("fullness", "Shape", "Fullness", explanation: "Describes the observed volume of the lips.", measurement: "Visible upper and lower lip heights are evaluated together."),
        spec("size", "Shape", "Size", explanation: "Describes the overall vertical lip proportion.", measurement: "Combined lip height is compared with the surrounding lower-face region."),
        spec("type", "Shape", "Type", explanation: "Summarizes the observed lip shape.", measurement: "Lip contour and upper-to-lower proportions are classified together."),
        spec("width", "Proportions", "Lip width", aliases: ["width", "lip_width"], explanation: "Describes mouth width relative to nearby facial features.", measurement: "Mouth-corner distance is normalized against a facial-width reference."),
        spec("lower_lip_to_upper_lip_ratio", "Proportions", "Lower-to-upper lip ratio", aliases: ["lower_lip_to_upper_lip_ratio", "lip_ratio"], explanation: "Compares lower-lip height with upper-lip height.", measurement: "Lower visible lip height is divided by upper visible lip height."),
        spec("mouth_to_nose_width", "Proportions", "Mouth-to-nose width", explanation: "Compares mouth width with alar nose width.", measurement: "Mouth-corner distance is divided by nose width."),
        spec("mouth_corner_position", "Shape", "Mouth-corner position", explanation: "Describes the vertical position of the mouth corners.", measurement: "Mouth-corner landmarks are compared with the central lip line."),
        spec("cupids_bow_depth", "Shape", "Cupid’s bow depth", explanation: "Quantifies the depth of the central upper-lip contour.", measurement: "The vertical difference between the Cupid’s bow peaks and centre is normalized."),
        spec("chin_to_philtrum_ratio", "Perioral proportions", "Chin-to-philtrum ratio", aliases: ["chin_to_philtrum_ratio", "philtrum_chin_ratio"], explanation: "Frames chin and philtrum length as a perioral proportion.", measurement: "Chin-region height is divided by philtrum length."),
        spec("philtrum", "Perioral proportions", "Philtrum length", explanation: "Describes the visible philtrum length within the perioral region.", measurement: "The base-of-nose to upper-lip landmark distance is normalized against the lower face.")
    ]

    private static let jawSpecs: [PageMetricSpec] = [
        spec("jaw_score", "Score", "Jaw score", explanation: "The model’s summary score for lower-face structure.", measurement: "The backend model combines supported jaw signals into a score out of 100."),
        spec("jaw_width", "Width", "Jaw width", explanation: "Describes the measured width of the lower jaw.", measurement: "Left and right jaw landmarks define the normalized width."),
        spec("bigonial_width", "Width", "Bigonial width", explanation: "Measures the width between the jaw angles.", measurement: "Distance between the left and right gonion landmarks is normalized."),
        spec("bigonial_width_percent", "Width", "Bigonial-width percentage", explanation: "Expresses bigonial width relative to facial width.", measurement: "Bigonial width is divided by the reference face width and expressed as a percentage."),
        spec("jaw_to_bigonial_ratio", "Width", "Jaw-to-bigonial ratio", explanation: "Compares the scan’s jaw-width references.", measurement: "Jaw width is divided by bigonial width."),
        spec("jaw_to_bigonial_classification", "Width", "Jaw-to-bigonial classification", aliases: ["jaw_to_bigonial_classification", "jaw_to_bigonial"], explanation: "Provides a readable classification of the jaw-width relationship.", measurement: "The jaw-to-bigonial ratio is assigned to the backend classification band."),
        spec("jaw_frontal_angle", "Angles", "Jaw frontal angle", explanation: "Describes the frontal angle formed by jaw landmarks.", measurement: "The chin and bilateral jaw anchors define the angle."),
        spec("jaw_slope", "Angles", "Jaw slope", explanation: "Describes the incline of the jawline from front landmarks.", measurement: "A line through the jaw landmarks is measured relative to horizontal."),
        spec("chin_width", "Chin", "Chin width", explanation: "Describes chin width within the lower face.", measurement: "Chin-side landmarks define a width normalized against the facial frame."),
        spec("chin_length", "Chin", "Chin length", explanation: "Describes the vertical extent of the chin region.", measurement: "The lower-lip-to-chin landmark distance is normalized."),
        spec("chin_roundness", "Chin", "Chin roundness", aliases: ["chin_roundness", "chin"], explanation: "Describes how rounded the chin contour appears.", measurement: "Contour curvature around the chin landmarks is evaluated."),
        spec("chin_square_score", "Chin", "Chin square score", explanation: "Quantifies how square the chin contour appears.", measurement: "Chin contour angles and width are combined into a normalized value."),
        spec("front_jaw_visibility", "Structure", "Jaw visibility", aliases: ["visibility", "jaw_visibility"], explanation: "Describes how clearly the jawline is visible in the frontal capture.", measurement: "The model evaluates jaw-edge contrast and landmark definition in the front image."),
        spec("cheekbone_prominence", "Structure", "Cheekbone prominence", explanation: "Describes cheekbone projection where it contributes to lower-face framing.", measurement: "Cheekbone width and contour landmarks are compared with adjacent face widths.")
    ]

    private static let sideProfileSpecs: [PageMetricSpec] = [
        spec("chin_projection", "Profile structure", "Chin projection", explanation: "Describes how the chin projects within the profile line.", measurement: "The chin landmark is compared with the nose-to-lip profile reference."),
        spec("facial_convexity", "Profile structure", "Facial convexity classification", explanation: "Summarizes the curve formed by forehead, midface, and chin.", measurement: "The measured convexity angle is assigned to a descriptive backend band."),
        spec("facial_convexity_angle", "Profile structure", "Facial convexity angle", aliases: ["facial_convexity_angle", "facialConvexityAngle"], explanation: "Quantifies the overall bend of the side-profile line.", measurement: "Forehead, midface, and chin landmarks form the reported angle."),
        spec("gonial_angle", "Jaw profile", "Gonial angle", explanation: "Describes the angle at the back corner of the jaw.", measurement: "Ramus and mandibular-body landmark lines form the angle."),
        spec("side_jaw_visibility", "Jaw profile", "Profile jaw visibility", aliases: ["jaw_visibility"], explanation: "Describes how clearly the jawline is visible from the side.", measurement: "The model evaluates the side-view jaw edge under the captured lighting."),
        spec("mandible", "Jaw profile", "Mandible", explanation: "Describes the observed position of the lower jaw.", measurement: "Mandibular landmarks are compared with the surrounding profile reference."),
        spec("over_under_bite", "Jaw profile", "Bite balance", aliases: ["over / under bite", "over_under_bite", "bite_balance"], explanation: "Describes the visible upper-to-lower jaw relationship in profile.", measurement: "Lip and jaw landmarks provide a visual alignment estimate; this is not a dental diagnosis."),
        spec("ramus", "Jaw profile", "Ramus classification", explanation: "Describes the visible height of the rear jaw segment.", measurement: "Ramus height is compared with the face-height reference."),
        spec("ramus_faceheight_ratio", "Jaw profile", "Ramus-to-face-height ratio", aliases: ["ramus_faceheight_ratio", "ramus_to_face_height_ratio"], explanation: "Quantifies ramus height relative to face height.", measurement: "Measured ramus height is divided by measured facial height."),
        spec("brow_ridge_prominence", "Nose and brow", "Brow-ridge prominence", explanation: "Describes the visible projection of the brow ridge.", measurement: "The brow-ridge contour is evaluated against the forehead and nose bridge."),
        spec("nose_bump", "Nose and brow", "Nose bump", explanation: "Reports whether a raised bridge contour is visible.", measurement: "The nasal bridge profile line is checked for a localized convex contour."),
        spec("nose_shape", "Nose and brow", "Nose shape", explanation: "Summarizes the nose’s side-profile silhouette.", measurement: "The bridge and tip contour are classified together."),
        spec("nose_tip_position", "Nose and brow", "Nose-tip position", explanation: "Quantifies nose-tip position within the profile reference.", measurement: "The tip landmark is normalized against the nose and face reference lines."),
        spec("nose_length_ratio", "Nose and brow", "Nose length", aliases: ["nose_length_ratio", "nose_length"], explanation: "Pairs the observed nose-length classification with its supported facial-height ratio.", measurement: "Nasal root-to-tip length is divided by the reference facial height.")
    ]
}
