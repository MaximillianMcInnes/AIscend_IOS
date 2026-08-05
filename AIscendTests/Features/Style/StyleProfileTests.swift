//
//  StyleProfileTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct StyleProfileTests {
    @Test func derivesCompleteColourProfileAndRGBSamplesFromCurrentScanNames() throws {
        let phenotype = PhenotypeMapper.derive(from: completeScan())

        #expect(phenotype.scanId == "scan-complete")
        #expect(phenotype.seasonalPalette == "True Winter")
        #expect(phenotype.undertone == "cool")
        #expect(phenotype.saturationLevel == "balanced")
        #expect(phenotype.contrastLevel == "high")
        #expect(phenotype.skinTone == "medium")
        #expect(phenotype.eyeColor == "Green Gray")
        #expect(phenotype.hairColor == "Dark Brown")
        #expect(phenotype.eyebrowColor == "brown")
        #expect(phenotype.lipColor == "Plum")
        #expect(phenotype.rgbSamples?["skin_rgb"] == [151, 111, 91])
        #expect(phenotype.rgbSamples?["hair_rgb"] == [38, 29, 25])
        #expect(phenotype.jawDefinition?.contains("defined") == true)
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
        #expect(phenotype.rgbSamples == nil)
        #expect(phenotype.hasStyleSignals)
    }

    @Test func failedScanDoesNotReplaceLatestPhenotype() async throws {
        let phenotypeRepository = RecordingPhenotypeRepository()
        let recommendationsRepository = RecordingRecommendationsRepository()
        let updater = StyleProfileUpdateService(
            phenotypeRepository: phenotypeRepository,
            recommendationsRepository: recommendationsRepository,
            recommendationService: service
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

    @Test(arguments: seasonCases)
    func generatesCompleteCanonicalPaletteForEverySupportedSeason(testCase: SeasonCase) async throws {
        let recommendations = try await service.generateRecommendations(
            from: phenotype(
                season: testCase.name,
                undertone: testCase.undertone,
                contrast: testCase.contrast,
                saturation: testCase.saturation,
                skinTone: testCase.depth
            )
        )

        #expect(recommendations.season.primary == testCase.name)
        #expect(recommendations.season.closestMissingSeason == nil)
        #expect((12 ... 20).contains(recommendations.palette.bestColors.count))
        #expect((4 ... 8).contains(recommendations.palette.bestNeutrals.count))
        #expect((4 ... 8).contains(recommendations.palette.accentColors.count))
        #expect((4 ... 8).contains(recommendations.palette.colorsToLimit.count))
        #expect((3 ... 5).contains(recommendations.outfitGuidance.recommendedFormulas.count))
        #expect(recommendations.palette.bestColors.allSatisfy { color in
            color.hex.hasPrefix("#")
                && color.hex.count == 7
                && !color.id.isEmpty
                && !color.family.isEmpty
                && ["warm", "neutral", "cool"].contains(color.temperature)
                && ["light", "medium", "deep"].contains(color.value)
                && ["muted", "balanced", "vibrant"].contains(color.chroma)
                && !color.roles.isEmpty
                && !color.reason.isEmpty
        })
        #expect(recommendations.metadata.engineVersion == "1.0")
        #expect(recommendations.metadata.scanId == "scan-style")
    }

    @Test func detectsTrueSpringOverlapWhenStoredSeasonIsMissing() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(
                season: nil,
                undertone: "warm",
                contrast: "medium",
                saturation: "vibrant",
                skinTone: "medium"
            )
        )

        #expect(result.season.primary == "Bright Spring")
        #expect(result.season.closestMissingSeason == "True Spring")
        #expect(result.explanation.whyItWorks.contains { $0.contains("True Spring") })
    }

    @Test func detectsSoftAutumnOverlapWhenStoredSeasonIsMissing() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(
                season: nil,
                undertone: "warm",
                contrast: "low",
                saturation: "muted",
                skinTone: "medium"
            )
        )

        #expect(result.season.primary == "True Autumn")
        #expect(result.season.closestMissingSeason == "Soft Autumn")
    }

    @Test func detectsDarkWinterOverlapWhenStoredSeasonIsMissing() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(
                season: nil,
                undertone: "cool",
                contrast: "high",
                saturation: "balanced",
                skinTone: "deep"
            )
        )

        #expect(result.season.primary == "True Winter")
        #expect(result.season.closestMissingSeason == "Dark Winter")
    }

    @Test func validStoredSeasonRemainsPrimaryWhenModifiersConflict() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(
                season: "True Winter",
                undertone: "warm",
                contrast: "low",
                saturation: "muted",
                skinTone: "medium"
            )
        )

        #expect(result.season.primary == "True Winter")
        #expect(result.season.confidence < 0.82)
        #expect(result.explanation.warnings.contains { $0.contains("warm undertone") })
        #expect(result.explanation.warnings.contains { $0.contains("muted saturation") })
        #expect(result.explanation.warnings.contains { $0.contains("low contrast") })
    }

    @Test func nullRGBIsOptionalAndDoesNotBlockRecommendation() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(season: "Soft Summer", rgbSamples: nil)
        )

        #expect(result.season.primary == "Soft Summer")
        #expect(result.palette.bestColors.count >= 12)
        #expect(!result.explanation.warnings.contains { $0.contains("RGB") || $0.contains("_rgb") })
    }

    @Test func malformedRGBIsIgnoredWithSpecificWarning() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(
                season: "True Autumn",
                undertone: "warm",
                rgbSamples: [
                    "skin_rgb": [151, 111],
                    "hair_rgb": [38, 29, 400]
                ]
            )
        )

        #expect(result.season.primary == "True Autumn")
        #expect(result.explanation.warnings.contains { $0.contains("skin_rgb") && $0.contains("malformed") })
        #expect(result.explanation.warnings.contains { $0.contains("hair_rgb") && $0.contains("malformed") })
    }

    @Test func RGBConversionUsesCIELABLightnessAndChroma() throws {
        let white = try validLab([255, 255, 255])
        let black = try validLab([0, 0, 0])
        let red = try validLab([255, 0, 0])

        #expect(white.lightness > 99)
        #expect(black.lightness < 1)
        #expect(red.chroma > 90)
    }

    @Test func skinDepthNeverDeterminesUndertone() async throws {
        let light = try await service.generateRecommendations(
            from: phenotype(
                season: "True Autumn",
                undertone: "warm",
                skinTone: "light"
            )
        )
        let deep = try await service.generateRecommendations(
            from: phenotype(
                season: "True Autumn",
                undertone: "warm",
                skinTone: "deep"
            )
        )

        #expect(light.profile.undertone == "warm")
        #expect(deep.profile.undertone == "warm")
        #expect(light.season.primary == deep.season.primary)
        #expect(light.palette.bestColors.first?.id != deep.palette.bestColors.first?.id)
    }

    @Test func highAndLowContrastProduceDifferentOutfitFormulas() async throws {
        let high = try await service.generateRecommendations(
            from: phenotype(season: "True Winter", undertone: "cool", contrast: "high")
        )
        let low = try await service.generateRecommendations(
            from: phenotype(season: "True Winter", undertone: "cool", contrast: "low")
        )

        #expect(high.outfitGuidance.preferredContrast == "high")
        #expect(low.outfitGuidance.preferredContrast == "low")
        #expect(high.outfitGuidance.recommendedFormulas != low.outfitGuidance.recommendedFormulas)
        #expect(high.outfitGuidance.printGuidance != low.outfitGuidance.printGuidance)
    }

    @Test func invalidSemanticValuesAreReportedAndHandledNullSafely() async throws {
        let result = try await service.generateRecommendations(
            from: phenotype(
                season: "Unknown Season",
                undertone: "chartreuse",
                contrast: "maximum",
                saturation: "glossy",
                skinTone: "bronzed"
            )
        )

        #expect(!result.season.primary.isEmpty)
        #expect(result.explanation.warnings.count >= 5)
        #expect(result.profile.undertone == "neutral")
        #expect(result.profile.depth == "medium")
    }

    @Test func canonicalColourIDsRemainStableAcrossScans() async throws {
        let first = try await service.generateRecommendations(
            from: phenotype(scanID: "scan-a", season: "Dark Autumn")
        )
        let second = try await service.generateRecommendations(
            from: phenotype(scanID: "scan-b", season: "Dark Autumn")
        )

        #expect(first.palette.bestColors.map(\.id) == second.palette.bestColors.map(\.id))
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

    @Test func rejectsMissingSourceScanID() async {
        await #expect(throws: StyleRecommendationServiceError.self) {
            try await service.generateRecommendations(from: phenotype(scanID: "   "))
        }
    }

    @Test func detectsStaleRecommendationsUsingScanAndEngineVersion() async throws {
        let recommendations = try await service.generateRecommendations(from: phenotype(scanID: "scan-a"))

        #expect(!recommendations.isStale(comparedWith: "scan-a"))
        #expect(recommendations.isStale(comparedWith: "scan-b"))
    }

    @Test func modelsRoundTripThroughCodableWithSnakeCaseStructuredFields() async throws {
        let originalPhenotype = phenotype(rgbSamples: ["skin_rgb": [151, 111, 91]])
        let originalRecommendations = try await service.generateRecommendations(from: originalPhenotype)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(originalRecommendations)
        let json = try #require(String(data: data, encoding: .utf8))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decodedPhenotype = try decoder.decode(UserPhenotype.self, from: encoder.encode(originalPhenotype))
        let decodedRecommendations = try decoder.decode(StyleRecommendations.self, from: data)

        #expect(json.contains("\"outfit_guidance\""))
        #expect(json.contains("\"best_colours\""))
        #expect(json.contains("\"engine_version\""))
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

    @Test func colourExplorerUsesDeterministicLabLCHPaletteComparison() async throws {
        let recommendations = try await service.generateRecommendations(
            from: phenotype(season: "Bright Winter", undertone: "cool", contrast: "high", saturation: "vibrant")
        )
        let exact = try #require(recommendations.palette.bestColors.first)
        let result = try StyleColourExplorerService().evaluate(
            hex: exact.hex.lowercased(),
            recommendations: recommendations
        )

        #expect(result.rating == .excellent)
        #expect(result.nearestAlternative.id == exact.id)
        #expect(result.inputHex == exact.hex.uppercased())
    }

    @Test func colourExplorerRejectsMalformedHexWithoutScoring() async throws {
        let recommendations = try await service.generateRecommendations(from: phenotype())

        #expect(throws: StyleColourExplorerError.invalidHex) {
            try StyleColourExplorerService().evaluate(hex: "#12FG", recommendations: recommendations)
        }
    }

    @Test func outfitFormulaBuilderCreatesStableMappedCombinations() async throws {
        let recommendations = try await service.generateRecommendations(from: phenotype(season: "Dark Autumn"))
        let first = StyleOutfitFormulaBuilder.formulas(from: recommendations)
        let second = StyleOutfitFormulaBuilder.formulas(from: recommendations)

        #expect(first.count == 4)
        #expect(first == second)
        #expect(first.allSatisfy { (2 ... 3).contains($0.pieces.count) })
        #expect(first.flatMap(\.pieces).allSatisfy { !$0.garment.isEmpty })
    }

    @Test func favouritesPersistenceDeduplicatesColoursAndFormulas() async throws {
        let suiteName = "StyleFavorites-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let remote = InMemoryStyleFavoritesRemoteStore()
        let repository = StyleFavoritesRepository(
            defaults: defaults,
            remote: remote,
            userIDProvider: { "test-user" }
        )
        let recommendations = try await service.generateRecommendations(from: phenotype())
        let color = try #require(recommendations.palette.bestColors.first)
        let formula = try #require(StyleOutfitFormulaBuilder.formulas(from: recommendations).first)
        let duplicates = StyleFavoritesSnapshot(
            colors: [color, color],
            formulas: [formula, formula]
        )

        try await repository.save(duplicates)
        let relaunchedRepository = StyleFavoritesRepository(
            defaults: defaults,
            remote: remote,
            userIDProvider: { "test-user" }
        )
        let loaded = await relaunchedRepository.load()

        #expect(loaded.colors == [color])
        #expect(loaded.formulas == [formula])
        #expect(await remote.snapshot?.colors == [color])
        #expect(await remote.snapshot?.formulas == [formula])
    }

    @Test func offlineFavouriteRemovalSurvivesRelaunchAndRepairsCloud() async throws {
        let suiteName = "StyleFavoritesRemoval-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let remote = InMemoryStyleFavoritesRemoteStore()
        let onlineRepository = StyleFavoritesRepository(
            defaults: defaults,
            remote: remote,
            userIDProvider: { "test-user" }
        )
        let recommendation = try await service.generateRecommendations(from: phenotype())
        let color = try #require(recommendation.palette.bestColors.first)
        try await onlineRepository.save(StyleFavoritesSnapshot(colors: [color], formulas: []))
        try await Task.sleep(nanoseconds: 2_000_000)
        let offlineRepository = StyleFavoritesRepository(
            defaults: defaults,
            remote: FailingStyleFavoritesRemoteStore(),
            userIDProvider: { "test-user" }
        )

        await #expect(throws: StyleProfileTestError.remoteUnavailable) {
            try await offlineRepository.save(.empty)
        }
        let relaunchedRepository = StyleFavoritesRepository(
            defaults: defaults,
            remote: remote,
            userIDProvider: { "test-user" }
        )
        let reloaded = await relaunchedRepository.load()

        #expect(reloaded.colors.isEmpty)
        #expect(reloaded.formulas.isEmpty)
        #expect(await remote.snapshot?.colors.isEmpty == true)
    }

    @Test func adaptsLegacyColourFieldNamesAtOneCanonicalBoundary() {
        let record = PersistedScanRecord(
            payload: ScanPayload(
                raw: [
                    "json_data": .object([
                        "colouring": .object([
                            "Hair colour": .string("Espresso Brown"),
                            "eyeColor": .string("Hazel"),
                            "seasonal_color": .string("Dark Autumn"),
                            "skinRgb": .array([.number(132), .number(94), .number(75)]),
                            "legacy_unused_field": .string("ignored")
                        ])
                    ])
                ]
            ),
            meta: ScanResultMeta(scanId: "legacy-scan", source: "legacy"),
            savedAt: Date(timeIntervalSince1970: 90)
        )

        let mapping = PhenotypeMapper.map(from: record)

        #expect(mapping.phenotype.hairColor == "Espresso Brown")
        #expect(mapping.phenotype.eyeColor == "Hazel")
        #expect(mapping.phenotype.seasonalPalette == "Dark Autumn")
        #expect(mapping.phenotype.rgbSamples?["skin_rgb"] == [132, 94, 75])
        #expect(mapping.diagnostics.fieldsUsed.contains("hair_colour"))
        #expect(mapping.diagnostics.ignoredFields == ["colouring.legacy_unused_field"])
    }

    @Test func legacyRecommendationPayloadDefaultsNewDiagnosticMetadata() async throws {
        let recommendation = try await service.generateRecommendations(from: phenotype())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var object = try #require(
            JSONSerialization.jsonObject(with: encoder.encode(recommendation)) as? [String: Any]
        )
        var metadata = try #require(object["metadata"] as? [String: Any])
        metadata.removeValue(forKey: "owner_user_id")
        metadata.removeValue(forKey: "source_scan_saved_at")
        object["metadata"] = metadata
        var explanation = try #require(object["explanation"] as? [String: Any])
        explanation.removeValue(forKey: "confidence_adjustments")
        object["explanation"] = explanation
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(StyleRecommendations.self, from: data)

        #expect(decoded.metadata.ownerUserId == nil)
        #expect(decoded.metadata.sourceScanSavedAt == nil)
        #expect(decoded.explanation.confidenceAdjustments.isEmpty)
    }

    @Test func malformedPersistedHexRejectsTheBackendDocument() async throws {
        let recommendation = try await service.generateRecommendations(from: phenotype())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var object = try #require(
            JSONSerialization.jsonObject(with: encoder.encode(recommendation)) as? [String: Any]
        )
        var palette = try #require(object["palette"] as? [String: Any])
        var bestColors = try #require(palette["best_colours"] as? [[String: Any]])
        bestColors[0]["hex"] = "#12XYZ9"
        palette["best_colours"] = bestColors
        object["palette"] = palette
        let malformedData = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        #expect(throws: DecodingError.self) {
            try decoder.decode(StyleRecommendations.self, from: malformedData)
        }
    }

    @Test func malformedLocalRecommendationCacheIsIgnored() async throws {
        let suiteName = "StyleMalformedCache-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(
            Data(#"{"not":"a-style-recommendation"}"#.utf8),
            forKey: "aiscend.style.recommendations.guest.v3"
        )
        let repository = StyleRecommendationsRepository(
            defaults: defaults,
            remoteStore: InMemoryStyleRemoteStore(),
            userIDProvider: { nil }
        )

        #expect(await repository.loadCachedRecommendations() == nil)
    }

    @Test func generationIsIdempotentAndDeduplicatesConcurrentRequests() async throws {
        let repository = RecordingRecommendationsRepository()
        let countingService = CountingRecommendationService()
        let coordinator = StyleRecommendationGenerationCoordinator(
            repository: repository,
            service: countingService,
            userIDProvider: { "user-1" }
        )
        let source = phenotype(scanID: "same-scan")

        async let first = coordinator.recommendations(for: source, force: false)
        async let second = coordinator.recommendations(for: source, force: false)
        let pair = try await (first, second)
        let cached = try await coordinator.recommendations(for: source, force: false)

        #expect(pair.0 == pair.1)
        #expect(cached == pair.0)
        #expect(pair.0.metadata.ownerUserId == "user-1")
        #expect(await countingService.invocationCount == 1)
        #expect(await repository.saveCount == 1)
    }

    @Test func offlineRecommendationGenerationStillReturnsAndCachesResult() async throws {
        let suiteName = "StyleOfflineGeneration-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let repository = StyleRecommendationsRepository(
            defaults: defaults,
            remoteStore: FailingStyleRemoteStore(),
            userIDProvider: { "offline-user" }
        )
        let coordinator = StyleRecommendationGenerationCoordinator(
            repository: repository,
            service: service,
            userIDProvider: { "offline-user" }
        )

        let generated = try await coordinator.recommendations(for: phenotype(), force: false)

        #expect(generated.metadata.ownerUserId == "offline-user")
        #expect(await repository.loadCachedRecommendations() == generated)
    }

    @Test func repositoriesDoNotLetAnOlderScanWinARace() async throws {
        let suiteName = "StyleRace-\(UUID().uuidString)"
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
        let newerPhenotype = phenotype(
            scanID: "newer",
            createdAt: Date(timeIntervalSince1970: 300)
        )
        let olderPhenotype = phenotype(
            scanID: "older",
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let newerRecommendation = try await service.generateRecommendations(from: newerPhenotype)
        let olderRecommendation = try await service.generateRecommendations(from: olderPhenotype)

        try await phenotypeRepository.saveLatestPhenotype(newerPhenotype)
        try await phenotypeRepository.saveLatestPhenotype(olderPhenotype)
        try await recommendationsRepository.saveLatestRecommendations(newerRecommendation)
        try await recommendationsRepository.saveLatestRecommendations(olderRecommendation)

        #expect(await phenotypeRepository.loadCachedPhenotype()?.scanId == "newer")
        #expect(await recommendationsRepository.loadCachedRecommendations()?.scanId == "newer")
    }

    @Test @MainActor
    func styleViewModelCoversLoadingEmptyContentOutdatedAndErrorStates() async throws {
        #if DEBUG
        let loading = StyleRecommendationsViewModel(
            previewPhenotype: nil,
            previewRecommendations: nil,
            previewState: .loading
        )
        #expect(loading.state == .loading)
        #endif

        let cachedPhenotype = phenotype(scanID: "deleted-scan")
        let cachedRecommendation = try await service.generateRecommendations(from: cachedPhenotype)
        let empty = StyleRecommendationsViewModel(
            latestScanRepository: StubScanResultsRepository(latest: nil),
            phenotypeRepository: RecordingPhenotypeRepository(saved: cachedPhenotype),
            recommendationsRepository: RecordingRecommendationsRepository(saved: cachedRecommendation),
            recommendationService: service
        )
        await empty.load()
        #expect(empty.state == .empty)
        #expect(empty.phenotype == nil)
        #expect(empty.recommendations == nil)

        let currentScan = completeScan()
        let currentPhenotype = PhenotypeMapper.derive(from: currentScan)
        let currentRecommendation = try await service.generateRecommendations(from: currentPhenotype)
        let content = StyleRecommendationsViewModel(
            latestScanRepository: StubScanResultsRepository(latest: currentScan),
            phenotypeRepository: RecordingPhenotypeRepository(saved: currentPhenotype),
            recommendationsRepository: RecordingRecommendationsRepository(saved: currentRecommendation),
            recommendationService: service
        )
        await content.load()
        #expect(content.state == .ready)
        #expect(content.recommendations?.scanId == "scan-complete")

        var newerScan = currentScan
        newerScan.meta.scanId = "newer-scan"
        newerScan.savedAt = Date(timeIntervalSince1970: 900)
        let outdated = StyleRecommendationsViewModel(
            latestScanRepository: StubScanResultsRepository(latest: newerScan),
            phenotypeRepository: RecordingPhenotypeRepository(saved: currentPhenotype),
            recommendationsRepository: RecordingRecommendationsRepository(saved: currentRecommendation),
            recommendationService: service
        )
        await outdated.load()
        #expect(outdated.state == .outdated)
        #expect(outdated.recommendations?.scanId == "scan-complete")

        let failed = StyleRecommendationsViewModel(
            latestScanRepository: StubScanResultsRepository(latest: currentScan),
            phenotypeRepository: RecordingPhenotypeRepository(),
            recommendationsRepository: RecordingRecommendationsRepository(),
            recommendationService: FailingRecommendationService()
        )
        await failed.load()
        #expect(failed.state == .error)
        #expect(failed.errorMessage != nil)
    }

    private var service: LocalStyleRecommendationService {
        LocalStyleRecommendationService(now: { Date(timeIntervalSince1970: 500) })
    }

    private func validLab(_ values: [Double]) throws -> StyleLabColor {
        switch StyleColorScience.validateAndConvert(values) {
        case .valid(let lab):
            return lab
        case .malformed:
            throw StyleProfileTestError.malformedRGB
        }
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
                    "lips": .object(["colour": .string("Plum")]),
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
                            "skin_tone": .string("medium"),
                            "undertone": .string("cool"),
                            "seasonal_colour": .string("True Winter"),
                            "skin_saturation": .string("balanced"),
                            "contrast": .string("high"),
                            "hair_colour": .string("Dark Brown"),
                            "eye_colour": .string("Green Gray"),
                            "samples": .object([
                                "skin_rgb": .array([.number(151), .number(111), .number(91)]),
                                "hair_rgb": .array([.number(38), .number(29), .number(25)]),
                                "eye_rgb": .array([.number(64), .number(50), .number(39)]),
                                "brow_rgb": .array([.number(45), .number(34), .number(29)])
                            ])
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
        createdAt: Date = Date(timeIntervalSince1970: 100),
        season: String? = "True Winter",
        undertone: String? = "cool",
        contrast: String? = "medium",
        saturation: String? = "balanced",
        skinTone: String? = "medium",
        faceShape: String? = "Oval",
        rgbSamples: [String: [Double]]? = nil
    ) -> UserPhenotype {
        UserPhenotype(
            id: "phenotype-\(scanID)",
            scanId: scanID,
            createdAt: createdAt,
            faceShape: faceShape,
            skinTone: skinTone,
            undertone: undertone,
            contrastLevel: contrast,
            saturationLevel: saturation,
            seasonalPalette: season,
            eyeColor: "green",
            hairColor: "brown",
            eyebrowColor: "brown",
            facialHairColor: nil,
            apparentAge: nil,
            jawDefinition: "defined",
            cheekboneProminence: "prominent",
            facialProportions: "balanced",
            lipColor: "Rose",
            rgbSamples: rgbSamples
        )
    }

    private static let seasonCases: [SeasonCase] = [
        .init(name: "Bright Spring", undertone: "warm", saturation: "vibrant", contrast: "high", depth: "medium"),
        .init(name: "Light Spring", undertone: "warm", saturation: "balanced", contrast: "low", depth: "light"),
        .init(name: "True Autumn", undertone: "warm", saturation: "muted", contrast: "medium", depth: "medium"),
        .init(name: "Dark Autumn", undertone: "warm", saturation: "balanced", contrast: "high", depth: "deep"),
        .init(name: "Bright Winter", undertone: "cool", saturation: "vibrant", contrast: "high", depth: "medium"),
        .init(name: "True Winter", undertone: "cool", saturation: "balanced", contrast: "high", depth: "medium"),
        .init(name: "Light Summer", undertone: "cool", saturation: "muted", contrast: "low", depth: "light"),
        .init(name: "True Summer", undertone: "cool", saturation: "muted", contrast: "medium", depth: "medium"),
        .init(name: "Soft Summer", undertone: "cool", saturation: "muted", contrast: "low", depth: "medium")
    ]
}

