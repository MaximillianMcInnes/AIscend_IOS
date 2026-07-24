//
//  ProtocolTrackerMVPPhases.swift
//  AIscend
//

import Foundation

enum ProtocolTrackerMVPPhase: String, CaseIterable, Identifiable, Sendable {
    case phase1CoreTracker
    case phase2ActiveLevels
    case phase3Metrics
    case phase4DocumentsBloodwork
    case phase5AILayer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .phase1CoreTracker:
            "Phase 1 - Core tracker"
        case .phase2ActiveLevels:
            "Phase 2 - Active levels"
        case .phase3Metrics:
            "Phase 3 - Metrics"
        case .phase4DocumentsBloodwork:
            "Phase 4 - Documents / bloodwork"
        case .phase5AILayer:
            "Phase 5 - AI layer"
        }
    }

    var scope: [String] {
        switch self {
        case .phase1CoreTracker:
            ["Protocol creation", "Dose logging", "Inventory", "Dashboard", "Reminders"]
        case .phase2ActiveLevels:
            ["Half-life calculator", "Estimated levels graph", "Peak/trough status", "Protocol comparison"]
        case .phase3Metrics:
            ["Weight", "Hunger", "Mood", "Energy", "Sleep", "Weekly summary from logged data"]
        case .phase4DocumentsBloodwork:
            ["Upload PDF/image metadata", "Manual biomarker input", "Bloodwork dashboard", "Flagged values UI"]
        case .phase5AILayer:
            ["What changed this week?", "What correlates with low energy?", "What should I track next?", "Generate protocol summary"]
        }
    }
}
