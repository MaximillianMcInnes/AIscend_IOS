//
//  RatioBattleArchive.swift
//  AIscend
//

import Foundation

struct ArchivedRatioBattleRecord: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let createdAt: Date
    let personAName: String
    let personBName: String
    let result: RatioBattleResult
    let personAPhotoData: Data?
    let personBPhotoData: Data?

    var winner: RatioWinner { result.summary.overallWinner }
    var ratioScore: String { "\(result.summary.personAWins)–\(result.summary.personBWins)" }
    var categoryScore: String { "\(result.summary.personACategoryWins)–\(result.summary.personBCategoryWins)" }
}

enum PreviousBattlesSortMode: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case closest
    case mostComparisons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .closest: "Closest"
        case .mostComparisons: "Most ratios"
        }
    }

    func sorted(_ records: [ArchivedRatioBattleRecord]) -> [ArchivedRatioBattleRecord] {
        records.sorted { lhs, rhs in
            switch self {
            case .newest:
                return lhs.createdAt == rhs.createdAt ? lhs.id < rhs.id : lhs.createdAt > rhs.createdAt
            case .oldest:
                return lhs.createdAt == rhs.createdAt ? lhs.id < rhs.id : lhs.createdAt < rhs.createdAt
            case .closest:
                let lhsMargin = abs(lhs.result.summary.personAWeightedWinScore - lhs.result.summary.personBWeightedWinScore)
                let rhsMargin = abs(rhs.result.summary.personAWeightedWinScore - rhs.result.summary.personBWeightedWinScore)
                return lhsMargin == rhsMargin ? lhs.createdAt > rhs.createdAt : lhsMargin < rhsMargin
            case .mostComparisons:
                let lhsCount = lhs.result.summary.countedComparisons
                let rhsCount = rhs.result.summary.countedComparisons
                return lhsCount == rhsCount ? lhs.createdAt > rhs.createdAt : lhsCount > rhsCount
            }
        }
    }
}

enum PreviousBattlesFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case personAWins
    case personBWins
    case ties
    case insufficientData

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .personAWins: "A wins"
        case .personBWins: "B wins"
        case .ties: "Ties"
        case .insufficientData: "Insufficient"
        }
    }

    func includes(_ record: ArchivedRatioBattleRecord) -> Bool {
        switch self {
        case .all: true
        case .personAWins: record.winner == .personA
        case .personBWins: record.winner == .personB
        case .ties: record.winner == .tie
        case .insufficientData: record.winner == .inconclusive || record.winner == .unsupported
        }
    }
}

enum PreviousBattlesPresentation {
    static func records(
        from records: [ArchivedRatioBattleRecord],
        sort: PreviousBattlesSortMode,
        filter: PreviousBattlesFilter,
        query: String
    ) -> [ArchivedRatioBattleRecord] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = records.filter { record in
            guard filter.includes(record) else { return false }
            guard !normalizedQuery.isEmpty else { return true }
            return record.personAName.localizedCaseInsensitiveContains(normalizedQuery)
                || record.personBName.localizedCaseInsensitiveContains(normalizedQuery)
                || record.result.comparisons.contains {
                    $0.displayName.localizedCaseInsensitiveContains(normalizedQuery)
                        || $0.category.rawValue.localizedCaseInsensitiveContains(normalizedQuery)
                }
        }
        return sort.sorted(filtered)
    }
}
