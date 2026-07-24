//
//  StyleProfileUpdateService.swift
//  AIscend
//

import Foundation

protocol StyleProfileUpdating: Sendable {
    func handle(_ scan: PersistedScanRecord, completion: ScanStyleProfileCompletion) async throws
}

actor StyleProfileUpdateService: StyleProfileUpdating {
    private let phenotypeRepository: PhenotypeRepositoryProtocol
    private let recommendationsRepository: StyleRecommendationsRepositoryProtocol
    private let recommendationService: StyleRecommendationServiceProtocol
    private var inFlightScanIDs: Set<String> = []

    init(
        phenotypeRepository: PhenotypeRepositoryProtocol = PhenotypeRepository(),
        recommendationsRepository: StyleRecommendationsRepositoryProtocol = StyleRecommendationsRepository(),
        recommendationService: StyleRecommendationServiceProtocol = LocalStyleRecommendationService()
    ) {
        self.phenotypeRepository = phenotypeRepository
        self.recommendationsRepository = recommendationsRepository
        self.recommendationService = recommendationService
    }

    func handle(_ scan: PersistedScanRecord, completion: ScanStyleProfileCompletion) async throws {
        guard case .succeeded = completion, scan.isDisplayable else { return }
        try Task.checkCancellation()

        let phenotype = PhenotypeMapper.derive(from: scan)
        guard !inFlightScanIDs.contains(phenotype.scanId) else { return }
        inFlightScanIDs.insert(phenotype.scanId)
        defer { inFlightScanIDs.remove(phenotype.scanId) }

        StyleProfileLogger.event("phenotype_derived", scanID: phenotype.scanId)
        var firstPersistenceError: Error?

        do {
            try await phenotypeRepository.saveLatestPhenotype(phenotype)
        } catch {
            // The repository writes the local cache before attempting Firestore.
            firstPersistenceError = error
        }

        do {
            let recommendations = try await recommendationService.generateRecommendations(from: phenotype)
            do {
                try await recommendationsRepository.saveLatestRecommendations(recommendations)
            } catch {
                firstPersistenceError = firstPersistenceError ?? error
            }
        } catch {
            StyleProfileLogger.event("style_recommendation_generation_failed", scanID: phenotype.scanId, error: error)
            throw error
        }

        if let firstPersistenceError {
            throw firstPersistenceError
        }
    }
}
