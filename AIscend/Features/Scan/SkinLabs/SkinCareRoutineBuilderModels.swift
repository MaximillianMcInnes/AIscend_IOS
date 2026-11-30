//
//  SkinCareRoutineBuilderModels.swift
//  AIscend
//

import Foundation

enum SkinCareRoutineDepth: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case essential
    case balanced
    case complete

    var id: String { rawValue }

    var title: String {
        switch self {
        case .essential: "3 steps"
        case .balanced: "5 steps"
        case .complete: "7 steps"
        }
    }

    var detail: String {
        switch self {
        case .essential: "Fast essentials"
        case .balanced: "Daily balance"
        case .complete: "Full routine"
        }
    }

    var stepCount: Int {
        switch self {
        case .essential: 3
        case .balanced: 5
        case .complete: 7
        }
    }
}

enum SkinCarePriceFocus: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case affordable
    case balanced
    case premium

    var id: String { rawValue }

    var title: String {
        switch self {
        case .affordable: "Affordable"
        case .balanced: "Balanced"
        case .premium: "Premium"
        }
    }

    var detail: String {
        switch self {
        case .affordable: "Best-value picks"
        case .balanced: "Mid-range picks"
        case .premium: "High-end picks"
        }
    }

    var catalogTier: String {
        switch self {
        case .affordable: "Cheap"
        case .balanced: "Average"
        case .premium: "High"
        }
    }

    fileprivate var rank: Int {
        switch self {
        case .affordable: 0
        case .balanced: 1
        case .premium: 2
        }
    }
}

enum SkinCareIngredientFocus: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case standard
    case gentle
    case organicMinimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .gentle: "Gentle"
        case .organicMinimal: "Organic / minimal"
        }
    }

    var detail: String {
        switch self {
        case .standard: "Evidence-led actives"
        case .gentle: "Lower-active options"
        case .organicMinimal: "Simpler ingredient lists"
        }
    }
}

enum SkinCareTretinoinStatus: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case notUsing
    case prescribed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notUsing: "Not using"
        case .prescribed: "Prescribed"
        }
    }

    var detail: String {
        switch self {
        case .notUsing: "Keep it over-the-counter"
        case .prescribed: "Build around my tretinoin"
        }
    }
}

struct SkinCareRoutinePreferences: Codable, Hashable, Sendable {
    let depth: SkinCareRoutineDepth
    let priceFocus: SkinCarePriceFocus
    let ingredientFocus: SkinCareIngredientFocus
    var tretinoin: SkinCareTretinoinStatus = .notUsing
    var template: SkinCareRoutineTemplate = .basic
}

/// A prescription tretinoin block that sits alongside catalog products.
/// Only built when the user says a professional has prescribed it.
struct SkinCareTretinoinPlan: Hashable, Sendable {
    struct Phase: Hashable, Sendable, Identifiable {
        let weeks: String
        let frequency: String
        let detail: String

        var id: String { weeks }
    }

    struct Step: Hashable, Sendable, Identifiable {
        let title: String
        let detail: String

        var id: String { title }
    }

    let eveningSteps: [Step]
    let rampUp: [Phase]
    let rules: [String]

    static let standard = SkinCareTretinoinPlan(
        eveningSteps: [
            Step(title: "Gentle cleanse", detail: "Non-foaming cleanser, then pat fully dry."),
            Step(title: "Wait 10–20 minutes", detail: "Damp skin absorbs more and stings more."),
            Step(title: "Pea-sized tretinoin", detail: "Dot on forehead, cheeks and chin, then spread thinly. Avoid eye corners, nostrils and lips."),
            Step(title: "Moisturise", detail: "Plain, fragrance-free moisturiser. Apply it first (\"sandwich\") if you're peeling.")
        ],
        rampUp: [
            Phase(weeks: "Weeks 1–2", frequency: "2 nights / week", detail: "Let your skin adjust. Some dryness is normal."),
            Phase(weeks: "Weeks 3–4", frequency: "Every other night", detail: "Step up only if peeling and stinging are settling."),
            Phase(weeks: "Week 5+", frequency: "Nightly if tolerated", detail: "Or stay at the frequency your prescriber set.")
        ],
        rules: [
            "SPF 30+ every morning, even indoors or on cloudy days.",
            "Don't use retinol, AHAs/BHAs or scrubs on tretinoin nights.",
            "Early breakouts (\"purging\") can happen in the first 4–8 weeks.",
            "Stop and contact your prescriber if you're pregnant, planning pregnancy or breastfeeding.",
            "Skip it before waxing, peels or laser, and ask your prescriber about timing."
        ]
    )
}

