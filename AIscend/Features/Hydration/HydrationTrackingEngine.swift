//
//  HydrationTrackingEngine.swift
//  AIscend
//
//  Created by Codex on 4/19/26.
//

import Foundation
import SwiftUI

struct HydrationTrackingConfig: Equatable, Sendable {
    struct Thresholds: Equatable, Sendable {
        var lowProgress: Double = 0.18
        var behindProgress: Double = 0.72
        var onTrackProgress: Double = 0.98
        var optimalProgressUpperBound: Double = 1.18
        var highWaterThresholdMl: Int = 3_000
    }

    var quickAddAmountsMl: [Int]
    var thresholds: Thresholds

    var defaultTargetMl: Int { HydrationGoalProfile.defaultTargetMl }

    static let live = HydrationTrackingConfig(
        quickAddAmountsMl: [250, 330, 500, 750],
        thresholds: Thresholds()
    )
}

struct HydrationGoalEngine {
    let config: HydrationTrackingConfig
    private let electrolyteEngine: ElectrolyteTrackingEngine

    init(
        config: HydrationTrackingConfig = .live,
        electrolyteEngine: ElectrolyteTrackingEngine = ElectrolyteTrackingEngine()
    ) {
        self.config = config
        self.electrolyteEngine = electrolyteEngine
    }

    func daySummary(
        for date: Date,
        logs: [DrinkLogEntry],
        targetHydrationMl: Int,
        electrolyteTargets: ElectrolyteTargets = .standard,
        isWorkoutDay: Bool = false
    ) -> HydrationDaySummary {
        let dayLogs = logs.sorted { $0.loggedAt > $1.loggedAt }
        let safeTarget = max(500, targetHydrationMl)
        let totalFluidMl = dayLogs.reduce(0) { $0 + max(0, $1.amountMl) }
        let hydrationCreditMl = dayLogs.reduce(0) { $0 + max(0, $1.hydrationCreditMl) }
        let waterOnlyMl = dayLogs.reduce(0) { partial, log in
            isWaterLog(log) ? partial + max(0, log.amountMl) : partial
        }
        let sodiumMg = dayLogs.reduce(0) { $0 + max(0, $1.sodiumMg) }
        let potassiumMg = dayLogs.reduce(0) { $0 + max(0, $1.potassiumMg) }
        let magnesiumMg = dayLogs.reduce(0) { $0 + max(0, $1.magnesiumMg) }
        let caffeineMg = dayLogs.reduce(0) { $0 + max(0, $1.caffeineMg) }
        let calories = dayLogs.reduce(0) { $0 + max(0, $1.calories) }
        let sugarG = dayLogs.reduce(0) { $0 + max(0, $1.sugarG) }
        let progress = progress(hydrationCreditMl: hydrationCreditMl, targetHydrationMl: safeTarget)
        let balanceStatus = electrolyteBalanceStatus(
            sodiumMg: sodiumMg,
            potassiumMg: potassiumMg,
            magnesiumMg: magnesiumMg,
            waterIntakeMl: hydrationCreditMl,
            targets: electrolyteTargets
        )

        return HydrationDaySummary(
            id: Self.dayKey(for: date),
            date: date,
            targetHydrationMl: safeTarget,
            totalFluidMl: totalFluidMl,
            hydrationCreditMl: hydrationCreditMl,
            waterOnlyMl: waterOnlyMl,
            sodiumMg: sodiumMg,
            potassiumMg: potassiumMg,
            magnesiumMg: magnesiumMg,
            caffeineMg: caffeineMg,
            calories: calories,
            sugarG: sugarG,
            dailyGoalProgress: progress,
            electrolyteBalanceStatus: balanceStatus,
            recentDrinks: Array(dayLogs.prefix(5)),
            logs: dayLogs,
            smartSuggestionText: smartSuggestionText(
                hydrationCreditMl: hydrationCreditMl,
                targetHydrationMl: safeTarget,
                totalFluidMl: totalFluidMl,
                waterOnlyMl: waterOnlyMl,
                sodiumMg: sodiumMg,
                potassiumMg: potassiumMg,
                magnesiumMg: magnesiumMg,
                caffeineMg: caffeineMg,
                sugarG: sugarG,
                balanceStatus: balanceStatus
            ),
            electrolyteTargets: electrolyteTargets,
            isWorkoutDay: isWorkoutDay
        )
    }

