//
//  ElectrolyteTrackingModels.swift
//  AIscend
//
//  Created by Codex on 4/19/26.
//

import Foundation

enum ElectrolyteBalanceState: String, CaseIterable, Codable, Identifiable, Sendable {
    case low
    case moderate
    case balanced
    case highSodiumLowPotassium
    case lowSodiumHighWater
    case unknown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .low:
            "Low"
        case .moderate:
            "Moderate"
        case .balanced:
            "Balanced"
        case .highSodiumLowPotassium:
            "Sodium Heavy"
        case .lowSodiumHighWater:
            "Low Sodium"
        case .unknown:
            "Not Logged"
        }
    }
}

struct ElectrolyteEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let date: Date
    let sourceName: String
    let sodiumMg: Int
    let potassiumMg: Int
    let magnesiumMg: Int
    let isManualEntry: Bool
    let note: String

    init(
        id: UUID = UUID(),
        date: Date = .now,
        sourceName: String,
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        isManualEntry: Bool = false,
        note: String = ""
    ) {
        self.id = id
        self.date = date
        self.sourceName = sourceName
        self.sodiumMg = sodiumMg
        self.potassiumMg = potassiumMg
        self.magnesiumMg = magnesiumMg
        self.isManualEntry = isManualEntry
        self.note = note
    }
}

extension ElectrolyteEntry {
    init(log: DrinkLogEntry) {
        self.init(
            id: UUID(uuidString: log.id) ?? UUID(),
            date: log.loggedAt,
            sourceName: log.drinkName,
            sodiumMg: log.sodiumMg,
            potassiumMg: log.potassiumMg,
            magnesiumMg: log.magnesiumMg,
            isManualEntry: log.electrolytePresetID == "manual",
            note: log.note ?? ""
        )
    }
}

struct ElectrolytePreset: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let sodiumMg: Int
    let potassiumMg: Int
    let magnesiumMg: Int
    let iconName: String
    /// Fluid the preset itself contains (e.g. a 500ml electrolyte drink). Zero for
    /// salt, food and capsules, which are logged as electrolyte-only entries.
    var fluidMl: Int = 0
    var drinkCategory: DrinkCategory? = nil

    func logEntry(loggedAt: Date = .now) -> DrinkLogEntry {
        let hasFluid = fluidMl > 0
        return DrinkLogEntry(
            drinkId: hasFluid ? id : DrinkLogEntry.electrolyteSupplementPrefix + id,
            drinkName: title,
            amountMl: fluidMl,
            loggedAt: loggedAt,
            hydrationCreditMl: fluidMl,
            sodiumMg: sodiumMg,
            potassiumMg: potassiumMg,
            magnesiumMg: magnesiumMg,
            drinkCategory: hasFluid ? (drinkCategory ?? .electrolyteDrink) : nil
        )
    }
}

struct ElectrolyteDailySummary: Equatable, Sendable {
    let totalSodiumMg: Int
    let totalPotassiumMg: Int
    let totalMagnesiumMg: Int
    let entries: [ElectrolyteEntry]
    let balanceState: ElectrolyteBalanceState
    let shortInsight: String
    var targets: ElectrolyteTargets = .standard
}

enum ElectrolyteMineral: String, CaseIterable, Identifiable, Sendable {
    case sodium
    case potassium
    case magnesium

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sodium: "Sodium"
        case .potassium: "Potassium"
        case .magnesium: "Magnesium"
        }
    }

    var symbol: String {
        switch self {
        case .sodium: "Na"
        case .potassium: "K"
        case .magnesium: "Mg"
        }
    }

    /// One line on what the mineral does, shown under its meter.
    var role: String {
        switch self {
        case .sodium: "Holds water in, replaces what you sweat"
        case .potassium: "Muscle contraction and fluid balance"
        case .magnesium: "Recovery, sleep and cramp prevention"
        }
    }

    var bestSources: String {
        switch self {
        case .sodium: "Salt, broth, LMNT, pickle juice, tomato juice"
        case .potassium: "Coconut water, potato, banana, avocado, OJ"
        case .magnesium: "Leafy greens, nuts & seeds, mineral water"
        }
    }

    func amount(in log: DrinkLogEntry) -> Int {
        switch self {
        case .sodium: log.sodiumMg
        case .potassium: log.potassiumMg
        case .magnesium: log.magnesiumMg
        }
    }

    func amount(in summary: ElectrolyteDailySummary) -> Int {
        switch self {
        case .sodium: summary.totalSodiumMg
        case .potassium: summary.totalPotassiumMg
        case .magnesium: summary.totalMagnesiumMg
        }
    }

    func target(in targets: ElectrolyteTargets) -> Int {
        switch self {
        case .sodium: targets.sodiumMg
        case .potassium: targets.potassiumMg
        case .magnesium: targets.magnesiumMg
        }
    }
}

struct ElectrolyteSourceShare: Identifiable, Equatable, Sendable {
    let name: String
    let mg: Int
    var id: String { name }
}
