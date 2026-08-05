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
    private let generationCoordinator: StyleRecommendationCoordinating

    init(
        phenotypeRepository: PhenotypeRepositoryProtocol = PhenotypeRepository(),
        generationCoordinator: StyleRecommendationCoordinating = StyleRecommendationGenerationCoordinator.shared
    ) {
        self.phenotypeRepository = phenotypeRepository
        self.generationCoordinator = generationCoordinator
    }

    init(
        phenotypeRepository: PhenotypeRepositoryProtocol,
        recommendationsRepository: StyleRecommendationsRepositoryProtocol,
        recommendationService: StyleRecommendationServiceProtocol
    ) {
        self.phenotypeRepository = phenotypeRepository
        self.generationCoordinator = StyleRecommendationGenerationCoordinator(
            repository: recommendationsRepository,
            service: recommendationService
        )
    }

    func handle(_ scan: PersistedScanRecord, completion: ScanStyleProfileCompletion) async throws {
        guard case .succeeded = completion, scan.isDisplayable else { return }
        try Task.checkCancellation()

        let mapping = PhenotypeMapper.map(from: scan)
        let phenotype = mapping.phenotype

        StyleProfileLogger.event("phenotype_derived", scanID: phenotype.scanId)
        var firstPersistenceError: Error?

        do {
            try await phenotypeRepository.saveLatestPhenotype(phenotype)
        } catch {
            // The repository writes the local cache before attempting Firestore.
            firstPersistenceError = error
        }

        do {
            _ = try await generationCoordinator.recommendations(for: phenotype, force: false)
        } catch {
            StyleProfileLogger.event("style_recommendation_generation_failed", scanID: phenotype.scanId, error: error)
            throw error
        }

        if let firstPersistenceError {
            throw firstPersistenceError
        }
    }
}
