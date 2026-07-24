//
//  ScanResultsViewModel.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import SwiftUI
import UIKit

@MainActor
final class ScanResultsViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading
        case empty
        case ready
    }

    @Published private(set) var loadState: LoadState = .loading
    @Published private(set) var result: PersistedScanRecord?
    @Published private(set) var pages: [ScanResultsPageID] = []
    @Published private(set) var autoSaveState: ScanAutoSaveState = .idle
    @Published var currentPageIndex: Int = 0

    private let session: AuthSessionStore
    private let repository: ScanResultsRepositoryProtocol
    private var accessController = ScanAccessController(isUserPremium: false)
    private var hasLoaded = false
    private var harmonyTraitsCache: [ScanTraitRowModel]?
    private var sectionTraitsCache: [ScanResultsPageID: [ScanTraitRowModel]] = [:]

    init(
        session: AuthSessionStore,
        repository: ScanResultsRepositoryProtocol = ScanResultsRepository()
    ) {
        self.session = session
        self.repository = repository
    }

    var pageCount: Int {
        pages.count
    }

    var accessLevel: ScanResultsAccess {
        result?.accessLevel ?? .free
    }

    var isPremium: Bool {
        accessController.isPremiumAccount
    }

    var currentPageID: ScanResultsPageID? {
        guard pages.indices.contains(currentPageIndex) else {
            return nil
        }

        return pages[currentPageIndex]
    }

    var currentStepLabel: String {
        guard pageCount > 0 else { return "" }
        return "\(currentPageIndex + 1) / \(pageCount)"
    }

    var syncStatusLine: String? {
        autoSaveState.statusLine
    }

    var scoreCards: [ResultsMetricCardModel] {
        guard let result else {
            return []
        }

        return [
            result.overallScoreValue.map { value in ResultsMetricCardModel(
                title: "Overall",
                value: scoreText(value),
                detail: result.tierTitle,
                symbol: "sparkles.rectangle.stack.fill",
                accent: .sky
            ) },
            result.potentialScoreValue.map { value in ResultsMetricCardModel(
                title: "Potential",
                value: scoreText(value),
                detail: "Visible upside",
                symbol: "arrow.up.right",
                accent: .dawn
            ) },
            result.payload.result.scores.eyes.map { value in ResultsMetricCardModel(
                title: "Eyes",
                value: scoreText(value),
                detail: "Upper-face read",
                symbol: "eye.fill",
                accent: .mint
            ) },
            result.payload.result.scores.jaw.map { value in ResultsMetricCardModel(
                title: "Jaw",
                value: scoreText(value),
                detail: "Lower-third strength",
                symbol: "triangle.bottomhalf.filled",
                accent: .sky
            ) },
            result.payload.result.scores.sideProfile.map { value in ResultsMetricCardModel(
                title: "Side profile",
                value: scoreText(value),
                detail: "Profile balance",
                symbol: "person.crop.rectangle.stack.fill",
                accent: .mint
            ) },
            result.payload.result.scores.skin.map { value in ResultsMetricCardModel(
                title: "Skin",
                value: scoreText(value),
                detail: "Surface quality",
                symbol: "drop.fill",
                accent: .dawn
            ) }
        ].compactMap { $0 }
    }

    func configureAccess(isUserPremium: Bool) {
        let nextController = ScanAccessController(
            isUserPremium: isUserPremium,
            scanAccess: result?.accessLevel ?? .free
        )

        guard nextController != accessController else {
            return
        }

        accessController = nextController
        if let result {
            pages = accessController.pageSequence(for: result)
            currentPageIndex = min(currentPageIndex, max(pages.count - 1, 0))
        }
        resetDerivedCaches()
    }

    func canViewSection(_ section: ScanResultsPageID) -> Bool {
        accessController.canViewSection(section)
    }

    func shouldBlurSection(_ section: ScanResultsPageID) -> Bool {
        accessController.shouldBlurSection(section)
    }

    func shouldHideScore(for section: ScanResultsPageID) -> Bool {
        accessController.shouldHideScore(for: section)
    }

    func shouldShowPaywall(after section: ScanResultsPageID) -> Bool {
        accessController.shouldShowPaywall(after: section)
    }

    var completionCards: [ResultsCompletionCardModel] {
        [
            ResultsCompletionCardModel(
                title: "Scan complete",
                detail: "The scan finished and the result is ready to turn into a focused next step.",
                symbol: "checkmark.seal.fill",
                accent: .mint
            ),
            ResultsCompletionCardModel(
                title: "Results saved",
                detail: completionArchiveDetail,
                symbol: "tray.full.fill",
                accent: .sky
            ),
            ResultsCompletionCardModel(
                title: "Results can be revisited",
                detail: "Your archive keeps the scan available so future progress has a clean comparison point.",
                symbol: "clock.arrow.circlepath",
                accent: .dawn
            ),
            ResultsCompletionCardModel(
                title: "Ask AI about scan",
                detail: "Use the advisor to translate any scan field into a sharper action plan or priority list.",
                symbol: "message.fill",
                accent: .dawn
            ),
            ResultsCompletionCardModel(
                title: "Go to Glow-Up plan",
                detail: isPremium
                    ? "Take this scan into a personalised routine generated from the actual result JSON."
                    : "Premium unlocks the personalised routine generated from this scan.",
                symbol: "scope",
                accent: .mint
            )
        ]
    }

    func load(initialResult: PersistedScanRecord? = nil) async {
        if hasLoaded && initialResult == nil {
            return
        }

        loadState = .loading
        autoSaveState = .idle
        currentPageIndex = 0

        if let initialResult {
            await repository.storeLatestPersistedResult(initialResult)
        }

        let resolvedResult: PersistedScanRecord?
        if let initialResult {
            resolvedResult = initialResult
        } else {
            resolvedResult = await repository.loadLatestPersistedResult()
        }

        guard let resolvedResult, resolvedResult.isDisplayable else {
            result = nil
            pages = []
            resetDerivedCaches()
            loadState = .empty
            hasLoaded = true
            return
        }

        result = resolvedResult
        accessController = ScanAccessController(
            isUserPremium: accessController.isPremiumAccount,
            scanAccess: resolvedResult.accessLevel
        )
        pages = accessController.pageSequence(for: resolvedResult)
        resetDerivedCaches()
        loadState = .ready

        if resolvedResult.isFreshScanCandidate {
            autoSaveState = .syncing
        }

        let autoSave = await repository.autoSaveFreshResultIfNeeded(
            resolvedResult,
            sessionUser: session.user
        )

        result = autoSave.result
        accessController = ScanAccessController(
            isUserPremium: accessController.isPremiumAccount,
            scanAccess: autoSave.result.accessLevel
        )
        pages = accessController.pageSequence(for: autoSave.result)
        resetDerivedCaches()
        autoSaveState = autoSave.state
        loadState = .ready
        hasLoaded = true
    }

    func advance() {
        guard currentPageIndex < pageCount - 1 else {
            return
        }

        AIscendHaptics.softImpact()

        withAnimation(
            ResultsMotion.animation(
                ResultsMotion.pageTransition.animation,
                reduceMotion: UIAccessibility.isReduceMotionEnabled
            )
        ) {
            currentPageIndex += 1
        }
    }

    func goToPage(_ index: Int) {
        guard pages.indices.contains(index) else {
            return
        }

        AIscendHaptics.lightTap()

        withAnimation(
            ResultsMotion.animation(
                ResultsMotion.pageTransition.animation,
                reduceMotion: UIAccessibility.isReduceMotionEnabled
            )
        ) {
            currentPageIndex = index
        }
    }

    func handlePageChange(from oldValue: Int, to newValue: Int) {
        guard oldValue != newValue else {
            return
        }

        AIscendHaptics.selection()
    }

    func title(for page: ScanResultsPageID) -> String {
        switch page {
        case .overview:
            "The read is in"
        case .placement:
            "Where you place"
        case .facialScoring:
            "Facial Scoring"
        case .harmony:
            "Harmony and facial balance"
        case .eyes:
            "Eye area and frame"
        case .lips:
            "Lips and mouth area"
        case .jaw:
            "Jaw and lower third"
        case .sideProfile:
            "Side profile read"
        case .colourAnalysis:
            "Colour analysis"
        case .premiumPush:
            "Unlock the full report"
        case .done:
            "Scan complete"
        }
    }

    func subtitle(for page: ScanResultsPageID) -> String {
        guard let result else {
            return ""
        }

        switch page {
        case .overview:
            return result.headline
        case .placement:
            return result.placementNarrative
        case .facialScoring:
            return "Landmark geometry and measured proportions are combined into separate computational scoring systems."
        case .harmony:
            return "AIScend is reading how the face holds together as a whole, not just how isolated features score."
        case .eyes:
            return isPremium
            ? "This section focuses on eye-area structure, brow framing, and the details that shape alertness and intensity."
            : "You can see the first layer of eye-area insight here, with deeper structure unlocked in premium."
        case .lips:
            return "This section keeps the mouth area concise and useful so the result feels clear instead of noisy."
        case .jaw:
            return "Jawline structure changes how the full face reads. Premium goes deeper into leverage and visual payoff."
        case .sideProfile:
            return "The side profile often changes the total impression more than expected. This page isolates that angle cleanly."
        case .colourAnalysis:
            return "Observed skin, hair, eye, and brow colouring is organized into a practical image-based palette read."
        case .premiumPush:
            return "Move from preview mode into the complete report with jaw, skin, side profile detail, and deeper guidance."
        case .done:
            switch autoSaveState {
            case .saved:
                return "The result has been archived and is ready for the next move."
            default:
                return "The result is ready to use, revisit, and turn into an actual plan."
            }
        }
    }

    func harmonyTraits() -> [ScanTraitRowModel] {
        if let harmonyTraitsCache {
            return harmonyTraitsCache
        }

        guard let result else {
            return []
        }

        let rows = Array(normalizedTraits(for: .harmony, result: result).prefix(4))
        harmonyTraitsCache = rows
        return rows
    }

    func sectionTraits(for page: ScanResultsPageID) -> [ScanTraitRowModel] {
        if let cachedRows = sectionTraitsCache[page] {
            return cachedRows
        }

        guard let result else {
            return []
        }

        let category: ScanMetricCategory?
        switch page {
        case .eyes: category = .eyes
        case .lips: category = .lips
        case .jaw: category = .jaw
        case .sideProfile: category = .sideProfile
        default: category = nil
        }
        let baseTraits = category.map { normalizedTraits(for: $0, result: result) } ?? []

        sectionTraitsCache[page] = baseTraits
        return baseTraits
    }

    func photoURL(for sideProfile: Bool) -> URL? {
        guard let raw = sideProfile ? result?.meta.sideUrl : result?.meta.frontUrl else {
            return nil
        }

        return URL(string: raw)
    }

    func primaryDoneTitle(isUserPremium: Bool) -> String {
        isUserPremium ? "Open Glow-Up Plan" : "Unlock Full Plan"
    }

    func sharePayload(for page: ScanResultsPageID) -> AIScendSharePayload? {
        guard let result else {
            return nil
        }

        guard canViewSection(page), !shouldHideScore(for: page) || page == .overview else {
            return nil
        }

        switch page {
        case .overview, .done:
            return .scanResult(from: result, identityLine: shareIdentityLine)
        case .placement:
            return .placement(from: result, identityLine: shareIdentityLine)
        case .facialScoring:
            return .scanResult(from: result, identityLine: shareIdentityLine)
        case .eyes, .lips, .jaw, .sideProfile:
            guard let highlight = sectionTraits(for: page).first(where: { !$0.locked }) else {
                return nil
            }

            return .traitHighlight(
                sectionTitle: title(for: page),
                trait: highlight,
                record: result,
                identityLine: shareIdentityLine
            )
        case .colourAnalysis:
            guard let highlight = result.payload.result.colouring.metrics.first else { return nil }
            let trait = ScanTraitRowModel(
                id: highlight.id,
                label: highlight.displayName,
                value: highlight.formattedValue,
                explanation: "An image-based colour characteristic from this scan.",
                locked: false
            )
            return .traitHighlight(
                sectionTitle: title(for: page),
                trait: trait,
                record: result,
                identityLine: shareIdentityLine
            )
        case .harmony:
            guard let highlight = harmonyTraits().first else {
                return nil
            }

            return .traitHighlight(
                sectionTitle: title(for: page),
                trait: highlight,
                record: result,
                identityLine: shareIdentityLine
            )
        case .premiumPush:
            return nil
        }
    }

    func scoreText(_ value: Double) -> String {
        ScanJSONValue.formatted(number: value.rounded())
    }

    private func normalizedTraits(
        for category: ScanMetricCategory,
        result: PersistedScanRecord
    ) -> [ScanTraitRowModel] {
        descriptiveMetrics(for: category, in: result.payload.result).map { metric in
            let explanation = metric.unsupportedReason
                ?? metric.interpretation
                ?? metric.details.first?.interpretation
                ?? "This value comes directly from the normalized scan analysis."
            return ScanTraitRowModel(
                id: metric.id,
                label: metric.displayName,
                value: metric.formattedValue,
                explanation: explanation,
                locked: false
            )
        }
    }

    private func descriptiveMetrics(
        for category: ScanMetricCategory,
        in result: ScanResult
    ) -> [NormalizedScanMetric] {
        let additionalFrontMetrics = result.frontProfile.additionalSections
            .keys
            .sorted()
            .flatMap { result.frontProfile.additionalSections[$0] ?? [] }
            .filter { $0.category == category }

        switch category {
        case .harmony:
            return result.frontProfile.face + additionalFrontMetrics
        case .eyes:
            return result.frontProfile.eyes + additionalFrontMetrics
        case .lips:
            return result.frontProfile.lips + additionalFrontMetrics
        case .jaw:
            return result.frontProfile.jawArea + additionalFrontMetrics + result.classifications
        case .sideProfile:
            return result.sideProfile.allMetrics
        default:
            return []
        }
    }

    private func resetDerivedCaches() {
        // Performance: result pages request traits during SwiftUI refreshes and page swipes.
        // Cache the flattened payload rows per result so body updates avoid repeated JSON walking.
        harmonyTraitsCache = nil
        sectionTraitsCache.removeAll(keepingCapacity: true)
    }

    private var completionArchiveTitle: String {
        switch autoSaveState {
        case .saved:
            "Saved to your archive"
        case .localOnly:
            "Stored locally for now"
        case .failed:
            "Result ready to revisit"
        case .idle, .skipped, .syncing:
            "Scan captured"
        }
    }

    private var completionArchiveDetail: String {
        switch autoSaveState {
        case .saved:
            "This scan now lives in your archive, so you can revisit it without losing the reveal."
        case .localOnly:
            "The scan is available on this device, even if archive sync is not active right now."
        case .failed:
            "The result is still available, and you can retry archive sync later from the app."
        case .idle, .skipped, .syncing:
            "Your result is ready to use now and can still be turned into a stronger plan."
        }
    }

    private var shareIdentityLine: String? {
        AIScendSharePayload.identityLine(
            displayName: session.user?.displayName,
            email: session.user?.email ?? result?.meta.email
        )
    }
}

struct ResultsMetricCardModel: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
}

struct ResultsCompletionCardModel: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
}
