//
//  StreakModels.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation

enum StreakDayStatus: String, Codable, Hashable, Sendable {
    case completed
    case protected
    case missed
    case pending
    case future
}

struct StreakFreezeUsage: Codable, Hashable, Identifiable, Sendable {
    let protectedDate: String
    let usedAt: Date
    let streakPreserved: Int

    var id: String { protectedDate }
}

enum WeeklyStreakRewardTier: Int, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case small = 3
    case medium = 5
    case full = 7

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .small:
            "3-day spark"
        case .medium:
            "5-day momentum"
        case .full:
            "Perfect week"
        }
    }

    var shortTitle: String {
        switch self {
        case .small:
            "Small"
        case .medium:
            "Medium"
        case .full:
            "Full"
        }
    }

    var detail: String {
        switch self {
        case .small:
            "Three routine days logged this week."
        case .medium:
            "Five routine days stacked this week."
        case .full:
            "Seven routine days completed. Adds one freeze."
        }
    }

    var symbol: String {
        switch self {
        case .small:
            "sparkle"
        case .medium:
            "bolt.fill"
        case .full:
            "shield.lefthalf.filled"
        }
    }

    var freezeGrant: Int {
        self == .full ? 1 : 0
    }
}

struct WeeklyStreakRewardClaim: Codable, Hashable, Identifiable, Sendable {
    let weekStart: String
    let tier: WeeklyStreakRewardTier
    let claimedAt: Date

    var id: String {
        Self.id(weekStart: weekStart, tier: tier)
    }

    static func id(weekStart: String, tier: WeeklyStreakRewardTier) -> String {
        "\(weekStart)-\(tier.rawValue)"
    }
}

enum WeeklyRewardClaimState: Hashable, Sendable {
    case locked
    case available
    case claimed
}

struct WeeklyStreakRewardStatus: Identifiable, Hashable, Sendable {
    let tier: WeeklyStreakRewardTier
    let state: WeeklyRewardClaimState

    var id: Int { tier.id }
}

struct WeeklyCompletionProgress: Hashable, Sendable {
    let weekStart: String
    let weekEnd: String
    let completedDays: Int
    let days: [StreakDayModel]
    let rewards: [WeeklyStreakRewardStatus]

    var totalDays: Int { days.count }

    var progress: Double {
        guard totalDays > 0 else { return 0 }
        return min(max(Double(completedDays) / Double(totalDays), 0), 1)
    }

    var availableRewards: [WeeklyStreakRewardStatus] {
        rewards.filter { $0.state == .available }
    }

    var claimableReward: WeeklyStreakRewardStatus? {
        availableRewards.max { $0.tier.rawValue < $1.tier.rawValue }
    }
}

struct WeeklyRewardClaimOutcome: Identifiable, Sendable {
    let claim: WeeklyStreakRewardClaim
    let grantedFreezes: Int
    let snapshot: StreakSnapshot

    var id: String { claim.id }
}

struct StreakState: Codable, Hashable, Sendable {
    var streak: Int
    var lastDate: String?
    var longest: Int
    var freezes: Int
    var freezeUsageHistory: [StreakFreezeUsage]
    var weeklyRewardsClaimed: [WeeklyStreakRewardClaim]

    static let `default` = StreakState(
        streak: 0,
        lastDate: nil,
        longest: 0,
        freezes: 2,
        freezeUsageHistory: [],
        weeklyRewardsClaimed: []
    )

    init(
        streak: Int,
        lastDate: String?,
        longest: Int,
        freezes: Int,
        freezeUsageHistory: [StreakFreezeUsage] = [],
        weeklyRewardsClaimed: [WeeklyStreakRewardClaim] = []
    ) {
        self.streak = streak
        self.lastDate = lastDate
        self.longest = longest
        self.freezes = freezes
        self.freezeUsageHistory = freezeUsageHistory
        self.weeklyRewardsClaimed = weeklyRewardsClaimed
    }

    private enum CodingKeys: String, CodingKey {
        case streak
        case lastDate
        case longest
        case freezes
        case freezeUsageHistory
        case weeklyRewardsClaimed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        streak = try container.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        lastDate = try container.decodeIfPresent(String.self, forKey: .lastDate)
        longest = try container.decodeIfPresent(Int.self, forKey: .longest) ?? max(streak, 0)
        freezes = try container.decodeIfPresent(Int.self, forKey: .freezes) ?? Self.default.freezes
        freezeUsageHistory = try container.decodeIfPresent([StreakFreezeUsage].self, forKey: .freezeUsageHistory) ?? []
        weeklyRewardsClaimed = try container.decodeIfPresent([WeeklyStreakRewardClaim].self, forKey: .weeklyRewardsClaimed) ?? []
    }
}

struct StreakDayModel: Identifiable, Hashable, Sendable {
    let id: String
    let date: Date
    let weekdayLabel: String
    let dayNumber: String
    let status: StreakDayStatus
}

enum StreakMilestone: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case three = 3
    case seven = 7
    case fourteen = 14
    case thirty = 30
    case sixty = 60

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .three:
            "3 day lock"
        case .seven:
            "7 day lock"
        case .fourteen:
            "14 day run"
        case .thirty:
            "30 day system"
        case .sixty:
            "60 day command"
        }
    }
}

struct StreakSnapshot: Hashable, Sendable {
    let currentStreak: Int
    let bestStreak: Int
    let lastCompletedDateKey: String?
    let totalCheckIns: Int
    let checkedInToday: Bool
    let freezesRemaining: Int
    let usedFreezeRecently: Bool
    let freezeUsageHistory: [StreakFreezeUsage]
    let lastFreezeUsedDate: String?
    let nextMilestone: Int
    let progressToNextMilestone: Double
    let recentDays: [StreakDayModel]
    let lastCheckInDate: Date?
    let perfectWeeks: Int
    let recentCompletionRate: Double
    let weeklyProgress: WeeklyCompletionProgress

    var hasAvailableFreeze: Bool {
        freezesRemaining > 0
    }

    var hasProtectedDayThisWeek: Bool {
        let protectedKeys = Set(freezeUsageHistory.map(\.protectedDate))
        return weeklyProgress.days.contains { protectedKeys.contains($0.id) }
    }

    var motivationalLine: String {
        if checkedInToday {
            return "Today's check-in is locked. Protect the chain tomorrow."
        }

        if usedFreezeRecently {
            return "A streak freeze protected the run. Lock today in so the chain keeps moving cleanly."
        }

        if currentStreak >= 14 {
            return "This is a serious run now. Keep the chain disciplined tonight."
        }

        if currentStreak > 0 {
            return "Protect your \(currentStreak)-day run before the day closes."
        }

        return "Start today's chain and put the system back in motion."
    }

    var statusTitle: String {
        if checkedInToday {
            return "Protected today"
        }

        if usedFreezeRecently {
            return "Freeze just used"
        }

        if currentStreak >= 7 {
            return "Momentum is live"
        }

        if currentStreak > 0 {
            return "Chain is exposed"
        }

        return "Chain is waiting"
    }

    var milestoneLabel: String {
        "\(nextMilestone)-day target"
    }
}
