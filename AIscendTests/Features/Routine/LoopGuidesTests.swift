import Foundation
import Testing

@testable import AIscend

@MainActor
struct LoopGuidesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    // 2026-11-02 is a Monday (weekday 2).
    private func schedule(from start: Date) -> WeeklyCheckInSchedule {
        WeeklyCheckInSchedule(weekday: 2, hour: 19, minute: 0, countsFrom: calendar.startOfDay(for: start), pausedAt: nil)
    }

    @Test func checkInWeekStartsOnChosenDayAndAnyPhotoThatWeekCounts() {
        let s = schedule(from: date(2026, 11, 2))
        #expect(s.weekStart(containing: date(2026, 11, 5), calendar: calendar) == calendar.startOfDay(for: date(2026, 11, 2)))
        #expect(s.isDue(photoDays: [], now: date(2026, 11, 5), calendar: calendar))
        #expect(!s.isDue(photoDays: ["2026-11-04"], now: date(2026, 11, 5), calendar: calendar))
        // A photo the Sunday before belongs to the previous week.
        #expect(s.isDue(photoDays: ["2026-11-01"], now: date(2026, 11, 5), calendar: calendar))
    }

    @Test func twoMissedWeeksInARowAndNotBeforeSetUp() {
        let s = schedule(from: date(2026, 11, 2))
        // Weeks of 2 Nov and 9 Nov missed; now in the week of 16 Nov.
        #expect(s.missedWeeksInARow(photoDays: [], now: date(2026, 11, 17), calendar: calendar) == 2)
        #expect(s.missedWeeksInARow(photoDays: ["2026-11-10"], now: date(2026, 11, 17), calendar: calendar) == 0)
        #expect(s.missedWeeksInARow(photoDays: ["2026-11-03"], now: date(2026, 11, 17), calendar: calendar) == 1)
        // Set up mid-week (Wed 4 Nov): that part-week can't count as missed.
        let midWeek = schedule(from: date(2026, 11, 4))
        #expect(midWeek.missedWeeksInARow(photoDays: [], now: date(2026, 11, 17), calendar: calendar) == 1)
    }

    private func product(_ name: String, _ actives: Set<SkinActive>, _ time: MyRoutineTime, spf: Bool = false, daysAgo: Int = 60) -> MyRoutineProduct {
        MyRoutineProduct(name: name, actives: actives, isSunscreen: spf, time: time, addedAt: Date.now.addingTimeInterval(Double(-daysAgo) * 86_400))
    }

    @Test func flagsStackedActivesMissingSPFAndPicksOneChange() {
        let flags = MyRoutineCheck.flags(for: [
            product("Tretinoin", [.prescriptionRetinoid], .evening),
            product("Glycolic toner", [.glycolicOrLacticAcid], .evening)
        ])
        let ids = Set(flags.map(\.id))
        #expect(ids.contains("stack-evening"))
        #expect(ids.contains("no-spf"))
        #expect(flags.first?.level == .clash)
        #expect(MyRoutineCheck.changeFirst(flags) == flags[0].change)
    }

    @Test func cleanRoutineHasNoFlags() {
        let flags = MyRoutineCheck.flags(for: [
            product("SPF 50", [], .morning, spf: true),
            product("Adapalene", [.prescriptionRetinoid], .evening),
            product("Niacinamide serum", [.niacinamide], .morning)
        ])
        #expect(flags.isEmpty)
        #expect(MyRoutineCheck.changeFirst(flags).hasPrefix("Nothing clashes"))
    }

    @Test func newActivesWithinTwoWeeksAskForOneAtATime() {
        let flags = MyRoutineCheck.flags(for: [
            product("SPF", [], .morning, spf: true),
            product("Azelaic", [.azelaicAcid], .evening, daysAgo: 10),
            product("Niacinamide", [.niacinamide], .morning, daysAgo: 2)
        ])
        #expect(flags.map(\.id) == ["one-at-a-time"])
        #expect(flags[0].change.contains("Niacinamide"))
    }

    @Test func pastedPlanUsesHeadingsAndKeywords() {
        let plan = """
        Morning:
        1. Gentle cleanser
        - Vitamin C serum
        - SPF 50 sunscreen
        Night routine
        • Tretinoin 0.025%
        • Moisturiser
        Drink water and sleep well
        """
        let products = MyRoutineCheck.importPlan(plan)
        #expect(products.map(\.name) == ["Gentle cleanser", "Vitamin C serum", "SPF 50 sunscreen", "Tretinoin 0.025%", "Moisturiser"])
        #expect(products[1].actives == [.vitaminC] && products[1].time == .morning)
        #expect(products[2].isSunscreen)
        #expect(products[3].actives == [.prescriptionRetinoid] && products[3].time == .evening)
    }

    private func contractRecord(savedAt: Date) throws -> PersistedScanRecord {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(ScanGlowupContractTests.contractResponse.utf8))
        return PersistedScanRecord(payload: payload, meta: ScanResultMeta(scanId: "scan-\(savedAt.timeIntervalSince1970)"), savedAt: savedAt)
    }

    @Test func barberCardUsesHairAndFramingFindingsOnly() throws {
        let payload = try contractRecord(savedAt: .now).payload
        let lines = BarberCard.lines(from: payload)
        let haircutTexts = Set(ScanGlowupFindings.findings(in: payload)
            .filter { $0.section == .haircut }
            .flatMap { [$0.note, $0.daily?.howTo, $0.weekly?.howTo].compactMap { $0 } })
        #expect(!lines.isEmpty)
        #expect(lines.allSatisfy(haircutTexts.contains))
        #expect(Set(lines).count == lines.count)
    }

    @Test func steadinessComparesTheTwoLatestScansOnVisibleScores() throws {
        let older = try contractRecord(savedAt: date(2026, 11, 1))
        let newer = try contractRecord(savedAt: date(2026, 11, 2))
        let free = try #require(ScanSteadiness.make(scans: [newer, older], isPremium: false, calendar: calendar))
        #expect(free.daysApart == 1 && free.isSameSession)
        #expect(free.rows.allSatisfy { $0.change == 0 })
        #expect(!free.rows.contains { $0.label == "Skin" })
        let premium = try #require(ScanSteadiness.make(scans: [older, newer], isPremium: true, calendar: calendar))
        #expect(premium.rows.count >= free.rows.count)
        #expect(ScanSteadiness.make(scans: [older], isPremium: true) == nil)
    }
}