struct SeasonCase: CustomTestStringConvertible, Sendable {
    let name: String
    let undertone: String
    let saturation: String
    let contrast: String
    let depth: String

    var testDescription: String { name }
}

private actor RecordingPhenotypeRepository: PhenotypeRepositoryProtocol {
    var saved: UserPhenotype?

    init(saved: UserPhenotype? = nil) {
        self.saved = saved
    }

    func saveLatestPhenotype(_ phenotype: UserPhenotype) async throws { saved = phenotype }
    func loadCachedPhenotype() async -> UserPhenotype? { saved }
    func loadLatestPhenotype() async throws -> UserPhenotype? { saved }
}

private actor RecordingRecommendationsRepository: StyleRecommendationsRepositoryProtocol {
    var saved: StyleRecommendations?
    var saveCount = 0

    init(saved: StyleRecommendations? = nil) {
        self.saved = saved
    }

    func saveLatestRecommendations(_ recommendations: StyleRecommendations) async throws {
        saved = recommendations
        saveCount += 1
    }
    func loadCachedRecommendations() async -> StyleRecommendations? { saved }
    func loadLatestRecommendations() async throws -> StyleRecommendations? { saved }
}

private actor InMemoryStyleRemoteStore: StyleProfileRemoteStoreProtocol {
    var phenotype: UserPhenotype?
    var recommendations: StyleRecommendations?

    func savePhenotype(_ phenotype: UserPhenotype, userID: String) async throws { self.phenotype = phenotype }
    func loadPhenotype(userID: String) async throws -> UserPhenotype? { phenotype }
    func saveRecommendations(_ recommendations: StyleRecommendations, userID: String) async throws {
        self.recommendations = recommendations
    }
    func loadRecommendations(userID: String) async throws -> StyleRecommendations? { recommendations }
}

