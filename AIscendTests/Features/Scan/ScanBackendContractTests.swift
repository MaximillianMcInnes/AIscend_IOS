//
//  ScanBackendContractTests.swift
//  AIscendTests
//
//  Pins the app to the face-scan backend's current response contract: the
//  `{data, email}` success envelope, the `{success: false, error: {code}}`
//  failure envelope, the debug-style 500, and the literal label values the
//  glow-up routine is built from.
//

import Foundation
import Testing
@testable import AIscend

struct ScanBackendFailureTests {
    private func parse(_ json: String) -> ScanBackendFailure.Parsed? {
        ScanBackendFailure.parse(Data(json.utf8))
    }

    @Test func everyDocumentedErrorCodeIsRecognised() {
        for code in ScanBackendErrorCode.allCases {
            let parsed = parse(#"{"success": false, "error": {"code": "\#(code.rawValue)", "message": "x"}}"#)
            #expect(parsed?.code == code)
        }
    }

    @Test func debugStyle500NeverExposesTheRawException() {
        let parsed = parse(#"{"error": "face_scan_failed", "exception_type": "KeyError", "message": "'side_profile' at line 88"}"#)
        #expect(parsed == ScanBackendFailure.Parsed(code: .unexpectedError, message: nil))

        let error = ScanBackendFailure.error(for: parsed!, statusCode: 500)
        #expect(error == .server(code: .unexpectedError, statusCode: 500))
        #expect(error.errorDescription?.contains("side_profile") == false)
    }

    @Test func photoCodeNamingASlotFlagsThatPhoto() throws {
        let parsed = try #require(parse(#"{"success": false, "error": {"code": "NO_FACE_DETECTED", "message": "No face detected in side image"}}"#))
        guard case .photoRejected(let issues) = ScanBackendFailure.error(for: parsed, statusCode: 422) else {
            Issue.record("Expected a per-photo rejection")
            return
        }
        #expect(issues.map(\.slot) == [.side])
    }

    @Test func photoCodeWithoutASlotStaysACodedError() throws {
        let parsed = try #require(parse(#"{"success": false, "error": {"code": "LANDMARK_EXTRACTION_FAILED", "message": "Could not extract landmarks"}}"#))
        let error = ScanBackendFailure.error(for: parsed, statusCode: 422)
        #expect(error == .server(code: .landmarkExtractionFailed, statusCode: 422))
        #expect(error.alertTitle == "Your features couldn't be mapped")
    }

    @Test func retryabilityMatchesWhatTheUserCanDo() {
        #expect(!ScanBackendErrorCode.noFaceDetected.isRetryable)
        #expect(!ScanBackendErrorCode.badAuth.isRetryable)
        #expect(ScanBackendErrorCode.modelFailure.isRetryable)
        #expect(ScanBackendErrorCode.storageFailure.isRetryable)
        #expect(ScanBackendErrorCode.validationError.isRetryable)
    }

    @Test func successEnvelopeIsNotAFailure() {
        #expect(parse(#"{"data": {"Scores": {"overall": 70}}, "email": "a@b.co"}"#) == nil)
    }
}

struct ScanGlowupContractTests {
    /// Shaped exactly like the current backend success response.
    static let contractResponse = """
    {
      "email": "user@example.com",
      "data": {
        "Scores": {"overall": 104, "potential": 99, "eyes": -3, "jaw": 61, "side_profile": 70, "skin": 52},
        "landmark_scores": {"harmony": 71, "dimorphism": null, "angularity": 64, "symmetry": 58},
        "colouring": {
          "skin_tone": "medium", "undertone": "warm", "skin_saturation": "balanced", "contrast": "high",
          "seasonal_colour": "Dark Autumn", "Hair colour": "Dark Brown",
          "samples": {"skin_rgb": [190, 150, 120], "hair_rgb": [40, 30, 20], "brow_rgb": [50, 40, 30], "eye_rgb": [80, 60, 40]}
        },
        "front_profile": {
          "face": {
            "face_shape": "Round", "FWHR": "ideal", "width_height": "ideal", "cheekbones": "N/A",
            "cheekbone_prominence": "flat", "facial_thirds": "lower third too small", "facial_symmetry": "N/A",
            "philtrum": "ideal", "nose_width": "ideal", "nose_length": "ideal", "nose_symmetry": "symmetrical",
            "nose_symmetry_score": 0.95
          },
          "eyes": {
            "eye_spacing": "ideal", "eye_length_height_ratio": "ideal", "eyebrows_colour": "dark brown",
            "eyebrow_tilt": "negative", "eyebrow_setness": "Mid", "eyebrow_type": "Straight Brows / High-Arch Brows",
            "eyebrow_symmetry": "Asymetical", "canthal_tilt": "neutral"
          },
          "lips": {"cupids_bow": "present", "size": "ideal", "width": "ideal", "fullness": "Full", "type": "Natural", "colour": "Rose"},
          "jaw_area": {
            "visibility": "poor", "chin_length": "ideal", "chin_width": "ideal", "chin": "too round",
            "jaw_width": 0.41, "bigonial_width": 0.44, "jaw_to_bigonial_ratio": 0.93, "jaw_to_bigonial_classification": "tapered"
          }
        },
        "ratios": {"facial_thirds": 33.3333, "chin_projection": 0, "fwhr": 1.9},
        "side_profile": {
          "face": {
            "ramus": "Average ramus", "mandible": "recessed", "chin_projection": "Projected",
            "gonial_angle": "ideal", "over / under bite": "Balanced", "jaw_visibility": "mid", "facial_convexity": "convex"
          },
          "nose": {"nose_bump": "Absent", "nose_shape": "Straight", "brow_ridge_prominence": "Prominent"}
        }
      }
    }
    """

    private func record() throws -> PersistedScanRecord {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.contractResponse.utf8))
        return PersistedScanRecord(payload: payload, meta: ScanResultMeta(scanId: "scan-1"), savedAt: nil)
    }