    func weeklySummary(
        endingOn date: Date = .now,
        logsByDay: [String: [DrinkLogEntry]],
        profile: HydrationGoalProfile
    ) -> [HydrationDaySummary] {
        let calendar = Calendar.current

        let summaries: [HydrationDaySummary] = (0..<7).compactMap { dayOffset -> HydrationDaySummary? in
            guard let summaryDate = calendar.date(byAdding: .day, value: -dayOffset, to: date) else {
                return nil
            }

            let dayKey = Self.dayKey(for: summaryDate)
            return daySummary(
                for: summaryDate,
                logs: logsByDay[dayKey] ?? [],
                targetHydrationMl: profile.targetMl(forDayKey: dayKey),
                electrolyteTargets: profile.electrolyteTargets(forDayKey: dayKey),
                isWorkoutDay: profile.isWorkoutDay(dayKey)
            )
        }

        return Array(summaries.reversed())
    }

    func progress(hydrationCreditMl: Int, targetHydrationMl: Int) -> Double {
        guard targetHydrationMl > 0 else {
            return 0
        }

        return Double(max(0, hydrationCreditMl)) / Double(targetHydrationMl)
    }

    func electrolyteBalanceStatus(
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        waterIntakeMl: Int?,
        targets: ElectrolyteTargets = .standard
    ) -> ElectrolyteBalanceState {
        electrolyteEngine.evaluateBalanceState(
            sodiumMg: sodiumMg,
            potassiumMg: potassiumMg,
            magnesiumMg: magnesiumMg,
            waterIntakeMl: waterIntakeMl,
            targets: targets
        )
    }

    /// Electrolyte view of a day summary. Drinks, supplements and presets all live in the
    /// same log, so this is the single number every screen and the widget should show.
    func electrolyteSummary(from summary: HydrationDaySummary) -> ElectrolyteDailySummary {
        ElectrolyteDailySummary(
            totalSodiumMg: summary.sodiumMg,
            totalPotassiumMg: summary.potassiumMg,
            totalMagnesiumMg: summary.magnesiumMg,
            entries: summary.electrolyteLogs.map(ElectrolyteEntry.init(log:)),
            balanceState: summary.electrolyteBalanceStatus,
            shortInsight: electrolyteEngine.shortInsight(
                for: summary.electrolyteBalanceStatus,
                sodiumMg: summary.sodiumMg,
                potassiumMg: summary.potassiumMg,
                magnesiumMg: summary.magnesiumMg,
                targets: summary.electrolyteTargets
            ),
            targets: summary.electrolyteTargets
        )
    }

    func isWaterLog(_ log: DrinkLogEntry) -> Bool {
        if log.isElectrolyteSupplement {
            return false
        }

        if log.drinkCategory == .water {
            return true
        }

        let normalizedID = log.drinkId.lowercased()
        let normalizedName = log.drinkName.lowercased()
        return normalizedID == "water" || normalizedID.contains("plain-water") || normalizedName == "water" || normalizedName == "still water"
    }

    func smartSuggestionText(
        hydrationCreditMl: Int,
        targetHydrationMl: Int,
        totalFluidMl: Int,
        waterOnlyMl: Int,
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        caffeineMg: Int,
        sugarG: Double,
        balanceStatus: ElectrolyteBalanceState
    ) -> String {
        let progress = progress(hydrationCreditMl: hydrationCreditMl, targetHydrationMl: targetHydrationMl)

        if totalFluidMl == 0 {
            return sodiumMg + potassiumMg + magnesiumMg > 0
                ? "Electrolytes are in, but no water yet. Have a glass so they’ve got something to work with."
                : "Nothing logged yet. Start with a glass of water: the NHS guide is 6 to 8 glasses of fluid a day."
        }

        if balanceStatus == .lowSodiumHighWater {
            return "Lots of plain water, little sodium. A pinch of salt or an electrolyte tab will help you hold onto it."
        }

        if sugarG >= 25 {
            return "Sugary drinks still count as fluid, but the sugar adds up. Water, milk or sugar-free drinks hydrate just as well."
        }

        if caffeineMg >= 120 {
            return "Tea and coffee count toward your fluid, the NHS says so. I’m tracking the caffeine separately."
        }

        if sodiumMg + potassiumMg + magnesiumMg > 0,
           balanceStatus == .balanced || balanceStatus == .moderate {
            return "Fluid and electrolytes are both building. Good balance, keep it going."
        }

        if progress < config.thresholds.behindProgress {
            return "You’re behind your target. A glass now and one with your next meal will catch you up."
        }

        if waterOnlyMl < hydrationCreditMl / 2 {
            return "Most of today’s fluid is from other drinks. Make the next one water."
        }

        if progress >= config.thresholds.onTrackProgress {
            return "On track for today. Quick check from the NHS: pale yellow pee means you’re drinking enough."
        }

        return "Totals are estimates and get sharper as you log more."
    }

    static func dayKey(for date: Date) -> String {
        HydrationDayKey.value(for: date)
    }
}

struct HydrationTrackingEngine {
    let config: HydrationTrackingConfig

    init(config: HydrationTrackingConfig = .live) {
        self.config = config
    }

