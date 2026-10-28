//
//  SkinLabsViewModels.swift
//  AIscend
//

import Foundation
import SwiftUI

@MainActor
final class SkinLabsViewModel: ObservableObject {
    @Published private(set) var state: SkinAnalysisState = .idle
    @Published private(set) var saveState: SkinScanSaveState = .idle
    @Published private(set) var history: [SavedSkinScan] = []
    @Published private(set) var previousScan: SavedSkinScan?
    @Published private(set) var comparison: SkinScanComparison?
    @Published private(set) var comparisonState: SkinComparisonLoadState = .idle
    @Published private(set) var topConcerns: [SkinMetric] = []
    @Published private(set) var regionAnchors: [SkinFaceRegionAnchor] = []
    @Published var selectedRegion: FaceSkinRegion?
    @Published var originalImageState: SkinImageLoadingState = .idle
    @Published var improvedImageState: SkinImageLoadingState = .idle
    @Published var visionProcessingState: SkinVisionProcessingState = .idle
    @Published private(set) var facePresentation: ProcessedFacePresentation?

    private let repository: SkinScanRepositoryProtocol
    private let comparisonService: SkinScanComparisonService
    private let concernService: SkinConcernRankingService
    private let facePipeline: SkinFacePresentationPipeline
    private var hasLoaded = false
    private var processedFaceScanID: String?

    init(
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        comparisonService: SkinScanComparisonService = SkinScanComparisonService(),
        concernService: SkinConcernRankingService = SkinConcernRankingService(),
        facePipeline: SkinFacePresentationPipeline = .shared
    ) {
        self.repository = repository
        self.comparisonService = comparisonService
        self.concernService = concernService
        self.facePipeline = facePipeline
    }

    var currentScan: SavedSkinScan? {
        if case .loaded(let scan) = state { return scan }
        return nil
    }

    var weeklyAllowance: SkinAnalysisWeeklyAllowance {
        SkinAnalysisWeeklyLimitPolicy.appDefault.allowance(for: history)
    }

    func load(force: Bool = false) async {
        guard force || !hasLoaded else { return }
        state = .loading
        do {
            let scans = try await repository.fetchScanHistory(limit: 50)
            apply(history: scans)
            hasLoaded = true
        } catch {
            state = .failed(message: userFacingLoadMessage(error))
        }
    }

    func accept(scanRecord: PersistedScanRecord, authenticatedUserUID: String?) async {
        guard let authenticatedUserUID,
              let scan = SkinAnalysisResponseMapper.savedScan(
                  from: scanRecord,
                  authenticatedUserUID: authenticatedUserUID
              )
        else {
            await load(force: true)
            return
        }

        // The backend result is presented before persistence completes.
        let prior = history.first { $0.scanID != scan.scanID && $0.createdAt < scan.createdAt }
        state = .loaded(scan)
        previousScan = prior
        comparison = prior.flatMap { comparisonService.comparison(current: scan, previous: $0) }
        comparisonState = prior == nil ? .noPreviousScan : .loaded
        topConcerns = concernService.topConcerns(for: scan)
        history = Self.merged([scan] + history)
        await save(scan)
    }

    func accept(scan: SavedSkinScan) async {
        let prior = history.first { $0.scanID != scan.scanID && $0.createdAt < scan.createdAt }
        state = .loaded(scan)
        previousScan = prior
        comparison = prior.flatMap { comparisonService.comparison(current: scan, previous: $0) }
        comparisonState = prior == nil ? .noPreviousScan : .loaded
        topConcerns = concernService.topConcerns(for: scan)
        history = Self.merged([scan] + history)
        await save(scan)
    }

    func retrySave() async {
        guard let currentScan else { return }
        await save(currentScan)
    }

    func retryLoad() async {
        await load(force: true)
    }

    func selectRegion(_ region: FaceSkinRegion?) {
        selectedRegion = region
    }

    func applyRegionAnchors(_ anchors: [SkinFaceRegionAnchor]) {
        regionAnchors = anchors.filter(\.isReliable)
        visionProcessingState = regionAnchors.isEmpty ? .unavailable : .ready
    }

    func updateVisionState(_ state: SkinVisionProcessingState) {
        visionProcessingState = state
        if case .failed = state { regionAnchors = [] }
        if state == .unavailable { regionAnchors = [] }
    }