struct SkinCareCatalogItem: Codable, Identifiable, Hashable, Sendable {
    let feature: String
    let scanScore: String
    let priceTier: String
    let product: String
    let keyIngredients: String
    let indicativePrice: String
    let routineSlot: String
    let frequency: String
    let ingredientStyle: String
    let notes: String

    var id: String {
        [feature, scanScore, priceTier, product].joined(separator: "|")
    }
}

enum SkinCareRoutineSchedule: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case morning
    case morningAndEvening
    case evening
    case weekly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Morning"
        case .morningAndEvening: "Morning + evening"
        case .evening: "Evening"
        case .weekly: "Weekly"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sun.max.fill"
        case .morningAndEvening: "circle.lefthalf.filled"
        case .evening: "moon.stars.fill"
        case .weekly: "calendar"
        }
    }
}

struct SkinCareRoutineRecommendation: Identifiable, Hashable, Sendable {
    let item: SkinCareCatalogItem
    let matchedConcern: String
    let schedule: SkinCareRoutineSchedule

    // A product can appear morning and evening, so the slot is part of the identity.
    var id: String { "\(item.id)|\(schedule.rawValue)" }
}

struct BuiltSkinCareRoutine: Hashable, Sendable {
    let preferences: SkinCareRoutinePreferences
    let recommendations: [SkinCareRoutineRecommendation]
    let focusLabels: [String]
    let warnings: [String]
    var tretinoinPlan: SkinCareTretinoinPlan?
    /// Ordered guide steps and the sourced rules behind them (empty for catalog-matched routines).
    var guideSteps: [SkinCareGuideStep] = []
    var rules: [SkinCareGuideRule] = []

    func recommendations(for schedule: SkinCareRoutineSchedule) -> [SkinCareRoutineRecommendation] {
        recommendations.filter { $0.schedule == schedule }
    }
}

protocol BuiltSkinCareRoutinePersisting: Sendable {
    func saveBuiltSkinCareRoutine(
        _ routine: BuiltSkinCareRoutine,
        scanID: String?,
        userID: String
    ) async throws
}

enum SkinCareRoutinePersistenceError: LocalizedError, Equatable, Sendable {
    case missingUserID
    case noRecommendations
    case firebaseUnavailable

    var errorDescription: String? {
        switch self {
        case .missingUserID:
            "Sign in before saving your skin care routine."
        case .noRecommendations:
            "Build at least one routine step before saving."
        case .firebaseUnavailable:
            "Routine sync is unavailable in this build."
        }
    }
}

