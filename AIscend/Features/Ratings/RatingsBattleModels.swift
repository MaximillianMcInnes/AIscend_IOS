import Foundation

enum RatingsLeague: String, Codable, CaseIterable, Sendable {
    case bronze
    case silver
    case gold
    case platinum
    case diamond
    case elite

    var title: String { rawValue.capitalized }
}

enum RatingsBattleSide: String, Codable, Sendable {
    case left
    case right
}

struct RatingsBattleCandidate: Identifiable, Equatable, Sendable {
    let id: String
    let activePhotoId: String
    let imageURL: URL
    let elo: Int
    let comparisonsReceived: Int
    let league: RatingsLeague
}

struct RatingsBattlePair: Identifiable, Equatable, Sendable {
    let id: String
    let left: RatingsBattleCandidate
    let right: RatingsBattleCandidate
    let pairKey: String
    let displayedAt: Date

    func candidate(on side: RatingsBattleSide) -> RatingsBattleCandidate {
        side == .left ? left : right
    }

    func opponent(of candidate: RatingsBattleCandidate) -> RatingsBattleCandidate {
        candidate.id == left.id ? right : left
    }
}

struct RatingsBattleVote: Equatable, Sendable {
    let comparisonId: String
    let pairKey: String
    let raterUserId: String
    let leftUserId: String
    let rightUserId: String
    let leftPhotoId: String
    let rightPhotoId: String
    let selectedUserId: String
    let selectedSide: RatingsBattleSide
    let responseDurationMilliseconds: Int
}

enum RatingsAbuseSignal: String, Codable, CaseIterable, Sendable {
    case tenMinuteLimitExceeded
    case twentyFourHourLimitExceeded
    case rapidVoting
    case ultraFastVoting
    case strongSideBias
    case sameDirectionStreak
    case mechanicalAlternatingPattern
    case duplicateComparison
    case stalePair
    case invalidSelection
    case highConfidenceAutomation
}

struct RatingsVoteReceipt: Equatable, Sendable {
    let comparisonId: String
    let accepted: Bool
    let affectedElo: Bool
    let abuseSignals: [RatingsAbuseSignal]
    let rateLimitedUntil: Date?
    let nextDelayMilliseconds: Int
}

struct RatingsRateLimitState: Equatable, Sendable {
    var startedAt: Date
    var lastActionAt: Date?
    var ratingCount: Int
    var recentActionTimestamps: [Date]
    var leftSelectionCount: Int
    var rightSelectionCount: Int
    var sameDirectionStreak: Int
    var alternatingPatternCount: Int
    var averageDecisionTime: Double
    var suspicionScore: Double
    var rateLimitedUntil: Date?
    var lastSelectionSide: RatingsBattleSide?
    var dailyWindowStartedAt: Date
    var dailyRatingCount: Int
    var suspiciousSessionCount: Int
    var duplicateComparisonCount: Int
    var stalePairCount: Int

    static func empty(at date: Date) -> Self {
        Self(
            startedAt: date,
            lastActionAt: nil,
            ratingCount: 0,
            recentActionTimestamps: [],
            leftSelectionCount: 0,
            rightSelectionCount: 0,
            sameDirectionStreak: 0,
            alternatingPatternCount: 0,
            averageDecisionTime: 0,
            suspicionScore: 0,
            rateLimitedUntil: nil,
            lastSelectionSide: nil,
            dailyWindowStartedAt: date,
            dailyRatingCount: 0,
            suspiciousSessionCount: 0,
            duplicateComparisonCount: 0,
            stalePairCount: 0
        )
    }
}

struct RatingsRateLimitDecision: Equatable, Sendable {
    let shouldAffectElo: Bool
    let state: RatingsRateLimitState
    let signals: [RatingsAbuseSignal]
    let blockedUntil: Date?
    let nextDelayMilliseconds: Int
}

enum RatingsVoteGuardFailure: String, Equatable, Sendable {
    case duplicateComparison
    case invalidSelection
    case sameUser
    case raterIsCandidate
    case ineligibleProfile
    case stalePhoto
}

enum RatingsVoteGuard {
    static func validate(
        vote: RatingsBattleVote,
        comparisonAlreadyExists: Bool,
        leftStillEligible: Bool,
        rightStillEligible: Bool,
        currentLeftPhotoId: String,
        currentRightPhotoId: String
    ) -> RatingsVoteGuardFailure? {
        if comparisonAlreadyExists { return .duplicateComparison }
        guard vote.leftUserId != vote.rightUserId else { return .sameUser }
        guard vote.raterUserId != vote.leftUserId,
              vote.raterUserId != vote.rightUserId else {
            return .raterIsCandidate
        }
        guard vote.selectedUserId == vote.leftUserId || vote.selectedUserId == vote.rightUserId else {
            return .invalidSelection
        }
        guard leftStillEligible, rightStillEligible else { return .ineligibleProfile }
        guard currentLeftPhotoId == vote.leftPhotoId,
              currentRightPhotoId == vote.rightPhotoId else {
            return .stalePhoto
        }
        return nil
    }
}

enum RatingsBattleError: LocalizedError, Equatable {
    case notAuthenticated
    case firebaseUnavailable
    case offline
    case noCandidates
    case duplicateComparison
    case stalePair
    case invalidSelection
    case rateLimited(until: Date, signals: [RatingsAbuseSignal])
    case serverUnavailable

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            "Sign in again to vote in Ratings."
        case .firebaseUnavailable:
            "Ratings battles are unavailable in this build."
        case .offline:
            "Voting requires an active internet connection. Votes are never queued offline."
        case .noCandidates:
            "There are not enough eligible people for a new comparison right now."
        case .duplicateComparison:
            "That choice was already received. A fresh pair is ready."
        case .stalePair:
            "One of these photos changed before your vote was saved. Load a fresh pair."
        case .invalidSelection:
            "That comparison is no longer valid. Load a fresh pair."
        case .rateLimited(let until, _):
            "Voting is temporarily paused until \(until.formatted(date: .abbreviated, time: .shortened))."
        case .serverUnavailable:
            "Firestore could not confirm this vote. Check your connection and try again."
        }
    }
}