    func processFacePresentation(for scan: SavedSkinScan) async {
        guard processedFaceScanID != scan.scanID else {
            SkinAnalysisDiagnostics.landmark("view_model_processing_skipped", "owner=dashboard scan_id=\(scan.scanID) reason=already_processed")
            return
        }
        processedFaceScanID = scan.scanID
        facePresentation = nil
        regionAnchors = []
        visionProcessingState = .processing
        SkinAnalysisDiagnostics.landmark(
            "view_model_processing_started",
            "owner=dashboard scan_id=\(scan.scanID) result_regions=\(Self.regionList(scan.faceRegionResults.map(\.region)))"
        )
        do {
            for try await presentation in facePipeline.presentations(for: scan) {
                facePresentation = presentation
                regionAnchors = Self.anchors(from: presentation)
                Self.logLandmarkDisplay(scan: scan, presentation: presentation, anchors: regionAnchors, owner: "dashboard")
            }
            visionProcessingState = regionAnchors.isEmpty ? .unavailable : .ready
            SkinAnalysisDiagnostics.landmark(
                "view_model_processing_finished",
                "owner=dashboard scan_id=\(scan.scanID) state=\(regionAnchors.isEmpty ? "unavailable" : "ready") anchors=\(regionAnchors.count)"
            )
        } catch {
            facePresentation = nil
            regionAnchors = []
            visionProcessingState = .failed(message: (error as? LocalizedError)?.errorDescription ?? "Face mapping could not be prepared.")
            SkinAnalysisDiagnostics.error("landmark_view_model_failed", error: error, details: "owner=dashboard scan_id=\(scan.scanID)")
        }
    }

    func setImageState(_ state: SkinImageLoadingState, improved: Bool) {
        if improved { improvedImageState = state }
        else { originalImageState = state }
    }

    private func save(_ scan: SavedSkinScan) async {
        guard saveState != .saving else { return }
        saveState = .saving
        do {
            try await repository.saveScan(scan)
            saveState = .saved
        } catch {
            saveState = .failed(message: "Your result is still visible, but it could not be saved. Check your connection and retry.")
        }
    }

    private func apply(history scans: [SavedSkinScan]) {
        history = Self.merged(scans)
        guard let latest = history.first else {
            state = .empty
            previousScan = nil
            comparison = nil
            comparisonState = .noPreviousScan
            topConcerns = []
            return
        }
        state = .loaded(latest)
        previousScan = history.dropFirst().first { $0.scanID != latest.scanID && $0.createdAt < latest.createdAt }
        comparison = previousScan.flatMap { comparisonService.comparison(current: latest, previous: $0) }
        comparisonState = previousScan == nil ? .noPreviousScan : .loaded
        topConcerns = concernService.topConcerns(for: latest)
    }

    private static func merged(_ scans: [SavedSkinScan]) -> [SavedSkinScan] {
        var values: [String: SavedSkinScan] = [:]
        scans.forEach { values[$0.scanID] = $0 }
        return values.values.sorted { $0.createdAt > $1.createdAt }
    }

    private func userFacingLoadMessage(_ error: Error) -> String {
        if let repositoryError = error as? SkinScanRepositoryError,
           repositoryError == .notAuthenticated {
            return "Sign in to load your Skin Labs history."
        }
        return "Skin Labs could not load your saved scans. Check your connection and try again."
    }


    static func anchors(from presentation: ProcessedFacePresentation) -> [SkinFaceRegionAnchor] {
        presentation.regionPoints.compactMap { region, point in
            guard let reliability = presentation.regionReliabilities[region] else { return nil }
            return SkinFaceRegionAnchor(region: region, normalizedX: point.x, normalizedY: point.y, confidence: reliability)
        }
        .filter(\.isReliable)
        .sorted { $0.region.backendKey < $1.region.backendKey }
    }

