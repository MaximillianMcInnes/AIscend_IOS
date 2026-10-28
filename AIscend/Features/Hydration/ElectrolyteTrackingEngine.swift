//
//  ElectrolyteTrackingEngine.swift
//  AIscend
//
//  Created by Codex on 4/19/26.
//

import Combine
import Foundation
import SwiftUI

enum ElectrolyteChatIntent: Sendable {
    case estimateToday
    case explainBalance
    case presetInfo(ElectrolytePreset)
}

struct ElectrolyteTrackingConfig: Equatable, Sendable {
    struct Thresholds: Equatable, Sendable {
        var lowSignalTotalMg: Int = 120
        var lowSodiumThresholdMg: Int = 450
        var highWaterThresholdMl: Int = 2_600
        var highSodiumThresholdMg: Int = 1_400
        var lowPotassiumThresholdMg: Int = 350
        var balancedSodiumThresholdMg: Int = 850
        var balancedPotassiumThresholdMg: Int = 450
    }

    var presets: [ElectrolytePreset]
    var thresholds: Thresholds

    static let live = ElectrolyteTrackingConfig(
        presets: [
            ElectrolytePreset(
                id: "electrolyte-drink",
                title: "Electrolyte drink",
                subtitle: "500ml · balanced mix, counts as fluid",
                sodiumMg: 500,
                potassiumMg: 200,
                magnesiumMg: 50,
                iconName: "sparkles",
                fluidMl: 500,
                drinkCategory: .electrolyteDrink
            ),
            ElectrolytePreset(
                id: "sports-drink",
                title: "Sports drink",
                subtitle: "500ml · light sodium, counts as fluid",
                sodiumMg: 300,
                potassiumMg: 100,
                magnesiumMg: 0,
                iconName: "bolt.fill",
                fluidMl: 500,
                drinkCategory: .sportsDrink
            ),
            ElectrolytePreset(
                id: "salt-added-to-water",
                title: "Pinch of salt",
                subtitle: "Sodium only · log the water separately",
                sodiumMg: 400,
                potassiumMg: 0,
                magnesiumMg: 0,
                iconName: "drop.fill"
            ),
            ElectrolytePreset(
                id: "salty-meal",
                title: "Salty meal",
                subtitle: "Food-led replenishment",
                sodiumMg: 700,
                potassiumMg: 150,
                magnesiumMg: 20,
                iconName: "fork.knife"
            ),
            ElectrolytePreset(
                id: "banana-potassium-snack",
                title: "Banana",
                subtitle: "Medium banana · potassium",
                sodiumMg: 5,
                potassiumMg: 400,
                magnesiumMg: 30,
                iconName: "leaf.fill"
            ),
            ElectrolytePreset(
                id: "potato",
                title: "Potato / sweet potato",
                subtitle: "Medium, skin on · big potassium",
                sodiumMg: 15,
                potassiumMg: 900,
                magnesiumMg: 50,
                iconName: "carrot.fill"
            ),
            ElectrolytePreset(
                id: "avocado",
                title: "Half an avocado",
                subtitle: "Potassium and magnesium",
                sodiumMg: 7,
                potassiumMg: 485,
                magnesiumMg: 29,
                iconName: "leaf.circle.fill"
            ),
            ElectrolytePreset(
                id: "leafy-greens",
                title: "Spinach / leafy greens",
                subtitle: "Cooked cup · magnesium-rich",
                sodiumMg: 125,
                potassiumMg: 840,
                magnesiumMg: 155,
                iconName: "leaf.fill"
            ),
            ElectrolytePreset(
                id: "nuts-seeds",
                title: "Nuts / pumpkin seeds",
                subtitle: "Handful · magnesium snack",
                sodiumMg: 5,
                potassiumMg: 220,
                magnesiumMg: 150,
                iconName: "circle.hexagongrid.fill"
            ),
            ElectrolytePreset(
                id: "electrolyte-capsule",
                title: "Electrolyte capsule",
                subtitle: "Salt cap · take with water",
                sodiumMg: 215,
                potassiumMg: 63,
                magnesiumMg: 11,
                iconName: "pills.fill"
            ),
            ElectrolytePreset(
                id: "magnesium-supplement",
                title: "Magnesium supplement",
                subtitle: "Magnesium-focused support",
                sodiumMg: 0,
                potassiumMg: 0,
                magnesiumMg: 200,
                iconName: "capsule.fill"
            )
        ],
        thresholds: Thresholds()
    )
}

struct ElectrolyteTrackingEngine {
    let config: ElectrolyteTrackingConfig

    init(config: ElectrolyteTrackingConfig = .live) {
        self.config = config
    }

    var presetLibrary: [ElectrolytePreset] {
        config.presets
    }

    func preset(id: String) -> ElectrolytePreset? {
        config.presets.first { $0.id == id }
    }

    func preset(title: String) -> ElectrolytePreset? {
        config.presets.first { $0.title == title }
    }

