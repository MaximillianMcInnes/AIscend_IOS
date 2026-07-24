//
//  StyleProfileTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct StyleProfileTests {
    @Test func derivesPhenotypeFromCompleteScanResponse() throws {
        let phenotype = PhenotypeMapper.derive(from: completeScan())

        #expect(phenotype.scanId == "scan-complete")
        #expect(phenotype.seasonalPalette == "Deep Winter")
        #expect(phenotype.undertone == "cool pink")
        #expect(phenotype.faceShape == "Square")
        #expect(phenotype.eyeColor == "Green Gray")
        #expect(phenotype.hairColor == "Dark Brown")
        #expect(phenotype.eyebrowColor == "brown")
        #expect(phenotype.jawDefinition?.contains("defined") == true)
        #expect(phenotype.cheekboneProminence == "prominent")
        #expect(phenotype.facialProportions?.contains("balanced thirds") == true)
    }

    @Test func derivesPhenotypeFromPartiallyPopulatedResponse() {
        let record = PersistedScanRecord(
            payload: ScanPayload(
                frontProfile: ["face": .object(["face_shape": .string("Oval")])]
            ),
            meta: ScanResultMeta(scanId: "scan-partial", source: "scan-flow"),
            savedAt: Date(timeIntervalSince1970: 100)
        )

        let phenotype = PhenotypeMapper.derive(from: record)
        #expect(phenotype.faceShape == "Oval")
        #expect(phenotype.undertone == nil)
        #expect(phenotype.hairColor == nil)
        #expect(phenotype.hasStyleSignals)
    }

    @Test func failedScanDoesNotReplaceLatestPhenotype() async throws {
        let phenotypeRepository = RecordingPhenotypeRepository()
        let recommendationsRepository = RecordingRecommendationsRepository()
        let updater = StyleProfileUpdateService(
            phenotypeRepository: phenotypeRepository,
            recommendationsRepository: recommendationsRepository,
            recommendationService: LocalStyleRecommendationService()
        )

        try await updater.handle(completeScan(), completion: .failed)

        #expect(await phenotypeRepository.saved == nil)
        #expect(await recommendationsRepository.saved == nil)
    }

    @Test func selectsLatestScanByCompletionDateInsteadOfArrayOrder() {
        var older = completeScan()
        older.savedAt = Date(timeIntervalSince1970: 100)
        older.meta.scanId = "older"
        var newer = completeScan()
        newer.savedAt = Date(timeIntervalSince1970: 300)
        newer.meta.scanId = "newer"
        var middle = completeScan()
        middle.savedAt = Date(timeIntervalSince1970: 200)
        middle.meta.scanId = "middle"

        #expect(LatestCompletedScanSelector.latest(in: [newer, older, middle])?.meta.scanId == "newer")
    }

    @Test func generatesWinterPaletteRecommendations() async throws {
        let recommendations = try await service.generateRecommendations(
            from: phenotype(season: "Winter", undertone: "cool", contrast: "high")
        )

        #expect(recommendations.paletteSwatches.contains { $0.name == "Charcoal" })
        #expect(recommendations.bestColors.contains { $0.title == "Burgundy" })
        #expect(recommendations.avoidColors.contains { $0.title == "Muddy orange" })
    }

    @Test func generatesAutumnPaletteRecommendations() async throws {
        let recommendations = try await service.generateRecommendations(
            from: phenotype(season: "Autumn", undertone: "warm", contrast: "medium")
        )

        #expect(recommendations.paletteSwatches.contains { $0.name == "Olive" })
        #expect(recommendations.bestColors.contains { $0.title == "Forest green" })
        #expect(recommendations.avoidColors.contains { $0.title == "Icy pastels" })
    }

    @Test func differentiatesHighAndLowContrastRecommendations() async throws {
        let high = try await service.generateRecommendations(
            from: phenotype(season: "Winter", undertone: "cool", contrast: "high contrast")
        )
        let low = try await service.generateRecommendations(
            from: phenotype(season: "Summer", undertone: "cool", contrast: "low contrast")
        )

        #expect(high.clothing.contains { $0.title == "Use defined light-dark separation" })
        #expect(low.clothing.contains { $0.title == "Build tonal outfits" })
    }

    @Test func appliesFaceShapeHairstyleLogic() async throws {
        let round = try await service.generateRecommendations(
            from: phenotype(faceShape: "Round")
        )
        let square = try await service.generateRecommendations(
            from: phenotype(faceShape: "Square")
        )

        #expect(round.hairstyles.contains { $0.title == "Add height with controlled sides" })
        #expect(square.hairstyles.contains { $0.title == "Use texture to soften the edges" })
    }

    @Test func detectsStaleRecommendationsUsingScanIDs() async throws {
        let recommendations = try await service.generateRecommendations(from: phenotype(scanID: "scan-a"))

        #expect(!recommendations.isStale(comparedWith: "scan-a"))
        #expect(recommendations.isStale(comparedWith: "scan-b"))
    }

    @Test func modelsRoundTripThroughCodable() async throws {
        let originalPhenotype = phenotype()
        let originalRecommendations = try await service.generateRecommendations(from: originalPhenotype)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decodedPhenotype = try decoder.decode(UserPhenotype.self, from: encoder.encode(originalPhenotype))
        let decodedRecommendations = try decoder.decode(StyleRecommendations.self, from: encoder.encode(originalRecommendations))

        #expect(decodedPhenotype == originalPhenotype)
        #expect(decodedRecommendations == originalRecommendations)
    }

    @Test func loadsPhenotypeAndRecommendationsFromLocalCache() async throws {
        let suiteName = "StyleProfileTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let remote = InMemoryStyleRemoteStore()
        let phenotypeRepository = PhenotypeRepository(
            defaults: defaults,
            remoteStore: remote,
            userIDProvider: { nil }
        )
        let recommendationsRepository = StyleRecommendationsRepository(
            defaults: defaults,
            remoteStore: remote,
            userIDProvider: { nil }
        )
        let savedPhenotype = phenotype()
        let savedRecommendations = try await service.generateRecommendations(from: savedPhenotype)

        try await phenotypeRepository.saveLatestPhenotype(savedPhenotype)
        try await recommendationsRepository.saveLatestRecommendations(savedRecommendations)

        #expect(await phenotypeRepository.loadCachedPhenotype() == savedPhenotype)
        #expect(await recommendationsRepository.loadCachedRecommendations() == savedRecommendations)
    }

    @Test func remotePersistenceFailureRetainsLocalCache() async throws {
        let suiteName = "StyleProfileRemoteFailure-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let remote = FailingStyleRemoteStore()
        let repository = PhenotypeRepository(
            defaults: defaults,
            remoteStore: remote,
            userIDProvider: { "test-user" }
        )
        let expected = phenotype()

        await #expect(throws: StyleProfileTestError.remoteUnavailable) {
            try await repository.saveLatestPhenotype(expected)
        }
        #expect(await repository.loadCachedPhenotype() == expected)
    }

    private var service: LocalStyleRecommendationService {
        LocalStyleRecommendationService(now: { Date(timeIntervalSince1970: 500) })
    }

    private func completeScan() -> PersistedScanRecord {
        PersistedScanRecord(
            payload: ScanPayload(
                scores: ScanScores(overall: 82),
                frontProfile: [
                    "face": .object([
                        "face_shape": .string("Square"),
                        "cheekbone_prominence": .string("prominent"),
                        "facial_thirds": .string("balanced thirds"),
                        "width_height": .string("balanced")
                    ]),
                    "eyes": .object([
                        "color": .string("Green Gray"),
                        "eyebrows_colour": .string("brown")
                    ]),
                    "jaw_area": .object(["visibility": .string("defined")]),
                    "Phenotype": .object([
                        "eyes": .string("Green Gray"),
                        "hair": .string("Dark Brown")
                    ])
                ],
                sideProfile: ["face": .object(["jaw_visibility": .string("good")])],
                raw: [
                    "json_data": .object([
                        "colouring": .object([
                            "skin_tone": .string("fair medium"),
                            "undertone": .string("cool pink"),
                            "season": .string("Deep Winter"),
                            "saturation": .string("clear"),
                            "contrast": .string("high contrast"),
                            "hair_colour": .string("Dark Brown"),
                            "eye_colour": .string("Green Gray")
                        ])
                    ])
                ]
            ),
            meta: ScanResultMeta(
                frontUrl: "https://example.com/front.jpg",
                sideUrl: "https://example.com/side.jpg",
                type: "paid",
                scanId: "scan-complete",
                source: "scan-flow"
            ),
            savedAt: Date(timeIntervalSince1970: 200)
        )
    }

    private func phenotype(
        scanID: String = "scan-style",
        season: String? = "Winter",
        undertone: String? = "cool",
        contrast: String? = "medium",
        faceShape: String? = "Oval"
    ) -> UserPhenotype {
        UserPhenotype(
            id: "phenotype-\(scanID)",
            scanId: scanID,
            createdAt: Date(timeIntervalSince1970: 100),
            faceShape: faceShape,
            skinTone: "medium",
            undertone: undertone,
            contrastLevel: contrast,
            saturationLevel: "clear",
            seasonalPalette: season,
            eyeColor: "green",
            hairColor: "brown",
            eyebrowColor: "brown",
            facialHairColor: nil,
            apparentAge: nil,
            jawDefinition: "defined",
            cheekboneProminence: "prominent",
            facialProportions: "balanced"
        )
    }
}

