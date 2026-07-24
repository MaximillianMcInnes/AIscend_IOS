//
//  CompoundTrackingTab.swift
//  AIscend
//

import SwiftUI

/// Bottom navigation for the peptide / compound tracker module.
enum CompoundTrackingTab: String, CaseIterable, Identifiable, Sendable {
    case dashboard
    case protocols
    case tracking
    case analytics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard:
            "Dashboard"
        case .protocols:
            "Protocols"
        case .tracking:
            "Tracking"
        case .analytics:
            "Analytics"
        }
    }

    /// SF Symbols aligned with spec: grid, atom, list, graph.
    var symbol: String {
        switch self {
        case .dashboard:
            "square.grid.2x2.fill"
        case .protocols:
            "atom"
        case .tracking:
            "list.bullet.rectangle.fill"
        case .analytics:
            "chart.xyaxis.line"
        }
    }
}
