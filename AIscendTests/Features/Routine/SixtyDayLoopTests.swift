import Foundation
import Testing

@testable import AIscend

@MainActor
struct SixtyDayLoopTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test func dayNumberStaysCompleteUntilANewPlanStarts() {
        let anchor = date(2026, 1, 1)

        let day1 = SixtyDayLoop(anchor: anchor, today: anchor, lastScanDate: nil, calendar: utcCalendar)
        let day30 = SixtyDayLoop(anchor: anchor, today: date(2026, 1, 30), lastScanDate: nil, calendar: utcCalendar)
        let day60 = SixtyDayLoop(anchor: anchor, today: date(2026, 3, 1), lastScanDate: nil, calendar: utcCalendar)
        let afterPlan = SixtyDayLoop(anchor: anchor, today: date(2026, 3, 12), lastScanDate: nil, calendar: utcCalendar)

        #expect(day1.day == 1)
        #expect(day1.cycle == 0)
        #expect(day30.day == 30)
        #expect(day60.day == 60)
        #expect(afterPlan.day == 60)
        #expect(afterPlan.cycle == 0)
        #expect(afterPlan.isPastEnd)
    }

    @Test func rescanCountdownDescribesDayOneAndDayTwentyNine() {
        let anchor = date(2026, 1, 1)
        let day1 = SixtyDayLoop(anchor: anchor, today: anchor, lastScanDate: nil, calendar: utcCalendar)
        let day29 = SixtyDayLoop(anchor: anchor, today: date(2026, 1, 29), lastScanDate: nil, calendar: utcCalendar)

        #expect(day1.daysUntilRescan == 29)
        #expect(day1.rescanChipText == "Re-scan in 29 days")
        #expect(day29.daysUntilRescan == 1)
        #expect(day29.rescanChipText == "Re-scan tomorrow")
    }

    @Test func rescanDueTracksEachCheckpointScan() {
        let anchor = date(2026, 1, 1)
        let beforeDay30 = date(2026, 1, 29)
        let day30 = date(2026, 1, 30)

        #expect(SixtyDayLoop(anchor: anchor, today: day30, lastScanDate: beforeDay30, calendar: utcCalendar).isRescanDue)
        #expect(!SixtyDayLoop(anchor: anchor, today: day30, lastScanDate: day30, calendar: utcCalendar).isRescanDue)
        #expect(SixtyDayLoop(anchor: anchor, today: date(2026, 2, 4), lastScanDate: nil, calendar: utcCalendar).isRescanDue)
        #expect(SixtyDayLoop(anchor: anchor, today: date(2026, 3, 1), lastScanDate: day30, calendar: utcCalendar).isRescanDue)
        #expect(SixtyDayLoop(anchor: anchor, today: date(2026, 3, 12), lastScanDate: day30, calendar: utcCalendar).isRescanDue)
    }

    @Test func progressPhotosAreWeeklyAndAtCheckpointsButNeverBacklogAfterThePlan() {
        let anchor = date(2026, 1, 1)

        #expect(SixtyDayLoop(anchor: anchor, today: anchor, lastScanDate: nil, calendar: utcCalendar).isProgressPhotoDue)
        #expect(!SixtyDayLoop(anchor: anchor, today: date(2026, 1, 2), lastScanDate: nil, calendar: utcCalendar).isProgressPhotoDue)
        #expect(SixtyDayLoop(anchor: anchor, today: date(2026, 1, 8), lastScanDate: nil, calendar: utcCalendar).isProgressPhotoDue)
        #expect(SixtyDayLoop(anchor: anchor, today: date(2026, 1, 30), lastScanDate: nil, calendar: utcCalendar).isProgressPhotoDue)
        #expect(!SixtyDayLoop(anchor: anchor, today: date(2026, 3, 12), lastScanDate: nil, calendar: utcCalendar).isProgressPhotoDue)
    }

    @Test func checkpointKeyIncludesCycleAndReachedDay() {
        let loop = SixtyDayLoop(
            anchor: date(2026, 1, 1),
            today: date(2026, 1, 30),
            lastScanDate: nil,
            calendar: utcCalendar
        )

        #expect(loop.checkpointKey == "c0-d30")
    }

    @Test func missedDayMapsYesterdayStatusAndIgnoresDayOne() {
        #expect(LoopMissedDay(yesterday: .protected, day: 2) == .freezeUsed)
        #expect(LoopMissedDay(yesterday: .missed, day: 2) == .missed)
        #expect(LoopMissedDay(yesterday: .completed, day: 2) == .none)
        #expect(LoopMissedDay(yesterday: .missed, day: 1) == .none)
    }

    @Test func onlyMissedDaysUseShortPath() {
        #expect(!LoopMissedDay.none.usesShortPath)
        #expect(LoopMissedDay.freezeUsed.usesShortPath)
        #expect(LoopMissedDay.missed.usesShortPath)
    }

    @Test func focusAreasPadAndDedupeToThree() {
        #expect(LoopFocusPlan.areas(from: []) == [.skin, .jawline, .eyes])
        #expect(LoopFocusPlan.areas(from: [.eyes, .eyes, .skin]) == [.eyes, .skin, .jawline])
    }

    @Test func focusGroupsAssignItemsAndLockFreeAreas() {
        let item = step("cleanse", section: .skinCare)
        let goals: [AnalysisGoal] = [.skin, .jawline, .eyes]
        let freeGroups = LoopFocusPlan.groups(items: [item], goals: goals, isPremium: false)
        let premiumGroups = LoopFocusPlan.groups(items: [item], goals: goals, isPremium: true)

        #expect(freeGroups.first(where: { $0.area == .skin })?.items == [item])
        #expect(freeGroups.filter { !$0.isLocked }.count == 1)
        #expect(premiumGroups.count == 3)
        #expect(premiumGroups.allSatisfy { !$0.isLocked })
    }

    @Test func unlockedItemsExcludeLockedGroups() {
        let skin = step("skin", section: .skinCare)
        let movement = step("movement", section: .movement)
        let groups = LoopFocusPlan.groups(
            items: [skin, movement],
            goals: [.skin, .jawline, .eyes],
            isPremium: false
        )

        #expect(LoopFocusPlan.unlockedItems(groups) == [skin])
    }

    @Test func startDateUsesRecentScanOtherwiseToday() {
        let now = date(2026, 3, 2)
        let recentScan = date(2026, 1, 2)
        let oldScan = date(2026, 1, 1)

        #expect(SixtyDayLoopStore.startDate(latestScanDate: recentScan, now: now, calendar: utcCalendar) == recentScan)
        #expect(SixtyDayLoopStore.startDate(latestScanDate: oldScan, now: now, calendar: utcCalendar) == now)
    }

    @Test func claimedAnchorPersistsForSameUser() {
        let defaults = cleanDefaults()
        let scan = date(2026, 4, 10)
        let now = date(2026, 4, 20)
        let firstStore = SixtyDayLoopStore(defaults: defaults)
        firstStore.applyAuthenticatedUserID("user-1")
        firstStore.claimAnchorIfNeeded(latestScanDate: scan, now: now, calendar: utcCalendar)

        let secondStore = SixtyDayLoopStore(defaults: defaults)
        secondStore.applyAuthenticatedUserID("user-1")

        #expect(firstStore.anchor == scan)
        #expect(secondStore.anchor == scan)
    }

    @Test func answerRoundTripsThroughDefaults() {
        let defaults = cleanDefaults()
        let firstStore = SixtyDayLoopStore(defaults: defaults)
        firstStore.applyAuthenticatedUserID("user-2")
        firstStore.setAnswer(.aLittle, area: .skin, checkpointKey: "c0-d30")

        let secondStore = SixtyDayLoopStore(defaults: defaults)
        secondStore.applyAuthenticatedUserID("user-2")

        #expect(secondStore.answers(for: "c0-d30")[AnalysisGoal.skin.rawValue] == .aLittle)
    }

    private func step(
        _ id: String,
        section: TodayPlanSection,
        period: TodayPlanPeriod = .morning,
        seconds: Int = 60,
        status: TodayStepStatus = .open
    ) -> TodayStep {
        TodayStep(
            id: id,
            kind: .routine,
            sourceID: id,
            title: id,
            summary: "",
            instructions: [],
            why: TodayPlanWhy(basis: .general, text: "General."),
            period: period,
            order: 0,
            estimatedSeconds: seconds,
            timerSeconds: nil,
            status: status,
            analyticsCategory: "test",
            section: section
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func cleanDefaults() -> UserDefaults {
        let suite = "SixtyDayLoopTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}
