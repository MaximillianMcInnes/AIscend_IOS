import Foundation
import Testing
@testable import AIscend

@Suite("Scan result page presentation")
struct ScanResultPagePresentationTests {
    @Test func everyOwnedMetricHasExactlyOnePrimaryPage() {
        let entries = ScanResultPagePresentation.ownershipEntries()
        let ids = entries.map(\.id)

        #expect(ids.count == Set(ids).count)
        #expect(ScanResultPagePresentation.canonicalOwnership()["facial_thirds"] == .harmony)
        #expect(ScanResultPagePresentation.canonicalOwnership()["cheekbone_prominence"] == .harmony)
        #expect(ScanResultPagePresentation.canonicalOwnership()["nose_length_ratio"] == .harmony)
        #expect(ScanResultPagePresentation.canonicalOwnership()["philtrum"] == .harmony)
        #expect(ScanResultPagePresentation.canonicalOwnership()["canthal_tilt"] == .eyes)
        #expect(ScanResultPagePresentation.canonicalOwnership()["lower_lip_to_upper_lip_ratio"] == .lips)
        #expect(ScanResultPagePresentation.canonicalOwnership()["mouth_to_nose_width"] == .lips)
        #expect(ScanResultPagePresentation.canonicalOwnership()["chin_roundness"] == .jaw)
        #expect(ScanResultPagePresentation.canonicalOwnership()["chin_length"] == .jaw)
        #expect(ScanResultPagePresentation.canonicalOwnership()["jaw_width"] == nil)
        #expect(ScanResultPagePresentation.canonicalOwnership()["jaw_to_bigonial_ratio"] == nil)
        #expect(ScanResultPagePresentation.canonicalOwnership()["facial_convexity_angle"] == .sideProfile)
    }