private actor RecordingPhenotypeRepository: PhenotypeRepositoryProtocol {
    var saved: UserPhenotype?

    func saveLatestPhenotype(_ phenotype: UserPhenotype) async throws { saved = phenotype }
    func loadCachedPhenotype() async -> UserPhenotype? { saved }
    func loadLatestPhenotype() async throws -> UserPhenotype? { saved }
}

private actor RecordingRecommendationsRepository: StyleRecommendationsRepositoryProtocol {
    var saved: StyleRecommendations?

    func saveLatestRecommendations(_ recommendations: StyleRecommendations) async throws { saved = recommendations }
    func loadCachedRecommendations() async -> StyleRecommendations? { saved }
    func loadLatestRecommendations() async throws -> StyleRecommendations? { saved }
}

private actor InMemoryStyleRemoteStore: StyleProfileRemoteStoreProtocol {
    var phenotype: UserPhenotype?
    var recommendations: StyleRecommendations?

    func savePhenotype(_ phenotype: UserPhenotype, userID: String) async throws { self.phenotype = phenotype }
    func loadPhenotype(userID: String) async throws -> UserPhenotype? { phenotype }
    func saveRecommendations(_ recommendations: StyleRecommendations, userID: String) async throws { self.recommendations = recommendations }
    func loadRecommendations(userID: String) async throws -> StyleRecommendations? { recommendations }
}

private enum StyleProfileTestError: Error {
    case remoteUnavailable
}

private struct FailingStyleRemoteStore: StyleProfileRemoteStoreProtocol {
    func savePhenotype(_ phenotype: UserPhenotype, userID: String) async throws { throw StyleProfileTestError.remoteUnavailable }
    func loadPhenotype(userID: String) async throws -> UserPhenotype? { throw StyleProfileTestError.remoteUnavailable }
    func saveRecommendations(_ recommendations: StyleRecommendations, userID: String) async throws { throw StyleProfileTestError.remoteUnavailable }
    func loadRecommendations(userID: String) async throws -> StyleRecommendations? { throw StyleProfileTestError.remoteUnavailable }
}
