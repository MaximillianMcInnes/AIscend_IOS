import SwiftUI
import Testing

@testable import AIscend

@Suite("Hydration presentation")
struct HydrationPresentationTests {
    @Test func totalsPreserveTheExpectedOrderAndValues() {
        let metrics = HydrationTotalsPresentation.metrics(for: summary)

        #expect(metrics.map(\.id) == HydrationMetricID.allCases)
        #expect(metrics.first(where: { $0.id == .totalFluid })?.value == "1.5L")
        #expect(metrics.first(where: { $0.id == .hydrationCredit })?.value == "1.2L")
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
