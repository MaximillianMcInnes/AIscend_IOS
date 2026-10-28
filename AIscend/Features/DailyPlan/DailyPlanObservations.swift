//
//  DailyPlanObservations.swift
//  AIscend
//
//  Turns raw inputs into the observations a plan may build on. This is where
//  photo quality is judged: a turned head or bad light lowers confidence here,
//  and the rules downstream refuse to build strong recommendations on it.
//

import Foundation

enum PlanFaceField {
    static let faceShape = "front_profile.face.face_shape"
    static let facialThirds = "front_profile.face.facial_thirds"
    static let faceLength = "front_profile.face.width_height"
    static let browTilt = "front_profile.eyes.eyebrow_tilt"
    static let browPosition = "front_profile.eyes.eyebrow_setness"
    static let browColour = "front_profile.eyes.eyebrows_colour"
    static let browSymmetry = "front_profile.eyes.eyebrow_symmetry"
    static let eyeSpacing = "front_profile.eyes.eye_spacing"
    static let chinLength = "front_profile.jaw_area.chin_length"
    static let colourSeason = "colouring.seasonal_colour"

    static let all = [
        faceShape, facialThirds, faceLength, browTilt, browPosition, browColour,
        browSymmetry, eyeSpacing, chinLength, colourSeason
    ]

    /// Readings that depend on the head facing the camera squarely.
    static let poseSensitive: Set<String> = [faceShape, facialThirds, faceLength, browSymmetry, eyeSpacing, chinLength]
    /// Readings that depend on even, neutral light.
    static let lightSensitive: Set<String> = [browColour, colourSeason]
}

struct PhotoQualityAssessment: Hashable, Sendable {
    var poseReliable = true
    var lightingReliable = true
    var sharpnessReliable = true
    var faceFullyVisible = true
    var notes: [String] = []

    static func assess(_ scan: FaceScanPlanInput) -> PhotoQualityAssessment {
        var result = PhotoQualityAssessment()
        let yaw = abs(scan.yawDegrees ?? 0)
        let pitch = abs(scan.pitchDegrees ?? 0)
        let roll = abs(scan.rollDegrees ?? 0)
        let warnings = scan.qualityWarnings.map { $0.lowercased() }

        if yaw > 12 || pitch > 15 || roll > 10 || warnings.contains(where: { $0.contains("pose") || $0.contains("angle") || $0.contains("yaw") || $0.contains("tilt") }) {
            result.poseReliable = false
            result.notes.append("Your face scan was taken with your head turned or tilted, so face-shape and proportion readings are tentative. A straight-on retake would firm them up.")
        }
        if let visibility = scan.faceVisibility, visibility < 0.85 {
            result.faceFullyVisible = false
            result.notes.append("Part of your face was covered or out of frame, so some proportions couldn't be read reliably.")
        }
        if warnings.contains(where: { $0.contains("light") || $0.contains("dark") || $0.contains("exposure") || $0.contains("shadow") }) {
            result.lightingReliable = false
            result.notes.append("The lighting was uneven, so colour and skin readings from the face scan are less reliable.")
        }
        if warnings.contains(where: { $0.contains("blur") || $0.contains("sharp") || $0.contains("focus") }) {
            result.sharpnessReliable = false
            result.notes.append("The photo was a little blurry, so fine details like brows are less certain.")
        }
        return result
    }
}

enum PlanObservationBuilder {
    static func observations(from inputs: PlanInputs) -> (observations: [PlanObservation], qualityNotes: [String]) {
        var observations: [PlanObservation] = []
        var notes: [String] = []

        if let face = inputs.faceScan {
            let quality = PhotoQualityAssessment.assess(face)
            notes.append(contentsOf: quality.notes)
            observations.append(contentsOf: faceObservations(face, quality: quality))
        }

        if let skin = inputs.skinScan {
            let (skinObservations, skinNote) = skinObservationsAndNote(skin)
            observations.append(contentsOf: skinObservations)
            if let skinNote { notes.append(skinNote) }
        }

        observations.append(contentsOf: profileObservations(inputs))
        return (observations, notes)
    }

    // MARK: Face

    static func faceObservationID(_ field: String) -> String { "face.\(field)" }