    static func logLandmarkDisplay(
        scan: SavedSkinScan,
        presentation: ProcessedFacePresentation,
        anchors: [SkinFaceRegionAnchor],
        owner: String
    ) {
        let results = SkinRegionPresentationService.visualResults(from: scan.faceRegionResults)
        let resolved = SkinFaceMapAnchorService.resolvedAnchors(detected: anchors, results: results)
        let detectedRegions = Set(anchors.map(\.region))
        let resultRegions = Set(results.map(\.region))
        let unmatchedLandmarks = detectedRegions.subtracting(resultRegions)
        let fallbackRegions = Set(resolved.map(\.region)).subtracting(detectedRegions)
        SkinAnalysisDiagnostics.landmark(
            "display_mapping_resolved",
            "owner=\(owner) scan_id=\(scan.scanID) mode=\(presentation.extractionMode.rawValue) "
                + "detected=\(regionList(detectedRegions)) results=\(regionList(resultRegions)) "
                + "resolved=\(regionList(resolved.map(\.region))) fallbacks=\(regionList(fallbackRegions)) "
                + "landmarks_without_results=\(regionList(unmatchedLandmarks))"
        )
    }

    static func regionList<S: Sequence>(_ regions: S) -> String where S.Element == FaceSkinRegion {
        let values = Set(regions).map(\.backendKey).sorted()
        return values.isEmpty ? "none" : values.joined(separator: ",")
    }
}

@MainActor
final class SkinScanResultViewModel: ObservableObject {
    @Published private(set) var scan: SavedSkinScan
    @Published private(set) var saveState: SkinScanSaveState = .idle
    @Published private(set) var previousScan: SavedSkinScan?
    @Published private(set) var comparison: SkinScanComparison?
    @Published private(set) var comparisonState: SkinComparisonLoadState = .idle
    @Published private(set) var topConcerns: [SkinMetric] = []
    @Published private(set) var regionAnchors: [SkinFaceRegionAnchor] = []
    @Published var selectedRegion: FaceSkinRegion?
    @Published var originalImageState: SkinImageLoadingState = .idle
    @Published var improvedImageState: SkinImageLoadingState = .idle
    @Published var visionProcessingState: SkinVisionProcessingState = .idle
    @Published private(set) var facePresentation: ProcessedFacePresentation?

    private let repository: SkinScanRepositoryProtocol
    private let comparisonService: SkinScanComparisonService
    private let facePipeline: SkinFacePresentationPipeline
    private var didProcessFace = false

    init(
        scan: SavedSkinScan,
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        comparisonService: SkinScanComparisonService = SkinScanComparisonService(),
        facePipeline: SkinFacePresentationPipeline = .shared,
        initialFacePresentation: ProcessedFacePresentation? = nil
    ) {
        self.scan = scan
        self.repository = repository
        self.comparisonService = comparisonService
        self.facePipeline = facePipeline
        self.topConcerns = SkinConcernRankingService().topConcerns(for: scan)
        if let initialFacePresentation {
            self.facePresentation = initialFacePresentation
            self.regionAnchors = SkinLabsViewModel.anchors(from: initialFacePresentation)
            self.visionProcessingState = self.regionAnchors.isEmpty ? .unavailable : .ready
            self.didProcessFace = !self.regionAnchors.isEmpty
        }
    }

    func prepareAndSave() async {
        async let face: Void = processFacePresentation()
        async let previous = repository.fetchPreviousScan(before: scan.createdAt)
        comparisonState = .loading
        saveState = .saving
        do {
            try await repository.saveScan(scan)
            saveState = .saved
        } catch {
            saveState = .failed(message: "The analysis is ready, but saving failed. You can retry without losing this result.")
        }
        _ = await face

        do {
            previousScan = try await previous
            comparison = previousScan.flatMap { comparisonService.comparison(current: scan, previous: $0) }
            comparisonState = previousScan == nil ? .noPreviousScan : .loaded
        } catch {
            previousScan = nil
            comparison = nil
            comparisonState = .failed(message: "The previous scan could not be loaded for comparison.")
        }
    }