    func evaluateState(totalWaterMl: Int, targetWaterMl: Int) -> HydrationState {
        guard targetWaterMl > 0 else {
            return .low
        }

        let progress = Double(totalWaterMl) / Double(targetWaterMl)

        if progress < config.thresholds.lowProgress {
            return .low
        }

        if progress < config.thresholds.behindProgress {
            return .behind
        }

        if progress < config.thresholds.onTrackProgress {
            return .onTrack
        }

        if progress <= config.thresholds.optimalProgressUpperBound {
            return .optimal
        }

        return .high
    }

    func combinedDashboardInsight(
        waterSummary: WaterDailySummary,
        electrolyteSummary: ElectrolyteDailySummary
    ) -> String {
        if waterSummary.hydrationState == .high,
           electrolyteSummary.balanceState == .lowSodiumHighWater {
            return "High water, low sodium support."
        }

        if waterSummary.hydrationState == .behind || waterSummary.hydrationState == .low {
            return "Water behind target."
        }

        if waterSummary.hydrationState == .optimal,
           electrolyteSummary.balanceState == .balanced {
            return "Water strong. Balance looks good."
        }

        if waterSummary.hydrationState == .onTrack || waterSummary.hydrationState == .optimal {
            switch electrolyteSummary.balanceState {
            case .low, .moderate, .unknown:
                return "Hydration on track. Electrolytes low."
            case .highSodiumLowPotassium:
                return "Hydration on track. Sodium is ahead."
            case .lowSodiumHighWater:
                return "High water, low sodium support."
            case .balanced:
                return "Water strong. Balance looks good."
            }
        }

        return waterSummary.shortInsight
    }

    func buildChatPrompt(summary: HydrationDaySummary, electrolyteSummary: ElectrolyteDailySummary) -> String {
        let targets = summary.electrolyteTargets
        return """
        Please review my hydration and electrolyte picture for today. Hydration credit \(summary.hydrationCreditMl)ml of a \(summary.targetHydrationMl)ml target (\(summary.totalFluidMl)ml total fluid, \(summary.waterOnlyMl)ml plain water, \(summary.caffeineMg)mg caffeine).
        Electrolytes: sodium \(summary.sodiumMg)/\(targets.sodiumMg)mg, potassium \(summary.potassiumMg)/\(targets.potassiumMg)mg, magnesium \(summary.magnesiumMg)/\(targets.magnesiumMg)mg\(summary.isWorkoutDay ? " (training day)" : "").
        Current insight: "\(electrolyteSummary.shortInsight)"
        Keep it short and practical: what should I drink or add for the rest of today?
        """
    }

    func makeInsight(
        for state: HydrationState,
        totalWaterMl: Int,
        targetWaterMl: Int,
        electrolyteSummary: ElectrolyteDailySummary?
    ) -> HydrationInsight {
        if totalWaterMl >= config.thresholds.highWaterThresholdMl,
           let electrolyteSummary,
           electrolyteSummary.balanceState == .lowSodiumHighWater || electrolyteSummary.balanceState == .low {
            return HydrationInsight(
                title: "Electrolytes lagging",
                shortText: "Water is high, but electrolyte support may be low."
            )
        }

        switch state {
        case .low, .behind:
            return HydrationInsight(
                title: "Behind target",
                shortText: "You're behind your hydration target today."
            )
        case .onTrack:
            return HydrationInsight(
                title: "On track",
                shortText: "Water intake is on track so far."
            )
        case .optimal:
            return HydrationInsight(
                title: "Strong",
                shortText: "Hydration looks strong today."
            )
        case .high:
            return HydrationInsight(
                title: "Above target",
                shortText: "You've moved past target. Ease off if you already feel topped up."
            )
        }
    }

    static func formatWater(_ amountMl: Int, prefersCompact: Bool = false) -> String {
        if prefersCompact || amountMl >= 1_000 {
            let liters = Double(amountMl) / 1_000
            return String(format: liters >= 10 ? "%.0fL" : "%.1fL", liters)
        }

        return "\(amountMl)ml"
    }
}


@MainActor
final class HydrationTrackingViewModel: ObservableObject {
    private enum Keys {
        static let legacyEntries = "hydration.entries"
        static let legacyDrinkLogs = "hydration.drinkLogs"
        static let legacyTargets = "hydration.targets"
        static let legacyElectrolyteEntries = "electrolytes.entries"
        static let electrolyteMigration = "hydration.electrolyteMigration.v2"
    }

    /// A deleted log kept briefly so the UI can offer undo.
    struct PendingUndo: Equatable {
        let entry: DrinkLogEntry
        let deletedAt: Date
    }

    @Published private(set) var drinkLogsByDay: [String: [DrinkLogEntry]] = [:]
    @Published private(set) var goalProfile: HydrationGoalProfile = .default
    @Published private(set) var pendingUndo: PendingUndo?

