//
//  SubscriptionRenewalReminderTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SubscriptionRenewalReminderTests {
    private let calendar = Calendar.current
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 9))! }

    private func renewal(inDays days: Int, hour: Int = 15) -> Date {
        let day = calendar.date(byAdding: .day, value: days, to: now)!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    @Test func renewalIn30DaysFiresAt10TwoDaysBefore() {
        let fire = SubscriptionRenewalReminder.fireDate(renewalDate: renewal(inDays: 30), willAutoRenew: true, now: now, calendar: calendar)
        let expectedDay = calendar.date(byAdding: .day, value: 28, to: now)!
        #expect(fire == calendar.date(bySettingHour: 10, minute: 0, second: 0, of: expectedDay))
    }

    @Test func renewalInOneDayGetsNoReminder() {
        #expect(SubscriptionRenewalReminder.fireDate(renewalDate: renewal(inDays: 1), willAutoRenew: true, now: now, calendar: calendar) == nil)
    }

    @Test func autoRenewOffGetsNoReminder() {
        #expect(SubscriptionRenewalReminder.fireDate(renewalDate: renewal(inDays: 30), willAutoRenew: false, now: now, calendar: calendar) == nil)
    }

    @Test func missingRenewalDateGetsNoReminder() {
        #expect(SubscriptionRenewalReminder.fireDate(renewalDate: nil, willAutoRenew: true, now: now, calendar: calendar) == nil)
    }

    @Test func weeklyPlanStillGetsItsReminder() {
        // Weekly is the default plan: 7 days out fires on day 5 at 10:00.
        let fire = SubscriptionRenewalReminder.fireDate(renewalDate: renewal(inDays: 7), willAutoRenew: true, now: now, calendar: calendar)
        #expect(fire.map { calendar.dateComponents([.day, .hour], from: $0) } == DateComponents(day: 23, hour: 10))
    }

    @Test func requestUsesStableIdentifierAndOpensSubscription() {
        let request = SubscriptionRenewalReminder.request(renewalDate: renewal(inDays: 30), fireDate: renewal(inDays: 28), calendar: calendar)
        #expect(request.identifier == SubscriptionRenewalReminder.identifier)
        #expect(request.content.userInfo["deep_link"] as? String == "aiscend://subscription")
    }
}