enum BuiltSkinCareRoutineTaskAdapter {
    static func tasks(
        from routine: BuiltSkinCareRoutine,
        scanID: String?,
        userID: String
    ) -> [ScanGeneratedRoutineTask] {
        let resolvedScanID = nonEmptyTrimmed(scanID) ?? "skin-routine-builder"

        let productTasks = routine.recommendations.enumerated().flatMap { recommendationIndex, recommendation in
            frequencies(for: recommendation.schedule).map { frequency in
                let category: ScanRoutineTaskCategory = switch frequency {
                case .am: .skincareAM
                case .pm: .skincarePM
                case .weekly: .skincareWeekly
                case .daily, .insight: .skincareInsights
                }
                let item = recommendation.item
                let id = [
                    "skin_builder",
                    frequency.rawValue,
                    String(format: "%02d", recommendationIndex + 1),
                    safeIdentifier(item.product)
                ].joined(separator: "_")

                return ScanGeneratedRoutineTask(
                    id: id,
                    scanId: resolvedScanID,
                    userId: userID,
                    title: item.product,
                    description: builderDescription(for: recommendation),
                    category: category,
                    frequency: frequency,
                    priority: .high,
                    linkedFeature: "skin.skincare_routine",
                    triggerValue: recommendation.matchedConcern,
                    estimatedMinutes: frequency == .weekly ? 8 : 3,
                    xpReward: frequency == .weekly ? 20 : 12,
                    isActive: true,
                    isGeneratedFromScan: true,
                    completedDates: [],
                    currentStreak: 0,
                    longestStreak: 0,
                    lastCompletedDate: nil,
                    createdAt: nil,
                    updatedAt: nil
                )
            }
        }

        guard let plan = routine.tretinoinPlan else { return productTasks }
        let tretinoinTask = ScanGeneratedRoutineTask(
            id: "skin_builder_pm_tretinoin",
            scanId: resolvedScanID,
            userId: userID,
            title: "Tretinoin (as prescribed)",
            description: (
                ["Pea-sized amount on fully dry skin, then moisturise."]
                    + plan.rampUp.map { "\($0.weeks): \($0.frequency)." }
                    + ["SPF 30+ every morning. Follow your prescriber's instructions over this plan."]
            ).joined(separator: " "),
            category: .skincarePM,
            frequency: .pm,
            priority: .high,
            linkedFeature: "skin.skincare_routine",
            triggerValue: "Tretinoin",
            estimatedMinutes: 3,
            xpReward: 12,
            isActive: true,
            isGeneratedFromScan: true,
            completedDates: [],
            currentStreak: 0,
            longestStreak: 0,
            lastCompletedDate: nil,
            createdAt: nil,
            updatedAt: nil
        )
        return productTasks + [tretinoinTask]
    }

    private static func frequencies(for schedule: SkinCareRoutineSchedule) -> [ScanRoutineTaskFrequency] {
        switch schedule {
        case .morning:
            [.am]
        case .morningAndEvening:
            [.am, .pm]
        case .evening:
            [.pm]
        case .weekly:
            [.weekly]
        }
    }

    private static func builderDescription(for recommendation: SkinCareRoutineRecommendation) -> String {
        let item = recommendation.item
        return [
            "Builder selection.",
            "Targets \(recommendation.matchedConcern).",
            item.keyIngredients,
            item.indicativePrice.isEmpty ? nil : "\(item.priceTier) tier, \(item.indicativePrice).",
            item.frequency,
            item.notes
        ]
        .compactMap { nonEmptyTrimmed($0) }
        .joined(separator: " ")
    }

    private static func nonEmptyTrimmed(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else {
            return nil
        }

        return trimmed
    }

    private static func safeIdentifier(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let mapped = value.unicodeScalars.map { scalar in
            allowed.contains(scalar) ? Character(scalar) : "_"
        }

        return String(mapped)
            .replacingOccurrences(of: "__+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
            .prefix(96)
            .description
    }
}

enum SkinCareCatalogError: LocalizedError {
    case missingResource
    case emptyCatalog

    var errorDescription: String? {
        switch self {
        case .missingResource:
            "The skin care catalog could not be found."
        case .emptyCatalog:
            "The skin care catalog is empty."
        }
    }
}

struct BundledSkinCareCatalog: Sendable {
    private let dataProvider: @Sendable () throws -> Data

    init(bundle: Bundle = .main, fileName: String = "aiscend_expanded_skincare_catalog") {
        dataProvider = {
            let candidates = [
                bundle.url(forResource: fileName, withExtension: "json", subdirectory: "SeedData"),
                bundle.url(forResource: fileName, withExtension: "json", subdirectory: "Resources/SeedData"),
                bundle.url(forResource: fileName, withExtension: "json")
            ]
            guard let url = candidates.compactMap({ $0 }).first else {
                throw SkinCareCatalogError.missingResource
            }
            return try Data(contentsOf: url)
        }
    }