    func evaluateBalanceState(
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        waterIntakeMl: Int?,
        targets: ElectrolyteTargets = .standard
    ) -> ElectrolyteBalanceState {
        let total = sodiumMg + potassiumMg + magnesiumMg
        // Scale the fixed thresholds with the day's sodium target (training days need more).
        let sodiumScale = Double(targets.sodiumMg) / Double(ElectrolyteTargets.standard.sodiumMg)
        let lowSodium = Int(Double(config.thresholds.lowSodiumThresholdMg) * sodiumScale)
        let balancedSodium = Int(Double(config.thresholds.balancedSodiumThresholdMg) * sodiumScale)

        if total < config.thresholds.lowSignalTotalMg {
            return .unknown
        }

        if sodiumMg < lowSodium,
           (waterIntakeMl ?? 0) >= config.thresholds.highWaterThresholdMl {
            return .lowSodiumHighWater
        }

        if sodiumMg >= config.thresholds.highSodiumThresholdMg,
           potassiumMg < config.thresholds.lowPotassiumThresholdMg {
            return .highSodiumLowPotassium
        }

        if sodiumMg >= balancedSodium,
           potassiumMg >= config.thresholds.balancedPotassiumThresholdMg {
            return .balanced
        }

        if sodiumMg > 0 || potassiumMg > 0 || magnesiumMg > 0 {
            if total >= 500 {
                return .moderate
            }

            return .low
        }

        return .unknown
    }

    func shortInsight(
        for state: ElectrolyteBalanceState,
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        targets: ElectrolyteTargets = .standard
    ) -> String {
        let magnesiumLow = magnesiumMg < targets.magnesiumMg / 4

        switch state {
        case .low:
            return "Electrolyte support looks low today."
        case .moderate:
            return magnesiumLow
                ? "Building, but still light. Magnesium hasn't shown up yet."
                : "Electrolyte support is building, but still light."
        case .balanced:
            return magnesiumLow
                ? "Sodium and potassium look solid. Magnesium is the gap."
                : "Balance looks solid so far."
        case .highSodiumLowPotassium:
            return "Sodium is ahead of potassium. A banana, potato or coconut water evens it out."
        case .lowSodiumHighWater:
            return "Lots of water, little sodium. Add a pinch of salt or an electrolyte tab."
        case .unknown:
            return "No meaningful electrolyte logs yet."
        }
    }

    func buildChatPrompt(
        intent: ElectrolyteChatIntent,
        summary: ElectrolyteDailySummary,
        lastSelectedPreset: ElectrolytePreset?,
        waterIntakeMl: Int?
    ) -> String {
        switch intent {
        case .estimateToday:
            var prompt = """
            Please estimate whether my electrolyte intake is reasonable today. Current logged totals: sodium \(summary.totalSodiumMg)mg, potassium \(summary.totalPotassiumMg)mg, magnesium \(summary.totalMagnesiumMg)mg
            """

            if let waterIntakeMl {
                prompt += ", water \(waterIntakeMl)ml"
            }

            prompt += ". My current app insight says: \"\(summary.shortInsight)\"."

            if let lastSelectedPreset {
                prompt += " The last preset I logged was \(lastSelectedPreset.title.lowercased())."
            }

            prompt += " Explain simply and suggest what I may be missing."
            return prompt

        case .explainBalance:
            return """
            I logged sodium \(summary.totalSodiumMg)mg, potassium \(summary.totalPotassiumMg)mg, and magnesium \(summary.totalMagnesiumMg)mg today\(waterIntakeMl.map { " with \($0)ml of water" } ?? "").
            My current electrolyte insight is: "\(summary.shortInsight)"
            Explain what that means simply and what I might want to think about next.
            """

        case .presetInfo(let preset):
            return """
            How much sodium, potassium, and magnesium is usually in \(preset.title.lowercased())?
            I currently have sodium \(summary.totalSodiumMg)mg, potassium \(summary.totalPotassiumMg)mg, and magnesium \(summary.totalMagnesiumMg)mg logged today.
            Keep it practical and brief.
            """
        }
    }
}

/// Electrolyte-focused view over `HydrationTrackingStore`. All electrolyte logs live in the
/// shared drink log, so totals match the hydration page, the Routine tile and the widget.
@MainActor
final class ElectrolyteTrackingStore: ObservableObject {
    let engine: ElectrolyteTrackingEngine
    private unowned let hydrationStore: HydrationTrackingStore
    private var forwardCancellable: AnyCancellable?

