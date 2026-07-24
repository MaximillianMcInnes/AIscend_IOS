//
//  ProtocolFeatureGate.swift
//  AIscend
//

import Foundation

enum ProtocolPremiumFeature: String, CaseIterable, Identifiable, Sendable {
    case unlimitedProtocols
    case activeLevelGraphs
    case bloodworkTracking
    case aiInsights
    case progressPhotos
    case documentStorage
    case advancedCorrelations
    case exportPDFReport

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unlimitedProtocols: "Unlimited protocols"
        case .activeLevelGraphs: "Active level graphs"
        case .bloodworkTracking: "Bloodwork tracking"
        case .aiInsights: "AI insights"
        case .progressPhotos: "Progress photos"
        case .documentStorage: "Document storage"
        case .advancedCorrelations: "Advanced correlations"
        case .exportPDFReport: "Export PDF report"
        }
    }
}

struct ProtocolFeatureGate: Equatable, Sendable {
    var isPremium: Bool
    var protocolCount: Int

    static let freeProtocolLimit = 2

    var historyWindowDays: Int? {
        isPremium ? nil : 7
    }

    func canUse(_ feature: ProtocolPremiumFeature) -> Bool {
        switch feature {
        case .unlimitedProtocols:
            isPremium || protocolCount < Self.freeProtocolLimit
        case .activeLevelGraphs,
             .bloodworkTracking,
             .aiInsights,
             .progressPhotos,
             .documentStorage,
             .advancedCorrelations,
             .exportPDFReport:
            isPremium
        }
    }

    func lockedDetail(for feature: ProtocolPremiumFeature) -> String {
        switch feature {
        case .unlimitedProtocols:
            "Free users can track up to \(Self.freeProtocolLimit) protocols. Upgrade to unlock unlimited protocol tracking."
        case .activeLevelGraphs:
            "Preview estimated levels now. Upgrade to unlock 7D, 30D, and 90D active level graphs."
        case .bloodworkTracking:
            "Preview bloodwork categories now. Upgrade to store manual biomarker entries and documents."
        case .aiInsights:
            "Preview AI summaries now. Upgrade to unlock weekly summaries from your logged data."
        case .progressPhotos:
            "Upgrade to attach progress photos to protocol timelines."
        case .documentStorage:
            "Upgrade to store PDF, image, scan, and report metadata."
        case .advancedCorrelations:
            "Upgrade to compare protocols with metrics, symptoms, and journal context."
        case .exportPDFReport:
            "Upgrade to export a clean PDF summary of your user-entered tracker data."
        }
    }
}