    init(dataProvider: @escaping @Sendable () throws -> Data) {
        self.dataProvider = dataProvider
    }

    func load() throws -> [SkinCareCatalogItem] {
        let items = try JSONDecoder().decode([SkinCareCatalogItem].self, from: dataProvider())
        guard !items.isEmpty else { throw SkinCareCatalogError.emptyCatalog }
        return items
    }
}

struct SkinCareRoutineGenerator {
    private struct Target: Hashable {
        let feature: String
        let label: String
        let qualifier: String?
    }

    let catalog: [SkinCareCatalogItem]

    func build(metrics: [SkinMetric], preferences: SkinCareRoutinePreferences) -> BuiltSkinCareRoutine {
        let reliableMetrics = metrics
            .filter(\.isReliable)
            .sorted { ($0.concernDisplayScore ?? 0) > ($1.concernDisplayScore ?? 0) }
        let targets = routineTargets(metrics: reliableMetrics, preferences: preferences)
        let catalog = preferences.tretinoin == .prescribed
            ? self.catalog.filter { !containsRetinoid($0.keyIngredients) }
            : self.catalog
        var recommendations: [SkinCareRoutineRecommendation] = []
        var usedProducts = Set<String>()

        for target in targets {
            guard recommendations.count < preferences.depth.stepCount else { break }
            let matches = catalog.filter { normalized($0.feature) == normalized(target.feature) }
            guard let item = bestItem(
                from: matches,
                target: target,
                preferences: preferences,
                excludingProducts: usedProducts
            ) else { continue }
            usedProducts.insert(normalized(item.product))
            recommendations.append(
                SkinCareRoutineRecommendation(
                    item: item,
                    matchedConcern: target.label,
                    schedule: schedule(for: item)
                )
            )
        }

        if recommendations.count < preferences.depth.stepCount {
            let fallbackTarget = Target(feature: "", label: "Routine support", qualifier: nil)
            let remaining = catalog
                .filter { !usedProducts.contains(normalized($0.product)) }
                .sorted {
                    itemScore($0, target: fallbackTarget, preferences: preferences)
                        > itemScore($1, target: fallbackTarget, preferences: preferences)
                }
            for item in remaining.prefix(preferences.depth.stepCount - recommendations.count) {
                usedProducts.insert(normalized(item.product))
                recommendations.append(
                    SkinCareRoutineRecommendation(
                        item: item,
                        matchedConcern: "Routine support",
                        schedule: schedule(for: item)
                    )
                )
            }
        }

        return BuiltSkinCareRoutine(
            preferences: preferences,
            recommendations: recommendations,
            focusLabels: Array(uniqueStrings(targets.map(\.label)).prefix(3)),
            warnings: warnings(for: recommendations, metrics: reliableMetrics, preferences: preferences),
            tretinoinPlan: preferences.tretinoin == .prescribed ? .standard : nil
        )
    }