private actor InMemoryStyleFavoritesRemoteStore: StyleFavoritesRemoteStoreProtocol {
    var snapshot: StyleFavoritesSnapshot?

    func load(userID: String) async throws -> StyleFavoritesSnapshot? { snapshot }
    func save(_ snapshot: StyleFavoritesSnapshot, userID: String) async throws {
        self.snapshot = snapshot
    }
}

private enum StyleProfileTestError: Error {
    case remoteUnavailable
    case malformedRGB
}

private struct FailingStyleRemoteStore: StyleProfileRemoteStoreProtocol {
    func savePhenotype(_ phenotype: UserPhenotype, userID: String) async throws {
        throw StyleProfileTestError.remoteUnavailable
    }
    func loadPhenotype(userID: String) async throws -> UserPhenotype? {
        throw StyleProfileTestError.remoteUnavailable
    }
    func saveRecommendations(_ recommendations: StyleRecommendations, userID: String) async throws {
        throw StyleProfileTestError.remoteUnavailable
    }
    func loadRecommendations(userID: String) async throws -> StyleRecommendations? {
        throw StyleProfileTestError.remoteUnavailable
    }
}

private actor CountingRecommendationService: StyleRecommendationServiceProtocol {
    private(set) var invocationCount = 0

    func generateRecommendations(from phenotype: UserPhenotype) async throws -> StyleRecommendations {
        invocationCount += 1
        try await Task.sleep(nanoseconds: 50_000_000)
        return try await LocalStyleRecommendationService(
            now: { Date(timeIntervalSince1970: 500) }
        ).generateRecommendations(from: phenotype)
    }
}

