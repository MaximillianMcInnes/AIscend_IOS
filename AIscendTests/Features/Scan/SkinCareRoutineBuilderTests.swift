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
