//
//  PillarInsights.swift
//  AIscend
//
//  Turns a face scan into the five pillars Cendi explains after sign-up: a score per
//  pillar (nil when the scan didn't measure it), one plain line each for what it means,
//  what moves it and what stays, and the pillar that matters most for this person.
//

import Foundation

struct PillarInsight: Hashable, Sendable {
    let pillar: FacePillar
    /// 0–100, nil when the scan didn't measure it. Never invented.
    let score: Double?
    var meaning: String { pillar.meaning }
    var improves: String { pillar.improves }
    var fixed: String { pillar.fixed }
}

struct PillarInsights: Hashable, Sendable {
    /// In `FacePillar.allCases` order.
    let entries: [PillarInsight]
    /// The pillar with the biggest importance-weighted gap. Nil when nothing was measured.
    let focus: FacePillar?

    /// How much each pillar counts. R-01 in review-needed.md is still open (the notes list
    /// symmetry as a pillar but weigh style instead), so the four measured pillars match the
    /// scan's own overall weights (`LandmarkAnalysisResult.landmarkOverallWeights`) and
    /// miscellaneous takes topic 01's 10%.
    static let importance: [FacePillar: Double] = [
        .harmony: 0.35, .dimorphism: 0.25, .symmetry: 0.20, .angularity: 0.20, .miscellaneous: 0.10
    ]

    init(scores: [FacePillar: Double]) {
        entries = FacePillar.allCases.map { pillar in
            let score = scores[pillar].flatMap { $0.isFinite ? min(max($0, 0), 100) : nil }
            return PillarInsight(pillar: pillar, score: score)
        }
        // Gap × importance: a weak pillar that counts a lot beats a weaker one that barely counts.
        focus = entries
            .compactMap { entry in entry.score.map { (entry.pillar, (100 - $0) * (Self.importance[entry.pillar] ?? 0)) } }
            .max { $0.1 < $1.1 }?
            .0
    }

    init(scan: ScanResult) {
        var scores: [FacePillar: Double] = [:]
        scores[.harmony] = scan.landmarkScores.harmony
        scores[.symmetry] = scan.landmarkScores.symmetry
        scores[.dimorphism] = scan.landmarkScores.dimorphism
        scores[.angularity] = scan.landmarkScores.angularity
        // Miscellaneous ≈ the health signals the image model scores: skin and eyes.
        let misc = [scan.scores.skin, scan.scores.eyes].compactMap { $0 }.filter(\.isFinite)
        if !misc.isEmpty { scores[.miscellaneous] = misc.reduce(0, +) / Double(misc.count) }
        self.init(scores: scores)
    }

    func entry(_ pillar: FacePillar) -> PillarInsight? { entries.first { $0.pillar == pillar } }

    /// Explainer order: the focus pillar goes last so it lands right before "Start here".
    var pageOrder: [PillarInsight] {
        entries.filter { $0.pillar != focus } + entries.filter { $0.pillar == focus }
    }

    /// Cendi's one-line why for the focus pillar.
    var focusReason: String? {
        guard let focus, let score = entry(focus)?.score else { return nil }
        return "It scored \(Int(score.rounded())), and closing this gap lifts your overall look the most."
    }

    /// First things to do for a pillar (the focus pillar by default), strongest evidence first.
    /// Empty is fine: the explainer then shows the pillar's "what moves it" line instead.
    func starterTasks(for pillar: FacePillar? = nil, from catalogue: [KnowledgeTask] = KnowledgeCatalogue.all, limit: Int = 3) -> [KnowledgeTask] {
        guard let focus = pillar ?? focus else { return [] }
        let rank: [KnowledgeEvidence: Int] = [.established: 0, .mixed: 1, .limited: 2]
        return Array(
            catalogue
                .filter { $0.pillars.contains(focus) && $0.changeability != .fixed && $0.evidence != .limited }
                .enumerated()
                .sorted { (rank[$0.element.evidence] ?? 2, $0.offset) < (rank[$1.element.evidence] ?? 2, $1.offset) }
                .map(\.element)
                .prefix(limit)
        )
    }
}

