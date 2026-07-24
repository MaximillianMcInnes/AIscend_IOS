import Foundation
import Testing
@testable import AIscend

@Suite("Facial scoring presentation")
struct FacialScoringPresentationTests {
    @Test func scoreBandsUseCentralizedBoundaries() {
        #expect(ScoringBand.band(for: 100) == .exceptional)
        #expect(ScoringBand.band(for: 85) == .exceptional)
        #expect(ScoringBand.band(for: 84.99) == .strong)
        #expect(ScoringBand.band(for: 70) == .strong)
        #expect(ScoringBand.band(for: 55) == .moderate)
        #expect(ScoringBand.band(for: 40) == .developing)
        #expect(ScoringBand.band(for: 39.99) == .low)
    }

    @Test func landmarkScoresAreOwnedByFacialScoringOnly() throws {
        let result = try decodedResult()
        let metrics = result.landmarkScores.metrics

        #expect(metrics.count == 5)
        #expect(metrics.allSatisfy { $0.category == .landmarkScoring })
        #expect(result.dimorphismSubscores.metrics.allSatisfy { $0.category == .landmarkScoring })
        #expect(result.metrics(for: .jaw).contains { $0.id == "angularity" } == false)
        #expect(result.metrics(for: .harmony).contains { ["dimorphism", "harmony", "symmetry"].contains($0.id) } == false)
        #expect(result.metrics(for: .eyes).contains { $0.id.hasPrefix("dimorphism_") } == false)
        #expect(result.metrics(for: .jaw).contains { $0.id.hasPrefix("dimorphism_") } == false)
        #expect(result.metrics(for: .harmony).contains { $0.id.hasPrefix("dimorphism_") } == false)
    }

    @Test func presentationMapsScoresBreakdownsSummaryAndAllRatioStates() throws {
        let presentation = FacialScoringPresentation(result: try decodedResult())

        #expect(presentation.overallScore == 74)
        #expect(Set(presentation.coreScores.map(\.id)) == ["angularity", "dimorphism", "harmony", "symmetry"])
        #expect(presentation.dimorphismMetrics.count == 7)
        #expect(presentation.harmonySummary.count == 6)
        #expect(presentation.topPositiveContributors.map(\.id) == ["fwhr"])
        #expect(presentation.weakestContributors.first?.id == "jaw_slope")

        let groupedIDs = Set(RatioSectionKind.allCases.flatMap { section in
            presentation.ratios(in: section, category: nil, searchText: "", sort: .rank).map(\.id)
        })
        #expect(groupedIDs == Set(presentation.ratioRankings.map(\.id)))
        #expect(presentation.ratios(in: .unsupported, category: nil, searchText: "", sort: .rank).first?.id == "neck_width")
        #expect(presentation.ratios(in: .strongest, category: .faceWidthStructure, searchText: "facial width", sort: .points).map(\.id) == ["fwhr"])
    }

    @Test func rawRatiosExcludeRankedEquivalents() throws {
        let presentation = FacialScoringPresentation(result: try decodedResult())

        #expect(presentation.unrankedRawRatios.map(\.id) == ["facialConvexityAngle"])
        #expect(presentation.unrankedRawRatios.contains { $0.id.lowercased().contains("fwhr") } == false)
    }

    @Test func resultFlowPlacesFacialScoringBetweenPlacementAndHarmony() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.response.utf8))
        let record = PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(type: "free", scanId: "facial-scoring-flow"),
            savedAt: .now
        )

        let recordPages = record.pageSequence
        #expect(recordPages.firstIndex(of: .placement).map { recordPages.index(after: $0) } == recordPages.firstIndex(of: .facialScoring))
        #expect(recordPages.firstIndex(of: .facialScoring).map { recordPages.index(after: $0) } == recordPages.firstIndex(of: .harmony))

        let freePages = ScanAccessController(isUserPremium: false).pageSequence(for: record)
        #expect(Array(freePages.prefix(4)) == [.overview, .placement, .facialScoring, .harmony])
    }

    private func decodedResult() throws -> ScanResult {
        try JSONDecoder().decode(ScanResult.self, from: Data(Self.response.utf8))
    }

    private static let response = #"""
    {
      "data": {
        "Scores": {"overall": 80},
        "landmark_ratings": {
          "overall": 74,
          "angularity": 67,
          "dimorphism": 46.4,
          "harmony": 63.34,
          "symmetry": 90
        },
        "subscores": {
          "dimorphism": {
            "brow_height_eye_distance": 71,
            "eye_height_width": 98.4,
            "eyebrow_thickness": 62,
            "eyebrow_tilt": 55,
            "lower_third_dominance": 44,
            "nose_width_ratio": 66,
            "palpebral_fissure_length": 82
          }
        },
        "harmony_details": {
          "total_points": 7.5,
          "min_points": -120,
          "max_points": 140,
          "ranked_ratio_count": 4,
          "geometry_version": "v2",
          "gender_profile": "male"
        },
        "ratio_rankings": {
          "fwhr": {"supported": true, "value": 1.82, "unit": "", "points": 12, "rank": 1},
          "jaw_slope": {"supported": true, "value": 36.5, "unit": "degrees", "points": -8, "rank": 6},
          "mouth_to_nose_width": {"supported": true, "value": 1.3, "unit": "", "points": 0, "rank": 3},
          "neck_width": {"supported": false, "value": null, "points": null, "rank": null, "reason": "Neck landmarks were not available."}
        },
        "ratios": {
          "FWHR": 1.82,
          "facialConvexityAngle": 155.7
        }
      }
    }
    """#
}
