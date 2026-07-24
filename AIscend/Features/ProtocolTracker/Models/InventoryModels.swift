//
//  InventoryModels.swift
//  AIscend
//

import Foundation

enum InventoryCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case glp1
    case peptide
    case supplement
    case skincare
    case hormone
    case recovery
    case supply
    case other

    var id: String { rawValue }
    var title: String { rawValue == "glp1" ? "GLP-1" : rawValue.capitalized }
}

enum InventoryFormKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case powder
    case liquid

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct InventoryItem: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var peptideId: String? = nil
    var linkedProtocolId: String? = nil
    var name: String
    var category: InventoryCategory
    var form: String = "other"
    var totalAmount: Double
    var remainingAmount: Double
    var unit: String
    var doseSize: Double
    var remainingDoses: Int
    var vialCount: Int
    var source: String
    var reconstitutionVolumeML: Double? = nil
    var diluent: String = ""
    var expiryDate: Date?
    var lowStockThreshold: Int
    var reorderReminderDate: Date?
    var createdAt: Date
    var updatedAt: Date? = nil

    var remainingRatio: Double {
        guard totalAmount > 0 else { return 0 }
        return min(max(remainingAmount / totalAmount, 0), 1)
    }

    var isLowStock: Bool {
        remainingDoses <= lowStockThreshold
    }

    var projectedRunOutDate: Date? {
        nil
    }

    var projectedRunOutLabel: String {
        "Run-out projection requires linked protocol or dose history"
    }

    var formKind: InventoryFormKind {
        InventoryFormKind(rawValue: form) ?? .liquid
    }

    var concentrationMGPerML: Double? {
        guard formKind == .powder,
              unit.lowercased() == "mg",
              let reconstitutionVolumeML,
              reconstitutionVolumeML > 0 else {
            return nil
        }
        return totalAmount / reconstitutionVolumeML
    }
}
