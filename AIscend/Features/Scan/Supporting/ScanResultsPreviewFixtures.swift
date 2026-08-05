//
//  ScanResultsPreviewFixtures.swift
//  AIscend
//

import Foundation

enum ScanResultsPreviewFixtures {
    static let structuredLandmarkResponse = record(json: #"""
    {
      "data": {
        "data": {
          "Scores": {"overall": 78, "potential": 88, "eyes": 82, "jaw": 76, "side_profile": 79},
          "landmark_analysis": {
            "overall": {"score": 76.4, "confidence": 0.89, "valid": true},
            "categories": {
              "harmony": {"score": 74.8, "confidence": 0.91, "valid": true, "metrics": {}},
              "symmetry": {
                "score": 81.2,
                "internal_score": 8.12,
                "confidence": 0.88,
                "valid": true,
                "warnings": [],
                "metrics": {
                  "global_bilateral": {"raw_value": 0.014, "raw_unit": "ratio", "score": 8.7, "weight": 0.30, "valid": true, "confidence": 0.93},
                  "midline": {"score": 8.2, "valid": true},
                  "eyes": {"score": 8.4, "valid": true},
                  "mouth": {"score": 7.8, "valid": true},
                  "jaw": {"score": 7.6, "valid": true},
                  "nose": {"score": 8.1, "valid": true},
                  "eyebrows": {"score": 8.0, "valid": true}
                }
              },
              "angularity": {
                "score": 72.6,
                "internal_score": 7.26,
                "confidence": 0.87,
                "valid": true,
                "warnings": [],
                "metrics": {
                  "bigonial_width_ratio": {"score": 7.5, "valid": true},
                  "gonial_flare_ratio": {"score": 7.2, "valid": true},
                  "lower_face_taper": {"score": 6.9, "valid": true},
                  "chin_width_ratio": {"score": 7.4, "valid": true},
                  "face_outline_sharpness": {"score": 7.3, "valid": true}
                }
              },
              "dimorphism": {
                "score": 79.1,
                "internal_score": 7.91,
                "profile": "male",
                "confidence": 0.90,
                "valid": true,
                "warnings": [],
                "metrics": {
                  "brow_height_eye_distance": {"score": 8.1, "valid": true},
                  "eye_height_width": {"score": 7.8, "valid": true},
                  "eyebrow_thickness": {"score": 8.3, "valid": true},
                  "eyebrow_tilt": {"score": 7.5, "valid": true},
                  "lower_third_dominance": {"score": 8.2, "valid": true},
                  "nose_width_ratio": {"score": 7.7, "valid": true},
                  "palpebral_fissure_length": {"score": 7.9, "valid": true}
                }
              }
            },
            "quality": {"yaw_degrees": 2.1, "blur_score": 0.91, "face_visibility": 0.97, "warnings": []},
            "scoring_version": "landmark_scoring_v2",
            "calibration_version": "2.0-provisional"
          }
        }
      }
    }
    """#, type: "premium", id: "preview-landmark-v2")

    static let lowConfidenceLandmarkResponse = record(json: #"""
    {
      "data": {
        "data": {
          "Scores": {"overall": 68},
          "landmark_analysis": {
            "overall": {"score": 68, "confidence": 0.58, "valid": true},
            "categories": {
              "harmony": {"score": 69, "confidence": 0.62, "valid": true, "metrics": {}},
              "symmetry": {"score": 71, "confidence": 0.49, "valid": true, "warnings": ["head_rotation"], "metrics": {"eyes": {"score": 6.8, "valid": true, "warning": "low_landmark_confidence"}}},
              "angularity": {"score": 66, "confidence": 0.61, "valid": true, "warnings": [], "metrics": {}},
              "dimorphism": {"score": 70, "profile": "neutral", "confidence": 0.60, "valid": true, "warnings": [], "metrics": {}}
            },
            "quality": {"yaw_degrees": 8.4, "blur_score": 0.63, "face_visibility": 0.88, "warnings": ["head_rotation"]}
          }
        }
      }
    }
    """#, type: "premium", id: "preview-landmark-low-confidence")

    static let highScoreLandmarkResponse = record(json: #"""
    {
      "data": {
        "data": {
          "landmark_analysis": {
            "overall": {"score": 92.4, "confidence": 0.94, "valid": true},
            "categories": {
              "harmony": {"score": 91.8, "confidence": 0.95, "valid": true, "metrics": {}},
              "symmetry": {"score": 94.2, "confidence": 0.93, "valid": true, "warnings": [], "metrics": {"global_bilateral": {"score": 9.5, "valid": true}}},
              "angularity": {"score": 90.6, "confidence": 0.92, "valid": true, "warnings": [], "metrics": {"face_outline_sharpness": {"score": 9.1, "valid": true}}},
              "dimorphism": {"score": 92.9, "profile": "neutral", "confidence": 0.94, "valid": true, "warnings": [], "metrics": {"eye_height_width": {"score": 9.3, "valid": true}}}
            },
            "quality": {"blur_score": 0.96, "face_visibility": 0.99, "warnings": []}
          }
        }
      }
    }
    """#, type: "premium", id: "preview-landmark-high")

    static let invalidSymmetryResponse = record(json: #"""
    {
      "data": {
        "data": {
          "Scores": {"overall": 72},
          "landmark_analysis": {
            "overall": {"score": 72, "confidence": 0.76, "valid": true},
            "categories": {
              "harmony": {"score": 73, "confidence": 0.8, "valid": true, "metrics": {}},
              "symmetry": {"score": null, "confidence": 0.31, "valid": false, "warnings": ["The face was turned too far to measure symmetry accurately."], "metrics": {}},
              "angularity": {"score": 70, "confidence": 0.75, "valid": true, "metrics": {}},
              "dimorphism": {"score": 74, "profile": "female", "confidence": 0.77, "valid": true, "metrics": {}}
            },
            "quality": {"warnings": ["Head rotation may reduce symmetry accuracy. Use a longer warning here to verify that the banner wraps cleanly on a small phone without clipping the action guidance."]}
          }
        }
      }
    }
    """#, type: "premium", id: "preview-landmark-invalid")

    static let fullResponse = record(json: #"""
    {"data":{"combined_rating":{"overall":78,"summary":"Balanced model and landmark signals."},"data":{"Scores":{"overall":82,"potential":91,"eyes":84,"jaw":79,"side_profile":77,"skin":73},"landmark_ratings":{"overall":76,"angularity":72,"dimorphism":68,"harmony":81,"symmetry":83},"front_profile":{"face":{"facial_thirds":"balanced","width_height":"ideal","FWHR":"balanced","cheekbones":"mid set","face_shape":"Oval","facial_symmetry":"Balanced","nose_width":"Proportional","nose_symmetry":"Balanced","nose_symmetry_score":0.91,"philtrum":"Proportional","nose_length":"Balanced","cheekbone_prominence":"Moderate"},"eyes":{"canthal_tilt":"positive","eye_spacing":"balanced","eyebrow_type":"Straight","eyebrow_symmetry":"Symmetrical"},"lips":{"colour":"Rose","cupids_bow":"present","fullness":"balanced","type":"Defined","width":"balanced"},"jaw_area":{"jaw_width":1.18,"bigonial_width":1.31,"visibility":"clear","chin":"rounded"}},"side_profile":{"face":{"chin_projection":"balanced","facial_convexity":"straight","gonial_angle":"balanced","jaw_visibility":"clear","mandible":"neutral","over / under bite":"Balanced","ramus":"Tall"},"nose":{"nose_shape":"Straight","nose_bump":"Absent","brow_ridge_prominence":"Moderate"}},"colouring":{"skin_tone":"medium","undertone":"neutral","skin_saturation":"muted","contrast":"medium","seasonal_colour":"Soft Autumn","Hair colour":"Dark Brown","samples":{"skin_rgb":[151,111,91],"hair_rgb":[38,29,25],"eye_rgb":[64,50,39],"brow_rgb":[45,34,29]}},"harmony_details":{"total_points":48,"min_points":-200,"max_points":250,"ranked_ratio_count":8,"geometry_version":"v3","gender_profile":"neutral"},"subscores":{"dimorphism":{"eyebrow_tilt":62,"lower_third_dominance":58,"brow_height_eye_distance":72,"eye_height_width":81,"eyebrow_thickness":70,"nose_width_ratio":66,"palpebral_fissure_length":78}},"ratios":{"left_palpebral_fissure_ratio":3.1,"right_palpebral_fissure_ratio":3.0,"palpebral_fissure_ratio":3.05,"palpebral_fissure_face_width_ratio":0.21,"facialConvexityAngle":158,"ramus_faceheight_ratio":0.72,"nose_length_ratio":0.61,"chin_roundness":0.31,"chin_square_score":0.42},"ratio_rankings":{"facial_thirds":{"supported":true,"value":34,"unit":"%","rank":2,"points":8,"details":{"upper":32,"middle":34,"lower":34}},"fwhr":{"supported":true,"value":1.84,"unit":"","rank":1,"points":10},"canthal_tilt":{"supported":true,"value":4.2,"unit":"degrees","rank":2,"points":7},"eye_aspect_ratio":{"supported":true,"value":3.05,"unit":"","rank":1,"points":9},"mouth_to_nose_width":{"supported":true,"value":1.31,"unit":"","rank":2,"points":6},"jaw_frontal_angle":{"supported":true,"value":84,"unit":"degrees","rank":2,"points":8},"nose_tip_position":{"supported":true,"value":0.55,"unit":"","rank":1,"points":7}}}}}
    """#, type: "premium", id: "preview-full")

    static let partialResponse = record(json: #"""
    {"data":{"data":{"Scores":{"overall":72,"eyes":74},"landmark_ratings":{"overall":70,"harmony":68},"front_profile":{"eyes":{"eye_spacing":"balanced","canthal_tilt":"neutral"},"lips":{"type":"Thin"}}}}}
    """#, type: "premium", id: "preview-partial")

    static let unsupportedRatios = record(json: #"""
    {"data":{"data":{"Scores":{"overall":75},"landmark_ratings":{"overall":73,"angularity":69,"dimorphism":66,"harmony":72,"symmetry":81},"ratio_rankings":{"neck_width":{"supported":false,"value":null,"points":null,"rank":null,"reason":"Neck landmarks were not available in this capture."},"fwhr":{"supported":true,"value":1.8,"points":8,"rank":1,"unit":""}}}}}
    """#, type: "premium", id: "preview-unsupported")

    static let emptySkinResponse = record(json: #"""
    {"data":{"data":{"Scores":{"overall":76,"skin":71},"regular_ratings":{"skin":{}},"landmark_ratings":{"overall":72},"front_profile":{"face":{"facial_thirds":"balanced"}},"colouring":{"skin_tone":"medium","undertone":"warm"}}}}
    """#, type: "premium", id: "preview-empty-skin")

    static let missingSideProfileResponse = record(json: #"""
    {"data":{"data":{"Scores":{"overall":79,"eyes":82,"jaw":77},"landmark_ratings":{"overall":75,"angularity":70,"dimorphism":67,"harmony":78,"symmetry":84},"front_profile":{"face":{"facial_thirds":"balanced"},"eyes":{"eye_spacing":"balanced"},"jaw_area":{"jaw_width":1.16}},"colouring":{"contrast":"medium","Hair colour":"Brown"}}}}
    """#, type: "premium", id: "preview-missing-side")

    private static func record(json: String, type: String, id: String) -> PersistedScanRecord {
        let payload = (try? JSONDecoder().decode(ScanPayload.self, from: Data(json.utf8)))
            ?? PersistedScanRecord.previewPremium.payload
        let hasSidePhoto = id != "preview-missing-side"
        return PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(
                frontUrl: "https://images.unsplash.com/photo-1500648767791-00dcc994a43e",
                sideUrl: hasSidePhoto
                    ? "https://images.unsplash.com/photo-1506794778202-cad84cf45f1d"
                    : nil,
                type: type,
                scanId: id,
                source: "preview"
            ),
            savedAt: .now
        )
    }
}
