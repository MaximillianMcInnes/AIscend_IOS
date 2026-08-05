//
//  StyleRecommendationGenerationCoordinator.swift
//  AIscend
//

import Foundation

protocol StyleRecommendationCoordinating: Sendable {
    func recommendations(
        for phenotype: UserPhenotype,
        force: Bool
    ) async throws -> StyleRecommendations
}

actor StyleRecommendationGenerationCoordinator: StyleRecommendationCoordinating {
    static let shared = StyleRecommendationGenerationCoordinator()

    private let repository: StyleRecommendationsRepositoryProtocol
    private let service: StyleRecommendationServiceProtocol
    private let userIDProvider: @Sendable () async -> String?
    private var inFlight: [
        StyleRecommendationGenerationKey: Task<StyleRecommendations, Error>
    ] = [:]

    init(
        repository: StyleRecommendationsRepositoryProtocol = StyleRecommendationsRepository(),
        service: StyleRecommendationServiceProtocol = LocalStyleRecommendationService(),
        userIDProvider: @escaping @Sendable () async -> String? = {
            await StyleProfileAuthentication.currentUserID()
        }
    ) {
        self.repository = repository
        self.service = service
        self.userIDProvider = userIDProvider
    }

    func recommendations(
        for phenotype: UserPhenotype,
        force: Bool = false
    ) async throws -> StyleRecommendations {
        let userID = await normalizedUserID() ?? "guest"
        let key = StyleRecommendationGenerationKey(
            userID: userID,
            scanID: phenotype.scanId,
            engineVersion: StyleRecommendationEngine.currentVersion
        )

        if !force,
           let cached = await repository.loadCachedRecommendations(),
           cached.isValid(for: key) {
            StyleProfileLogger.event("style_generation_idempotent_cache_hit", scanID: key.scanID)
            return cached
        }

        if let existing = inFlight[key] {
            StyleProfileLogger.event("style_generation_deduplicated", scanID: key.scanID)
            return try await existing.value
        }

        let repository = repository
        let service = service
        let task = Task<StyleRecommendations, Error> {
            let generated = try await service.generateRecommendations(from: phenotype)
                .owned(by: userID)
            do {
                try await repository.saveLatestRecommendations(generated)
            } catch {
                // Repositories persist locally before cloud sync. The result remains
                // usable offline and the next load retries the remote path.
                StyleProfileLogger.event(
                    "style_recommendations_remote_sync_deferred",
                    scanID: key.scanID,
                    error: error
                )
            }
            return generated
        }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        return try await task.value
    }

    private func normalizedUserID() async -> String? {
        let value = await userIDProvider()?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }
}