    @Test func fullFixtureRoutesUsefulFieldsToTheirOwnedPages() {
        let result = ScanResultsPreviewFixtures.fullResponse.payload.result

        #expect(result.scores.overall == 78)
        #expect(result.scores.potential == 91)
        #expect(result.landmarkScores.overall == 76)
        #expect(result.colouring.seasonalColour == "Soft Autumn")
        #expect(result.colouring.samples["skin_rgb"] == [151, 111, 91])

        #expect(ids(on: .harmony, result: result).isSuperset(of: [
            "facial_thirds", "fwhr", "face_length", "cheekbone_prominence",
            "cheekbone_setness", "face_shape", "facial_symmetry", "nose_width",
            "nose_length_ratio", "nose_symmetry", "philtrum"
        ]))
        let eyeMetricIDs = ids(on: .eyes, result: result)
        #expect(eyeMetricIDs.isSuperset(of: ["canthal_tilt", "eye_spacing", "eye_aspect_ratio"]))
        #expect(eyeMetricIDs.isDisjoint(with: [
            "left_palpebral_fissure_ratio",
            "right_palpebral_fissure_ratio",
            "palpebral_fissure_ratio",
            "palpebral_fissure_face_width_ratio"
        ]))
        #expect(ids(on: .lips, result: result).isSuperset(of: ["colour", "cupids_bow", "mouth_to_nose_width"]))
        #expect(ids(on: .jaw, result: result).isSuperset(of: ["chin_roundness", "front_jaw_visibility"]))
        #expect(ids(on: .sideProfile, result: result).isSuperset(of: ["chin_projection", "facial_convexity_angle", "gonial_angle", "ramus_faceheight_ratio", "nose_shape"]))
    }

    @Test func partialAndMissingFixturesHideAbsentCardsInsteadOfMakingZeroes() {
        let partial = ScanResultsPreviewFixtures.partialResponse.payload.result
        let missingSide = ScanResultsPreviewFixtures.missingSideProfileResponse.payload.result
        let emptySkin = ScanResultsPreviewFixtures.emptySkinResponse.payload.result

        #expect(ScanResultPagePresentation.metrics(for: .jaw, result: partial).isEmpty)
        #expect(ScanResultPagePresentation.metrics(for: .sideProfile, result: missingSide).isEmpty)
        #expect(ScanResultsPreviewFixtures.missingSideProfileResponse.meta.sideUrl == nil)
        #expect(emptySkin.skinDetails.isEmpty)
        #expect(partial.scores.jaw == nil)
        #expect(partial.scores.sideProfile == nil)
    }

    @Test func unsupportedFixturePreservesNilValuesAndReason() throws {
        let result = ScanResultsPreviewFixtures.unsupportedRatios.payload.result
        let neckWidth = try #require(result.ratioRankings.first { $0.id == "neck_width" })

        #expect(neckWidth.supported == false)
        #expect(neckWidth.value == nil)
        #expect(neckWidth.points == nil)
        #expect(neckWidth.rank == nil)
        #expect(neckWidth.unsupportedReason == "Neck landmarks were not available in this capture.")
    }

    @Test func eyeMetricsUseConfiguredReferenceBands() throws {
        let canthalTilt = try #require(MetricRatioReference.reference(for: "canthal_tilt"))
        #expect(canthalTilt.mean == 2)
        #expect(canthalTilt.standardDeviation == 2)
        #expect(canthalTilt.domain == -2...7)
        #expect(canthalTilt.idealRange == 1...4)
        #expect(canthalTilt.warningRanges == [-0.5...1, 4...5.5])

        let eyeSeparation = try #require(MetricRatioReference.reference(for: "eye_separation_ratio"))
        #expect(eyeSeparation.mean == 46)
        #expect(eyeSeparation.standardDeviation == 1)
        #expect(eyeSeparation.domain == 43...49)
        #expect(eyeSeparation.idealRange == 45...47)
        #expect(eyeSeparation.warningRanges == [44...45, 47...48])

        let eyebrowTilt = try #require(MetricRatioReference.reference(for: "eyebrow_tilt"))
        #expect(eyebrowTilt.mean == 2)
        #expect(eyebrowTilt.standardDeviation == 1.5)
        #expect(eyebrowTilt.domain == 0...8)
        #expect(eyebrowTilt.idealRange == 3...5)
        #expect(eyebrowTilt.warningRanges == [1.5...3, 5...6.5])

        let eyeAspect = try #require(MetricRatioReference.reference(for: "eye_aspect_ratio"))
        #expect(eyeAspect.mean == 3)
        #expect(eyeAspect.standardDeviation == 0.5)
        #expect(eyeAspect.domain == 2.2...5)
        #expect(eyeAspect.idealRange == 3.2...4)
        #expect(eyeAspect.warningRanges == [2.7...3.2, 4...4.5])
    }

    @Test func eyeReferenceMetricsPreserveLabelsAndMeasuredValues() throws {
        let response = #"""
        {
          "data": {
            "front_profile": {
              "eyes": {
                "canthal_tilt": "neutral",
                "eye_spacing": "ideal",
                "eyebrow_setness": "Low",
                "eyebrow_symmetry": "Symetical",
                "eyebrow_tilt": "neutral",
                "eyebrow_type": "Straight Brows",
                "eyebrows_colour": "black",
                "eye_aspect_ratio": "ideal"
              }
            },
            "ratios": {
              "canthal_tilt": -0.0379,
              "eye_separation_ratio": 46.915,
              "eyebrow_tilt": 1.4444,
              "eye_aspect_ratio": 3.0891
            }
          }
        }
        """#
        let result = try JSONDecoder().decode(ScanResult.self, from: Data(response.utf8))
        let metrics = ScanResultPagePresentation.metrics(for: .eyes, result: result)
        let byID = Dictionary(uniqueKeysWithValues: metrics.map { ($0.id, $0) })
        let canthalTilt = try #require(metrics.first { $0.id == "canthal_tilt" })
        let eyeSeparation = try #require(metrics.first { $0.id == "eye_separation_ratio" })
        let eyebrowTilt = try #require(metrics.first { $0.id == "eyebrow_tilt" })
        let eyeAspect = try #require(metrics.first { $0.id == "eye_aspect_ratio" })

        #expect(canthalTilt.value == "neutral")
        #expect(canthalTilt.technicalNumber == -0.0379)
        #expect(canthalTilt.ratioReference != nil)
        #expect(eyeSeparation.technicalNumber == 46.915)
        #expect(eyeSeparation.ratioReference != nil)
        #expect(eyebrowTilt.value == "neutral")
        #expect(eyebrowTilt.technicalNumber == 1.4444)
        #expect(eyebrowTilt.ratioReference != nil)
        #expect(eyeAspect.value == "ideal")
        #expect(eyeAspect.technicalNumber == 3.0891)
        #expect(eyeAspect.ratioReference != nil)
        #expect(byID["eye_spacing"]?.value == "ideal")
        #expect(byID["eyebrow_setness"]?.value == "Low")
        #expect(byID["eyebrow_symmetry"]?.value == "Symetical")
        #expect(byID["eyebrow_type"]?.value == "Straight Brows")
        #expect(byID["eyebrows_colour"]?.value == "black")
    }

    @Test func harmonyReferenceBandsMatchTheConfiguredRanges() throws {
        let cheekbones = try #require(MetricRatioReference.reference(for: "cheekbone_setness"))
        #expect(cheekbones.mean == 60)
        #expect(cheekbones.standardDeviation == 15)
        #expect(cheekbones.domain == 0...100)
        #expect(cheekbones.idealRange == 60...100)
        #expect(cheekbones.warningRanges == [50...60])

        let fwhr = try #require(MetricRatioReference.reference(for: "fwhr"))
        #expect(fwhr.mean == 1.8)
        #expect(fwhr.standardDeviation == 0.2)
        #expect(fwhr.domain == 1.5...2.5)
        #expect(fwhr.idealRange == 1.8...2.2)
        #expect(fwhr.warningRanges == [1.6...1.8, 2.2...2.4])

        let faceHeightWidth = try #require(MetricRatioReference.reference(for: "face_length"))
        #expect(faceHeightWidth.mean == 1.4)
        #expect(faceHeightWidth.standardDeviation == 0.2)
        #expect(faceHeightWidth.domain == 1.0...1.8)
        #expect(faceHeightWidth.idealRange == 1.2...1.6)
        #expect(faceHeightWidth.warningRanges == [1.1...1.2, 1.6...1.7])
    }

    @Test func lipLabelsPairWithTheirGeometricMeasurements() throws {
        let response = #"""
        {
          "data": {
            "front_profile": {
              "lips": {
                "colour": "Plum",
                "cupids_bow": "present",
                "fullness": "Thin",
                "size": "top lip too thin",
                "width": "ideal"
              },
              "jaw_area": {
                "jaw_width": 1.1797881184734882
              }
            },
            "ratios": {
              "cupids_bow_angle": 132,
              "cupids_bow_depth": 0.0242,
              "lower_lip_to_upper_lip_ratio": 1.548,
              "mouth_to_nose_width": 1.3343,
              "jaw_width": 1.1797881184734882
            }
          }
        }
        """#
        let result = try JSONDecoder().decode(ScanResult.self, from: Data(response.utf8))
        let metrics = ScanResultPagePresentation.metrics(for: .lips, result: result)
        let byID = Dictionary(uniqueKeysWithValues: metrics.map { ($0.id, $0) })

        #expect(byID["colour"]?.value == "Plum")
        #expect(byID["cupids_bow"]?.value == "present")
        #expect(byID["cupids_bow"]?.technicalNumber == 132)
        #expect(byID["cupids_bow"]?.ratioReference != nil)
        #expect(byID["fullness"]?.value == "Thin")
        #expect(byID["lower_lip_to_upper_lip_ratio"]?.value == "top lip too thin")
        #expect(byID["lower_lip_to_upper_lip_ratio"]?.technicalNumber == 1.548)
        #expect(byID["lower_lip_to_upper_lip_ratio"]?.ratioReference != nil)
        #expect(byID["mouth_to_nose_width"]?.value == "ideal")
        #expect(byID["mouth_to_nose_width"]?.technicalNumber == 1.3343)
        #expect(byID["mouth_to_nose_width"]?.ratioReference != nil)
        #expect(byID["jaw_width"] == nil)
    }

    @Test func lipReferenceBandsUseBroadAestheticRanges() throws {
        let cupidsBow = try #require(MetricRatioReference.reference(for: "cupids_bow"))
        #expect(cupidsBow.mean == 132.5)
        #expect(cupidsBow.standardDeviation == 7.5)
        #expect(cupidsBow.domain == 100...160)
        #expect(cupidsBow.idealRange == 125...140)

        let lipRatio = try #require(MetricRatioReference.reference(for: "lower_lip_to_upper_lip_ratio"))
        #expect(lipRatio.mean == 1.6)
        #expect(lipRatio.standardDeviation == 0.2)
        #expect(lipRatio.domain == 1.0...2.4)
        #expect(lipRatio.idealRange == 1.25...2.0)
        #expect(lipRatio.warningRanges == [1.1...1.25, 2.0...2.2])

        let mouthWidth = try #require(MetricRatioReference.reference(for: "mouth_to_nose_width"))
        #expect(mouthWidth.mean == 1.5)
        #expect(mouthWidth.standardDeviation == 0.15)
        #expect(mouthWidth.domain == 1.0...1.9)
        #expect(mouthWidth.idealRange == 1.33...1.62)
        #expect(mouthWidth.warningRanges == [1.2...1.33, 1.62...1.75])
    }

    @Test func jawPageShowsOnlyTheRequestedJawAreaFields() throws {
        let response = #"""
        {
          "data": {
            "front_profile": {
              "jaw_area": {
                "chin": "too round",
                "chin_length": "ideal",
                "chin_width": "ideal",
                "jaw_to_bigonial_classification": "tapered",
                "jaw_to_bigonial_ratio": 0.8998564382268351,
                "jaw_width": 1.1797881184734882,
                "visibility": "great"
              }
            },
            "ratios": {
              "chin_roundness": 0.3192112147808075,
              "chin_length": 2.1670369592382825,
              "jaw_to_bigonial_ratio": 0.8998564382268351,
              "jaw_width": 1.1797881184734882
            }
          }
        }
        """#
        let result = try JSONDecoder().decode(ScanResult.self, from: Data(response.utf8))
        let metrics = ScanResultPagePresentation.metrics(for: .jaw, result: result)
        let byID = Dictionary(uniqueKeysWithValues: metrics.map { ($0.id, $0) })

        #expect(Set(byID.keys) == [
            "chin_roundness",
            "chin_length",
            "chin_width",
            "jaw_to_bigonial_classification",
            "front_jaw_visibility"
        ])
        #expect(byID["chin_roundness"]?.value == "too round")
        #expect(byID["chin_roundness"]?.technicalNumber == 0.3192112147808075)
        #expect(byID["chin_length"]?.value == "ideal")
        #expect(byID["chin_length"]?.technicalNumber == 2.1670369592382825)
        #expect(byID["chin_width"]?.value == "ideal")
        #expect(byID["jaw_to_bigonial_classification"]?.value == "tapered")
        #expect(byID["front_jaw_visibility"]?.value == "great")
        #expect(byID["jaw_width"] == nil)
        #expect(byID["jaw_to_bigonial_ratio"] == nil)
    }

    @Test func jawReferenceBandsMatchTheConfiguredHeuristics() throws {
        let roundness = try #require(MetricRatioReference.reference(for: "chin_roundness"))
        #expect(roundness.mean == 0.22)
        #expect(roundness.standardDeviation == 0.07)
        #expect(roundness.domain == 0.05...0.45)
        #expect(roundness.idealRange == 0.14...0.25)
        #expect(roundness.warningRanges == [0.1...0.14, 0.25...0.3])

        let length = try #require(MetricRatioReference.reference(for: "chin_length"))
        #expect(length.mean == 2.2)
        #expect(length.standardDeviation == 0.2)
        #expect(length.domain == 1.6...2.8)
        #expect(length.idealRange == 2.0...2.4)
        #expect(length.warningRanges == [1.9...2.0, 2.4...2.5])
    }

    @Test func sideProfileUsesHarmonyAndNoseSections() throws {
        let response = #"""
        {
          "data": {
            "side_profile": {
              "face": {
                "chin_projection": "Projected",
                "facial_convexity": "convex",
                "gonial_angle": "ideal",
                "jaw_visibility": "mid",
                "mandible": "neutral",
                "over / under bite": "Balanced",
                "ramus": "Tall ramus"
              },
              "nose": {
                "brow_ridge_prominence": "Prominent",
                "nose_bump": "Absent",
                "nose_shape": "Straight"
              }
            },
            "ratios": {
              "facialConvexityAngle": 155.796,
              "gonial_angle": 128.80609775430764,
              "ramus_faceheight_ratio": 0.7224541639907697,
              "nose_tip_position": 0.5512
            }
          }
        }
        """#
        let result = try JSONDecoder().decode(ScanResult.self, from: Data(response.utf8))
        let sections = ScanResultPagePresentation.sections(for: .sideProfile, result: result)
        let metrics = sections.flatMap(\.metrics)
        let byID = Dictionary(uniqueKeysWithValues: metrics.map { ($0.id, $0) })

        #expect(sections.map(\.title) == ["Harmony", "Nose"])
        #expect(Set(byID.keys) == [
            "chin_projection",
            "facial_convexity_angle",
            "gonial_angle",
            "side_jaw_visibility",
            "mandible",
            "over_under_bite",
            "ramus_faceheight_ratio",
            "brow_ridge_prominence",
            "nose_bump",
            "nose_shape"
        ])
        #expect(byID["chin_projection"]?.value == "Projected")
        #expect(byID["facial_convexity_angle"]?.value == "convex")
        #expect(byID["facial_convexity_angle"]?.technicalNumber == 155.796)
        #expect(byID["gonial_angle"]?.value == "ideal")
        #expect(byID["gonial_angle"]?.technicalNumber == 128.80609775430764)
        #expect(byID["side_jaw_visibility"]?.value == "mid")
        #expect(byID["mandible"]?.value == "neutral")
        #expect(byID["over_under_bite"]?.value == "Balanced")
        #expect(byID["ramus_faceheight_ratio"]?.value == "Tall ramus")
        #expect(byID["ramus_faceheight_ratio"]?.technicalNumber == 0.7224541639907697)
        #expect(byID["brow_ridge_prominence"]?.value == "Prominent")
        #expect(byID["nose_bump"]?.value == "Absent")
        #expect(byID["nose_shape"]?.value == "Straight")
        #expect(byID["nose_tip_position"] == nil)
    }

    @Test func sideProfileReferenceBandsMatchTheConfiguredRanges() throws {
        let convexity = try #require(MetricRatioReference.reference(for: "facial_convexity_angle"))
        #expect(convexity.mean == 165)
        #expect(convexity.standardDeviation == 5)
        #expect(convexity.domain == 150...180)
        #expect(convexity.idealRange == 160...170)
        #expect(convexity.warningRanges == [155...160, 170...175])

        let gonial = try #require(MetricRatioReference.reference(for: "gonial_angle"))
        #expect(gonial.mean == 135)
        #expect(gonial.standardDeviation == 15)
        #expect(gonial.domain == 105...155)
        #expect(gonial.idealRange == 125...135)
        #expect(gonial.warningRanges == [115...125, 135...145])

        let ramus = try #require(MetricRatioReference.reference(for: "ramus_faceheight_ratio"))
        #expect(ramus.mean == 0.65)
        #expect(ramus.standardDeviation == 0.075)
        #expect(ramus.domain == 0.48...0.85)
        #expect(ramus.idealRange == 0.58...0.75)
        #expect(ramus.warningRanges == [0.53...0.58, 0.75...0.8])
    }

    @Test func everyMetricReferenceHasIndependentValidCurveAndPlacementConfiguration() {
        #expect(MetricRatioReference.configuredReferences.count == 15)

        for (id, reference) in MetricRatioReference.configuredReferences {
            #expect(reference.isValid, "Invalid reference configuration for \(id)")
            #expect(reference.curve.standardDeviation > 0)
            #expect(reference.placement.domain.contains(reference.placement.idealRange.lowerBound))
            #expect(reference.placement.domain.contains(reference.placement.idealRange.upperBound))
        }

        let deliberatelyDifferentScales = MetricRatioReference(
            curve: MetricDistributionCurve(mean: 100, standardDeviation: 10),
            placement: MetricPlacementBands(
                domain: 0...1,
                idealRange: 0.4...0.6,
                warningRanges: [0.2...0.4, 0.6...0.8]
            )
        )

        #expect(deliberatelyDifferentScales.isValid)
        #expect(abs(deliberatelyDifferentScales.percentile(for: 100) - 50) < 0.001)
        #expect(deliberatelyDifferentScales.placement.idealRange == 0.4...0.6)
    }

    @Test func metricPlacementMarkerUsesItsDomainAndClampsAtTheEdges() {
        #expect(abs(MetricScale.normalizedPosition(value: 2.17, domain: 1.6...2.8) - 0.475) < 0.0001)
        #expect(MetricScale.normalizedPosition(value: 1.2, domain: 1.6...2.8) == 0)
        #expect(MetricScale.normalizedPosition(value: 3.2, domain: 1.6...2.8) == 1)
        #expect(MetricScale.normalizedPosition(value: 2, domain: 2...2) == 0.5)
    }

    @Test func placementDistributionUsesTheTenPointReferenceScale() {
        #expect(ScanPlacementDistribution.mean == 5)
        #expect(ScanPlacementDistribution.standardDeviation == 0.5)
        #expect(ScanPlacementDistribution.rating(forScore: 77) == 7.7)
        #expect(abs(ScanPlacementDistribution.percentile(forScore: 50) - 50) < 0.001)
    }

    @Test func placementCurveUsesTheSevenRequestedTiers() {
        #expect(ScanPlacementTier.allCases.map(\.rawValue) == [
            "Sub LTN", "LTN", "MTN", "HTN", "Chadlite", "Chad", "Adamlite"
        ])
        #expect(ScanPlacementTier.tier(for: 39.99) == .subLTN)
        #expect(ScanPlacementTier.tier(for: 40) == .ltn)
        #expect(ScanPlacementTier.tier(for: 50) == .mtn)
        #expect(ScanPlacementTier.tier(for: 60) == .htn)
        #expect(ScanPlacementTier.tier(for: 70) == .chadlite)
        #expect(ScanPlacementTier.tier(for: 80) == .chad)
        #expect(ScanPlacementTier.tier(for: 90) == .adamlite)
    }

    @Test func colourAnalysisFollowsSideProfileAndPrecedesCompletion() {
        let record = ScanResultsPreviewFixtures.fullResponse
        let sequences = [
            record.pageSequence,
            ScanAccessController(isUserPremium: false).pageSequence(for: record)
        ]

        for pages in sequences {
            let sideIndex = pages.firstIndex(of: .sideProfile)
            let colourIndex = pages.firstIndex(of: .colourAnalysis)

            #expect(sideIndex.map { pages.index(after: $0) } == colourIndex)
            #expect(colourIndex != nil)
            #expect(pages.last == .done)
        }
    }

    private func ids(on page: ScanResultsPageID, result: ScanResult) -> Set<String> {
        Set(ScanResultPagePresentation.metrics(for: page, result: result).map(\.id))
    }
}
