//
//  ScanResultsPreviewFixtures.swift
//  AIscend
//

import Foundation

enum ScanResultsPreviewFixtures {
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
