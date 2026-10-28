//
//  GlowPlanObservations.swift
//  AIscend
//
//  Turns a stored scan into the few observations the planner may act on,
//  each with its provenance and any photo-quality reason it can't be trusted.
//  Fields with no supportable practical action (jaw ratios, canthal tilt,
//  nose metrics, scores) are never read here, so they can't produce tasks.
//

import Foundation

enum GlowPlanObservations {
    /// Product thresholds for when a capture is too poor to read a field.
    enum Threshold {
        static let maxYawDegrees = 15.0
        static let maxRollDegrees = 10.0
        static let maxPitchDegrees = 20.0
        static let minBlurScore = 0.45
        static let unusableBlurScore = 0.30
        static let minFaceVisibility = 0.80
        static let unusableFaceVisibility = 0.60
        static let minSymmetryConfidence = 0.50
    }

    private struct FieldSpec {
        let field: String
        let label: String
        /// Capture problems that make this particular reading unreliable.
        let sensitiveTo: Set<GlowPlanQualityFlag>
    }

    private static let specs: [FieldSpec] = [
        FieldSpec(field: GlowPlanFields.faceShape, label: "Face shape", sensitiveTo: [.tilted, .occluded, .closeUp]),
        FieldSpec(field: GlowPlanFields.faceLength, label: "Face length", sensitiveTo: [.tilted, .occluded, .closeUp]),
        FieldSpec(field: GlowPlanFields.facialThirds, label: "Facial thirds", sensitiveTo: [.tilted, .occluded, .closeUp]),
        FieldSpec(field: GlowPlanFields.browColour, label: "Brow colour", sensitiveTo: [.lighting, .blurred, .occluded]),
        FieldSpec(field: GlowPlanFields.browSymmetry, label: "Brow symmetry", sensitiveTo: [.tilted, .blurred, .occluded, .lowConfidence]),
        FieldSpec(field: GlowPlanFields.browType, label: "Brow shape", sensitiveTo: [.blurred, .occluded]),
        FieldSpec(field: GlowPlanFields.jawVisibility, label: "Jaw-line definition", sensitiveTo: [.tilted, .occluded, .lighting, .blurred]),
        FieldSpec(field: GlowPlanFields.colourContrast, label: "Colour contrast", sensitiveTo: [.lighting, .blurred])
    ]

    static func assess(_ record: PersistedScanRecord) -> GlowPlanScanAssessment {
        let quality = record.payload.result.landmarkAnalysis.quality
        let flags = captureFlags(quality)
        let scanID = scanIdentifier(for: record)
        let symmetryConfidence = record.payload.result.landmarkAnalysis.categories["symmetry"]?.confidence

        let observations: [GlowPlanObservation] = specs.compactMap { spec in
            let path = spec.field.split(separator: ".").map(String.init)
            guard let value = record.payload.scanGlowupString(at: path)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else {
                return nil
            }

            var fieldFlags = flags.intersection(spec.sensitiveTo)
            let confidence = spec.field == GlowPlanFields.browSymmetry ? symmetryConfidence : nil
            if let confidence, confidence < Threshold.minSymmetryConfidence, spec.sensitiveTo.contains(.lowConfidence) {
                fieldFlags.insert(.lowConfidence)
            }

            return GlowPlanObservation(
                id: "\(scanID)|\(spec.field)",
                scanID: scanID,
                field: spec.field,
                value: value,
                label: spec.label,
                confidence: confidence,
                qualityFlags: GlowPlanQualityFlag.allCases.filter(fieldFlags.contains)
            )
        }

        let status: GlowPlanScanStatus
        if isUnusable(quality) || observations.allSatisfy({ !$0.isUsable }) {
            status = .unusable
        } else if !flags.isEmpty || observations.contains(where: { !$0.isUsable }) {
            status = .limited
        } else {
            status = .usable
        }

        return GlowPlanScanAssessment(
            scanID: scanID,
            scanVersion: scanVersion(for: record),
            scannedAt: record.savedAt,
            status: status,
            flags: GlowPlanQualityFlag.allCases.filter(flags.contains),
            observations: observations
        )
    }

