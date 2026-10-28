//
//  RatioBattleVerdict.swift
//  AIscend
//
//  Plain-English read of a ratio battle: who mogs, how hard, the four
//  pillars head-to-head and the few reasons that actually decided it.
//  Everything the reveal, pillars, verdict and share card show comes from
//  here so the screens stay consistent with each other.
//

import SwiftUI

enum RatioBattlePillar: String, CaseIterable, Identifiable, Sendable {
    case harmony
    case dimorphism
    case symmetry
    case angularity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .harmony: "Harmony"
        case .dimorphism: "Dimorphism"
        case .symmetry: "Symmetry"
        case .angularity: "Angularity"
        }
    }

    var symbol: String {
        switch self {
        case .harmony: "circle.hexagongrid.fill"
        case .dimorphism: "figure.stand"
        case .symmetry: "square.split.2x1.fill"
        case .angularity: "triangle.fill"
        }
    }

    /// One line a first-time user understands without a glossary.
    var meaning: String {
        switch self {
        case .harmony: "How well every feature fits together as one face."
        case .dimorphism: "How strongly the face reads as masculine or feminine."
        case .symmetry: "How closely the left and right sides mirror."
        case .angularity: "How sharp and defined the bone structure is."
        }
    }

    var tint: Color {
        switch self {
        case .harmony: AIscendTheme.Colors.accentGlow
        case .dimorphism: AIscendTheme.Colors.accentAmber
        case .symmetry: AIscendTheme.Colors.accentMint
        case .angularity: AIscendTheme.Colors.accentCyan
        }
    }

    func edgeSentence(for name: String) -> String {
        switch self {
        case .harmony: "\(name)'s features fit together more naturally."
        case .dimorphism: "\(name)'s face reads more strongly sex-typical."
        case .symmetry: "\(name)'s left and right sides mirror more closely."
        case .angularity: "\(name) has the sharper, more defined bone structure."
        }
    }
}

struct RatioBattlePillarResult: Identifiable, Sendable {
    let pillar: RatioBattlePillar
    let personA: Double?
    let personB: Double?

    var id: String { pillar.id }

    var isAvailable: Bool { personA != nil && personB != nil }

    /// Scores within half a point are a draw; the backend scale is 0–100.
    var winner: RatioWinner {
        guard let personA, let personB else { return .unsupported }
        if abs(personA - personB) < 0.5 { return .tie }
        return personA > personB ? .personA : .personB
    }

    var gap: Double {
        guard let personA, let personB else { return 0 }
        return abs(personA - personB)
    }
}

enum RatioBattleMogLevel: Sendable {
    case total
    case hard
    case clear
    case slight
    case photoFinish
    case even
    case none

    var title: String {
        switch self {
        case .total: "Total Mog"
        case .hard: "Hard Mog"
        case .clear: "Clear Mog"
        case .slight: "Slight Edge"
        case .photoFinish: "Photo Finish"
        case .even: "Dead Even"
        case .none: "No Verdict"
        }
    }

    var symbol: String {
        switch self {
        case .total: "flame.fill"
        case .hard: "bolt.fill"
        case .clear: "arrow.up.right"
        case .slight, .photoFinish: "plusminus"
        case .even: "equal"
        case .none: "questionmark"
        }
    }

    /// 0...1 – how full the "mog meter" is.
    var intensity: Double {
        switch self {
        case .total: 1
        case .hard: 0.8
        case .clear: 0.6
        case .slight: 0.4
        case .photoFinish: 0.25
        case .even, .none: 0
        }
    }
}

struct RatioBattleVerdictReason: Identifiable, Sendable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
    let tint: Color
}

struct RatioBattleVerdict {
    enum Side { case personA, personB }

    let result: RatioBattleResult
    let personAName: String
    let personBName: String

    // MARK: Winner

    var outcome: RatioWinner { result.summary.overallWinner }

    var winnerSide: Side? {
        switch outcome {
        case .personA: .personA
        case .personB: .personB
        default: nil
        }
    }

    var hasWinner: Bool { winnerSide != nil }

    var winnerName: String? { winnerSide.map(name(for:)) }
    var loserName: String? { winnerSide.map { name(for: opposite($0)) } }

