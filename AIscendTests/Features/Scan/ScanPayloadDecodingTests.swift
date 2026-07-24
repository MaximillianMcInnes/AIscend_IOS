//
//  ScanPayloadDecodingTests.swift
//  AIscendTests
//
//  Created by Codex on 5/11/26.
//

import Foundation
import Testing
@testable import AIscend

struct ScanPayloadDecodingTests {

    @Test func backendScanPayloadWithSnakeCaseSideProfileDecodesIntoDisplayableRecord() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.backendPayload.utf8))
        let record = PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(type: "paid"),
            savedAt: nil
        )

        #expect(payload.scores.overall == 85)
        #expect(payload.scores.potential == 95)
        #expect(payload.scores.skin == 88.5)
        #expect(payload.scores.side == 85)
        #expect(payload.frontProfile["face"]?.objectValue?["face_shape"]?.stringValue == "Square")
        #expect(payload.frontProfile["skin"]?.objectValue?["acne_level"]?.stringValue == "Clear Skin")
        #expect(payload.frontProfile["skin"]?.objectValue?["features"]?.arrayValue?.count == 3)
        #expect(payload.sideProfile["face"]?.objectValue?["chin_projection"]?.stringValue == "Projected")
        #expect(payload.frontProfile["lips"]?.objectValue?["size"]?.stringValue == "top lip too thin")
        #expect(payload.frontProfile["lips"]?.objectValue?["fullness"]?.stringValue == "Thin")
        #expect(record.isDisplayable)
        #expect(record.accessLevel == .premium)
        #expect(record.pageSequence.contains(.sideProfile))
    }

    @Test func backendEnvelopeDataPayloadDecodesLikeWebClientResponse() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.backendEnvelopePayload.utf8))
        let meta = try JSONDecoder().decode(ScanResultMeta.self, from: Data(Self.backendEnvelopePayload.utf8))
        let record = PersistedScanRecord(
            payload: payload,
            meta: meta,
            savedAt: nil
        )

        #expect(payload.scores.overall == 85)
        #expect(payload.scores.side == 85)
        #expect(payload.frontProfile["lips"]?.objectValue?["type"]?.stringValue == "Thin")
        #expect(payload.sideProfile["face"]?.objectValue?["ramus"]?.stringValue == "Tall ramus")
        #expect(meta.email == "maxsasmryt@gmail.com")
        #expect(meta.type == "paid")
        #expect(record.isDisplayable)
        #expect(record.accessLevel == .premium)
    }

    @Test func skincareRoutineUsesAcneLevelAndSkinFeaturesFromScanPayload() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.backendPayload.utf8))
        let record = PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(type: "paid"),
            savedAt: nil
        )

        let input = buildGlowupInputFromScanResult(scanResult: record)
        let routine = try #require(input.skincareRoutine)
        let skinSection = try #require(input.sections.first { $0.key == .skin })

        #expect(routine.acneLevel == "Clear Skin")
        #expect(routine.skinFeatures.contains("FOREHEAD WRINKLES"))
        #expect(routine.skinFeatures.contains("FACE REDNESS"))
        #expect(routine.skinFeatures.contains("RAZOR BUMPS"))
        #expect(routine.am.contains { $0.step.contains("SPF") })
        #expect(routine.pm.contains { $0.step.contains("Retinoid") || $0.step.contains("Salicylic") })
        #expect(routine.weekly.contains { $0.step == "Retinol Night" && $0.frequency == "2-5x/week" })
        #expect(routine.weekly.contains { $0.step == "Barrier Recovery Night" })
        #expect(routine.weekly.contains { $0.ingredients.contains("Centella") })
        #expect(routine.warnings.contains { $0.contains("retinol") || $0.contains("exfoliants") })
        #expect(skinSection.title == "Weekly Skin Care")
        #expect(skinSection.goals.map(\.title).contains("Retinol Night"))
        #expect(!skinSection.goals.map(\.title).contains("Daily AM routine"))
    }

    @Test func backendPayloadWithPlaceholderScoresUsesTopLevelOverallScore() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.placeholderScoresPayload.utf8))
        let record = PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(type: "paid"),
            savedAt: nil
        )

        #expect(payload.scores.overall == nil)
        #expect(payload.raw["Scores"]?.objectValue?["overall"]?.stringValue == "N/A")
        #expect(payload.raw["Skin_features"]?.arrayValue?.count == 3)
        #expect(record.overallScore == 60)
        #expect(record.isDisplayable)
    }

    @Test func skinLabsMapperReadsJsonDataSkinObject() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.skinLabsJsonDataPayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "paid"), savedAt: nil)
        let snapshot = SkinLabsScanMapper.snapshot(from: record)

        #expect(snapshot.overallScore == 91)
        #expect(snapshot.scanStatus == "Latest scan analysis")
        #expect(snapshot.metrics.first { $0.title == "Acne" }?.score == 88)
        #expect(snapshot.metrics.first { $0.title == "Acne" }?.state == "excellent")
        #expect(snapshot.metrics.first { $0.title == "Hydration" }?.state == "moderate")
    }

    @Test func skinLabsMapperReadsSkinAttributesObject() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.skinLabsSkinAttributesPayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "paid"), savedAt: nil)
        let snapshot = SkinLabsScanMapper.snapshot(from: record)

        #expect(snapshot.overallScore == 76)
        #expect(snapshot.metrics.first { $0.title == "Redness" }?.state == "needs improvement")
        #expect(snapshot.metrics.first { $0.title == "Texture" }?.score == 81)
        #expect(snapshot.recommendationGroups.first { $0.title == "Skincare" }?.items.isEmpty == false)
    }

    @Test func skinLabsMapperFallsBackForIncompleteScanData() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.incompleteSkinLabsPayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "free"), savedAt: nil)
        let snapshot = SkinLabsScanMapper.snapshot(from: record)

        #expect(snapshot.metrics.count == 9)
        #expect(snapshot.scanStatus == "Latest scan, partial skin data")
        #expect(snapshot.metrics.allSatisfy { (0...100).contains($0.score) })
        #expect(SkinLabsScanMapper.severityLabel(for: 90) == "excellent")
        #expect(SkinLabsScanMapper.severityLabel(for: 76) == "good")
        #expect(SkinLabsScanMapper.severityLabel(for: 60) == "moderate")
        #expect(SkinLabsScanMapper.severityLabel(for: 40) == "needs improvement")
    }

    @Test func celebrityLookalikeMapperReadsJsonDataMatches() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.celebrityLookalikePayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "paid"), savedAt: nil)
        let snapshot = CelebrityLookalikeMapper.snapshot(from: record)

        #expect(snapshot.isPlaceholder == false)
        #expect(snapshot.matches.count == 2)
        #expect(snapshot.matches.first?.celebrityName == "Dev Patel")
        #expect(snapshot.matches.first?.similarity == 91)
        #expect(snapshot.matches.first?.sharedTraits.contains("angular cheek line") == true)
        #expect(snapshot.matches.first?.faceShapeSimilarity == "Excellent oval overlap")
        #expect(snapshot.matches.first?.colouringSimilarity == "Warm deep contrast")
        #expect(CelebrityLookalikeMapper.similarityLabel(for: 91) == "excellent")
        #expect(CelebrityLookalikeMapper.formattedScore(0.82) == 82)
    }

    @Test func celebrityLookalikeMapperFallsBackWhenMatchesAreMissing() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.incompleteSkinLabsPayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "free"), savedAt: nil)
        let snapshot = CelebrityLookalikeMapper.snapshot(from: record)

        #expect(snapshot.isPlaceholder)
        #expect(snapshot.matches.count >= 3)
        #expect(snapshot.matches.allSatisfy { (0...100).contains($0.similarity) })
        #expect(CelebrityLookalikeMapper.similarityLabel(for: 82) == "good")
        #expect(CelebrityLookalikeMapper.similarityLabel(for: 64) == "moderate")
        #expect(CelebrityLookalikeMapper.similarityLabel(for: 44) == "needs improvement")
    }

    @Test func localCelebrityLookalikeProviderRanksMockProfilesFromFacialAnalysis() {
        let analysis = CelebrityFacialAnalysis(
            faceShape: "oval angular",
            jaw: "slim defined",
            cheekbones: "angular high",
            eyeArea: "soft expressive",
            colouring: "dark warm",
            contrast: "warm deep contrast",
            aestheticTags: ["textured", "editorial", "relaxed"]
        )

        let matches = LocalCelebrityLookalikeProvider().rankedMatches(for: analysis, limit: 3)
        let topMatch = matches.first

        #expect(matches.count == 3)
        #expect(topMatch?.celebrityName == "Dev Patel")
        #expect(topMatch?.source == .localMock)
        #expect(topMatch?.sharedTraits.isEmpty == false)
        #expect(topMatch?.styleNotes.contains("identity") == false)
    }

    @Test func styleMapperUsesFaceAnalysisForRecommendations() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.stylePayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "paid"), savedAt: nil)
        let snapshot = AIscendStyleMapper.snapshot(from: record)

        #expect(snapshot.isPlaceholder == false)
        #expect(snapshot.sourceLabel == "Latest scan style")
        #expect(snapshot.signals.first { $0.title == "Undertone" }?.value == "warm olive")
        #expect(snapshot.palette.contains { $0.name == "Olive" })
        #expect(snapshot.clothing.contains { $0.title == "Structured top layers" })
        #expect(snapshot.materials.isEmpty == false)
        #expect(snapshot.outfitRules.dos.isEmpty == false)
        #expect(snapshot.outfitRules.donts.isEmpty == false)
    }

    @Test func styleMapperReadsColouringAndFaceAttributesFromJsonData() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.styleColouringPayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "paid"), savedAt: nil)
        let snapshot = AIscendStyleMapper.snapshot(from: record)

        #expect(snapshot.isPlaceholder == false)
        #expect(snapshot.signals.first { $0.title == "Undertone" }?.value == "cool pink")
        #expect(snapshot.signals.first { $0.title == "Season" }?.value == "deep winter")
        #expect(snapshot.signals.first { $0.title == "Face shape" }?.value == "oblong")
        #expect(snapshot.palette.contains { $0.name == "Ink navy" })
        #expect(snapshot.materials.contains { $0.title == "Clean compact texture" })
        #expect(snapshot.hairstyles.contains { $0.title == "Controlled side volume" })
    }

    @Test func styleMapperFallsBackWithoutStyleSignals() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.incompleteSkinLabsPayload.utf8))
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "free"), savedAt: nil)
        let snapshot = AIscendStyleMapper.snapshot(from: record)

        #expect(snapshot.isPlaceholder)
        #expect(snapshot.palette.count == 5)
        #expect(snapshot.clothing.count >= 3)
        #expect(snapshot.hairstyles.isEmpty == false)
        #expect(snapshot.facialHair.isEmpty == false)
        #expect(snapshot.accessories.isEmpty == false)
    }

    private static let backendEnvelopePayload = """
    {
        "status": "success",
        "uid": "H9jf9coulDOa2Jp6xLId4TvlUOm1",
        "email": "maxsasmryt@gmail.com",
        "subscription": "paid",
        "data": \(backendPayload)
    }
    """

    private static let backendPayload = """
    {
        "Scores": {
            "overall": 85.0,
            "potential": 95.0,
            "eyes": 82.0,
            "jaw": 82.0,
            "side_profile": 85.0,
            "skin": 88.5
        },
        "front_profile": {
            "face": {
                "face_shape": "Square",
                "FWHR": "ideal",
                "width_height": "face too short",
                "cheekbones": "ultra high set",
                "cheekbone_prominence": "prominent",
                "facial_thirds": "forehead too small",
                "facial_symmetry": "Good",
                "philtrum": "too long",
                "nose_width": "Too wide",
                "nose_length": "ideal",
                "nose_symmetry": "asymmetrical",
                "nose_symmetry_score": 0.6066
            },
            "eyes": {
                "eye_spacing": "ideal",
                "type": "hunter",
                "colour": "N/A",
                "eyebrows_colour": "brown",
                "eyebrow_tilt": "negative",
                "eyebrow_setness": "Low",
                "eyebrow_type": "Straight Brows",
                "canthal_tilt": "neutral",
                "eyebrow_symmetry": "Symetical",
                "color": "Green Gray"
            },
            "lips": {
                "cupids_bow": "present",
                "size": "top lip too thin",
                "colour": "Coral Rose",
                "width": "ideal",
                "fullness": "Thin",
                "type": "Thin"
            },
            "jaw_area": {
                "visibility": "normal",
                "chin_length": "ideal",
                "chin_width": "ideal",
                "chin": "too round",
                "jaw_width": "ideal"
            },
            "Phenotype": {
                "eyes": "Green Gray",
                "hair": "Dark Brown"
            }
        },
        "side_profile": {
            "face": {
                "ramus": "Tall ramus",
                "mandible": "neutral",
                "maxilla": "convex",
                "chin_projection": "Projected",
                "gonial_angle": "gonial angle too large",
                "over / under bite": "Balanced",
                "jaw_visibility": "good"
            },
            "nose": {
                "nose_bump": "Present",
                "nose_shape": "Straight",
                "brow_ridge_prominence": "Prominent"
            }
        },
        "ratios": {
            "canthal_tilt": -0.003643173638137493,
            "cheekbone_prominence": 1.6380321732667875,
            "chin_projection": 0.0,
            "gonial_angle": 143.2165696451322
        },
        "sideProfile": {},
        "Acne_level": "Clear Skin",
        "Skin_features": [
            "FOREHEAD WRINKLES",
            "FACE REDNESS",
            "RAZOR BUMPS"
        ]
    }
    """

    private static let placeholderScoresPayload = """
    {
        "Scores": {
            "Face": "N/A",
            "Side_Face": "N/A",
            "Side_Nose": "N/A",
            "Side_Overall": "N/A",
            "eyes": "N/A",
            "jaw": "N/A",
            "lips": "N/A",
            "overall": "N/A",
            "potential": "N/A"
        },
        "Acne_level": "Clear Skin",
        "Skin_features": [
            "FOREHEAD WRINKLES",
            "FACE REDNESS",
            "EYE BAGS"
        ],
        "front_profile": {
            "face": {
                "facial_symmetry": "Perfect"
            }
        },
        "side_profile": {
            "face": {
                "chin_projection": "Projected"
            }
        },
        "overallScore": 60
    }
    """

    private static let skinLabsJsonDataPayload = """
    {
        "Scores": {
            "overall": 86,
            "skin": 91
        },
        "json_data": {
            "skin": {
                "overall_skin_score": 91,
                "acne": {
                    "score": 88,
                    "severity": "low"
                },
                "redness_score": 74,
                "texture_score": 80,
                "pores_score": 73,
                "pigmentation_score": 78,
                "oiliness_score": 83,
                "hydration_score": 69,
                "eye_area_score": 77,
                "features": ["FACE REDNESS", "DRY SKIN"]
            }
        },
        "front_profile": {
            "face": {
                "facial_symmetry": "Good"
            }
        }
    }
    """

    private static let skinLabsSkinAttributesPayload = """
    {
        "Scores": {
            "overall": 74,
            "skin": 76
        },
        "SkinAttributes": {
            "overall": 76,
            "redness": {
                "score": 48,
                "description": "Cheek redness is the main surface signal."
            },
            "texture": {
                "score": 81,
                "description": "Texture reads controlled."
            },
            "pores": 72,
            "pigmentation": 75,
            "oiliness": 68,
            "hydration": 70,
            "eyeArea": 73,
            "acne_level": "Mild"
        },
        "front_profile": {
            "face": {
                "facial_symmetry": "Good"
            }
        }
    }
    """

    private static let incompleteSkinLabsPayload = """
    {
        "Scores": {
            "overall": 67
        },
        "front_profile": {
            "skin": {
                "acne_level": "Clear Skin"
            }
        }
    }
    """

    private static let celebrityLookalikePayload = """
    {
        "Scores": {
            "overall": 83
        },
        "json_data": {
            "celebrityLookalike": {
                "celebrity_matches": [
                    {
                        "celebrity_name": "Dev Patel",
                        "similarity": 91,
                        "shared_traits": ["angular cheek line", "soft eye area"],
                        "face_shape_similarity": "Excellent oval overlap",
                        "colouring_similarity": "Warm deep contrast",
                        "style_notes": "Use tousled hair volume and textured tailoring."
                    },
                    {
                        "name": "Henry Golding",
                        "similarity_percentage": 0.84,
                        "traits": "clean smile zone, balanced midface",
                        "faceShape": "Good structure overlap",
                        "coloringSimilarity": "Neutral contrast",
                        "aesthetic_notes": "Lean into polished grooming and refined basics."
                    }
                ]
            }
        },
        "front_profile": {
            "face": {
                "facial_symmetry": "Good"
            }
        }
    }
    """

    private static let stylePayload = """
    {
        "Scores": {
            "overall": 84
        },
        "json_data": {
            "style": {
                "skin_tone": "medium",
                "undertone": "warm olive",
                "contrast": "high contrast",
                "saturation": "muted rich",
                "aesthetic_tags": ["classic", "polished", "tailored"]
            }
        },
        "front_profile": {
            "face": {
                "face_shape": "Square",
                "cheekbone_prominence": "prominent"
            },
            "jaw_area": {
                "visibility": "defined",
                "chin": "projected"
            },
            "eyes": {
                "color": "Green Gray",
                "eyebrow_type": "Straight Brows"
            },
            "Phenotype": {
                "hair": "Dark Brown",
                "eyes": "Green Gray"
            }
        }
    }
    """

    private static let styleColouringPayload = """
    {
        "Scores": {
            "overall": 82,
            "jaw": 79
        },
        "json_data": {
            "colouring": {
                "skin_tone": "fair medium",
                "undertone": "cool pink",
                "season": "deep winter",
                "saturation": "clear",
                "contrast": "high contrast",
                "hair_colour": "black brown",
                "eye_colour": "blue gray"
            },
            "FaceAttributes": {
                "faceShape": "oblong",
                "jawline": "defined",
                "cheekbones": "high angular",
                "aestheticTags": ["editorial", "sharp"]
            },
            "ratings": {
                "jaw_rating": "good",
                "cheekbone_rating": "excellent"
            }
        }
    }
    """
}
