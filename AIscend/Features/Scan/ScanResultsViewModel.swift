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
            ResultsMetricCardModel(
                title: "Overall",
                value: scoreText(result.overallScore),
                detail: result.tierTitle,
                symbol: "sparkles.rectangle.stack.fill",
                accent: .sky
            ),
            ResultsMetricCardModel(
                title: "Potential",
                value: scoreText(result.potentialScore),
                detail: "Visible upside",
                symbol: "arrow.up.right",
                accent: .dawn
            ),
            ResultsMetricCardModel(
                title: "Eyes",
                value: scoreText(result.payload.scores.eyes ?? result.overallScore - 3),
                detail: "Upper-face read",
                symbol: "eye.fill",
                accent: .mint
            ),
            ResultsMetricCardModel(
                title: "Jaw",
                value: scoreText(result.payload.scores.jaw ?? result.overallScore - 1),
                detail: "Lower-third strength",
                symbol: "triangle.bottomhalf.filled",
                accent: .sky
            ),
            ResultsMetricCardModel(
                title: "Side profile",
                value: scoreText(result.payload.scores.side ?? result.overallScore - 2),
                detail: "Profile balance",
                symbol: "person.crop.rectangle.stack.fill",
                accent: .mint
            ),
            ResultsMetricCardModel(
                title: "Skin",
                value: scoreText(result.payload.scores.skin ?? result.overallScore - 4),
                detail: "Surface quality",
                symbol: "drop.fill",
                accent: .dawn
            )
        ]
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

        withAnimation(.spring(response: 0.48, dampingFraction: 0.90)) {
            currentPageIndex += 1
        }
    }

    func goToPage(_ index: Int) {
        guard pages.indices.contains(index) else {
            return
        }

        AIscendHaptics.lightTap()

        withAnimation(.spring(response: 0.48, dampingFraction: 0.90)) {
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

        let rows: [ScanTraitRowModel]
        if let matched = traits(
            keywords: ["harmony", "symmetry", "balance", "proportion", "ratio", "alignment"],
            in: combinedFrontProfile()
        ), !matched.isEmpty {
            rows = Array(matched.prefix(4))
            harmonyTraitsCache = rows
            return rows
        }

        guard let result else {
            return []
        }

        rows = [
            trait(
                label: "Overall symmetry",
                value: qualitativeLabel(for: result.overallScore - 1),
                explanation: "The face reads composed when the major planes stay orderly relative to each other."
            ),
            trait(
                label: "Feature balance",
                value: qualitativeLabel(for: result.overallScore),
                explanation: "The strongest global improvement now comes from keeping each feature working in the same direction."
            ),
            trait(
                label: "Lower-third composition",
                value: qualitativeLabel(for: result.payload.scores.jaw ?? result.overallScore - 2),
                explanation: "The lower third has enough structure to keep the read masculine without feeling forced."
            ),
            trait(
                label: "Presentation coherence",
                value: qualitativeLabel(for: result.potentialScore),
                explanation: "The scan suggests the total impression responds well to disciplined routine and cleaner captures."
            )
        ]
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

        let baseTraits: [ScanTraitRowModel]

        switch page {
        case .eyes:
            baseTraits = traits(
                keywords: ["eye", "brow", "canthal", "orbital", "eyelid"],
                in: combinedFrontProfile()
            ) ?? fallbackTraits(for: .eyes, result: result)
        case .lips:
            baseTraits = traits(
                keywords: ["lip", "mouth", "philtrum", "smile"],
                in: combinedFrontProfile()
            ) ?? fallbackTraits(for: .lips, result: result)
        case .jaw:
            baseTraits = traits(
                keywords: ["jaw", "chin", "mandible", "lower"],
                in: combinedFrontProfile()
            ) ?? fallbackTraits(for: .jaw, result: result)
        case .sideProfile:
            baseTraits = traits(
                keywords: ["side", "profile", "nose", "projection", "convexity", "chin"],
                in: combinedSideProfile()
            ) ?? fallbackTraits(for: .sideProfile, result: result)
        default:
            baseTraits = []
        }

        guard page == .eyes, !isPremium else {
            sectionTraitsCache[page] = baseTraits
            return baseTraits
        }

        let descriptiveTraits = baseTraits.filter { !isSensitiveEyeMetric($0) }
        let unlocked = Array(descriptiveTraits.prefix(3)).map {
            ScanTraitRowModel(
                id: $0.id,
                label: $0.label,
                value: "Insight",
                explanation: sanitizeDescriptiveText($0.explanation),
                locked: false
            )
        }

        let rows = unlocked.isEmpty ? fallbackDescriptiveEyeTraits() : unlocked
        sectionTraitsCache[page] = rows
        return rows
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

    func qualitativeLabel(for value: Double) -> String {
        switch value {
        case ..<62:
            "Developing"
        case ..<72:
            "Balanced"
        case ..<82:
            "Strong"
        default:
            "Elite"
        }
    }

    func trait(label: String, value: String, explanation: String, locked: Bool = false) -> ScanTraitRowModel {
        ScanTraitRowModel(
            id: label.lowercased().replacingOccurrences(of: " ", with: "-"),
            label: label,
            value: value,
            explanation: explanation,
            locked: locked
        )
    }

    func traits(
        keywords: [String],
        in source: [String: ScanJSONValue]
    ) -> [ScanTraitRowModel]? {
        let flattened = flatten(source)
        let matches = flattened
            .filter { item in
                let lowered = item.key.lowercased()
                return keywords.contains(where: { lowered.contains($0) })
            }
            .compactMap { makeTraitRow(key: $0.key, value: $0.value) }

        guard !matches.isEmpty else {
            return nil
        }

        return deduplicated(matches)
    }

    func fallbackTraits(
        for page: ScanResultsPageID,
        result: PersistedScanRecord
    ) -> [ScanTraitRowModel] {
        switch page {
        case .eyes:
            return [
                trait(label: "Eye spacing", value: qualitativeLabel(for: result.payload.scores.eyes ?? result.overallScore - 3), explanation: "Spacing is one of the main variables that shapes how calm or intense the face reads."),
                trait(label: "Brow frame", value: qualitativeLabel(for: result.payload.scores.eyes ?? result.overallScore - 1), explanation: "The brow line influences eye presence more than most users expect."),
                trait(label: "Upper lid exposure", value: qualitativeLabel(for: result.overallScore - 2), explanation: "Cleaner upper-lid support helps the eyes read more awake and more composed."),
                trait(label: "Canthal tilt", value: qualitativeLabel(for: result.overallScore - 1), explanation: "Tilt influences how sharp and energised the eyes feel at first glance."),
                trait(label: "Orbital support", value: qualitativeLabel(for: result.potentialScore - 4), explanation: "Orbital structure affects how stable and rested the eye area appears.")
            ]
        case .lips:
            return [
                trait(label: "Lip balance", value: qualitativeLabel(for: result.overallScore - 1), explanation: "Balanced lip proportion keeps the centre face looking composed."),
                trait(label: "Upper lip definition", value: qualitativeLabel(for: result.payload.scores.skin ?? result.overallScore - 4), explanation: "Definition can be lifted through hydration, skin quality, and better contrast."),
                trait(label: "Mouth width", value: qualitativeLabel(for: result.overallScore - 2), explanation: "Width changes how grounded the lower half of the face feels."),
                trait(label: "Philtrum read", value: qualitativeLabel(for: result.potentialScore - 5), explanation: "The philtrum subtly shapes balance through the centre face.")
            ]
        case .jaw:
            return [
                trait(label: "Jaw definition", value: qualitativeLabel(for: result.payload.scores.jaw ?? result.overallScore), explanation: "This is one of the strongest masculine-read levers in the scan."),
                trait(label: "Chin support", value: qualitativeLabel(for: result.payload.scores.jaw ?? result.overallScore - 2), explanation: "Chin support determines how complete the lower third feels."),
                trait(label: "Lower-third balance", value: qualitativeLabel(for: result.payload.scores.jaw ?? result.overallScore - 1), explanation: "A stable lower third helps the whole face read cleaner."),
                trait(label: "Mandible sharpness", value: qualitativeLabel(for: result.potentialScore - 2), explanation: "Sharper angles usually amplify presence when paired with clean body composition.")
            ]
        case .sideProfile:
            return [
                trait(label: "Nasal profile", value: qualitativeLabel(for: result.payload.scores.side ?? result.overallScore - 2), explanation: "Profile harmony depends on nose, chin, and neck line reading together."),
                trait(label: "Chin projection", value: qualitativeLabel(for: result.payload.scores.side ?? result.overallScore - 1), explanation: "Projection controls how supported the profile line feels."),
                trait(label: "Facial convexity", value: qualitativeLabel(for: result.potentialScore - 3), explanation: "Convexity changes whether the profile reads calm, balanced, or over-pronounced."),
                trait(label: "Posture line", value: qualitativeLabel(for: result.overallScore), explanation: "The profile often improves more from posture and capture discipline than from anything else.")
            ]
        default:
            return []
        }
    }

    func combinedFrontProfile() -> [String: ScanJSONValue] {
        result?.payload.frontProfile ?? [:]
    }

    func lipsProfile() -> [String: ScanJSONValue] {
        combinedFrontProfile()["lips"]?.objectValue ?? [:]
    }

    func combinedSideProfile() -> [String: ScanJSONValue] {
        result?.payload.sideProfile ?? [:]
    }

    func harmonyProfile() -> [String: ScanJSONValue] {
        var profile = combinedSideProfile().merging(combinedFrontProfile()) { _, front in front }

        if let ratios = result?.payload.raw["ratios"]?.objectValue {
            profile["ratios"] = .object(ratios)

            for (key, value) in ratios {
                profile[key] = value
            }
        }

        return profile
    }

    private func resetDerivedCaches() {
        // Performance: result pages request traits during SwiftUI refreshes and page swipes.
        // Cache the flattened payload rows per result so body updates avoid repeated JSON walking.
        harmonyTraitsCache = nil
        sectionTraitsCache.removeAll(keepingCapacity: true)
    }

    func flatten(
        _ values: [String: ScanJSONValue],
        prefix: String = ""
    ) -> [(key: String, value: ScanJSONValue)] {
        values.flatMap { key, value in
            let composedKey = prefix.isEmpty ? key : "\(prefix).\(key)"

            if let object = value.objectValue {
                return flatten(object, prefix: composedKey)
            }

            return [(key: composedKey, value: value)]
        }
    }

    func makeTraitRow(key: String, value: ScanJSONValue) -> ScanTraitRowModel? {
        let normalizedLabel = PersistedScanRecord.normalizedLabel(
            for: key.components(separatedBy: ".").last ?? key
        )
        let displayValue = value.displayString ?? qualitativeLabel(for: (result?.overallScore ?? 72) - 1)

        let explanation: String
        if let object = value.objectValue {
            explanation = object["description"]?.stringValue
                ?? object["why"]?.stringValue
                ?? object["notes"]?.stringValue
                ?? "AIScend is reading this feature as part of the wider facial presentation, not in isolation."
        } else {
            explanation = "AIScend is reading this feature as part of the wider facial presentation, not in isolation."
        }

        return trait(label: normalizedLabel, value: displayValue, explanation: explanation)
    }

    private func sanitizeDescriptiveText(_ value: String) -> String {
        var sanitized = value.replacingOccurrences(
            of: #"(?i)\b(top\s*)?\d+(\.\d+)?\s*(%|percentile|/100)\b"#,
            with: "the premium range",
            options: .regularExpression
        )
        sanitized = sanitized.replacingOccurrences(
            of: #"(?i)\b\d+(\.\d+)?\s*(ratio|score|degrees?)\b"#,
            with: "the measured read",
            options: .regularExpression
        )
        return sanitized.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? "The eye area has readable structure. Premium unlocks the numeric scoring and deeper geometry."
    }

    private func isSensitiveEyeMetric(_ row: ScanTraitRowModel) -> Bool {
        let text = (row.id + " " + row.label + " " + row.value).lowercased()
        let sensitiveTerms = [
            "score",
            "percentile",
            "ratio",
            "geometry",
            "angle",
            "degree",
            "tilt",
            "canthal",
            "distance",
            "width",
            "orbital"
        ]

        return sensitiveTerms.contains { text.contains($0) }
            || text.range(of: #"\d"#, options: .regularExpression) != nil
    }

    private func fallbackDescriptiveEyeTraits() -> [ScanTraitRowModel] {
        [
            trait(
                label: "Eye area read",
                value: "Insight",
                explanation: "The upper-face frame is one of the clearest first-impression signals in this scan."
            ),
            trait(
                label: "Brow frame",
                value: "Insight",
                explanation: "Brows shape the eye area and can change how focused, rested, and composed the face reads."
            ),
            trait(
                label: "Expression balance",
                value: "Insight",
                explanation: "The scan is reading how the eyes sit inside the wider facial balance without exposing premium geometry."
            )
        ]
    }

    func deduplicated(_ rows: [ScanTraitRowModel]) -> [ScanTraitRowModel] {
        var seen = Set<String>()
        var unique: [ScanTraitRowModel] = []

        for row in rows {
            if seen.insert(row.id).inserted {
                unique.append(row)
            }
        }

        return unique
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

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
