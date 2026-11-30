import Foundation
import Testing
@testable import AIscend

struct SkinCareRoutineBuilderTests {
    @Test func generatorHonoursStepCountAndPriceFocus() {
        let catalog = [
            Self.item(feature: "blemishes", tier: "Cheap", product: "Cheap blemish"),
            Self.item(feature: "blemishes", tier: "Average", product: "Average blemish"),
            Self.item(feature: "pores", tier: "Cheap", product: "Cheap pores"),
            Self.item(feature: "pores", tier: "Average", product: "Average pores"),
            Self.item(feature: "sun_spots", tier: "Cheap", product: "Cheap SPF", slot: "AM"),
            Self.item(feature: "sun_spots", tier: "Average", product: "Average SPF", slot: "AM"),
            Self.item(feature: "hydration", tier: "Cheap", product: "Cheap hydration", slot: "AM/PM", style: "Low-active/simple"),
            Self.item(feature: "hydration", tier: "Average", product: "Average hydration", slot: "AM/PM", style: "Normal"),
            Self.item(feature: "Weekly treatment", score: "Oil/pores", tier: "Cheap", product: "Cheap weekly"),
            Self.item(feature: "Weekly treatment", score: "Oil/pores", tier: "Average", product: "Average weekly")
        ]
        let metrics = [
            SkinMetric(type: .acne, rawSeverityScore: 7, severity: .severe),
            SkinMetric(type: .pores, rawSeverityScore: 5, severity: .moderate)
        ]
        let preferences = SkinCareRoutinePreferences(
            depth: .balanced,
            priceFocus: .balanced,
            ingredientFocus: .standard
        )

        let result = SkinCareRoutineGenerator(catalog: catalog).build(
            metrics: metrics,
            preferences: preferences
        )

        #expect(result.recommendations.count == 5)
        #expect(result.recommendations.allSatisfy { $0.item.priceTier == "Average" })
        #expect(result.recommendations.contains { $0.schedule == SkinCareRoutineSchedule.morning })
        #expect(result.recommendations.contains { $0.schedule == SkinCareRoutineSchedule.weekly })
    }

    @Test func organicPreferencePrioritisesOrganicMinimalOption() {
        let catalog = [
            Self.item(
                feature: "Low-ingredient alternative",
                score: "Hydration / dullness",
                tier: "Average",
                product: "Organic oil",
                style: "Organic/minimal ingredient"
            ),
            Self.item(feature: "blemishes", tier: "Average", product: "Active serum"),
            Self.item(feature: "sun_spots", tier: "Average", product: "SPF", slot: "AM"),
            Self.item(feature: "hydration", tier: "Average", product: "Moisturiser", slot: "AM/PM", style: "Normal")
        ]
        let preferences = SkinCareRoutinePreferences(
            depth: .essential,
            priceFocus: .balanced,
            ingredientFocus: .organicMinimal
        )

        let result = SkinCareRoutineGenerator(catalog: catalog).build(
            metrics: [SkinMetric(type: .acne, rawSeverityScore: 6, severity: .moderate)],
            preferences: preferences
        )

        #expect(result.recommendations.count == 3)
        #expect(result.recommendations.first?.item.product == "Organic oil")
        #expect(result.warnings.contains { $0.contains("Organic") })
    }