    let engine: HydrationTrackingEngine
    let goalEngine: HydrationGoalEngine
    private(set) lazy var electrolytes = ElectrolyteTrackingStore(hydrationStore: self)

    private let defaults: UserDefaults
    private let decoder: JSONDecoder
    private let drinkLogStore: HydrationDrinkLogStore
    private let syncsExternally: Bool
    private var storageNamespace: String
    private var undoClearTask: Task<Void, Never>?

    init(
        defaults: UserDefaults = .standard,
        userID: String? = nil,
        engine: HydrationTrackingEngine = HydrationTrackingEngine(),
        goalEngine: HydrationGoalEngine = HydrationGoalEngine(),
        drinkLogStore: HydrationDrinkLogStore = HydrationDrinkLogStore(),
        syncsExternally: Bool = true
    ) {
        self.defaults = defaults
        self.engine = engine
        self.goalEngine = goalEngine
        self.drinkLogStore = drinkLogStore
        self.syncsExternally = syncsExternally
        self.storageNamespace = HydrationDayKey.namespace(for: userID)
        self.drinkLogStore.applyAuthenticatedUserID(userID)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        restorePersistedState()
    }

    var quickAddAmountsMl: [Int] {
        engine.config.quickAddAmountsMl
    }

    // MARK: - Identity & sync

    func applyAuthenticatedUserID(_ userID: String?) {
        let newNamespace = HydrationDayKey.namespace(for: userID)
        guard newNamespace != storageNamespace else {
            return
        }

        storageNamespace = newNamespace
        drinkLogStore.applyAuthenticatedUserID(userID)
        pendingUndo = nil
        restorePersistedState()
        refreshWidgetSnapshot()
    }

    /// Merges Firestore logs and the goal profile into local state. Remote-only logs are
    /// added; local logs are never removed so offline entries survive.
    func refreshFromCloud() async {
        guard syncsExternally else { return }
        let namespace = storageNamespace

        async let remoteLogs = drinkLogStore.fetchRemoteLogs()
        async let remoteProfile = drinkLogStore.fetchRemoteGoalProfile()
        let (logs, profile) = await (remoteLogs, remoteProfile)

        guard namespace == storageNamespace else { return }

        if let profile, drinkLogStore.loadGoalProfile(defaults: defaults) == nil {
            goalProfile = profile
            drinkLogStore.saveGoalProfile(profile, defaults: defaults)
        }

        let knownIDs = Set(drinkLogsByDay.values.flatMap { $0 }.map(\.id))
        let missing = logs.filter { !knownIDs.contains($0.id) }
        guard !missing.isEmpty else { return }

        var merged = drinkLogsByDay
        for entry in missing {
            merged = drinkLogStore.logsByAdding(entry, to: merged)
        }
        drinkLogsByDay = merged
        persist()
        refreshWidgetSnapshot()
    }

    // MARK: - Summaries

    var todayHydrationSummary: HydrationDaySummary {
        hydrationSummary(for: .now)
    }

    var todayElectrolyteSummary: ElectrolyteDailySummary {
        goalEngine.electrolyteSummary(from: todayHydrationSummary)
    }

    func hydrationSummary(for date: Date = .now) -> HydrationDaySummary {
        let dayKey = Self.dayKey(for: date)
        return goalEngine.daySummary(
            for: date,
            logs: drinkLogsByDay[dayKey] ?? [],
            targetHydrationMl: goalProfile.targetMl(forDayKey: dayKey),
            electrolyteTargets: goalProfile.electrolyteTargets(forDayKey: dayKey),
            isWorkoutDay: goalProfile.isWorkoutDay(dayKey)
        )
    }

    func electrolyteSummary(for date: Date = .now) -> ElectrolyteDailySummary {
        goalEngine.electrolyteSummary(from: hydrationSummary(for: date))
    }

    func waterSummary(for date: Date = .now) -> WaterDailySummary {
        let summary = hydrationSummary(for: date)
        let hydrationState = hydrationState(for: summary)
        let insight = engine.makeInsight(
            for: hydrationState,
            totalWaterMl: summary.hydrationCreditMl,
            targetWaterMl: summary.targetHydrationMl,
            electrolyteSummary: goalEngine.electrolyteSummary(from: summary)
        )

        return WaterDailySummary(
            totalWaterMl: summary.hydrationCreditMl,
            targetWaterMl: summary.targetHydrationMl,
            progress: summary.dailyGoalProgress,
            hydrationState: hydrationState,
            insight: insight
        )
    }

    func hydrationState(for summary: HydrationDaySummary) -> HydrationState {
        engine.evaluateState(
            totalWaterMl: summary.hydrationCreditMl,
            targetWaterMl: summary.targetHydrationMl
        )
    }