    private static func faceObservations(_ scan: FaceScanPlanInput, quality: PhotoQualityAssessment) -> [PlanObservation] {
        var result: [PlanObservation] = []

        for field in PlanFaceField.all {
            guard let raw = scan.labels[field]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
                  let description = describe(field: field, raw: raw)
            else { continue }

            // One photo is an estimate; never claim more than moderate from it.
            var confidence: PlanConfidence = .moderate
            var caveat: String?
            if PlanFaceField.poseSensitive.contains(field), !quality.poseReliable || !quality.faceFullyVisible {
                confidence = .low
                caveat = "Head angle or framing affects this reading."
            }
            if PlanFaceField.lightSensitive.contains(field), !quality.lightingReliable {
                confidence = .low
                caveat = "Lighting affects this reading."
            }
            if field.contains("eyebrow"), !quality.sharpnessReliable {
                confidence = .low
                caveat = "The photo was slightly blurry around the brows."
            }

            result.append(
                PlanObservation(
                    id: faceObservationID(field),
                    source: .faceScan,
                    sourceRecordID: scan.scanID,
                    recordedAt: scan.capturedAt,
                    field: field,
                    label: description.label,
                    value: description.value,
                    rawValue: raw,
                    kind: field == PlanFaceField.colourSeason ? .inferred : .observed,
                    confidence: confidence,
                    caveat: caveat
                )
            )
        }

        if let skinScore = scan.skinScore, skinScore.isFinite {
            result.append(
                PlanObservation(
                    id: "face.Scores.skin",
                    source: .faceScan,
                    sourceRecordID: scan.scanID,
                    recordedAt: scan.capturedAt,
                    field: "Scores.skin",
                    label: "Skin estimate",
                    value: "\(Int(skinScore.rounded()))/100 overall skin estimate (no detail on which concern)",
                    rawValue: String(format: "%.1f", skinScore),
                    kind: .inferred,
                    confidence: quality.lightingReliable ? .moderate : .low,
                    caveat: quality.lightingReliable ? nil : "Lighting affects this estimate."
                )
            )
        }
        return result
    }

    /// Plain-language label/value for a backend face field. Returns nil for values the
    /// plan has no use for, so they never surface as evidence.
    static func describe(field: String, raw: String) -> (label: String, value: String)? {
        let key = raw.scanGlowupKey
        switch field {
        case PlanFaceField.faceShape:
            return ("Face shape", "\(raw.capitalized) outline")
        case PlanFaceField.facialThirds:
            switch key {
            case "upperfacetoolarge": return ("Facial thirds", "Forehead third is larger than the other two")
            case "upperfacetoosmall": return ("Facial thirds", "Forehead third is smaller than the other two")
            case "lowerthirdtoolong": return ("Facial thirds", "Lower third (nose to chin) is the longest")
            case "lowerthirdtoosmall": return ("Facial thirds", "Lower third (nose to chin) is the shortest")
            case "midfacetoolong": return ("Facial thirds", "Middle third is the longest")
            case "midfacetoosmall": return ("Facial thirds", "Middle third is the shortest")
            default: return ("Facial thirds", "Roughly even thirds")
            }
        case PlanFaceField.faceLength:
            switch key {
            case "facetoolong": return ("Face length", "Face is long relative to its width")
            case "facetooshort": return ("Face length", "Face is short relative to its width")
            default: return ("Face length", "Balanced length to width")
            }
        case PlanFaceField.browTilt:
            switch key {
            case "negative": return ("Brow tilt", "Brows slope down toward the outer ends")
            case "positive": return ("Brow tilt", "Brows lift toward the outer ends")
            default: return ("Brow tilt", "Brows sit roughly level")
            }
        case PlanFaceField.browPosition:
            switch key {
            case "low": return ("Brow position", "Brows sit close to the upper lid")
            case "high": return ("Brow position", "Brows sit high above the eye")
            default: return ("Brow position", "Brows sit at a mid height")
            }
        case PlanFaceField.browColour:
            return ("Brow colour", "\(raw.capitalized) brows")
        case PlanFaceField.browSymmetry:
            switch key {
            case "veryasymetical", "asymetical": return ("Brow symmetry", "Left and right brows differ in shape or height")
            case "slightlyasymetical": return ("Brow symmetry", "Brows differ slightly")
            default: return ("Brow symmetry", "Brows closely match")
            }
        case PlanFaceField.eyeSpacing:
            switch key {
            case "toofarapart": return ("Eye spacing", "Eyes set wider than average for face width")
            case "tooclose": return ("Eye spacing", "Eyes set closer than average for face width")
            default: return ("Eye spacing", "Average eye spacing")
            }
        case PlanFaceField.chinLength:
            switch key {
            case "tooshort": return ("Chin length", "Chin is short relative to the lower face")
            case "toolong": return ("Chin length", "Chin is long relative to the lower face")
            default: return ("Chin length", "Average chin length")
            }
        case PlanFaceField.colourSeason:
            return ("Colour season", "\(raw) colouring (estimated from skin, hair and eye colour)")
        default:
            return nil
        }
    }

    // MARK: Skin

    static func skinObservationID(_ key: String) -> String { "skin.\(key)" }

