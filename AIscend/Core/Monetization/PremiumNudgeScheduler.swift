//
//  PremiumNudgeScheduler.swift
//  AIscend
//
//  Occasional Premium pop-ups for free users: at most twice a day, a few hours apart,
//  never in the first session and never on top of another screen. Each nudge leads
//  with a different feature so it does not feel like the same ad on repeat.
//

import Foundation

@MainActor
enum PremiumNudgeScheduler {
    static let maxPerDay = 2
    static let minimumGap: TimeInterval = 4 * 60 * 60
    /// How long the user has to be settled in the app before a nudge appears.
    static let settleDelay: Duration = .seconds(14)

    private static let dayKey = "aiscend.premiumNudge.day"
    private static let countKey = "aiscend.premiumNudge.count"
    private static let lastShownKey = "aiscend.premiumNudge.lastShown"
    private static let rotationKey = "aiscend.premiumNudge.rotation"
    private static let firstSeenKey = "aiscend.premiumNudge.firstSeen"

    /// Rotated in order, one per nudge.
    private static let featureRotation: [AIScendPremiumFeature] = [
        .scanTransformation,
        .fullRoutine,
        .chatQuota,
        .glowUpProgress,
        .personalisedSkinRoutine,
        .styleAnalysis
    ]

    static func shouldShow(now: Date = .now, defaults: UserDefaults = .standard) -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--uitest") }) else { return false }

        // Give brand-new users their first hours without interruptions.
        if let firstSeen = defaults.object(forKey: firstSeenKey) as? Date {
            guard now.timeIntervalSince(firstSeen) > 3 * 60 * 60 else { return false }
        } else {
            defaults.set(now, forKey: firstSeenKey)
            return false
        }

        if let last = defaults.object(forKey: lastShownKey) as? Date,
           now.timeIntervalSince(last) < minimumGap {
            return false
        }
        return shownToday(now: now, defaults: defaults) < maxPerDay
    }

    /// Records the nudge and returns the feature it should lead with.
    static func recordShown(now: Date = .now, defaults: UserDefaults = .standard) -> AIScendPremiumFeature {
        let today = dayString(now)
        let count = shownToday(now: now, defaults: defaults)
        defaults.set(today, forKey: dayKey)
        defaults.set(count + 1, forKey: countKey)
        defaults.set(now, forKey: lastShownKey)

        let rotation = defaults.integer(forKey: rotationKey)
        defaults.set(rotation + 1, forKey: rotationKey)
        return featureRotation[rotation % featureRotation.count]
    }

    private static func shownToday(now: Date, defaults: UserDefaults) -> Int {
        defaults.string(forKey: dayKey) == dayString(now) ? defaults.integer(forKey: countKey) : 0
    }

    private static func dayString(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }
}
