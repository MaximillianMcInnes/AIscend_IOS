import Foundation

struct RatingsEloUpdate: Equatable, Sendable {
    let winnerRating: Int
    let loserRating: Int
    let winnerDelta: Int
    let loserDelta: Int
}

enum RatingsEloService {
    static let minimumRating = 100

    static func expectedScore(playerElo: Int, opponentElo: Int) -> Double {
        1 / (1 + pow(10, Double(opponentElo - playerElo) / 400))
    }

    static func kFactor(comparisonsReceived: Int) -> Int {
        if comparisonsReceived < 20 { return 40 }
        if comparisonsReceived < 200 { return 24 }
        return 16
    }

    static func update(
        winnerElo: Int,
        loserElo: Int,
        winnerComparisonsReceived: Int,
        loserComparisonsReceived: Int
    ) -> RatingsEloUpdate {
        let winnerExpected = expectedScore(playerElo: winnerElo, opponentElo: loserElo)
        let loserExpected = expectedScore(playerElo: loserElo, opponentElo: winnerElo)
        let winner = max(
            minimumRating,
            Int((Double(winnerElo) + Double(kFactor(comparisonsReceived: winnerComparisonsReceived)) * (1 - winnerExpected)).rounded())
        )
        let loser = max(
            minimumRating,
            Int((Double(loserElo) + Double(kFactor(comparisonsReceived: loserComparisonsReceived)) * (0 - loserExpected)).rounded())
        )
        return RatingsEloUpdate(
            winnerRating: winner,
            loserRating: loser,
            winnerDelta: winner - winnerElo,
            loserDelta: loser - loserElo
        )
    }

    static func league(for elo: Int) -> RatingsLeague {
        switch elo {
        case ..<900: .bronze
        case 900..<1050: .silver
        case 1050..<1200: .gold
        case 1200..<1350: .platinum
        case 1350..<1500: .diamond
        default: .elite
        }
    }

    static func normalizedPairKey(_ firstUserId: String, _ secondUserId: String) -> String {
        firstUserId < secondUserId
            ? "\(firstUserId)_\(secondUserId)"
            : "\(secondUserId)_\(firstUserId)"
    }
}
