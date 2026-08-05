import Foundation
import Testing
@testable import AIscend

@Suite("Normalized scan result decoding")
struct ScanNormalizedResultTests {
    @Test func realBackendEnvelopeNormalizesEverySupportedBranch() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.realResponse.utf8))
        let result = payload.result

        #expect(result.scores.overall == 77.17)
        #expect(result.scores.regularOverall == 85)
        #expect(result.scores.potential == 95)
        #expect(result.scores.eyes == 72)
        #expect(result.scores.jaw == 87)
        #expect(result.scores.sideProfile == 85)
        #expect(result.scores.skin == 78)

        #expect(result.landmarkScores.angularity == 67)
        #expect(result.landmarkScores.dimorphism == 46.4)
        #expect(result.landmarkScores.harmony == 63.34)
        #expect(result.landmarkScores.symmetry == 90)

        let supportedIDs = Set(result.ratioRankings.filter(\.supported).map(\.id))
        #expect(supportedIDs == Self.expectedSupportedRankingIDs)
        #expect(result.ratioRankings.count == Self.expectedSupportedRankingIDs.count + 1)

        let neckWidth = try #require(result.ratioRankings.first { $0.id == "neck_width" })
        #expect(neckWidth.supported == false)
        #expect(neckWidth.value == nil)
        #expect(neckWidth.points == nil)
        #expect(neckWidth.rank == nil)
        #expect(neckWidth.unsupportedReason == "Neck width is not available from the front-face landmark-only battle input.")

        let thirds = try #require(result.ratioRankings.first { $0.id == "facial_thirds" })
        #expect(thirds.details.first { $0.id == "upper" }?.value?.numberValue == 29.4255)
        #expect(thirds.details.first { $0.id == "middle" }?.value?.numberValue == 30.4047)
        #expect(thirds.details.first { $0.id == "lower" }?.value?.numberValue == 40.1698)
        #expect(thirds.details.first { $0.id == "classification" }?.formattedValue == "midface too small")

        let fwhr = try #require(result.ratioRankings.first { $0.id == "fwhr" })
        #expect(fwhr.displayName == "Facial Width-to-Height Ratio")
        #expect(fwhr.details.first { $0.id == "bizygomatic_width" }?.value?.numberValue == 1.4778)
        #expect(fwhr.details.first { $0.id == "midbrow_to_upper_lip_height" }?.value?.numberValue == 0.8783)

        let deviation = try #require(result.ratioRankings.first { $0.id == "deviation_iaa_to_jfa" })
        #expect(deviation.displayName == "IAA-to-Jaw Angle Deviation")
        #expect(deviation.details.first { $0.id == "ipsilateral_alar_angle" }?.value?.numberValue == 93.572)
        #expect(deviation.details.first { $0.id == "jaw_frontal_angle" }?.value?.numberValue == 83.6103)

        let harmonyMetrics = ScanResultPagePresentation.metrics(for: .harmony, result: result)
        #expect(harmonyMetrics.first { $0.id == "cheekbone_prominence" }?.value == "prominent")
        #expect(harmonyMetrics.first { $0.id == "cheekbone_prominence" }?.technicalNumber == 1.5382824056635618)
        #expect(harmonyMetrics.first { $0.id == "cheekbone_setness" }?.value == "low set")
        #expect(harmonyMetrics.first { $0.id == "cheekbone_setness" }?.technicalNumber == 47.8339)
        #expect(harmonyMetrics.first { $0.id == "fwhr" }?.value == "ideal")
        #expect(harmonyMetrics.first { $0.id == "fwhr" }?.technicalNumber == 1.6825)
        #expect(harmonyMetrics.first { $0.id == "face_length" }?.technicalNumber == 1.2303)
        #expect(harmonyMetrics.first { $0.id == "nose_length_ratio" }?.value == "too long")
        #expect(harmonyMetrics.first { $0.id == "nose_length_ratio" }?.technicalNumber == 0.6593)
        #expect(harmonyMetrics.first { $0.id == "nose_symmetry" }?.technicalNumber == 0.6398)
        #expect(harmonyMetrics.first { $0.id == "facial_thirds" }?.details.first { $0.id == "upper" }?.value?.numberValue == 29.4255)

        #expect(result.sideProfile.face.first { $0.id == "over / under bite" }?.formattedValue == "Balanced")
        #expect(result.sideProfile.face.first { $0.id == "facial_convexity" }?.formattedValue == "convex")
        #expect(result.sideProfile.nose.first { $0.id == "nose_shape" }?.formattedValue == "Straight")

        #expect(result.colouring.contrast == "low")
        #expect(result.colouring.skinSaturation == "muted")
        #expect(result.colouring.seasonalColour == "Soft Summer")
        #expect(result.colouring.hairColour == "Dark Brown")
        #expect(result.colouring.skinTone == "deep")
        #expect(result.colouring.undertone == "neutral")
        #expect(result.colouring.samples["eye_rgb"] == [31, 28, 19])

        #expect(result.harmonyMetadata.rankedRatioCount == 24)
        #expect(result.dimorphismSubscores.eyeHeightWidth == 98.4)
        #expect(payload.raw["combined_rating"] == nil)
        #expect(payload.rootRaw["data"] != nil)
    }

    @Test func dataBranchesWinAndRootBranchesOnlyFillAbsences() throws {
        let result = try JSONDecoder().decode(ScanResult.self, from: Data(Self.priorityResponse.utf8))

        #expect(result.scores.regularOverall == 91)
        #expect(result.landmarkScores.harmony == 88)
        #expect(result.facialRatios.first { $0.id == "fwhr" }?.value == 1.91)
        #expect(result.ratioRankings.first { $0.id == "fwhr" }?.rank == 1)
        #expect(result.sideProfile.face.first { $0.id == "over / under bite" }?.formattedValue == "Balanced")
    }

    @Test func formattersUseStableBackendMetricNamesAndUnits() {
        #expect(ScanDisplayNameFormatter.displayName(for: "jaw_frontal_angle") == "Jaw Frontal Angle")
        #expect(ScanDisplayNameFormatter.displayName(for: "chin_to_philtrum_ratio") == "Chin-to-Philtrum Ratio")
        #expect(ScanDisplayNameFormatter.displayName(for: "fwhr") == "Facial Width-to-Height Ratio")
        #expect(ScanDisplayNameFormatter.displayName(for: "deviation_iaa_to_jfa") == "IAA-to-Jaw Angle Deviation")
        #expect(ScanResultValueFormatter.percentage(46.915) == "46.92%")
        #expect(ScanResultValueFormatter.degrees(36.5289) == "36.53°")
        #expect(ScanResultValueFormatter.metric(value: nil, id: "neck_width", unit: "%", supported: false) == "Unavailable")
    }

    @Test func explicitUnsupportedStateDiscardsStaleNumericFields() throws {
        let response = #"""
        {
          "data": {
            "Scores": {"overall": 80},
            "ratio_rankings": {
              "neck_width": {
                "supported": false,
                "value": 0,
                "points": 0,
                "rank": 0,
                "unsupported_reason": "Not measured by this scan."
              }
            }
          }
        }
        """#
        let result = try JSONDecoder().decode(ScanResult.self, from: Data(response.utf8))
        let metric = try #require(result.ratioRankings.first)

        #expect(metric.supported == false)
        #expect(metric.value == nil)
        #expect(metric.points == nil)
        #expect(metric.rank == nil)
        #expect(metric.unsupportedReason == "Not measured by this scan.")
    }

    private static let expectedSupportedRankingIDs: Set<String> = [
        "cupids_bow_depth", "jaw_frontal_angle", "nose_tip_position", "eyebrow_setness",
        "facial_thirds", "canthal_tilt", "fwhr", "bigonial_width_percent", "eyebrow_tilt",
        "intercanthal_nasal_width_ratio", "lower_third_proportion", "eye_separation_ratio",
        "eye_aspect_ratio", "lower_lip_to_upper_lip_ratio", "midface_ratio", "mouth_to_nose_width",
        "eyebrow_low_setedness", "jaw_slope", "face_length", "cheekbone_setness",
        "chin_to_philtrum_ratio", "mouth_corner_position", "deviation_iaa_to_jfa", "bitemporal_width"
    ]

    private static let priorityResponse = #"""
    {
      "landmark_ratings": {"harmony": 12},
      "ratios": {"fwhr": 9.9},
      "regular_ratings": {"overall": 44, "face": {"scores": {"overall": 44}}},
      "data": {
        "Scores": {"overall": 91},
        "landmark_ratings": {"harmony": 88},
        "ratios": {"fwhr": 1.91},
        "ratio_rankings": {"fwhr": {"value": 1.91, "unit": "", "points": 10, "rank": 1, "supported": true}},
        "side_profile": {"face": {"over / under bite": "Balanced"}}
      }
    }
    """#

    // Redacted production-shaped response captured from the real scan pipeline on 2026-07-20.
    private static let realResponse = #"""
    {
      "status": "completed",
      "scan_id": "redacted-scan-id",
      "uid": "redacted-user-id",
      "email": "redacted@example.com",
      "subscription": "paid",
      "data": {
        "success": true,
        "scan_id": "redacted-scan-id",
        "combined_rating": {
          "overall": 77.17,
          "summary": "Combined landmark and regular model ratings are available."
        },
        "landmark_ratings": {
          "harmony": 63.34,
          "angularity": 67,
          "symmetry": 90,
          "overall": 69.346,
          "dimorphism": 46.4
        },
        "ratios": {"fwhr": 1.6825217004210713, "facialConvexityAngle": 155.796},
        "regular_ratings": {
          "overall": 85,
          "skin": {},
          "face": {"scores": {"side_profile": 85, "overall": 85, "skin": 78, "eyes": 72, "potential": 95, "jaw": 87}},
          "recommendations": []
        },
        "model_ratings": {
          "overall": 85,
          "skin": {},
          "face": {"scores": {"side_profile": 85, "overall": 85, "skin": 78, "eyes": 72, "potential": 95, "jaw": 87}},
          "recommendations": []
        },
        "metadata": {"landmarks_used": true, "pipeline_version": "2026-06-landmark-first"},
        "data": {
          "Scores": {"side_profile": 85, "overall": 85, "skin": 78, "eyes": 72, "potential": 95, "jaw": 87},
          "classifications": {"jaw_to_bigonial": "tapered"},
          "colouring": {
            "contrast": "low",
            "skin_saturation": "muted",
            "seasonal_colour": "Soft Summer",
            "Hair colour": "Dark Brown",
            "skin_tone": "deep",
            "undertone": "neutral",
            "samples": {"eye_rgb": [31, 28, 19], "brow_rgb": [24, 22, 13], "hair_rgb": [2, 5, 2], "skin_rgb": [19, 16, 15]}
          },
          "front_profile": {
            "face": {"width_height": "ideal", "facial_symmetry": "Good", "cheekbones": "low set", "cheekbone_prominence": "prominent", "face_shape": "Square", "nose_width": "Too wide", "nose_symmetry": "asymmetrical", "nose_symmetry_score": 0.6398, "FWHR": "ideal", "philtrum": "too long", "nose_length": "too long", "facial_thirds": "midface too small"},
            "eyes": {"eye_spacing": "ideal", "eyebrow_tilt": "neutral", "eyebrow_setness": "Low", "eyebrows_colour": "black", "eyebrow_type": "Straight Brows", "eyebrow_symmetry": "Symetical", "canthal_tilt": "neutral"},
            "jaw_area": {"chin_length": "ideal", "bigonial_width": 1.3110848223726195, "chin": "too round", "jaw_to_bigonial_classification": "tapered", "visibility": "great", "chin_width": "ideal", "jaw_width": 1.1797881184734882, "jaw_to_bigonial_ratio": 0.8998564382268351},
            "lips": {"cupids_bow": "present", "colour": "Plum", "type": "Thin", "size": "top lip too thin", "width": "ideal", "fullness": "Thin"}
          },
          "side_profile": {
            "nose": {"nose_shape": "Straight", "brow_ridge_prominence": "Prominent", "nose_bump": "Absent"},
            "face": {"over / under bite": "Balanced", "chin_projection": "Projected", "mandible": "neutral", "facial_convexity": "convex", "ramus": "Tall ramus", "jaw_visibility": "mid", "gonial_angle": "ideal"}
          },
          "landmark_ratings": {"harmony": 63.34, "angularity": 67, "symmetry": 90, "overall": 69.346, "dimorphism": 46.4},
          "harmony_details": {"max_points": 297.76, "total_points": 48.92, "ranked_ratio_count": 24, "min_points": -381.11, "geometry_version": "2026-07-17-v3", "gender_profile": "male"},
          "subscores": {"dimorphism": {"eyebrow_tilt": 0, "lower_third_dominance": 0, "brow_height_eye_distance": 0, "eye_height_width": 98.4, "eyebrow_thickness": 92.8, "nose_width_ratio": 36.7, "palpebral_fissure_length": 100}},
          "ratios": {
            "eyebrow_tilt_deg": 1.4444278347912594,
            "chin_to_philtrum_ratio": 2.423,
            "cupids_bow_depth": 0.0242,
            "intercanthal_nasal_width_ratio": 0.9279,
            "facial_thirds_proportions": {"midface_proportion": 0.3040469192900414, "upper_face_proportion": 0.294255207681055, "lower_third_proportion": 0.40169787302890364},
            "bigonial_width": 1.3110848223726195,
            "bigonial_width_percent": 88.7211,
            "face_height_width": 1.2302955582452095,
            "canthal_tilt_slope": -0.0006632110729943054,
            "left_palpebral_fissure_ratio": 3.1007876019572733,
            "facialConvexityAngle": 155.796,
            "nose_tip_position": 0.5512,
            "jaw_to_bigonial_ratio": 0.8998564382268351,
            "right_palpebral_fissure_ratio": 3.0773694493607535,
            "chin_width": 0.47740798156101955,
            "gonial_angle": 128.80609775430764,
            "eyebrow_tilt": 1.4444,
            "chin_square_score": 0.3022364644360029,
            "fwhr": 1.6825217004210713,
            "nose_width": 0.28233914557051243,
            "eye_aspect_ratio": 3.0891,
            "cheekbone_setness_percent": 47.8338708491571,
            "lip_ratio": 1.548,
            "eyebrow_low_setedness": 0.0983,
            "eyebrow_setness_face_height_ratio": 0.1393188774668818,
            "cheekbone_setness": 47.8339,
            "jaw_frontal_angle": 83.6103,
            "ramus_faceheight_ratio": 0.7224541639907697,
            "canthal_tilt": -0.0379,
            "eye_separation_ratio": 46.915,
            "mouth_corner_position": 0.3065,
            "nose_length_ratio": 0.6593,
            "deviation_iaa_to_jfa": 9.9617,
            "palpebral_fissure_face_width_ratio": 0.20736540121230165,
            "eye_spacing": 0.4691499439310629,
            "mouth_to_nose_width": 1.3343,
            "face_length": 1.2303,
            "eyebrow_setness": 1.8019,
            "midface_ratio": 0.9624,
            "chin_roundness": 0.3192112147808075,
            "lower_third_proportion": 40.1698,
            "palpebral_fissure_ratio": 3.0890785256590134,
            "chin_projection": 0,
            "jaw_width": 1.1797881184734882,
            "philtrum_chin_ratio": 2.7418704022767386,
            "jaw_slope": 36.5289,
            "cheekbone_prominence": 1.5382824056635618,
            "lower_lip_to_upper_lip_ratio": 1.548,
            "bitemporal_width": 96.1455,
            "facial_thirds": 40.1698,
            "chin_length": 2.1670369592382825
          },
          "ratio_rankings": {
            "cupids_bow_depth": {"unit": "", "supported": true, "points": 2.5, "rank": 2, "value": 0.0242},
            "jaw_frontal_angle": {"supported": true, "value": 83.6103, "unit": "degrees", "rank": 2, "details": {"chin_anchor": 152, "right_anchor": 323, "left_anchor": 93}, "points": 8.24},
            "nose_tip_position": {"unit": "", "supported": true, "points": 7.5, "rank": 1, "value": 0.5512},
            "neck_width": {"points": null, "unit": "%", "rank": null, "value": null, "reason": "Neck width is not available from the front-face landmark-only battle input.", "supported": false},
            "eyebrow_setness": {"points": -11.9, "unit": "", "rank": 6, "value": 1.8019, "supported": true},
            "facial_thirds": {"unit": "%", "supported": true, "points": 9.91, "details": {"upper": 29.4255, "classification": "midface too small", "middle": 30.4047, "lower": 40.1698, "worst_third": "lower"}, "rank": 3, "value": 40.1698},
            "canthal_tilt": {"unit": "degrees", "points": -3.71, "supported": true, "rank": 5, "value": -0.0379},
            "fwhr": {"unit": "", "supported": true, "points": -85, "details": {"midbrow_to_upper_lip_height": 0.8783, "bizygomatic_width": 1.4778}, "rank": 7, "value": 1.6825},
            "bigonial_width_percent": {"supported": true, "value": 88.7211, "unit": "%", "rank": 1, "points": 20.59},
            "eyebrow_tilt": {"unit": "degrees", "points": 5, "supported": true, "rank": 2, "value": 1.4444},
            "intercanthal_nasal_width_ratio": {"unit": "", "points": 8, "supported": true, "rank": 2, "value": 0.9279},
            "lower_third_proportion": {"points": 1.25, "unit": "%", "rank": 3, "value": 40.1698, "supported": true},
            "eye_separation_ratio": {"unit": "%", "points": 12.2, "supported": true, "rank": 1, "value": 46.915},
            "eye_aspect_ratio": {"points": 18.3, "unit": "", "rank": 1, "value": 3.0891, "supported": true},
            "lower_lip_to_upper_lip_ratio": {"points": 5, "unit": "", "rank": 1, "value": 1.548, "supported": true},
            "midface_ratio": {"unit": "", "points": 11.9, "supported": true, "rank": 1, "value": 0.9624},
            "mouth_to_nose_width": {"unit": "", "supported": true, "points": 6.18, "rank": 3, "value": 1.3343},
            "eyebrow_low_setedness": {"unit": "", "supported": true, "points": 8, "rank": 2, "value": 0.0983},
            "jaw_slope": {"unit": "degrees", "supported": true, "points": 12, "rank": 2, "value": 36.5289},
            "face_length": {"unit": "", "supported": true, "points": 2.5, "rank": 4, "value": 1.2303},
            "cheekbone_setness": {"unit": "%", "supported": true, "points": -5, "rank": 7, "value": 47.8339},
            "chin_to_philtrum_ratio": {"points": 12.96, "unit": "", "rank": 1, "value": 2.423, "supported": true},
            "mouth_corner_position": {"points": -5, "unit": "", "rank": 6, "value": 0.3065, "supported": true},
            "deviation_iaa_to_jfa": {"unit": "degrees", "supported": true, "points": 3.75, "details": {"ipsilateral_alar_angle": 93.572, "jaw_frontal_angle": 83.6103}, "rank": 2, "value": 9.9617},
            "bitemporal_width": {"unit": "%", "points": 3.75, "supported": true, "rank": 2, "value": 96.1455}
          }
        }
      }
    }
    """#
}