    func weeklySummary(endingOn date: Date = .now) -> [HydrationDaySummary] {
        goalEngine.weeklySummary(
            endingOn: date,
            logsByDay: drinkLogsByDay,
            profile: goalProfile
        )
    }

    func combinedInsight(now: Date = .now) -> String {
        engine.combinedDashboardInsight(
            waterSummary: waterSummary(for: now),
            electrolyteSummary: electrolyteSummary(for: now)
        )
    }

    func chatPrompt(now: Date = .now) -> String {
        let summary = hydrationSummary(for: now)
        return engine.buildChatPrompt(
            summary: summary,
            electrolyteSummary: goalEngine.electrolyteSummary(from: summary)
        )
    }

    func isBehindPace(now: Date = .now) -> Bool {
        let summary = hydrationSummary(for: now)
        return HydrationPace.isBehind(
            creditMl: summary.hydrationCreditMl,
            targetMl: summary.targetHydrationMl,
            at: now
        )
    }

    func todayDrinkLogs(now: Date = .now) -> [DrinkLogEntry] {
        drinkLogs(on: now)
    }

    func drinkLogs(on date: Date = .now) -> [DrinkLogEntry] {
        let dayKey = Self.dayKey(for: date)
        return (drinkLogsByDay[dayKey] ?? []).sorted { $0.loggedAt > $1.loggedAt }
    }

