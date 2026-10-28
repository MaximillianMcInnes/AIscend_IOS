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
            "Three action days this week."
        case .medium:
            "Five action days this week."
        case .full:
            "Every day this week."
        }
    }

    var symbol: String {
        switch self {
        case .small:
            "sparkle"
        case .medium:
            "bolt.fill"
        case .full:
            "crown.fill"
        }
    }

    /// Premium users already scan freely, so they get a freeze where free users get a scan.
    func freezeGrant(isPremium: Bool) -> Int {
        switch self {
        case .small: 1
        case .medium: isPremium ? 1 : 0
        case .full: isPremium ? 2 : 1
        }
    }

    func bonusScanGrant(isPremium: Bool) -> Int {
        guard !isPremium else { return 0 }
        return self == .small ? 0 : 1
    }

    /// What opening this gift gives, shown before and after it opens.
    func prizes(isPremium: Bool) -> [WeeklyRewardPrize] {
        var prizes: [WeeklyRewardPrize] = []
        let freezes = freezeGrant(isPremium: isPremium)
        if freezes > 0 { prizes.append(.freezes(freezes)) }
        let scans = bonusScanGrant(isPremium: isPremium)
        if scans > 0 { prizes.append(.bonusScans(scans)) }
        return prizes
    }
}

enum WeeklyRewardPrize: Hashable, Sendable {
    case freezes(Int)
    case bonusScans(Int)

    var symbol: String {
        switch self {
        case .freezes: "snowflake"
        case .bonusScans: "faceid"
        }
    }

    var title: String {
        switch self {
        case .freezes(let count): count == 1 ? "Streak freeze" : "\(count) streak freezes"
        case .bonusScans(let count): count == 1 ? "Free face scan" : "\(count) free face scans"
        }
    }

    var detail: String {
        switch self {
        case .freezes: "Saves your streak on a day you miss."
        case .bonusScans: "On top of your weekly scan. Kept until you use it."
        }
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
    let grantedBonusScans: Int
    let snapshot: StreakSnapshot

    var prizes: [WeeklyRewardPrize] {
        var prizes: [WeeklyRewardPrize] = []
        if grantedFreezes > 0 { prizes.append(.freezes(grantedFreezes)) }
        if grantedBonusScans > 0 { prizes.append(.bonusScans(grantedBonusScans)) }
        return prizes
    }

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
    case nine = 9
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
        case .nine:
            "9 day kickstart"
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
            return "Today's action is in. Streak locked until tomorrow."
        }

        if usedFreezeRecently {
            return "A streak freeze saved your run. Complete an action today to keep it moving."
        }

        if currentStreak >= 14 {
            return "This is a serious run now. Complete one action to keep it alive."
        }

        if currentStreak > 0 {
            return "Complete one action to protect your \(currentStreak)-day run."
        }

        return "Complete any action today to light your first flame."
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