    func processFacePresentation() async {
        guard !didProcessFace else {
            SkinAnalysisDiagnostics.landmark("view_model_processing_skipped", "owner=result scan_id=\(scan.scanID) reason=already_processed")
            return
        }
        didProcessFace = true
        visionProcessingState = .processing
        SkinAnalysisDiagnostics.landmark(
            "view_model_processing_started",
            "owner=result scan_id=\(scan.scanID) result_regions=\(SkinLabsViewModel.regionList(scan.faceRegionResults.map(\.region)))"
        )
        do {
            for try await presentation in facePipeline.presentations(for: scan) {
                facePresentation = presentation
                regionAnchors = SkinLabsViewModel.anchors(from: presentation)
                SkinLabsViewModel.logLandmarkDisplay(scan: scan, presentation: presentation, anchors: regionAnchors, owner: "result")
            }
            visionProcessingState = regionAnchors.isEmpty ? .unavailable : .ready
            SkinAnalysisDiagnostics.landmark(
                "view_model_processing_finished",
                "owner=result scan_id=\(scan.scanID) state=\(regionAnchors.isEmpty ? "unavailable" : "ready") anchors=\(regionAnchors.count)"
            )
        } catch {
            facePresentation = nil
            regionAnchors = []
            visionProcessingState = .failed(message: (error as? LocalizedError)?.errorDescription ?? "Face mapping could not be prepared.")
            SkinAnalysisDiagnostics.error("landmark_view_model_failed", error: error, details: "owner=result scan_id=\(scan.scanID)")
        }
    }

    func retrySave() async {
        guard saveState != .saving else { return }
        saveState = .saving
        do {
            try await repository.saveScan(scan)
            saveState = .saved
        } catch {
            saveState = .failed(message: "Saving failed again. Your result remains available on this screen.")
        }
    }

    func applyRegionAnchors(_ anchors: [SkinFaceRegionAnchor]) {
        regionAnchors = anchors.filter(\.isReliable)
        visionProcessingState = regionAnchors.isEmpty ? .unavailable : .ready
    }

    func setImageState(_ state: SkinImageLoadingState, improved: Bool) {
        if improved { improvedImageState = state }
        else { originalImageState = state }
    }
}

@MainActor
final class SkinScanHistoryViewModel: ObservableObject {
    enum LoadState: Equatable { case idle, loading, loaded, empty, failed(String) }

    @Published private(set) var state: LoadState = .idle
    @Published private(set) var scans: [SavedSkinScan] = []
    @Published private(set) var deletingScanIDs: Set<String> = []
    @Published private(set) var errorMessage: String?

    private let repository: SkinScanRepositoryProtocol
    private let comparisonService: SkinScanComparisonService
    private let limit: Int
    private var observationTask: Task<Void, Never>?

    init(
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        comparisonService: SkinScanComparisonService = SkinScanComparisonService(),
        limit: Int = 50
    ) {
        self.repository = repository
        self.comparisonService = comparisonService
        self.limit = max(limit, 1)
    }

    deinit { observationTask?.cancel() }

    func load() async {
        state = .loading
        do {
            scans = try await repository.fetchScanHistory(limit: limit)
            state = scans.isEmpty ? .empty : .loaded
            startObserving()
        } catch {
            state = .failed("Skin scan history could not be loaded.")
        }
    }

    func retry() async { await load() }

    func clearError() { errorMessage = nil }

    func previousScan(for scan: SavedSkinScan) -> SavedSkinScan? {
        scans.first { $0.scanID != scan.scanID && $0.createdAt < scan.createdAt }
    }

    func comparison(for scan: SavedSkinScan) -> SkinScanComparison? {
        previousScan(for: scan).flatMap { comparisonService.comparison(current: scan, previous: $0) }
    }

    func delete(scan: SavedSkinScan) async {
        guard !deletingScanIDs.contains(scan.scanID) else { return }
        deletingScanIDs.insert(scan.scanID)
        defer { deletingScanIDs.remove(scan.scanID) }
        do {
            try await repository.deleteScan(id: scan.scanID)
            await SkinFacePresentationPipeline.shared.invalidate(scanID: scan.scanID)
            scans.removeAll { $0.scanID == scan.scanID }
            state = scans.isEmpty ? .empty : .loaded
        } catch {
            errorMessage = "That scan could not be deleted. Your history has not changed."
        }
    }

    private func startObserving() {
        observationTask?.cancel()
        observationTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await updates in repository.observeScanHistory(limit: limit) {
                    guard !Task.isCancelled else { return }
                    scans = updates
                    state = updates.isEmpty ? .empty : .loaded
                }
            } catch {
                guard !Task.isCancelled else { return }
                // Preserve already loaded data when the live listener drops.
                if scans.isEmpty { state = .failed("Live scan updates are temporarily unavailable.") }
            }
        }
    }
}