    var winnerTint: Color {
        switch outcome {
        case .personA: MogBattleParticipantSlot.person1.accent
        case .personB: MogBattleParticipantSlot.person2.accent
        case .tie: AIscendTheme.Colors.success
        case .inconclusive, .unsupported: AIscendTheme.Colors.textMuted
        }
    }

    /// "MOGS" for a win, otherwise the whole headline.
    var headline: String {
        switch outcome {
        case .personA, .personB: "MOGS"
        case .tie: "DEAD EVEN"
        case .inconclusive, .unsupported: "NO VERDICT"
        }
    }

    var shareTitle: String {
        switch outcome {
        case .personA, .personB: "\(winnerName ?? "") mogs \(loserName ?? "")"
        case .tie: "\(personAName) and \(personBName) are dead even"
        case .inconclusive, .unsupported: "No verdict in this mog battle"
        }
    }

    // MARK: Ratio tally

    var personARatioWins: Int { result.summary.personAWins }
    var personBRatioWins: Int { result.summary.personBWins }
    /// Every ratio that produced a result. Taken as the larger of the
    /// engine's count and the tally so the two can never disagree on screen.
    var countedRatios: Int {
        max(result.summary.countedComparisons, personARatioWins + personBRatioWins + result.summary.ties)
    }

    var winnerRatioWins: Int { winnerSide == .personB ? personBRatioWins : personARatioWins }
    var loserRatioWins: Int { winnerSide == .personB ? personARatioWins : personBRatioWins }

    /// The winner's share of every decided (non-tied) ratio.
    var winnerShare: Double? {
        guard hasWinner else { return nil }
        let decided = personARatioWins + personBRatioWins
        guard decided > 0 else { return nil }
        return Double(winnerRatioWins) / Double(decided)
    }

    var mogLevel: RatioBattleMogLevel {
        switch outcome {
        case .tie: return .even
        case .inconclusive, .unsupported: return .none
        case .personA, .personB:
            guard let share = winnerShare else { return .slight }
            switch share {
            case 0.75...: return .total
            case 0.65..<0.75: return .hard
            case 0.56..<0.65: return .clear
            case 0.52..<0.56: return .slight
            default: return .photoFinish
            }
        }
    }

    // MARK: Pillars

    var pillars: [RatioBattlePillarResult] {
        let a = result.personAAttributeScores
        let b = result.personBAttributeScores
        return RatioBattlePillar.allCases.map { pillar in
            let pair: (Double?, Double?) = switch pillar {
            case .harmony: (a?.harmony, b?.harmony)
            case .dimorphism: (a?.dimorphism, b?.dimorphism)
            case .symmetry: (a?.symmetry, b?.symmetry)
            case .angularity: (a?.angularity, b?.angularity)
            }
            // Both pinned to the scale edge means the backend could not score it.
            if RatioBattleAttributeScores.isSaturatedPair(pair.0, pair.1) {
                return RatioBattlePillarResult(pillar: pillar, personA: nil, personB: nil)
            }
            return RatioBattlePillarResult(pillar: pillar, personA: pair.0, personB: pair.1)
        }
    }

    var hasPillars: Bool { pillars.contains(where: \.isAvailable) }

    var personAPillarWins: Int { pillars.filter { $0.winner == .personA }.count }
    var personBPillarWins: Int { pillars.filter { $0.winner == .personB }.count }

    var personAOverall: Double? {
        result.personAAttributeScores?.overall ?? result.summary.personALandmarkOverall
    }

    var personBOverall: Double? {
        result.personBAttributeScores?.overall ?? result.summary.personBLandmarkOverall
    }

    var pillarsHeadline: String {
        let a = personAPillarWins
        let b = personBPillarWins
        let available = pillars.filter(\.isAvailable).count
        if a == b { return "Split \(a)–\(b)" }
        let leader = a > b ? personAName : personBName
        return "\(leader) takes \(max(a, b)) of \(available)"
    }

    // MARK: Reasons

    /// Up to three plain-English reasons the winner won.
    var winningReasons: [RatioBattleVerdictReason] {
        guard let side = winnerSide else { return [] }
        return Array(reasons(for: side).prefix(3))
    }