    private func routineTargets(
        metrics: [SkinMetric],
        preferences: SkinCareRoutinePreferences
    ) -> [Target] {
        var resolvedTargets: [Target] = []

        if preferences.ingredientFocus == .organicMinimal {
            resolvedTargets.append(Target(feature: "Low-ingredient alternative", label: "Minimal ingredients", qualifier: "Hydration / dullness"))
        }

        for metric in metrics {
            resolvedTargets.append(contentsOf: targets(for: metric.type))
        }

        resolvedTargets.append(Target(feature: "sun_spots", label: "Daily protection", qualifier: nil))
        resolvedTargets.append(Target(feature: "hydration", label: "Hydration", qualifier: nil))

        if preferences.ingredientFocus == .gentle {
            resolvedTargets.append(Target(feature: "Weekly treatment", label: "Barrier recovery", qualifier: "Barrier recovery"))
            resolvedTargets.append(Target(feature: "Low-ingredient alternative", label: "Minimal hydration", qualifier: "Hydration"))
        } else {
            resolvedTargets.append(Target(feature: "Weekly treatment", label: weeklyLabel(for: metrics), qualifier: weeklyQualifier(for: metrics)))
        }

        let fallbacks = [
            Target(feature: "pores", label: "Pore support", qualifier: nil),
            Target(feature: "under_eye", label: "Under-eye support", qualifier: nil),
            Target(feature: "forehead_lines", label: "Fine-line support", qualifier: nil),
            Target(feature: "uneven_pigmentation", label: "Even tone", qualifier: nil),
            Target(feature: "eczema_like_irritation", label: "Barrier support", qualifier: nil),
            Target(feature: "Low-ingredient alternative", label: "Minimal hydration", qualifier: "Hydration")
        ]
        resolvedTargets.append(contentsOf: fallbacks)

        var seen = Set<String>()
        return resolvedTargets.filter { target in
            let key = [normalized(target.feature), normalized(target.qualifier ?? "")].joined(separator: "|")
            return seen.insert(key).inserted
        }
    }

    private func targets(for type: SkinMetricType) -> [Target] {
        switch type {
        case .acne:
            [Target(feature: "blemishes", label: "Blemishes", qualifier: nil)]
        case .darkCircles, .underEye:
            [Target(feature: "under_eye", label: "Under-eye", qualifier: nil)]
        case .redness, .rosaceaLikeRedness:
            [Target(feature: "rosacea_like_redness", label: "Visible redness", qualifier: nil)]
        case .texture:
            [Target(feature: "Weekly treatment", label: "Texture", qualifier: "Texture/pigment")]
        case .crowFeet:
            [Target(feature: "crows_feet", label: "Crow's feet", qualifier: nil)]
        case .foreheadLines:
            [Target(feature: "forehead_lines", label: "Forehead lines", qualifier: nil)]
        case .hydration, .dryness:
            [Target(feature: "hydration", label: "Hydration", qualifier: nil)]
        case .hyperpigmentation:
            [Target(feature: "hyperpigmentation", label: "Hyperpigmentation", qualifier: nil)]
        case .nasolabialFolds:
            [Target(feature: "nasolabial_folds", label: "Nasolabial folds", qualifier: nil)]
        case .sunSpots:
            [Target(feature: "sun_spots", label: "Sun spots", qualifier: nil)]
        case .pigmentation, .unevenPigmentation:
            [Target(feature: "uneven_pigmentation", label: "Uneven pigmentation", qualifier: nil)]
        case .wrinkles:
            [
                Target(feature: "forehead_lines", label: "Fine lines", qualifier: nil),
                Target(feature: "crows_feet", label: "Eye-area lines", qualifier: nil)
            ]
        case .pores:
            [Target(feature: "pores", label: "Visible pores", qualifier: nil)]
        case .oiliness:
            [Target(feature: "oiliness", label: "Oil balance", qualifier: nil)]
        case .eczemaLikeIrritation:
            [Target(feature: "eczema_like_irritation", label: "Barrier support", qualifier: nil)]
        case .milia:
            [Target(feature: "milia", label: "Milia-like texture", qualifier: nil)]
        case .unknown:
            []
        }
    }

    private func bestItem(
        from items: [SkinCareCatalogItem],
        target: Target,
        preferences: SkinCareRoutinePreferences,
        excludingProducts: Set<String>
    ) -> SkinCareCatalogItem? {
        items
            .filter { !excludingProducts.contains(normalized($0.product)) }
            .max {
                itemScore($0, target: target, preferences: preferences)
                    < itemScore($1, target: target, preferences: preferences)
            }
    }