    init(
        hydrationStore: HydrationTrackingStore,
        engine: ElectrolyteTrackingEngine = ElectrolyteTrackingEngine()
    ) {
        self.hydrationStore = hydrationStore
        self.engine = engine
        forwardCancellable = hydrationStore.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    var presets: [ElectrolytePreset] {
        engine.presetLibrary
    }

    var defaultPreset: ElectrolytePreset {
        hydrationStore.goalProfile.defaultElectrolytePresetID
            .flatMap(engine.preset(id:))
            ?? engine.presetLibrary[0]
    }

    func setDefaultPreset(_ preset: ElectrolytePreset) {
        hydrationStore.updateGoalProfile { $0.defaultElectrolytePresetID = preset.id }
    }

    func todaySummary(now: Date = .now) -> ElectrolyteDailySummary {
        hydrationStore.electrolyteSummary(for: now)
    }

    func recentEntries(limit: Int = 5, on date: Date = .now) -> [DrinkLogEntry] {
        hydrationStore.hydrationSummary(for: date)
            .electrolyteLogs
            .prefix(limit)
            .map { $0 }
    }

    func addPreset(_ preset: ElectrolytePreset, date: Date = .now) {
        hydrationStore.logElectrolytePreset(preset, date: date)
    }

    func addManualEntry(
        sodiumMg: Int?,
        potassiumMg: Int?,
        magnesiumMg: Int?,
        note: String,
        date: Date = .now
    ) {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        hydrationStore.logElectrolytes(
            sourceName: trimmedNote.isEmpty ? "Manual entry" : trimmedNote,
            sodiumMg: sodiumMg ?? 0,
            potassiumMg: potassiumMg ?? 0,
            magnesiumMg: magnesiumMg ?? 0,
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            date: date
        )
    }

    func delete(_ entry: DrinkLogEntry) {
        hydrationStore.deleteLog(entry)
    }

    func lastSelectedPreset(on date: Date = .now) -> ElectrolytePreset? {
        recentEntries(limit: 20, on: date)
            .lazy
            .compactMap { self.engine.preset(title: $0.drinkName) }
            .first
    }

    /// The underlying hydration store, for drink logging and activity.
    var hydration: HydrationTrackingStore {
        hydrationStore
    }

    /// Library drinks that carry electrolytes, best sources first.
    var electrolyteDrinks: [DrinkItem] {
        let order = Self.electrolyteDrinkOrder
        return DrinkLibrary.shared.drinks
            .filter { $0.totalElectrolytesMg >= 50 }
            .sorted { lhs, rhs in
                let left = order.firstIndex(of: lhs.id) ?? Int.max
                let right = order.firstIndex(of: rhs.id) ?? Int.max
                if left != right { return left < right }
                return lhs.totalElectrolytesMg > rhs.totalElectrolytesMg
            }
    }

    private static let electrolyteDrinkOrder = [
        "coconut-water", "electrolyte-tablet-drink", "lmnt", "liquid-iv", "pedialyte",
        "gatorade", "powerade", "lucozade-sport", "orange-juice", "tomato-juice",
        "watermelon-juice", "milk", "chocolate-milk", "smoothie", "protein-shake",
        "bone-broth", "pickle-juice", "mineral-water"
    ]

    func logDrink(_ drink: DrinkItem, amountMl: Int, date: Date = .now) {
        hydrationStore.logDrink(drink, amountMl: amountMl, loggedAt: date)
    }

    /// A custom item from a label. With fluid it counts toward hydration like any drink;
    /// without it is an electrolyte-only entry (food, tablets, salt).
    func addCustomEntry(
        name: String,
        fluidMl: Int,
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        date: Date = .now
    ) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fluid = max(0, fluidMl)
        guard fluid > 0 else {
            addManualEntry(
                sodiumMg: sodiumMg,
                potassiumMg: potassiumMg,
                magnesiumMg: magnesiumMg,
                note: trimmedName
            )
            return
        }

        hydrationStore.logDrink(
            DrinkLogEntry(
                drinkId: "custom-electrolyte-\(UUID().uuidString.prefix(8).lowercased())",
                drinkName: trimmedName.isEmpty ? "Custom drink" : trimmedName,
                amountMl: fluid,
                loggedAt: date,
                hydrationCreditMl: fluid,
                sodiumMg: max(0, sodiumMg),
                potassiumMg: max(0, potassiumMg),
                magnesiumMg: max(0, magnesiumMg),
                drinkCategory: .custom
            )
        )
    }

    /// Where today's milligrams of one mineral came from, largest first.
    func sources(of mineral: ElectrolyteMineral, on date: Date = .now) -> [ElectrolyteSourceShare] {
        var totals: [String: Int] = [:]
        for log in hydrationStore.hydrationSummary(for: date).logs {
            let mg = mineral.amount(in: log)
            guard mg > 0 else { continue }
            totals[log.drinkName, default: 0] += mg
        }
        return totals
            .map { ElectrolyteSourceShare(name: $0.key, mg: $0.value) }
            .sorted { $0.mg > $1.mg }
    }

    func chatPrompt(for intent: ElectrolyteChatIntent, now: Date = .now) -> String {
        let summary = todaySummary(now: now)
        return engine.buildChatPrompt(
            intent: intent,
            summary: summary,
            lastSelectedPreset: lastSelectedPreset(on: now),
            waterIntakeMl: hydrationStore.hydrationSummary(for: now).hydrationCreditMl
        )
    }
}