    /// The loser's single best moment – keeps the result fair and shareable.
    var foughtBackReason: RatioBattleVerdictReason? {
        guard let side = winnerSide else { return nil }
        return reasons(for: opposite(side)).first
    }

    /// For a tie, each side's best edge.
    var tieEdges: [(name: String, reason: RatioBattleVerdictReason)] {
        guard outcome == .tie else { return [] }
        var edges: [(String, RatioBattleVerdictReason)] = []
        if let a = reasons(for: .personA).first { edges.append((personAName, a)) }
        if let b = reasons(for: .personB).first { edges.append((personBName, b)) }
        return edges
    }

    /// How the battle is scored, in one or two sentences.
    var methodExplanation: String {
        var text = "Each of the \(countedRatios) ratios measured fairly on both photos goes to whoever sits closer to the ideal. Bigger, more important wins count for more."
        switch result.summary.overallMethod {
        case .weightedRatioWins, .noComparableRatios:
            break
        case .totalBackendPoints, .clearOrDominantWins, .landmarkOverallScore, .finalTie:
            text += " Ratio wins were level, so it went to a tie-break: \(RatioBattlePresentation.overallMethodTitle(result.summary.overallMethod).lowercased())."
        }
        return text
    }

    private func reasons(for side: Side) -> [RatioBattleVerdictReason] {
        let name = name(for: side)
        let tint = side == .personA ? MogBattleParticipantSlot.person1.accent : MogBattleParticipantSlot.person2.accent
        let ratioWinner: RatioWinner = side == .personA ? .personA : .personB
        var reasons: [RatioBattleVerdictReason] = []

        if let pillar = pillars
            .filter({ $0.winner == ratioWinner })
            .max(by: { $0.gap < $1.gap }) {
            let own = side == .personA ? pillar.personA : pillar.personB
            let other = side == .personA ? pillar.personB : pillar.personA
            reasons.append(.init(
                id: "pillar-\(pillar.pillar.id)",
                symbol: pillar.pillar.symbol,
                title: "Stronger \(pillar.pillar.title.lowercased())",
                detail: "\(pillar.pillar.edgeSentence(for: name)) \(MogBattleValueFormatter.score(own)) vs \(MogBattleValueFormatter.score(other)).",
                tint: tint
            ))
        }

        if let category = result.summary.categoryScores
            .filter({ $0.category != .unsupported && $0.winner == ratioWinner })
            .max(by: { abs($0.personAWeightedScore - $0.personBWeightedScore) < abs($1.personAWeightedScore - $1.personBWeightedScore) }) {
            let wins = side == .personA ? category.personAWins : category.personBWins
            let total = category.personAWins + category.personBWins + category.ties
            reasons.append(.init(
                id: "category-\(category.category.id)",
                symbol: "square.grid.2x2.fill",
                title: "Owned \(category.category.rawValue.lowercased())",
                detail: "Won \(wins) of \(total) ratio\(total == 1 ? "" : "s") in this part of the face.",
                tint: RatioBattlePresentation.tint(for: category.category)
            ))
        }

        if let comparison = result.comparisons
            .filter({ $0.winner == ratioWinner && $0.normalizedMargin != nil })
            .max(by: { ($0.normalizedMargin ?? 0) < ($1.normalizedMargin ?? 0) }) {
            reasons.append(.init(
                id: "ratio-\(comparison.id)",
                symbol: "scope",
                title: "Biggest gap: \(comparison.displayName)",
                detail: comparison.shortExplanation,
                tint: RatioBattlePresentation.tint(for: comparison.category)
            ))
        }

        return reasons
    }

    private func name(for side: Side) -> String {
        side == .personA ? personAName : personBName
    }

    private func opposite(_ side: Side) -> Side {
        side == .personA ? .personB : .personA
    }
}

extension RatioBattleAttributeScores {
    init(overall: Double?, harmony: Double?, dimorphism: Double?, symmetry: Double?, angularity: Double?) {
        self.overall = overall
        self.harmony = harmony
        self.dimorphism = dimorphism
        self.symmetry = symmetry
        self.angularity = angularity
    }
}
