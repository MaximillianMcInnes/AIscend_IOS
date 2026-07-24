//
//  ChallengeModels.swift
//  AIscend
//

import Foundation

enum ChallengeEventType: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case routineCompleted = "routine_completed"
    case fullDayCompleted = "full_day_completed"
    case streak3 = "streak_3"
    case streak7 = "streak_7"
    case streak14 = "streak_14"
    case streak30 = "streak_30"
    case referralSignup = "referral_signup"
    case referralPremium = "referral_premium"
    case weeklyScanCompleted = "weekly_scan_completed"
    case progressPhotoUploaded = "progress_photo_uploaded"
    case streakFreezeUsed = "streak_freeze_used"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .routineCompleted:
            "Routine completed"
        case .fullDayCompleted:
            "Full day completed"
        case .streak3:
            "3-day streak"
        case .streak7:
            "7-day streak"
        case .streak14:
            "14-day streak"
        case .streak30:
            "30-day streak"
        case .referralSignup:
            "Referral signup"
        case .referralPremium:
            "Premium referral"
        case .weeklyScanCompleted:
            "Weekly scan"
        case .progressPhotoUploaded:
            "Progress photo"
        case .streakFreezeUsed:
            "Streak freeze used"
        }
    }

    var points: Int {
        switch self {
        case .routineCompleted:
            25
        case .fullDayCompleted:
            50
        case .streak3:
            100
        case .streak7:
            300
        case .streak14:
            750
        case .streak30:
            2_000
        case .referralSignup:
            500
        case .referralPremium:
            2_500
        case .weeklyScanCompleted:
            300
        case .progressPhotoUploaded:
            100
        case .streakFreezeUsed:
            0
        }
    }

    var pointBucket: ChallengePointBucket {
        switch self {
        case .routineCompleted, .fullDayCompleted:
            .routine
        case .streak3, .streak7, .streak14, .streak30, .streakFreezeUsed:
            .streak
        case .referralSignup, .referralPremium:
            .referral
        case .weeklyScanCompleted, .progressPhotoUploaded:
            .scan
        }
    }
}

enum ChallengePointBucket: String, Codable, Sendable {
    case xp
    case referral
    case streak
    case routine
    case scan
}

struct Challenge: Identifiable, Codable, Hashable, Sendable {
    static let currentChallengeID = "current_month"

    let id: String
    var title: String
    var startsAt: Date
    var endsAt: Date
    var rewardAmount: Int
    var isActive: Bool
    var rules: [String]
    var createdAt: Date?
    var updatedAt: Date?

    static func currentMonth(now: Date = .now, calendar: Calendar = .current) -> Challenge {
        currentSummer(now: now, calendar: calendar)
    }

    static func currentSummer(now: Date = .now, calendar: Calendar = .current) -> Challenge {
        let year = calendar.component(.year, from: now)
        let start = calendar.date(from: DateComponents(year: year, month: 6, day: 1)) ?? now
        let septemberStart = calendar.date(from: DateComponents(year: year, month: 9, day: 1)) ?? now
        let end = calendar.date(byAdding: .second, value: -1, to: septemberStart) ?? septemberStart

        return Challenge(
            id: currentChallengeID,
            title: "AIscend £100 Summer Challenge",
            startsAt: start,
            endsAt: end,
            rewardAmount: 100,
            isActive: true,
            rules: ChallengeRules.defaultRules,
            createdAt: nil,
            updatedAt: nil
        )
    }

    var daysLeft: Int {
        max(Calendar.current.dateComponents([.day], from: .now, to: endsAt).day ?? 0, 0)
    }

    var rewardDisplayAmount: String {
        "£\(rewardAmount)"
    }
}

struct ChallengeParticipant: Identifiable, Codable, Hashable, Sendable {
    var id: String { uid }

    var uid: String
    var email: String?
    var displayName: String
    var photoURL: String?
    var isPremium: Bool
    var totalPoints: Int
    var xpPoints: Int
    var referralPoints: Int
    var streakPoints: Int
    var routinePoints: Int
    var scanPoints: Int
    var currentStreak: Int
    var longestStreak: Int
    var referralCount: Int
    var premiumReferralCount: Int
    var routinesCompleted: Int
    var scansCompleted: Int
    var progressPhotosUploaded: Int
    var rank: Int?
    var joinedAt: Date?
    var updatedAt: Date?
    var eligibleForReward: Bool
    var verificationStatus: String