private struct FailingRecommendationService: StyleRecommendationServiceProtocol {
    func generateRecommendations(from phenotype: UserPhenotype) async throws -> StyleRecommendations {
        throw StyleProfileTestError.remoteUnavailable
    }
}

private struct FailingStyleFavoritesRemoteStore: StyleFavoritesRemoteStoreProtocol {
    func load(userID: String) async throws -> StyleFavoritesSnapshot? {
        throw StyleProfileTestError.remoteUnavailable
    }

    func save(_ snapshot: StyleFavoritesSnapshot, userID: String) async throws {
        throw StyleProfileTestError.remoteUnavailable
    }
}

private actor StubScanResultsRepository: ScanResultsRepositoryProtocol {
    private var latest: PersistedScanRecord?

    init(latest: PersistedScanRecord?) {
        self.latest = latest
    }

    func loadLatestPersistedResult() async -> PersistedScanRecord? { latest }
    func loadPersistedArchive() async -> [PersistedScanRecord] { latest.map { [$0] } ?? [] }
    func storeLatestPersistedResult(_ result: PersistedScanRecord?) async { latest = result }

    func autoSaveFreshResultIfNeeded(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser?
    ) async -> ScanAutoSaveResult {
        latest = result
        return ScanAutoSaveResult(result: result, state: .localOnly)
    }
}