    @Test func bundledCatalogDecoderRejectsEmptyCatalog() {
        let repository = BundledSkinCareCatalog(dataProvider: { Data("[]".utf8) })
        #expect(throws: SkinCareCatalogError.self) {
            try repository.load()
        }
    }

    @Test func builtRoutineBecomesTrackableMorningEveningAndWeeklyTasks() {
        let preferences = SkinCareRoutinePreferences(
            depth: .balanced,
            priceFocus: .balanced,
            ingredientFocus: .standard
        )
        let routine = BuiltSkinCareRoutine(
            preferences: preferences,
            recommendations: [
                SkinCareRoutineRecommendation(
                    item: Self.item(feature: "hydration", tier: "Average", product: "Daily moisturiser", slot: "AM/PM"),
                    matchedConcern: "Hydration",
                    schedule: .morningAndEvening
                ),
                SkinCareRoutineRecommendation(
                    item: Self.item(feature: "sun_spots", tier: "Average", product: "Daily SPF", slot: "AM"),
                    matchedConcern: "Sun protection",
                    schedule: .morning
                ),
                SkinCareRoutineRecommendation(
                    item: Self.item(feature: "Weekly treatment", tier: "Average", product: "Weekly mask"),
                    matchedConcern: "Texture",
                    schedule: .weekly
                )
            ],
            focusLabels: ["Hydration", "Texture"],
            warnings: []
        )

        let tasks = BuiltSkinCareRoutineTaskAdapter.tasks(
            from: routine,
            scanID: "skin-scan-1",
            userID: "user-a"
        )

        #expect(tasks.count == 4)
        #expect(tasks.filter { $0.frequency == .am }.count == 2)
        #expect(tasks.filter { $0.frequency == .pm }.count == 1)
        #expect(tasks.filter { $0.frequency == .weekly }.count == 1)
        #expect(tasks.allSatisfy { $0.scanId == "skin-scan-1" && $0.userId == "user-a" })
        #expect(tasks.allSatisfy { $0.linkedFeature == "skin.skincare_routine" })
    }

    @Test func prescribedTretinoinDropsOtherRetinoidsAndAddsEveningTask() {
        let catalog = [
            Self.item(feature: "forehead_lines", tier: "Average", product: "Retinol serum"),
            Self.item(feature: "forehead_lines", tier: "Average", product: "Peptide serum"),
            Self.item(feature: "sun_spots", tier: "Average", product: "Daily SPF", slot: "AM"),
            Self.item(feature: "hydration", tier: "Average", product: "Moisturiser", slot: "AM/PM")
        ]
        let preferences = SkinCareRoutinePreferences(
            depth: .essential,
            priceFocus: .balanced,
            ingredientFocus: .standard,
            tretinoin: .prescribed
        )

        let routine = SkinCareRoutineGenerator(catalog: catalog).build(
            metrics: [SkinMetric(type: .foreheadLines, rawSeverityScore: 6, severity: .moderate)],
            preferences: preferences
        )
        let tasks = BuiltSkinCareRoutineTaskAdapter.tasks(from: routine, scanID: nil, userID: "user-a")

        #expect(routine.tretinoinPlan != nil)
        #expect(!routine.recommendations.contains { $0.item.product == "Retinol serum" })
        #expect(tasks.contains { $0.id == "skin_builder_pm_tretinoin" && $0.frequency == .pm })
    }

    @Test func tretinoinPlanIsOmittedByDefault() {
        let preferences = SkinCareRoutinePreferences(depth: .essential, priceFocus: .balanced, ingredientFocus: .standard)
        let routine = SkinCareRoutineGenerator(
            catalog: [Self.item(feature: "hydration", tier: "Average", product: "Moisturiser", slot: "AM/PM")]
        ).build(metrics: [], preferences: preferences)

        #expect(routine.tretinoinPlan == nil)
    }

    // MARK: Guide routines

    private static func guideRoutine(
        _ template: SkinCareRoutineTemplate,
        metrics: [SkinMetric] = [],
        tretinoin: SkinCareTretinoinStatus = .notUsing
    ) -> BuiltSkinCareRoutine {
        SkinCareGuideRoutineBuilder(
            preferences: SkinCareRoutinePreferences(
                depth: .balanced,
                priceFocus: .balanced,
                ingredientFocus: .standard,
                tretinoin: tretinoin,
                template: template
            )
        ).build(metrics: metrics)
    }

    private static func kinds(_ routine: BuiltSkinCareRoutine, _ time: SkinCareGuideStep.Time) -> [SkinCareStepKind] {
        routine.guideSteps.filter { $0.time == time }.map(\.kind)
    }

    @Test func basicRoutineIsSkinHealthFirstInGuideOrder() {
        let routine = Self.guideRoutine(.basic)
        #expect(Self.kinds(routine, .morning) == [.cleanse, .moisturiser, .sunscreen])
        #expect(Self.kinds(routine, .evening) == [.firstCleanse, .cleanse, .moisturiser])
    }

    @Test func extrasFollowSkinSignalsAndLayerThinToThick() {
        let routine = Self.guideRoutine(.withExtras, metrics: [
            SkinMetric(type: .acne, rawSeverityScore: 7, severity: .severe),
            SkinMetric(type: .hyperpigmentation, rawSeverityScore: 5, severity: .moderate)
        ])
        #expect(Self.kinds(routine, .morning) == [.cleanse, .vitaminC, .moisturiser, .sunscreen])
        #expect(Self.kinds(routine, .evening) == [.firstCleanse, .cleanse, .exfoliantBHA, .moisturiser])
        // Breakout-prone skin gets micellar water instead of an oil first cleanse.
        #expect(routine.guideSteps.first { $0.kind == .firstCleanse }?.product.contains("micellar") == true)
    }

    @Test func rednessKeepsItGentleWithoutAcids() {
        let metrics = [
            SkinMetric(type: .redness, rawSeverityScore: 7, severity: .severe),
            SkinMetric(type: .acne, rawSeverityScore: 5, severity: .moderate)
        ]
        let signals = SkinCareGuideRoutineBuilder.signals(from: metrics)
        #expect(SkinCareGuideRoutineBuilder.recommendedTemplate(for: signals) == .basic)
        let extras = SkinCareGuideRoutineBuilder.extras(for: signals)
        #expect(!extras.contains(.exfoliantAHA) && !extras.contains(.exfoliantBHA))
        #expect(extras.contains(.niacinamide))
        #expect(extras.count <= 2)
    }

    @Test func retinoidStarterKeepsAcidsOffRetinoidNights() {
        let routine = Self.guideRoutine(.retinoidStarter, metrics: [
            SkinMetric(type: .wrinkles, rawSeverityScore: 6, severity: .moderate)
        ])
        #expect(Self.kinds(routine, .evening) == [.firstCleanse, .cleanse, .retinoid, .moisturiser])
        #expect(Self.kinds(routine, .morning).last == .sunscreen)
        #expect(routine.rules.contains { $0.id == "retinoid_alone" })
        #expect(routine.rules.contains { $0.id == "prescription_retinoids" })
        #expect(routine.tretinoinPlan == nil)
    }

    @Test func prescribedTretinoinReplacesTheRetinolProduct() {
        let routine = Self.guideRoutine(.retinoidStarter, tretinoin: .prescribed)
        #expect(routine.guideSteps.first { $0.kind == .retinoid }?.product == "Your prescribed tretinoin")
        #expect(routine.tretinoinPlan != nil)
        // Tretinoin is ignored outside the retinoid template.
        #expect(Self.guideRoutine(.basic, tretinoin: .prescribed).tretinoinPlan == nil)
    }

    @Test func everyStepAndRuleLinksAReputableSource() {
        for template in SkinCareRoutineTemplate.allCases {
            let routine = Self.guideRoutine(template, metrics: [
                SkinMetric(type: .acne, rawSeverityScore: 6, severity: .moderate),
                SkinMetric(type: .texture, rawSeverityScore: 5, severity: .moderate)
            ])
            let sources = routine.guideSteps.flatMap(\.sources) + routine.rules.flatMap(\.sources)
            #expect(routine.guideSteps.allSatisfy { !$0.sources.isEmpty })
            #expect(routine.rules.allSatisfy { !$0.sources.isEmpty })
            #expect(sources.allSatisfy { $0.url.hasPrefix("https://") && URL(string: $0.url) != nil })
        }
    }

    @Test func guideRoutineSavesAsOrderedMorningAndEveningTasks() {
        let routine = Self.guideRoutine(.withExtras, metrics: [SkinMetric(type: .acne, rawSeverityScore: 7, severity: .severe)])
        #expect(Set(routine.recommendations.map(\.id)).count == routine.recommendations.count)
        let tasks = BuiltSkinCareRoutineTaskAdapter.tasks(from: routine, scanID: nil, userID: "user-a")
        #expect(tasks.filter { $0.frequency == .am }.count == Self.kinds(routine, .morning).count)
        #expect(tasks.filter { $0.frequency == .pm }.count == Self.kinds(routine, .evening).count)
        #expect(tasks.filter { $0.frequency == .am }.sorted { $0.id < $1.id }.last?.title == routine.guideSteps.last { $0.time == .morning }?.product)
    }

    private static func item(
        feature: String,
        score: String = "5",
        tier: String,
        product: String,
        slot: String = "PM",
        style: String = "Normal active"
    ) -> SkinCareCatalogItem {
        SkinCareCatalogItem(
            feature: feature,
            scanScore: score,
            priceTier: tier,
            product: product,
            keyIngredients: product,
            indicativePrice: "€20",
            routineSlot: slot,
            frequency: "Daily",
            ingredientStyle: style,
            notes: ""
        )
    }
}
