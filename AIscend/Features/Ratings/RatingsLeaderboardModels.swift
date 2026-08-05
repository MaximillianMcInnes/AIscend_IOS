import Foundation

enum RatingsLeaderboardTab: String, CaseIterable, Identifiable, Sendable {
    case global
    case myLeague
    case weeklyMovers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .global: "Global"
        case .myLeague: "My League"
        case .weeklyMovers: "Weekly Movers"
        }
    }
}

struct RatingsLeaderboardProfile: Identifiable, Equatable, Sendable {
    let id: String
    let rank: Int
    let photoURL: URL
    let displayName: String
    let elo: Int
    let league: RatingsLeague
    let isProvisional: Bool
    let weeklyEloChange: Int
    let ratingsReceived: Int
}

struct RatingsFirestoreLeaderboardPage: Equatable, Sendable {
    let profiles: [RatingsLeaderboardProfile]
    let hasMore: Bool
}

enum RatingsWeeklyPeriod {
    static func id(for date: Date) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(
            format: "%04d-W%02d",
            components.yearForWeekOfYear ?? 0,
            components.weekOfYear ?? 0
        )
    }
}

struct RatingsCurrentUserRanking: Equatable, Sendable {
    let userId: String
    let displayName: String
    let photoURL: URL?
    let elo: Int
    let league: RatingsLeague
    let globalRank: Int?
    let leagueRank: Int?
    let ratingsReceived: Int
    let weeklyEloChange: Int
    let isProvisional: Bool
    let progress: RatingsEloLeagueProgress
}

struct RatingsEloLeagueProgress: Equatable, Sendable {
    let current: RatingsLeague
    let previous: RatingsLeague?
    let next: RatingsLeague?
    let currentElo: Int
    let currentFloor: Int
    let nextThreshold: Int?
    let eloToNextLeague: Int?
    let fraction: Double
}

struct RatingsEloLeagueTier: Equatable, Sendable {
    let league: RatingsLeague
    let lowerBound: Int
    let upperBound: Int?
}

struct RatingsLeagueConfiguration: Equatable, Sendable {
    let tiers: [RatingsEloLeagueTier]

    static let standard = RatingsLeagueConfiguration(
        tiers: [
            RatingsEloLeagueTier(league: .bronze, lowerBound: 100, upperBound: 899),
            RatingsEloLeagueTier(league: .silver, lowerBound: 900, upperBound: 1_049),
            RatingsEloLeagueTier(league: .gold, lowerBound: 1_050, upperBound: 1_199),
            RatingsEloLeagueTier(league: .platinum, lowerBound: 1_200, upperBound: 1_349),
            RatingsEloLeagueTier(league: .diamond, lowerBound: 1_350, upperBound: 1_499),
            RatingsEloLeagueTier(league: .elite, lowerBound: 1_500, upperBound: nil)
        ]
    )

    func league(for elo: Int) -> RatingsLeague {
        tiers.last(where: { elo >= $0.lowerBound })?.league ?? .bronze
    }

    func progress(for elo: Int) -> RatingsEloLeagueProgress {
        let safeElo = max(RatingsEloService.minimumRating, elo)
        let index = tiers.lastIndex(where: { safeElo >= $0.lowerBound }) ?? 0
        let tier = tiers[index]
        let previous = index > 0 ? tiers[index - 1].league : nil
        let nextTier = index + 1 < tiers.count ? tiers[index + 1] : nil
        let fraction: Double
        if let nextTier {
            let span = max(1, nextTier.lowerBound - tier.lowerBound)
            fraction = min(1, max(0, Double(safeElo - tier.lowerBound) / Double(span)))
        } else {
            fraction = 1
        }
        return RatingsEloLeagueProgress(
            current: tier.league,
            previous: previous,
            next: nextTier?.league,
            currentElo: safeElo,
            currentFloor: tier.lowerBound,
            nextThreshold: nextTier?.lowerBound,
            eloToNextLeague: nextTier.map { max(0, $0.lowerBound - safeElo) },
            fraction: fraction
        )
    }
}

extension RatingsLeague {
    var symbol: String {
        switch self {
        case .bronze: "shield.fill"
        case .silver: "medal.fill"
        case .gold: "crown.fill"
        case .platinum: "sparkles"
        case .diamond: "diamond.fill"
        case .elite: "star.circle.fill"
        }
    }
}
