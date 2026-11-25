import SwiftUI
import Testing

@testable import AIscend

@Suite("Hydration presentation")
struct HydrationPresentationTests {
    @Test func waterAmountsShowTheValueTheyAdd() {
        // A 250 ml glass must never read as "0.2 L"; a 3,220 ml target reads the same everywhere.
        #expect(WaterUnitFormatter.format(ml: 250, unit: .ml) == "250 ml")
        #expect(WaterUnitFormatter.format(ml: 3_220, unit: .ml) == 3.22.formatted(.number.precision(.fractionLength(0...2))) + " L")
        #expect(WaterUnitFormatter.format(ml: 3_200, unit: .ml) == 3.2.formatted(.number.precision(.fractionLength(0...2))) + " L")
        #expect(WaterUnitFormatter.format(ml: 237, unit: .oz).hasSuffix(" oz"))
    }

    @Test func editedBottleSizesDriveTheQuickAdd() {
        #expect(WaterDisplayPreferences(unit: .ml, servingsMl: [500, 330]).primaryServingMl == 500)
        #expect(WaterDisplayPreferences.defaults(for: .ml).primaryServingMl == 250)
    }

    @Test func totalsPreserveTheExpectedOrderAndValues() {
        let metrics = HydrationTotalsPresentation.metrics(for: summary)

        #expect(metrics.map(\.id) == HydrationMetricID.allCases)
        #expect(metrics.first(where: { $0.id == .totalFluid })?.value == HydrationTrackingEngine.formatWater(summary.totalFluidMl))
        #expect(metrics.first(where: { $0.id == .hydrationCredit })?.value == HydrationTrackingEngine.formatWater(summary.hydrationCreditMl))
        #expect(metrics.first(where: { $0.id == .sugar })?.value == "12.5g")
    }

    @Test func progressIsAlwaysClampedToAVisibleRange() {
        #expect(HydrationTotalsPresentation.clampedProgress(-10, target: 100) == 0)
        #expect(HydrationTotalsPresentation.clampedProgress(50, target: 100) == 0.5)
        #expect(HydrationTotalsPresentation.clampedProgress(150, target: 100) == 1)
        #expect(HydrationTotalsPresentation.clampedProgress(50, target: 0) == 0)
    }

    @Test func accessibilityTextUsesSingleColumnMetrics() {
        #expect(!HydrationTotalsPresentation.usesSingleColumn(dynamicTypeSize: .large))
        #expect(HydrationTotalsPresentation.usesSingleColumn(dynamicTypeSize: .accessibility1))
        #expect(HydrationTotalsPresentation.usesSingleColumn(dynamicTypeSize: .accessibility5))
        #expect(
            HydrationTotalsPresentation.usesSingleColumn(
                availableWidth: HydrationTotalsPresentation.minimumTwoColumnWidth - 1,
                dynamicTypeSize: .large
            )
        )
        #expect(
            !HydrationTotalsPresentation.usesSingleColumn(
                availableWidth: HydrationTotalsPresentation.minimumTwoColumnWidth,
                dynamicTypeSize: .large
            )
        )
    }

    private var summary: HydrationDaySummary {
        HydrationDaySummary(
            id: "2026-09-16",
            date: Date(timeIntervalSince1970: 0),
            targetHydrationMl: 2_800,
            totalFluidMl: 1_500,
            hydrationCreditMl: 1_200,
            waterOnlyMl: 1_000,
            sodiumMg: 500,
            potassiumMg: 800,
            magnesiumMg: 120,
            caffeineMg: 90,
            calories: 330,
            sugarG: 12.5,
            dailyGoalProgress: 1_200.0 / 2_800.0,
            electrolyteBalanceStatus: .moderate,
            recentDrinks: [],
            logs: [],
            smartSuggestionText: "Keep going."
        )
    }
}
