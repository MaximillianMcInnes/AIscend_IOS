//
//  PlanWaterSupport.swift
//  AIscend
//
//  Units, serving sizes and schedule-aware pace for the home water card.
//  Amounts are always stored in millilitres by the hydration store; this only
//  changes how they're entered and shown.
//

import Foundation

enum WaterUnit: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case ml
    case oz

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ml: "Millilitres"
        case .oz: "Fluid ounces"
        }
    }

    static let mlPerOunce = 29.5735

    /// Step used when correcting an entry.
    var correctionStepMl: Int {
        switch self {
        case .ml: 50
        case .oz: 30
        }
    }

    static var localeDefault: WaterUnit {
        Locale.current.measurementSystem == .us ? .oz : .ml
    }
}

enum WaterUnitFormatter {
    static func format(ml: Int, unit: WaterUnit) -> String {
        switch unit {
        case .ml:
            if ml >= 1000 {
                let litres = Double(ml) / 1000
                return litres.formatted(.number.precision(.fractionLength(0...2))) + " L"
            }
            return "\(ml) ml"
        case .oz:
            let ounces = Double(ml) / WaterUnit.mlPerOunce
            return ounces.formatted(.number.precision(.fractionLength(0...1))) + " oz"
        }
    }

    static func ml(fromOunces ounces: Double) -> Int {
        Int((ounces * WaterUnit.mlPerOunce).rounded())
    }
}

struct WaterDisplayPreferences: Codable, Equatable, Sendable {
    var unit: WaterUnit
    /// One-tap serving sizes in millilitres.
    var servingsMl: [Int]

    static func defaults(for unit: WaterUnit) -> WaterDisplayPreferences {
        switch unit {
        case .ml: WaterDisplayPreferences(unit: .ml, servingsMl: [250, 330, 500])
        case .oz: WaterDisplayPreferences(unit: .oz, servingsMl: [237, 355, 500])
        }
    }

    var primaryServingMl: Int { servingsMl.first ?? 250 }

    private static let key = "aiscend.dailyPlan.waterDisplay.v1"

    static func load(defaults: UserDefaults = .standard) -> WaterDisplayPreferences {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(WaterDisplayPreferences.self, from: data),
              !decoded.servingsMl.isEmpty
        else { return .defaults(for: .localeDefault) }
        return decoded
    }

    func save(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

/// Expected intake by time of day across the user's own waking hours, so pace
/// prompts follow their schedule rather than a fixed 7am-9pm window.
enum PlanWaterPace {
    static func expectedFraction(at date: Date, wakeMinutes: Int?, bedMinutes: Int?, calendar: Calendar = .current) -> Double {
        guard let wake = wakeMinutes, let bed = bedMinutes else {
            return HydrationPace.expectedFraction(at: date, calendar: calendar)
        }
        let components = calendar.dateComponents([.hour, .minute], from: date)
        var now = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        // Stop expecting intake an hour before bed so the target isn't pushed late.
        var end = bed - 60
        if end <= wake { end += 1440 }
        if now < wake { now += 1440 }
        let span = Double(end - wake)
        guard span > 0 else { return 0 }
        return min(max(Double(now - wake) / span, 0), 1)
    }

    /// Ml behind the user's own pace, or 0. Only meaningful once they've been up two hours.
    static func shortfallMl(loggedMl: Int, goalMl: Int, at date: Date, wakeMinutes: Int?, bedMinutes: Int?, calendar: Calendar = .current) -> Int {
        guard goalMl > 0, loggedMl < goalMl else { return 0 }
        let expected = expectedFraction(at: date, wakeMinutes: wakeMinutes, bedMinutes: bedMinutes, calendar: calendar)
        guard expected >= 0.15 else { return 0 }
        let expectedMl = Int(Double(goalMl) * expected)
        let shortfall = expectedMl - loggedMl
        return shortfall > Int(Double(goalMl) * 0.15) ? shortfall : 0
    }
}
