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
        #expect(ScanResultPagePresentation.canonicalOwnership()["canthal_tilt"] == .eyes)
        #expect(ScanResultPagePresentation.canonicalOwnership()["mouth_to_nose_width"] == .lips)
        #expect(ScanResultPagePresentation.canonicalOwnership()["jaw_frontal_angle"] == .jaw)
        #expect(ScanResultPagePresentation.canonicalOwnership()["facial_convexity_angle"] == .sideProfile)
    }

    @Test func fullFixtureRoutesUsefulFieldsToTheirOwnedPages() {
        let result = ScanResultsPreviewFixtures.fullResponse.payload.result

        #expect(result.scores.overall == 78)
        #expect(result.scores.potential == 91)
        #expect(result.landmarkScores.overall == 76)
        #expect(result.colouring.seasonalColour == "Soft Autumn")
        #expect(result.colouring.samples["skin_rgb"] == [151, 111, 91])

        #expect(ids(on: .harmony, result: result).isSuperset(of: ["facial_thirds", "fwhr", "cheekbone_setness", "face_shape", "facial_symmetry", "nose_width", "nose_symmetry"]))
        #expect(ids(on: .eyes, result: result).isSuperset(of: ["canthal_tilt", "eye_spacing", "eye_aspect_ratio", "left_palpebral_fissure_ratio"]))
        #expect(ids(on: .lips, result: result).isSuperset(of: ["colour", "cupids_bow", "mouth_to_nose_width", "philtrum"]))
        #expect(ids(on: .jaw, result: result).isSuperset(of: ["jaw_score", "jaw_width", "jaw_frontal_angle", "chin_roundness", "cheekbone_prominence"]))
        #expect(ids(on: .sideProfile, result: result).isSuperset(of: ["chin_projection", "facial_convexity_angle", "ramus_faceheight_ratio", "nose_tip_position", "nose_length_ratio"]))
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
