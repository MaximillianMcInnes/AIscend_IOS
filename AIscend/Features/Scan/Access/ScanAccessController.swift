//
//  ScanAccessController.swift
//  AIscend
//

import Foundation

struct ScanAccessController: Hashable, Sendable {
    let accountAccess: ScanResultsAccess
    let scanAccess: ScanResultsAccess

    init(isUserPremium: Bool, scanAccess: ScanResultsAccess = .free) {
        self.accountAccess = isUserPremium ? .premium : .free
        self.scanAccess = scanAccess
    }

    var isPremiumAccount: Bool {
        accountAccess == .premium
    }

    func canViewSection(_ section: ScanResultsPageID) -> Bool {
        guard !isPremiumAccount else {
            return true
        }

        return AIScendPremiumAccessPolicy.freeHarmonySections.contains(section)
    }

    func shouldBlurSection(_ section: ScanResultsPageID) -> Bool {
        !canViewSection(section)
    }

    func shouldHideScore(for section: ScanResultsPageID) -> Bool {
        guard !isPremiumAccount else {
            return false
        }

        switch section {
        // Free accounts keep overall, potential and eyes; every other score is locked.
        case .overview, .facialScoring, .harmony, .eyes:
            return false
        case .jaw, .placement, .lips, .sideProfile, .colourAnalysis, .premiumPush, .done:
            return true
        }
    }

    func shouldShowPaywall(after section: ScanResultsPageID) -> Bool {
        !isPremiumAccount && section == .harmony
    }

    func pageSequence(for record: PersistedScanRecord) -> [ScanResultsPageID] {
        guard !isPremiumAccount else {
            return record.pageSequence
        }

        // Free users see only the non-sensitive read first. The hard paywall then
        // separates the preview from locked premium sections without rendering
        // premium payload fields underneath the overlays.
        return [
            .overview,
            .placement,
            .facialScoring,
            .harmony,
            .eyes,
            .lips,
            .jaw,
            .sideProfile,
            .colourAnalysis,
            .premiumPush,
            .done
        ]
    }
}