    private func itemScore(
        _ item: SkinCareCatalogItem,
        target: Target,
        preferences: SkinCareRoutinePreferences
    ) -> Int {
        var score = 0
        let tierDistance = abs(priceRank(item.priceTier) - preferences.priceFocus.rank)
        score += max(0, 90 - tierDistance * 30)

        let style = normalized(item.ingredientStyle)
        switch preferences.ingredientFocus {
        case .standard:
            score += style.contains("normal") ? 30 : 14
        case .gentle:
            if style.contains("lowactive") { score += 70 }
            else if style.contains("minimal") { score += 58 }
            else if style == "normal" { score += 28 }
        case .organicMinimal:
            if style.contains("organic") { score += 120 }
            else if style.contains("minimal") { score += 80 }
            else if style.contains("lowactive") { score += 52 }
        }

        if let qualifier = target.qualifier {
            let itemQualifier = normalized(item.scanScore)
            score += itemQualifier.contains(normalized(qualifier)) ? 45 : -12
        }
        return score
    }

    private func priceRank(_ tier: String) -> Int {
        switch normalized(tier) {
        case "cheap": 0
        case "average": 1
        case "high": 2
        default: 1
        }
    }

    private func schedule(for item: SkinCareCatalogItem) -> SkinCareRoutineSchedule {
        if normalized(item.feature) == "weeklytreatment" { return .weekly }
        let slot = normalized(item.routineSlot)
        if slot.contains("am") && slot.contains("pm") { return .morningAndEvening }
        if slot.contains("am") { return .morning }
        return .evening
    }

    private func weeklyQualifier(for metrics: [SkinMetric]) -> String {
        if metrics.contains(where: { [.acne, .oiliness, .pores].contains($0.type) }) {
            return "Oil/pores"
        }
        if metrics.contains(where: { [.eczemaLikeIrritation, .redness, .rosaceaLikeRedness, .dryness].contains($0.type) }) {
            return "Barrier recovery"
        }
        return "Texture/pigment"
    }

    private func weeklyLabel(for metrics: [SkinMetric]) -> String {
        switch weeklyQualifier(for: metrics) {
        case "Oil/pores": "Weekly pore care"
        case "Barrier recovery": "Barrier recovery"
        default: "Weekly texture care"
        }
    }

    private func warnings(
        for recommendations: [SkinCareRoutineRecommendation],
        metrics: [SkinMetric],
        preferences: SkinCareRoutinePreferences
    ) -> [String] {
        var values = ["Patch test new products and add one change at a time."]
        let ingredients = normalized(recommendations.map { $0.item.keyIngredients }.joined(separator: " "))
        let hasRetinoid = ingredients.contains("retinol") || ingredients.contains("retinal")
        let hasExfoliant = ingredients.contains("salicylic") || ingredients.contains("glycolic") || ingredients.contains("bha") || ingredients.contains("aha")
        if hasRetinoid && hasExfoliant {
            values.append("Alternate retinoids and exfoliating acids instead of using them in the same evening.")
        }
        if metrics.contains(where: { [.eczemaLikeIrritation, .rosaceaLikeRedness].contains($0.type) }) {
            values.append("Pause actives if irritation increases and seek professional advice for persistent symptoms.")
        }
        if preferences.tretinoin == .prescribed {
            values.append("Other retinoid products were left out so they don't double up with your tretinoin.")
            if hasExfoliant {
                values.append("Use exfoliating acids on non-tretinoin nights only.")
            }
        }
        if preferences.ingredientFocus == .organicMinimal {
            values.append("Organic or minimal does not automatically mean non-irritating; tolerance still matters.")
        }
        return values
    }

    private func containsRetinoid(_ ingredients: String) -> Bool {
        let value = normalized(ingredients)
        return ["retinol", "retinal", "retinoid", "retinyl", "adapalene", "tretinoin"].contains { value.contains($0) }
    }

    private func normalized(_ value: String) -> String {
        value.unicodeScalars
            .filter(CharacterSet.alphanumerics.contains)
            .map(String.init)
            .joined()
            .lowercased()
    }

    private func uniqueStrings(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert(normalized($0)).inserted }
    }
}