extension FacePillar {
    var title: String {
        switch self {
        case .harmony: "Harmony"
        case .symmetry: "Symmetry"
        case .dimorphism: "Dimorphism"
        case .angularity: "Angularity"
        case .miscellaneous: "Skin, eyes & hair"
        }
    }

    var symbol: String {
        switch self {
        case .harmony: "circle.grid.cross"
        case .symmetry: "arrow.left.and.right"
        case .dimorphism: "person.crop.circle"
        case .angularity: "triangle"
        case .miscellaneous: "sparkles"
        }
    }

    var meaning: String {
        switch self {
        case .harmony: "How well your features fit together, like face width to height."
        case .symmetry: "How closely your left and right sides match."
        case .dimorphism: "How strongly your features read as masculine or feminine."
        case .angularity: "How defined your jaw, cheekbones and chin look."
        case .miscellaneous: "The \u{201C}everything else\u{201D} pillar: skin, eyes, hair and colouring."
        }
    }

    /// Why the pillar shows in how a face reads.
    var whyItMatters: String {
        switch self {
        case .harmony: "It's the overall impression. Balanced proportions look good even when no single feature stands out."
        case .symmetry: "People tend to read more even faces as healthier and more attractive. Small differences are normal."
        case .dimorphism: "Clear masculine or feminine features are one of the strongest attractiveness cues, and extra body fat blurs them."
        case .angularity: "Definition is what makes a face look sharp in photos. Puffiness and fat hide it first."
        case .miscellaneous: "Clear skin, bright eyes and good hair read as healthy and rested before anyone notices bone structure."
        }
    }

    /// The real feature in the app that works on this pillar.
    var inAIscend: String {
        switch self {
        case .harmony: "Your face scan measures your facial thirds and width-to-height ratio from landmark points."
        case .symmetry: "The symmetry scan compares your left and right sides point by point and maps where they differ."
        case .dimorphism: "Fitness Cendi reads your Apple Health workouts and steps and sets starting goals from your own numbers."
        case .angularity: "Facial Training has guided lymphatic massage and neck sessions for puffiness and jaw definition."
        case .miscellaneous: "Skin Labs builds a skin routine from your face photo, and the sleep coach tracks your nights."
        }
    }

    var improves: String {
        switch self {
        case .harmony: "A leaner face, good posture and a haircut that suits your shape."
        case .symmetry: "Even brows, a balanced hairstyle and steady, straight-on photos."
        case .dimorphism: "Fitness, a leaner face, and brows, facial hair or hair styled for you."
        case .angularity: "Lower body fat, less puffiness and a stronger neck sharpen definition."
        case .miscellaneous: "Sunscreen, simple skincare, sleep and grooming. Often the quickest wins."
        }
    }

    var fixed: String {
        switch self {
        case .harmony: "Adult bone proportions stay as they are."
        case .symmetry: "Small bone differences are normal and stay."
        case .dimorphism: "Brow ridge and jaw bone size are set in adults."
        case .angularity: "Jaw and cheekbone bone shape won't change with habits."
        case .miscellaneous: "Eye colour and natural skin tone are yours for life."
        }
    }
}

/// Once per user: pending after the first scan post sign-in, seen once shown.
enum PillarsExplainerGate {
    private static func key(_ userID: String) -> String { "aiscend.pillarsExplainer.\(userID)" }

    static func markPending(for userID: String?, defaults: UserDefaults = .standard) {
        guard let userID, !userID.isEmpty, defaults.string(forKey: key(userID)) == nil else { return }
        defaults.set("pending", forKey: key(userID))
    }

    static func isPending(for userID: String?, defaults: UserDefaults = .standard) -> Bool {
        guard let userID, !userID.isEmpty else { return false }
        return defaults.string(forKey: key(userID)) == "pending"
    }

    static func markSeen(for userID: String?, defaults: UserDefaults = .standard) {
        guard let userID, !userID.isEmpty else { return }
        defaults.set("seen", forKey: key(userID))
    }
}