    func recentDrinkLogs(limit: Int = 8) -> [DrinkLogEntry] {
        drinkLogsByDay
            .values
            .flatMap { $0 }
            .filter { !$0.isElectrolyteSupplement }
            .sorted { $0.loggedAt > $1.loggedAt }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - Logging

    @discardableResult
    func addWater(
        amountMl: Int,
        sourceName: String? = nil,
        date: Date = .now
    ) -> DrinkLogEntry? {
        let safeAmount = max(0, amountMl)
        guard safeAmount > 0 else {
            return nil
        }

        let water = DrinkItem(
            id: "water",
            name: sourceName ?? "Water",
            category: .water,
            servingSize: DrinkServingSize(id: "water-\(safeAmount)ml", name: "Water", amountMl: safeAmount),
            hydrationProfile: DrinkHydrationProfile(effectivenessMultiplier: 1),
            notes: "Plain water. Values are approximate."
        )
        return logDrink(water, amountMl: safeAmount, loggedAt: date)
    }

    @discardableResult
    func logDrink(
        _ drink: DrinkItem,
        amountMl: Int,
        loggedAt: Date = .now
    ) -> DrinkLogEntry? {
        let safeAmount = max(0, amountMl)
        guard safeAmount > 0 else {
            return nil
        }

        let entry = drink.logEntry(amountMl: safeAmount, loggedAt: loggedAt)
        logDrink(entry)
        return entry
    }

    func logDrink(_ entry: DrinkLogEntry) {
        drinkLogsByDay = drinkLogStore.logsByAdding(entry, to: drinkLogsByDay)
        persist()
        syncAdded(entry)
        didChangeLogs(on: entry.loggedAt)
    }

    func deleteLog(_ entry: DrinkLogEntry) {
        let dayKey = Self.dayKey(for: entry.loggedAt)
        guard drinkLogsByDay[dayKey]?.contains(where: { $0.id == entry.id }) == true else {
            return
        }

        drinkLogsByDay = drinkLogStore.logsByDeleting(entry, from: drinkLogsByDay)
        persist()
        syncDeleted(entry)
        didChangeLogs(on: entry.loggedAt)
        offerUndo(for: entry)
    }

    func undoLastDelete() {
        guard let pendingUndo else { return }
        undoClearTask?.cancel()
        self.pendingUndo = nil
        var restored = pendingUndo.entry
        restored.healthKitSampleIDs = nil
        logDrink(restored)
    }

    func dismissUndo() {
        undoClearTask?.cancel()
        pendingUndo = nil
    }

    func updateLog(_ entry: DrinkLogEntry, amountMl: Int) {
        let safeAmount = max(1, amountMl)
        let dayKey = Self.dayKey(for: entry.loggedAt)
        guard drinkLogsByDay[dayKey]?.contains(where: { $0.id == entry.id }) == true else {
            return
        }

        var updatedEntry = scaledEntry(entry, amountMl: safeAmount)
        updatedEntry.healthKitSampleIDs = nil
        drinkLogsByDay = drinkLogStore.logsByUpdating(updatedEntry, in: drinkLogsByDay)
        persist()
        syncDeleted(entry, firestore: false)
        syncAdded(updatedEntry)
        didChangeLogs(on: updatedEntry.loggedAt)
    }

    // MARK: - Electrolytes

    func logElectrolytePreset(_ preset: ElectrolytePreset, date: Date = .now) {
        logDrink(preset.logEntry(loggedAt: date))
    }

    func logElectrolytes(
        sourceName: String,
        sodiumMg: Int,
        potassiumMg: Int,
        magnesiumMg: Int,
        note: String? = nil,
        date: Date = .now
    ) {
        let sodium = max(0, sodiumMg)
        let potassium = max(0, potassiumMg)
        let magnesium = max(0, magnesiumMg)
        guard sodium + potassium + magnesium > 0 else { return }

        logDrink(
            DrinkLogEntry(
                drinkId: DrinkLogEntry.electrolyteSupplementPrefix + "manual",
                drinkName: sourceName,
                amountMl: 0,
                loggedAt: date,
                hydrationCreditMl: 0,
                sodiumMg: sodium,
                potassiumMg: potassium,
                magnesiumMg: magnesium,
                note: note
            )
        )
    }

    // MARK: - Goal

    func setTarget(_ targetMl: Int) {
        updateGoalProfile { $0.manualTargetMl = HydrationGoalProfile.clamp(targetMl) }
    }

    func clearManualTarget() {
        updateGoalProfile { $0.manualTargetMl = nil }
    }

    func target(for date: Date = .now) -> Int {
        goalProfile.targetMl(forDayKey: Self.dayKey(for: date))
    }

    func isWorkoutDay(_ date: Date = .now) -> Bool {
        goalProfile.isWorkoutDay(Self.dayKey(for: date))
    }

    func setWorkoutDay(_ isWorkout: Bool, on date: Date = .now) {
        let dayKey = Self.dayKey(for: date)
        updateGoalProfile { profile in
            if isWorkout {
                profile.workoutDayKeys.insert(dayKey)
            } else {
                profile.workoutDayKeys.remove(dayKey)
            }
            profile.pruneWorkoutDays(now: date)
        }
    }

    func updateGoalProfile(_ mutate: (inout HydrationGoalProfile) -> Void) {
        var profile = goalProfile
        mutate(&profile)
        guard profile != goalProfile else { return }
        goalProfile = profile
        drinkLogStore.saveGoalProfile(profile, defaults: defaults)
        refreshWidgetSnapshot()
        NotificationCenter.default.post(name: .aiscendHydrationLogged, object: nil)
    }

    /// Feeds Apple Health readings into the goal: the latest weight replaces the stored one,
    /// days with a recorded workout become training days (manual markers are kept), and
    /// today's active energy raises the water and electrolyte targets.
    func applyHealthData(
        weightKg: Double?,
        workoutDayKeys: Set<String>,
        activeKcalToday: Double? = nil,
        now: Date = .now
    ) {
        updateGoalProfile { profile in
            if let weightKg, weightKg > 0,
               abs((profile.weightKg ?? 0) - weightKg) >= 0.1 {
                profile.weightKg = (weightKg * 10).rounded() / 10
            }
            profile.workoutDayKeys.formUnion(workoutDayKeys)
            if let activeKcalToday, activeKcalToday > 0 {
                var byDay = profile.healthActiveKcalByDay ?? [:]
                byDay[Self.dayKey(for: now)] = Int(activeKcalToday.rounded())
                profile.healthActiveKcalByDay = byDay
            }
            profile.pruneWorkoutDays(now: now)
        }
    }

    /// Seeds height and weight from onboarding. Values the user already set here win.
    func applyBodyMetrics(heightCm: Double?, weightKg: Double?) {
        updateGoalProfile { profile in
            if profile.heightCm == nil, let heightCm, (120...230).contains(heightCm) {
                profile.heightCm = heightCm.rounded()
            }
            if profile.weightKg == nil, let weightKg, (30...250).contains(weightKg) {
                profile.weightKg = (weightKg * 10).rounded() / 10
            }
        }
    }

    // MARK: - Activity

    func targetBreakdown(for date: Date = .now) -> HydrationTargetBreakdown {
        goalProfile.targetBreakdown(forDayKey: Self.dayKey(for: date))
    }

    func exerciseLogs(on date: Date = .now) -> [HydrationExerciseLog] {
        goalProfile.exerciseLogs(forDayKey: Self.dayKey(for: date))
    }

    func healthActiveKcal(on date: Date = .now) -> Int? {
        goalProfile.healthActiveKcal(forDayKey: Self.dayKey(for: date))
    }

    func logExercise(kind: HydrationExerciseKind, minutes: Int, date: Date = .now) {
        let safeMinutes = min(max(minutes, 1), 600)
        let dayKey = Self.dayKey(for: date)
        updateGoalProfile { profile in
            var byDay = profile.exerciseLogsByDay ?? [:]
            byDay[dayKey, default: []].append(HydrationExerciseLog(kind: kind, minutes: safeMinutes, loggedAt: date))
            profile.exerciseLogsByDay = byDay
            profile.pruneWorkoutDays(now: date)
        }
    }

    func deleteExercise(_ log: HydrationExerciseLog) {
        let dayKey = Self.dayKey(for: log.loggedAt)
        updateGoalProfile { profile in
            var byDay = profile.exerciseLogsByDay ?? [:]
            byDay[dayKey]?.removeAll { $0.id == log.id }
            if byDay[dayKey]?.isEmpty == true {
                byDay[dayKey] = nil
            }
            profile.exerciseLogsByDay = byDay
        }
    }

    /// Turns Apple Health sync on or off. Enabling asks for permission and back-fills today.
    @discardableResult
    func setHealthKitSyncEnabled(_ enabled: Bool) async -> Bool {
        guard enabled else {
            updateGoalProfile { $0.healthKitSyncEnabled = false }
            return true
        }

        guard HealthKitHydrationSync.shared.isAvailable,
              await HealthKitHydrationSync.shared.requestAuthorization() else {
            return false
        }

        updateGoalProfile { $0.healthKitSyncEnabled = true }
        for entry in todayDrinkLogs() where entry.healthKitSampleIDs == nil {
            writeToHealthKit(entry)
        }
        return true
    }

    // MARK: - Widget

    func refreshWidgetSnapshot(now: Date = .now) {
        guard syncsExternally else { return }
        let summary = hydrationSummary(for: now)
        WidgetBridge.shared.updateHydration(
            totalMl: summary.hydrationCreditMl,
            targetMl: summary.targetHydrationMl
        )
        WidgetBridge.shared.updateElectrolytes(
            sodiumMg: summary.sodiumMg,
            potassiumMg: summary.potassiumMg,
            magnesiumMg: summary.magnesiumMg,
            defaultPreset: electrolytes.defaultPreset
        )
    }

    // MARK: - Private

    private func didChangeLogs(on date: Date) {
        guard Calendar.current.isDateInToday(date) else { return }
        refreshWidgetSnapshot()
        NotificationCenter.default.post(name: .aiscendHydrationLogged, object: nil)
    }

    private func offerUndo(for entry: DrinkLogEntry) {
        undoClearTask?.cancel()
        let undo = PendingUndo(entry: entry, deletedAt: .now)
        pendingUndo = undo
        undoClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self?.pendingUndo == undo {
                    self?.pendingUndo = nil
                }
            }
        }
    }

    private func syncAdded(_ entry: DrinkLogEntry) {
        guard syncsExternally else { return }
        drinkLogStore.syncToFirebaseIfAvailable(entry)
        writeToHealthKit(entry)
    }

    private func syncDeleted(_ entry: DrinkLogEntry, firestore: Bool = true) {
        guard syncsExternally else { return }
        if firestore {
            drinkLogStore.deleteFromFirebaseIfAvailable(entry)
        }
        if let sampleIDs = entry.healthKitSampleIDs, !sampleIDs.isEmpty {
            Task {
                await HealthKitHydrationSync.shared.delete(sampleIDs: sampleIDs)
            }
        }
    }

    private func writeToHealthKit(_ entry: DrinkLogEntry) {
        guard goalProfile.healthKitSyncEnabled else { return }
        Task { [weak self] in
            let sampleIDs = await HealthKitHydrationSync.shared.save(entry)
            guard !sampleIDs.isEmpty else { return }
            self?.attachHealthKitSampleIDs(sampleIDs, to: entry)
        }
    }

    private func attachHealthKitSampleIDs(_ sampleIDs: [String], to entry: DrinkLogEntry) {
        let dayKey = Self.dayKey(for: entry.loggedAt)
        guard var current = drinkLogsByDay[dayKey]?.first(where: { $0.id == entry.id }) else {
            // The log was deleted while the save was in flight.
            Task { await HealthKitHydrationSync.shared.delete(sampleIDs: sampleIDs) }
            return
        }
        current.healthKitSampleIDs = sampleIDs
        drinkLogsByDay = drinkLogStore.logsByUpdating(current, in: drinkLogsByDay)
        persist()
    }

    private func scaledEntry(_ entry: DrinkLogEntry, amountMl: Int) -> DrinkLogEntry {
        let previousAmount = max(entry.amountMl, 1)
        let scale = Double(amountMl) / Double(previousAmount)

        return DrinkLogEntry(
            id: entry.id,
            drinkId: entry.drinkId,
            drinkName: entry.drinkName,
            amountMl: amountMl,
            loggedAt: entry.loggedAt,
            hydrationCreditMl: Int((Double(entry.hydrationCreditMl) * scale).rounded()),
            sodiumMg: Int((Double(entry.sodiumMg) * scale).rounded()),
            potassiumMg: Int((Double(entry.potassiumMg) * scale).rounded()),
            magnesiumMg: Int((Double(entry.magnesiumMg) * scale).rounded()),
            caffeineMg: Int((Double(entry.caffeineMg) * scale).rounded()),
            calories: Int((Double(entry.calories) * scale).rounded()),
            sugarG: entry.sugarG * scale,
            drinkCategory: entry.drinkCategory,
            createdAt: entry.createdAt ?? entry.loggedAt,
            updatedAt: .now,
            note: entry.note
        )
    }

    private func persist() {
        drinkLogStore.saveLogsByDay(drinkLogsByDay)
    }

    private func restorePersistedState() {
        drinkLogsByDay = restoredDrinkLogs()
        goalProfile = drinkLogStore.loadGoalProfile(defaults: defaults) ?? migratedGoalProfile()
        migrateLegacyWaterEntriesIfNeeded()
        migrateLegacyElectrolyteEntriesIfNeeded()
    }

    private func restoredDrinkLogs() -> [String: [DrinkLogEntry]] {
        let fileBackedLogs = drinkLogStore.loadLogsByDay()
        guard fileBackedLogs.values.allSatisfy(\.isEmpty) else {
            return fileBackedLogs
        }

        guard let data = defaults.data(forKey: namespacedKey(Keys.legacyDrinkLogs)),
              let decoded = try? decoder.decode([String: [DrinkLogEntry]].self, from: data) else {
            return [:]
        }

        drinkLogStore.saveLogsByDay(decoded)
        return decoded
    }

    /// Carries a user-edited target from the old per-day map over as a manual override.
    private func migratedGoalProfile() -> HydrationGoalProfile {
        var profile = HydrationGoalProfile.default
        if let data = defaults.data(forKey: namespacedKey(Keys.legacyTargets)),
           let targets = try? decoder.decode([String: Int].self, from: data),
           let latest = targets.max(by: { $0.key < $1.key })?.value,
           latest != HydrationGoalProfile.defaultTargetMl,
           latest != 2_000 {
            profile.manualTargetMl = HydrationGoalProfile.clamp(latest)
        }
        return profile
    }

    private func migrateLegacyWaterEntriesIfNeeded() {
        guard drinkLogsByDay.values.allSatisfy(\.isEmpty),
              let data = defaults.data(forKey: namespacedKey(Keys.legacyEntries)),
              let entriesByDay = try? decoder.decode([String: [WaterEntry]].self, from: data),
              !entriesByDay.isEmpty else {
            return
        }

        drinkLogsByDay = entriesByDay.mapValues { entries in
            entries.map { entry in
                DrinkLogEntry(
                    drinkId: "water",
                    drinkName: entry.sourceName ?? "Water",
                    amountMl: entry.amountMl,
                    loggedAt: entry.date,
                    hydrationCreditMl: entry.amountMl,
                    drinkCategory: .water
                )
            }
            .sorted { $0.loggedAt > $1.loggedAt }
        }
        defaults.removeObject(forKey: namespacedKey(Keys.legacyEntries))
        persist()
    }

    /// Folds the old standalone electrolyte store into the unified drink log.
    private func migrateLegacyElectrolyteEntriesIfNeeded() {
        let migrationKey = namespacedKey(Keys.electrolyteMigration)
        guard !defaults.bool(forKey: migrationKey) else { return }
        defaults.set(true, forKey: migrationKey)

        guard let data = defaults.data(forKey: namespacedKey(Keys.legacyElectrolyteEntries)),
              let entriesByDay = try? decoder.decode([String: [ElectrolyteEntry]].self, from: data) else {
            return
        }

        var merged = drinkLogsByDay
        for entry in entriesByDay.values.flatMap({ $0 }) {
            let log = DrinkLogEntry(
                id: entry.id.uuidString,
                drinkId: DrinkLogEntry.electrolyteSupplementPrefix + (entry.isManualEntry ? "manual" : "legacy"),
                drinkName: entry.sourceName,
                amountMl: 0,
                loggedAt: entry.date,
                hydrationCreditMl: 0,
                sodiumMg: entry.sodiumMg,
                potassiumMg: entry.potassiumMg,
                magnesiumMg: entry.magnesiumMg,
                note: entry.note.isEmpty ? nil : entry.note
            )
            merged = drinkLogStore.logsByAdding(log, to: merged)
            if syncsExternally {
                drinkLogStore.syncToFirebaseIfAvailable(log)
            }
        }
        drinkLogsByDay = merged
        defaults.removeObject(forKey: namespacedKey(Keys.legacyElectrolyteEntries))
        persist()
    }

    private func namespacedKey(_ key: String) -> String {
        "\(key).\(storageNamespace)"
    }

    private static func dayKey(for date: Date) -> String {
        HydrationDayKey.value(for: date)
    }
}

typealias HydrationTrackingStore = HydrationTrackingViewModel