    static func scanIdentifier(for record: PersistedScanRecord) -> String {
        if let id = record.meta.scanId?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return id
        }
        return "scan-" + GlowPlanHash.stable(record.archiveFingerprint)
    }

    /// Identifies the exact stored result, so a re-analysed scan gets a new version.
    static func scanVersion(for record: PersistedScanRecord) -> String {
        GlowPlanHash.stable([
            scanIdentifier(for: record),
            record.archiveFingerprint,
            record.savedAt.map { String(Int($0.timeIntervalSince1970)) } ?? ""
        ].joined(separator: "|"))
    }

    static func captureFlags(_ quality: ImageQualityResult) -> Set<GlowPlanQualityFlag> {
        var flags = Set<GlowPlanQualityFlag>()
        if abs(quality.yawDegrees ?? 0) > Threshold.maxYawDegrees
            || abs(quality.rollDegrees ?? 0) > Threshold.maxRollDegrees
            || abs(quality.pitchDegrees ?? 0) > Threshold.maxPitchDegrees {
            flags.insert(.tilted)
        }
        if let blur = quality.blurScore, blur < Threshold.minBlurScore {
            flags.insert(.blurred)
        }
        if let visibility = quality.faceVisibility, visibility < Threshold.minFaceVisibility {
            flags.insert(.occluded)
        }

        for warning in quality.warnings.map({ $0.lowercased() }) {
            if ["rotation", "turned", "tilt", "angle", "yaw", "roll"].contains(where: { warning.contains($0) }) {
                flags.insert(.tilted)
            }
            if warning.contains("blur") {
                flags.insert(.blurred)
            }
            if ["dark", "light", "exposure", "shadow"].contains(where: { warning.contains($0) }) {
                flags.insert(.lighting)
            }
            if ["close", "distance", "too large"].contains(where: { warning.contains($0) }) {
                flags.insert(.closeUp)
            }
            if ["occlu", "hidden", "covered", "obstruct"].contains(where: { warning.contains($0) }) {
                flags.insert(.occluded)
            }
        }
        return flags
    }

    private static func isUnusable(_ quality: ImageQualityResult) -> Bool {
        if let visibility = quality.faceVisibility, visibility < Threshold.unusableFaceVisibility { return true }
        if let blur = quality.blurScore, blur < Threshold.unusableBlurScore { return true }
        return false
    }
}

// MARK: - Interpretation

/// What a usable observation means for a project, in user-facing words.
/// Returning nil means the reading supports no action.
enum GlowPlanInterpretation {
    struct HairSilhouette: Equatable {
        let observation: GlowPlanObservation
        /// The outline to experiment with.
        let experiment: String
    }

    static func hairSilhouette(
        assessment: GlowPlanScanAssessment?,
        presentation: Set<GlowPlanPresentation>
    ) -> HairSilhouette? {
        guard let assessment else { return nil }
        let wantsSofter = presentation.contains(.softer) && !presentation.contains(.sharper)

        if let thirds = assessment.usable(GlowPlanFields.facialThirds) {
            switch thirds.value.scanGlowupKey {
            case "upperfacetoolarge":
                return HairSilhouette(observation: thirds, experiment: "a textured fringe or forward crop that covers a little of the forehead")
            case "upperfacetoosmall":
                return HairSilhouette(observation: thirds, experiment: "hair pushed up or back so more forehead shows")
            default:
                break
            }
        }

        if let length = assessment.usable(GlowPlanFields.faceLength) {
            switch length.value.scanGlowupKey {
            case "facetoolong":
                return HairSilhouette(observation: length, experiment: "fuller sides with a lower top, rather than extra height")
            case "facetooshort":
                return HairSilhouette(observation: length, experiment: "more height on top with closer sides")
            default:
                break
            }
        }

        guard let shape = assessment.usable(GlowPlanFields.faceShape) else { return nil }
        let experiment: String
        switch shape.value.scanGlowupKey {
        case "round":
            experiment = wantsSofter
                ? "soft texture on top with sides left a little fuller"
                : "more height on top with closer sides"
        case "rectangular", "oblong":
            experiment = "fuller sides and a lower, forward-textured top"
        case "diamond":
            experiment = "a side-swept or textured fringe with medium-length sides"
        case "triangular":
            experiment = "more volume on top and at the temples"
        case "oval", "square":
            experiment = wantsSofter
                ? "a softer, textured version of your current cut — your outline suits most styles"
                : "a cleaner, more structured version of your current cut — your outline suits most styles"
        default:
            return nil
        }
        return HairSilhouette(observation: shape, experiment: experiment)
    }

    /// Light brows are the only colour reading that supports a removable-product trial.
    static func browsReadLight(_ assessment: GlowPlanScanAssessment?) -> GlowPlanObservation? {
        guard let colour = assessment?.usable(GlowPlanFields.browColour) else { return nil }
        let key = colour.value.scanGlowupKey
        return ["blond", "blonde", "lightbrown", "red", "grey", "gray", "light"].contains(key) ? colour : nil
    }

    static func browsReadDark(_ assessment: GlowPlanScanAssessment?) -> GlowPlanObservation? {
        guard let colour = assessment?.usable(GlowPlanFields.browColour) else { return nil }
        let key = colour.value.scanGlowupKey
        return ["black", "darkbrown", "brown", "dark"].contains(key) ? colour : nil
    }

    /// Clear brow asymmetry changes brushing instructions; it never creates a plucking task.
    static func browAsymmetry(_ assessment: GlowPlanScanAssessment?) -> GlowPlanObservation? {
        guard let symmetry = assessment?.usable(GlowPlanFields.browSymmetry) else { return nil }
        return ["veryasymetical", "asymetical", "veryasymmetrical", "asymmetrical"].contains(symmetry.value.scanGlowupKey)
            ? symmetry : nil
    }

    static func softJawDefinition(_ assessment: GlowPlanScanAssessment?) -> GlowPlanObservation? {
        guard let jaw = assessment?.usable(GlowPlanFields.jawVisibility) else { return nil }
        return ["poor", "terrible", "normal"].contains(jaw.value.scanGlowupKey) ? jaw : nil
    }

    static func colourContrast(_ assessment: GlowPlanScanAssessment?) -> GlowPlanObservation? {
        assessment?.usable(GlowPlanFields.colourContrast)
    }
}