    @Test func unclampedModelScoresArePinnedToTheScale() throws {
        let record = try record()
        #expect(record.payload.result.scores.overall == 100)
        #expect(record.payload.result.scores.eyes == 0)
        #expect(record.payload.scores.overall == 100)
        #expect(record.payload.scores.eyes == 0)
        #expect(record.payload.result.scores.skin == 52)
    }

    @Test func naPlaceholdersAreDroppedNotShownAsLabels() throws {
        let record = try record()
        let faceIDs = record.payload.result.frontProfile.face.map(\.id)
        #expect(!faceIDs.contains("cheekbones"))
        #expect(!faceIDs.contains("facial_symmetry"))
        #expect(faceIDs.contains("face_shape"))
    }

    @Test func findingsComeFromRealLabels() throws {
        let findings = ScanGlowupFindings.findings(in: try record().payload)
        let improve = Set(findings.filter { $0.kind == .improve }.map { "\($0.path)=\($0.value)" })

        #expect(improve.contains("front_profile.eyes.eyebrow_tilt=negative"))
        #expect(improve.contains("front_profile.eyes.eyebrow_symmetry=Asymetical"))
        #expect(improve.contains("front_profile.eyes.eyebrow_type=High-Arch Brows"))
        #expect(improve.contains("front_profile.jaw_area.visibility=poor"))
        #expect(improve.contains("front_profile.jaw_area.chin=too round"))
        #expect(improve.contains("front_profile.face.facial_thirds=lower third too small"))
        #expect(improve.contains("side_profile.face.mandible=recessed"))
        #expect(improve.contains("colouring.seasonal_colour=Dark Autumn"))
        #expect(improve.contains("Scores.skin=52/100"))

        // Strengths are insights, never tasks.
        let keep = Set(findings.filter { $0.kind == .keep }.map(\.path))
        #expect(keep.contains("front_profile.eyes.eyebrow_type"))
        #expect(keep.contains("side_profile.nose.nose_shape"))

        // Known-defective or absent fields never drive the plan.
        let paths = Set(findings.map(\.path))
        #expect(!paths.contains("side_profile.face.chin_projection"))
        #expect(!paths.contains("front_profile.face.cheekbones"))
        #expect(!paths.contains("front_profile.face.facial_symmetry"))
    }

    @Test func tasksAreCappedDeduplicatedAndHighPriorityFirst() throws {
        let tasks = ScanGeneratedRoutineGenerator.tasks(from: try record(), userId: "user-1")
        let daily = tasks.filter { $0.frequency == .daily || $0.frequency == .am }
        let weekly = tasks.filter { $0.frequency == .weekly }

        #expect(!tasks.isEmpty)
        #expect(daily.count <= ScanGeneratedRoutineGenerator.maximumDailyTasks)
        #expect(weekly.count <= ScanGeneratedRoutineGenerator.maximumWeeklyTasks)
        #expect(Set(tasks.map(\.id)).count == tasks.count)
        #expect(Set(tasks.map(\.description)).count == tasks.count)
        #expect(daily.first?.priority == .high)
        // Every task is tied to a value the backend actually returned.
        #expect(tasks.allSatisfy { !$0.triggerValue.isEmpty && $0.triggerValue != "N/A" })
    }

    @Test func skinPlanDoesNotClaimClearSkinWithoutASkinAnalysis() throws {
        let input = buildGlowupInputFromScanResult(scanResult: try record())
        #expect(input.skincareRoutine?.acneLevel == "Not analysed")
        #expect(input.skincareRoutine?.weekly.contains { $0.reason.lowercased().contains("clear skin") } == false)
    }

    @Test func planSectionsShowBackendLabelsNotRawRatios() throws {
        let input = buildGlowupInputFromScanResult(scanResult: try record())
        let jaw = try #require(input.sections.first { $0.key == .jaw })
        #expect(jaw.observedSignals.contains { $0.label == "Jaw definition" && $0.value == "poor" })
        #expect(jaw.personalisedTips.contains { $0.hasPrefix("Jaw definition (poor)") })

        let allSignals = input.sections.flatMap(\.observedSignals)
        #expect(!allSignals.contains { $0.id.hasPrefix("ratios.") || $0.id.contains("chin_projection") })
    }
}