    static func empty(uid: String, email: String?, displayName: String, photoURL: String?, isPremium: Bool) -> ChallengeParticipant {
        ChallengeParticipant(
            uid: uid,
            email: email,
            displayName: displayName.isEmpty ? "AIscend Climber" : displayName,
            photoURL: photoURL,
            isPremium: isPremium,
            totalPoints: 0,
            xpPoints: 0,
            referralPoints: 0,
            streakPoints: 0,
            routinePoints: 0,
            scanPoints: 0,
            currentStreak: 0,
            longestStreak: 0,
            referralCount: 0,
            premiumReferralCount: 0,
            routinesCompleted: 0,
            scansCompleted: 0,
            progressPhotosUploaded: 0,
            rank: nil,
            joinedAt: nil,
            updatedAt: nil,
            eligibleForReward: false,
            verificationStatus: "pending"
        )
    }

    var publicDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "AIscend Climber"
        }

        if trimmed.contains("@") {
            return "AIscend \(String(uid.suffix(4)).uppercased())"
        }

        return trimmed
    }

    var nextTier: ChallengeRewardTier {
        ChallengeRewardTier.next(forRank: rank)
    }
}

struct PremiumChallengeEligibility: Codable, Hashable, Sendable {
    var hasPremium: Bool
    var referralCount: Int
    var totalXP: Int
    var streakCount: Int
    var activeDays: Int
    var hasSuspiciousActivityFlag: Bool

    var isEligible: Bool {
        referralCount >= Self.minimumReferralCount
            && totalXP >= Self.minimumTotalXP
            && streakCount >= Self.minimumStreakCount
            && activeDays >= Self.minimumActiveDays
            && !hasSuspiciousActivityFlag
    }

    private static let minimumReferralCount = 0
    private static let minimumTotalXP = 0
    private static let minimumStreakCount = 0
    private static let minimumActiveDays = 1
}

struct ChallengeEvent: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let uid: String
    let eventType: ChallengeEventType
    let points: Int
    let challengeId: String
    let metadata: [String: String]
    let createdAt: Date
}

struct ChallengeRewardTier: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let detail: String
    let rankThreshold: Int
    let accentSymbol: String

    static let top1 = ChallengeRewardTier(
        id: "top-1",
        title: "Top 1 verified user",
        detail: "Eligible for up to £100 after review.",
        rankThreshold: 1,
        accentSymbol: "crown.fill"
    )

    static let top3 = ChallengeRewardTier(
        id: "top-3",
        title: "Top 3",
        detail: "Bonus rewards or premium extensions.",
        rankThreshold: 3,
        accentSymbol: "medal.fill"
    )

    static let top10 = ChallengeRewardTier(
        id: "top-10",
        title: "Top 10",
        detail: "Exclusive challenge badges.",
        rankThreshold: 10,
        accentSymbol: "rosette"
    )

    static let participant = ChallengeRewardTier(
        id: "participant",
        title: "All participants",
        detail: "XP, badges, and progress tracking.",
        rankThreshold: Int.max,
        accentSymbol: "sparkles"
    )

    static let all: [ChallengeRewardTier] = [.top1, .top3, .top10, .participant]

    static func next(forRank rank: Int?) -> ChallengeRewardTier {
        guard let rank, rank > 0 else {
            return .top10
        }

        return all.first { rank <= $0.rankThreshold } ?? .participant
    }
}

enum ChallengeRules {
    static let eligibilityDisclaimer = "Rewards are subject to eligibility, verification, and challenge rules."
    static let rewardDisclaimer = "Rewards are not guaranteed. Eligibility depends on verified activity, referral quality, account standing, and compliance with challenge rules."

    static let defaultRules: [String] = [
        "The AIscend £100 Summer Challenge is open to free and premium users.",
        "The summer challenge runs from 1 June to 31 August.",
        "Premium users earn 3x challenge points.",
        "Use real referrals only. Fake referrals, duplicate accounts, self-referrals, or incentivised abuse may be disqualified.",
        "Rewards are subject to eligibility, verification, and challenge rules.",
        "Rewards are not guaranteed. Eligibility depends on verified activity, referral quality, account standing, and compliance with challenge rules.",
        "AIscend may review activity before any reward is issued.",
        "Social posts using #aiscend may be reviewed as a visibility bonus. Public view and engagement signals from TikTok, Instagram, YouTube, and similar platforms can improve reward weighting, but never guarantee a reward.",
        "Streak freezes preserve streak continuity but do not grant bonus challenge points."
    ]
}