@MainActor
final class SkinScanDetailViewModel: ObservableObject {
    @Published private(set) var state: SkinAnalysisState
    @Published private(set) var previousScan: SavedSkinScan?
    @Published private(set) var comparison: SkinScanComparison?
    @Published private(set) var comparisonState: SkinComparisonLoadState = .idle
    @Published private(set) var isDeleting = false
    @Published private(set) var regionAnchors: [SkinFaceRegionAnchor] = []
    @Published var selectedRegion: FaceSkinRegion?
    @Published var originalImageState: SkinImageLoadingState = .idle
    @Published var improvedImageState: SkinImageLoadingState = .idle
    @Published var visionProcessingState: SkinVisionProcessingState = .idle
    @Published private(set) var facePresentation: ProcessedFacePresentation?

    private let scanID: String
    private let repository: SkinScanRepositoryProtocol
    private let comparisonService: SkinScanComparisonService
    private let facePipeline: SkinFacePresentationPipeline
    private var didProcessFace = false

    init(
        scan: SavedSkinScan,
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        comparisonService: SkinScanComparisonService = SkinScanComparisonService(),
        facePipeline: SkinFacePresentationPipeline = .shared
    ) {
        self.scanID = scan.scanID
        self.repository = repository
        self.comparisonService = comparisonService
        self.facePipeline = facePipeline
        self.state = .loaded(scan)
    }

    func load() async {
        let current: SavedSkinScan
        if case .loaded(let loaded) = state { current = loaded }
        else {
            state = .loading
            do {
                guard let fetched = try await repository.fetchScan(id: scanID) else {
                    state = .empty
                    return
                }
                current = fetched
                state = .loaded(fetched)
            } catch {
                state = .failed(message: "This skin scan could not be loaded.")
                return
            }
        }

        comparisonState = .loading
        do {
            previousScan = try await repository.fetchPreviousScan(before: current.createdAt)
            comparison = previousScan.flatMap { comparisonService.comparison(current: current, previous: $0) }
            comparisonState = previousScan == nil ? .noPreviousScan : .loaded
        } catch {
            previousScan = nil
            comparison = nil
            comparisonState = .failed(message: "The preceding scan could not be loaded for comparison.")
        }
        await processFacePresentation(for: current)
    }


    func processFacePresentation(for scan: SavedSkinScan) async {
        guard !didProcessFace else {
            SkinAnalysisDiagnostics.landmark("view_model_processing_skipped", "owner=detail scan_id=\(scan.scanID) reason=already_processed")
            return
        }
        didProcessFace = true
        visionProcessingState = .processing
        SkinAnalysisDiagnostics.landmark(
            "view_model_processing_started",
            "owner=detail scan_id=\(scan.scanID) result_regions=\(SkinLabsViewModel.regionList(scan.faceRegionResults.map(\.region)))"
        )
        do {
            for try await presentation in facePipeline.presentations(for: scan) {
                facePresentation = presentation
                regionAnchors = SkinLabsViewModel.anchors(from: presentation)
                SkinLabsViewModel.logLandmarkDisplay(scan: scan, presentation: presentation, anchors: regionAnchors, owner: "detail")
            }
            visionProcessingState = regionAnchors.isEmpty ? .unavailable : .ready
            SkinAnalysisDiagnostics.landmark(
                "view_model_processing_finished",
                "owner=detail scan_id=\(scan.scanID) state=\(regionAnchors.isEmpty ? "unavailable" : "ready") anchors=\(regionAnchors.count)"
            )
        } catch {
            facePresentation = nil
            regionAnchors = []
            visionProcessingState = .failed(message: (error as? LocalizedError)?.errorDescription ?? "Face mapping could not be prepared.")
            SkinAnalysisDiagnostics.error("landmark_view_model_failed", error: error, details: "owner=detail scan_id=\(scan.scanID)")
        }
    }

    func setImageState(_ state: SkinImageLoadingState, improved: Bool) {
        if improved { improvedImageState = state }
        else { originalImageState = state }
    }

    func applyRegionAnchors(_ anchors: [SkinFaceRegionAnchor]) {
        regionAnchors = anchors.filter(\.isReliable)
        visionProcessingState = regionAnchors.isEmpty ? .unavailable : .ready
    }

    func delete() async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await repository.deleteScan(id: scanID)
            await facePipeline.invalidate(scanID: scanID)
            state = .empty
            return true
        } catch {
            state = .failed(message: "This skin scan could not be deleted.")
            return false
        }
    }
}
