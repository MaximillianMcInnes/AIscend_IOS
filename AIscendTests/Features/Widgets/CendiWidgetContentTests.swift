//
//  CendiWidgetContentTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct CendiWidgetContentTests {
    private let calendar = Calendar.current

    private func at(hour: Int, minute: Int = 0, daysFromToday: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: daysFromToday, to: calendar.startOfDay(for: .now))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    @Test func nextStepOpensTheStepDirectly() {
        let snapshot = AIscendWidgetSnapshot.preview()
        let content = CendiWidgetContent.make(mode: .nextStep, snapshot: snapshot, now: at(hour: 19))
        #expect(content.headline == "Evening skin care")
        #expect(content.url == WidgetDeepLink.skinCare(evening: true))
        #expect(content.outfit == .skincare)

        var routineStep = snapshot
        routineStep.today?.nextKind = "routine"
        #expect(CendiWidgetContent.make(mode: .nextStep, snapshot: routineStep, now: at(hour: 19)).url == WidgetDeepLink.nextStep)
    }

    @Test func yesterdaysPlanIsShownAsStaleNotAsToday() {
        var snapshot = AIscendWidgetSnapshot.preview()
        snapshot.today?.dateKey = AIscendWidgetDateKey.value(for: at(hour: 12, daysFromToday: -1))
        for mode in [CendiWidgetMode.nextStep, .daily] {
            let content = CendiWidgetContent.make(mode: mode, snapshot: snapshot)
            #expect(content.isStale)
            #expect(content.progress == nil)
            #expect(!content.headline.contains("Evening skin care"))
        }
    }

    @Test func privacyHidesStepNamesAndBedtimes() {
        var snapshot = AIscendWidgetSnapshot.preview()
        snapshot.hidesPersonalDetails = true
        let next = CendiWidgetContent.make(mode: .nextStep, snapshot: snapshot, now: at(hour: 10))
        #expect(next.headline == "Your next step")
        let bedtime = CendiWidgetContent.make(mode: .bedtime, snapshot: snapshot, now: at(hour: 10))
        #expect(bedtime.headline == "Evening plan")
        #expect(!bedtime.detail.contains(":"))
    }

    @Test func bedtimeFlipsToWindDownAndOpensSleep() {
        let snapshot = AIscendWidgetSnapshot.preview() // bed 23:00, wind-down 45 min
        let afternoon = CendiWidgetContent.make(mode: .bedtime, snapshot: snapshot, now: at(hour: 15))
        #expect(afternoon.mood == .happy)
        #expect(afternoon.url == WidgetDeepLink.sleep)
        let winding = CendiWidgetContent.make(mode: .bedtime, snapshot: snapshot, now: at(hour: 22, minute: 30))
        #expect(winding.headline == "Wind-down time")
        #expect(winding.mood == .sleepy)
        #expect(winding.outfit == .sleep)

        var empty = snapshot
        empty.bedtime = nil
        #expect(CendiWidgetContent.make(mode: .bedtime, snapshot: empty).headline == "Set your bedtime")
    }

    @Test func bedtimeAfterMidnightBelongsToTheEvening() {
        let schedule = WidgetBedtimeSnapshot(bedMinutesByWeekday: Array(repeating: 30, count: 7), windDownMinutes: 30)
        let upcoming = schedule.upcoming(after: at(hour: 22))
        #expect(upcoming?.bed == at(hour: 0, minute: 30, daysFromToday: 1))
        #expect(upcoming?.windDown == at(hour: 0, daysFromToday: 1))
    }

    @Test func waterOffersLoggingUntilTheGoalAndIgnoresYesterday() {
        var snapshot = AIscendWidgetSnapshot.preview()
        snapshot.hydrationTotalMl = 900
        let water = CendiWidgetContent.make(mode: .water, snapshot: snapshot)
        #expect(water.offersWaterLog)
        #expect(water.url == WidgetDeepLink.water)

        snapshot.hydrationTotalMl = snapshot.hydrationTargetMl
        #expect(!CendiWidgetContent.make(mode: .water, snapshot: snapshot).offersWaterLog)

        snapshot.hydrationDateKey = AIscendWidgetDateKey.value(for: at(hour: 12, daysFromToday: -1))
        let rolledOver = CendiWidgetContent.make(mode: .water, snapshot: snapshot)
        #expect(rolledOver.progress == 0)
        #expect(rolledOver.detail == "Nothing logged yet today.")
    }

    @Test func dailyCompletionCelebratesOnlyAFullDay() {
        var snapshot = AIscendWidgetSnapshot.preview()
        #expect(CendiWidgetContent.make(mode: .daily, snapshot: snapshot).headline == "4 of 7 done")
        snapshot.today?.doneCount = 7
        snapshot.today?.nextTitle = nil
        let done = CendiWidgetContent.make(mode: .daily, snapshot: snapshot)
        #expect(done.headline == "Day complete")
        #expect(done.mood == .celebrating)
    }
}
