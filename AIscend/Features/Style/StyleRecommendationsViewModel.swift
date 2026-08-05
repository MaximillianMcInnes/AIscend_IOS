//
//  StyleRecommendationsViewModel.swift
//  AIscend
//

import Foundation
import Combine

@MainActor
final class StyleRecommendationsViewModel: ObservableObject {
    @Published private(set) var phenotype: UserPhenotype?
    @Published private(set) var recommendations: StyleRecommendations?
    @Published private(set) var latestScan: PersistedScanRecord?
    @Published private(set) var state: StyleProfileLoadingState = .idle
    @Published private(set) var errorMessage: String?
    @Published private(set) var mappingDiagnostics: PhenotypeMappingDiagnostics?

    private let latestScanRepository: ScanResultsRepositoryProtocol
    private let phenotypeRepository: PhenotypeRepositoryProtocol
    private let recommendationsRepository: StyleRecommendationsRepositoryProtocol
    private let generationCoordinator: StyleRecommendationCoordinating
    private var loadTask: Task<Void, Never>?
    private var generationTask: Task<Void, Never>?
    private var lastManualRefreshAt: Date = .distantPast

    init() {
        let recommendationsRepository = StyleRecommendationsRepository()
        self.latestScanRepository = ScanResultsRepository()
        self.phenotypeRepository = PhenotypeRepository()
        self.recommendationsRepository = recommendationsRepository
        self.generationCoordinator = StyleRecommendationGenerationCoordinator.shared
    }

    init(
        latestScanRepository: ScanResultsRepositoryProtocol,
        phenotypeRepository: PhenotypeRepositoryProtocol,
        recommendationsRepository: StyleRecommendationsRepositoryProtocol,
        recommendationService: StyleRecommendationServiceProtocol
    ) {
        self.latestScanRepository = latestScanRepository
        self.phenotypeRepository = phenotypeRepository
        self.recommendationsRepository = recommendationsRepository
        self.generationCoordinator = StyleRecommendationGenerationCoordinator(
            repository: recommendationsRepository,
            service: recommendationService
        )
    }

    #if DEBUG
    init(
        previewPhenotype: UserPhenotype?,
        previewRecommendations: StyleRecommendations?,
        previewState: StyleProfileLoadingState,
        previewErrorMessage: String? = nil
    ) {
        self.latestScanRepository = ScanResultsRepository()
        self.phenotypeRepository = PhenotypeRepository()
        self.recommendationsRepository = StyleRecommendationsRepository()
        self.generationCoordinator = StyleRecommendationGenerationCoordinator.shared
        self.phenotype = previewPhenotype
        self.recommendations = previewRecommendations
        self.state = previewState
        self.errorMessage = previewErrorMessage
    }
    #endif

    var isShowingCachedData: Bool { state == .showingCache }

    var isRefreshing: Bool {
        state == .loading || state == .generating
    }

    var isOutdated: Bool { state == .outdated }

    func load() async {
        loadTask?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.performLoad()
        }
        loadTask = task
        await task.value
    }

    func refreshManually() {
        guard Date().timeIntervalSince(lastManualRefreshAt) >= 1.25,
              generationTask == nil else { return }
        lastManualRefreshAt = .now

        generationTask = Task { [weak self] in
            guard let self else { return }
            defer { generationTask = nil }
            await regenerateForLatestScan(force: true)
        }
    }

    func cancel() {
        loadTask?.cancel()
        generationTask?.cancel()
        loadTask = nil
        generationTask = nil
    }
}

private extension StyleRecommendationsViewModel {
    func performLoad() async {
        state = .loading
        errorMessage = nil

        async let cachedPhenotype = phenotypeRepository.loadCachedPhenotype()
        async let cachedRecommendations = recommendationsRepository.loadCachedRecommendations()
        let cache = await (cachedPhenotype, cachedRecommendations)

        guard !Task.isCancelled else { return }
        phenotype = cache.0
        recommendations = cache.1
        if cache.0 != nil || cache.1 != nil {
            state = .showingCache
        }

        let scan = await latestScanRepository.loadLatestPersistedResult()
        guard !Task.isCancelled else { return }
        latestScan = scan

        guard let scan else {
            phenotype = nil
            recommendations = nil
            state = .empty
            return
        }
        let scanID = scan.meta.scanId?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfStyleEmpty
            ?? PhenotypeMapper.stableLocalScanID(for: scan)
        StyleProfileLogger.event("latest_scan_loaded", scanID: scanID)

        do {
            async let remotePhenotype = phenotypeRepository.loadLatestPhenotype()
            async let remoteRecommendations = recommendationsRepository.loadLatestRecommendations()
            let remote = try await (remotePhenotype, remoteRecommendations)
            guard !Task.isCancelled else { return }

            if let remotePhenotype = remote.0, remotePhenotype.scanId == scanID {
                phenotype = remotePhenotype
            }
            if let remoteRecommendations = remote.1, remoteRecommendations.scanId == scanID {
                recommendations = remoteRecommendations
            }
        } catch {
            errorMessage = "Your cached style profile is available, but cloud refresh could not finish."
        }

        let mapping = PhenotypeMapper.map(from: scan)
        mappingDiagnostics = mapping.diagnostics
        let derived = mapping.phenotype
        if let recommendations, recommendations.isStale(comparedWith: derived.scanId) {
            state = .outdated
            return
        }

        await regenerateForLatestScan(force: false)
    }

    func regenerateForLatestScan(force: Bool) async {
        guard let latestScan else {
            state = .empty
            return
        }

        let mapping = PhenotypeMapper.map(from: latestScan)
        mappingDiagnostics = mapping.diagnostics
        let derived = mapping.phenotype
        let needsPhenotype = phenotype?.scanId != derived.scanId
        let needsRecommendations = recommendations?.isStale(comparedWith: derived.scanId) ?? true

        if !force, !needsPhenotype, !needsRecommendations {
            state = .ready
            return
        }

        state = .generating
        do {
            if needsPhenotype || force {
                phenotype = derived
                StyleProfileLogger.event("phenotype_derived", scanID: derived.scanId)
                do {
                    try await phenotypeRepository.saveLatestPhenotype(derived)
                } catch {
                    errorMessage = "Saved on this device; cloud profile sync will retry later."
                }
            }

            let generated = try await generationCoordinator.recommendations(
                for: derived,
                force: force
            )
            guard !Task.isCancelled else { return }
            recommendations = generated
            state = .ready
        } catch is CancellationError {
            return
        } catch {
            StyleProfileLogger.event("style_recommendation_generation_failed", scanID: derived.scanId, error: error)
            errorMessage = "Style recommendations could not be generated from this scan."
            state = recommendations == nil ? .error : .ready
        }
    }
}

private extension String {
    var nilIfStyleEmpty: String? { isEmpty ? nil : self }
}