    private static func skinObservationsAndNote(_ scan: SkinScanPlanInput) -> ([PlanObservation], String?) {
        let lightingIssue = scan.warnings.contains { warning in
            let lower = warning.lowercased()
            return lower.contains("light") || lower.contains("dark") || lower.contains("exposure") || lower.contains("glare")
        }
        let observations = scan.metrics.compactMap { metric -> PlanObservation? in
            // Unreliable scorer output is not evidence. It isn't shown or used.
            guard metric.isReliable, let concern = metric.concernScore, concern.isFinite else { return nil }
            var confidence: PlanConfidence
            switch metric.confidence {
            case .some(let value) where value >= 0.75: confidence = .high
            case .some(let value) where value >= 0.5: confidence = .moderate
            case .some: confidence = .low
            case .none: confidence = .moderate
            }
            if lightingIssue { confidence = confidence.lowered }
            return PlanObservation(
                id: skinObservationID(metric.key),
                source: .skinScan,
                sourceRecordID: scan.scanID,
                recordedAt: scan.capturedAt,
                field: "metrics.\(metric.key)",
                label: metric.displayName,
                value: "\(severityWord(concern)) (\(String(format: "%.1f", concern))/10 visibility)",
                rawValue: String(format: "%.2f", concern),
                kind: .observed,
                confidence: confidence,
                caveat: lightingIssue ? "Lighting in this skin scan was uneven." : nil
            )
        }
        let note = lightingIssue
            ? "Your latest Skin Labs photo had uneven lighting, so skin readings are treated more cautiously."
            : nil
        return (observations, note)
    }

    static func severityWord(_ concern: Double) -> String {
        switch concern {
        case ..<2: "Barely visible"
        case ..<4: "Mild"
        case ..<6.5: "Moderate"
        default: "Clearly visible"
        }
    }

    // MARK: Profile and tracking

    private static func profileObservations(_ inputs: PlanInputs) -> [PlanObservation] {
        var result: [PlanObservation] = []
        func reported(_ id: String, _ label: String, _ value: String, source: ObservationSource = .profile) {
            result.append(
                PlanObservation(
                    id: id, source: source, sourceRecordID: nil, recordedAt: nil,
                    field: id, label: label, value: value, rawValue: value,
                    kind: .reported, confidence: .high, caveat: nil
                )
            )
        }

        if !inputs.goals.isEmpty {
            reported("profile.goals", "Your goals", inputs.goals.map(\.title).joined(separator: ", "))
        }
        if let bed = inputs.plannedBedMinutes, let wake = inputs.plannedWakeMinutes {
            reported(
                "profile.sleep_schedule", "Planned sleep",
                "Bed \(PlanClock.label(bed)), wake \(PlanClock.label(wake))"
            )
        }
        reported("profile.sleep_goal", "Sleep goal", PlanClock.duration(inputs.sleepGoalMinutes))
        reported("profile.water_goal", "Water goal", WaterUnitFormatter.format(ml: inputs.waterGoalMl, unit: .ml) + " a day")

        let preferences = inputs.preferences
        if let sensitivity = preferences.sensitivity {
            reported("profile.sensitivity", "Skin sensitivity", sensitivity == .sensitive ? "Reacts easily" : "Not usually sensitive")
        }
        if let actives = preferences.currentActives {
            reported(
                "profile.actives", "Current actives",
                actives.isEmpty ? "None" : actives.map(\.shortTitle).sorted().joined(separator: ", ")
            )
        }
        if let sunscreen = preferences.usesDailySunscreen {
            reported("profile.sunscreen", "Daily sunscreen", sunscreen ? "Already most mornings" : "Not yet a habit")
        }
        if let facialHair = preferences.facialHair {
            reported("profile.facial_hair", "Facial hair", facialHair.title)
        }
        if let glasses = preferences.wearsGlasses {
            reported("profile.glasses", "Glasses", glasses ? "Wears glasses" : "Doesn't wear glasses")
        }
        if inputs.recentSleepNights >= 3, let average = inputs.recentSleepAverageMinutes {
            reported(
                "tracking.sleep_average", "Logged sleep",
                "About \(PlanClock.duration(average)) in bed on average over \(inputs.recentSleepNights) nights (your estimates)",
                source: .tracking
            )
        }
        if inputs.recentSleepNights >= 4, let spread = inputs.wakeTimeSpreadMinutes {
            reported(
                "tracking.wake_spread", "Wake-time spread",
                "Wake times varied by about \(PlanClock.duration(spread)) across logged nights",
                source: .tracking
            )
        }
        return result
    }
}

enum PlanClock {
    static func label(_ minutesOfDay: Int) -> String {
        let value = ((minutesOfDay % 1440) + 1440) % 1440
        var components = DateComponents()
        components.hour = value / 60
        components.minute = value % 60
        let date = Calendar.current.date(from: components) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func duration(_ minutes: Int) -> String {
        let safe = max(minutes, 0)
        let hours = safe / 60
        let remainder = safe % 60
        if hours == 0 { return "\(remainder)m" }
        if remainder == 0 { return "\(hours)h" }
        return "\(hours)h \(remainder)m"
    }
}
