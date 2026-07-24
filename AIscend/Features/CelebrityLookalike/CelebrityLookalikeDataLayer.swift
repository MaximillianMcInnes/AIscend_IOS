//
//  CelebrityLookalikeDataLayer.swift
//  AIscend
//
//  Created by Codex on 7/3/26.
//

import Foundation

struct CelebrityFacialAnalysis: Hashable, Sendable {
    var faceShape: String?
    var jaw: String?
    var cheekbones: String?
    var eyeArea: String?
    var colouring: String?
    var contrast: String?
    var aestheticTags: [String]

    init(
        faceShape: String? = nil,
        jaw: String? = nil,
        cheekbones: String? = nil,
        eyeArea: String? = nil,
        colouring: String? = nil,
        contrast: String? = nil,
        aestheticTags: [String] = []
    ) {
        self.faceShape = faceShape?.nilIfBlank
        self.jaw = jaw?.nilIfBlank
        self.cheekbones = cheekbones?.nilIfBlank
        self.eyeArea = eyeArea?.nilIfBlank
        self.colouring = colouring?.nilIfBlank
        self.contrast = contrast?.nilIfBlank
        self.aestheticTags = aestheticTags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var hasSignals: Bool {
        faceShape != nil
            || jaw != nil
            || cheekbones != nil
            || eyeArea != nil
            || colouring != nil
            || contrast != nil
            || !aestheticTags.isEmpty
    }

    static let neutralPreview = CelebrityFacialAnalysis(
        faceShape: "oval square",
        jaw: "defined",
        cheekbones: "prominent",
        eyeArea: "focused brows",
        colouring: "dark brown hair",
        contrast: "medium high contrast",
        aestheticTags: ["classic", "polished", "masculine"]
    )
}

struct CelebrityMatch: Identifiable, Hashable, Sendable {
    let id: String
    let rank: Int
    let celebrityName: String
    let similarity: Int
    let sharedTraits: [String]
    let faceShapeSimilarity: String
    let colouringSimilarity: String
    let styleNotes: String
    let source: CelebrityMatchSource

    init(
        rank: Int,
        celebrityName: String,
        similarity: Int,
        sharedTraits: [String],
        faceShapeSimilarity: String,
        colouringSimilarity: String,
        styleNotes: String,
        source: CelebrityMatchSource = .localMock
    ) {
        self.id = "\(rank)-\(celebrityName)"
        self.rank = rank
        self.celebrityName = celebrityName
        self.similarity = min(max(similarity, 0), 100)
        self.sharedTraits = sharedTraits.isEmpty ? ["balanced proportions", "style-reference overlap"] : sharedTraits
        self.faceShapeSimilarity = faceShapeSimilarity.isEmpty ? "Moderate structure overlap" : faceShapeSimilarity
        self.colouringSimilarity = colouringSimilarity.isEmpty ? "Neutral palette overlap" : colouringSimilarity
        self.styleNotes = styleNotes.isEmpty ? "Use this as style inspiration only, not as identity verification." : styleNotes
        self.source = source
    }
}

extension CelebrityMatch {
    static let placeholderMatches = LocalCelebrityLookalikeProvider()
        .rankedMatches(for: .neutralPreview, limit: 5)
}

typealias CelebrityLookalikeMatch = CelebrityMatch

enum CelebrityMatchSource: String, Hashable, Sendable {
    case backend
    case localMock
}

protocol CelebrityLookalikeSearchProviding: Sendable {
    func rankedMatches(for analysis: CelebrityFacialAnalysis, limit: Int) -> [CelebrityMatch]
}

struct LocalCelebrityLookalikeProvider: CelebrityLookalikeSearchProviding {
    private let profiles: [CelebrityReferenceProfile]

    init(profiles: [CelebrityReferenceProfile] = CelebrityReferenceProfile.localMockProfiles) {
        self.profiles = profiles
    }

    func rankedMatches(for analysis: CelebrityFacialAnalysis, limit: Int = 5) -> [CelebrityMatch] {
        let resolvedAnalysis = analysis.hasSignals ? analysis : .neutralPreview

        return profiles
            .map { profile in
                scoredProfile(profile, against: resolvedAnalysis)
            }
            .sorted { lhs, rhs in
                if lhs.score == rhs.score {
                    return lhs.profile.name < rhs.profile.name
                }

                return lhs.score > rhs.score
            }
            .prefix(max(3, min(limit, 5)))
            .enumerated()
            .map { index, scored in
                CelebrityMatch(
                    rank: index + 1,
                    celebrityName: scored.profile.name,
                    similarity: scored.score,
                    sharedTraits: sharedTraitDescriptions(for: resolvedAnalysis, profile: scored.profile),
                    faceShapeSimilarity: similarityDescription(
                        userValue: resolvedAnalysis.faceShape,
                        referenceValue: scored.profile.faceShape,
                        label: "face shape"
                    ),
                    colouringSimilarity: colouringDescription(for: resolvedAnalysis, profile: scored.profile),
                    styleNotes: scored.profile.styleNotes,
                    source: .localMock
                )
            }
    }

    private func scoredProfile(
        _ profile: CelebrityReferenceProfile,
        against analysis: CelebrityFacialAnalysis
    ) -> (profile: CelebrityReferenceProfile, score: Int) {
        var score = 58
        score += overlapScore(analysis.faceShape, profile.faceShape, weight: 10)
        score += overlapScore(analysis.jaw, profile.jaw, weight: 9)
        score += overlapScore(analysis.cheekbones, profile.cheekbones, weight: 8)
        score += overlapScore(analysis.eyeArea, profile.eyeArea, weight: 6)
        score += overlapScore(analysis.colouring, profile.colouring, weight: 7)
        score += overlapScore(analysis.contrast, profile.contrast, weight: 6)
        score += tagOverlapScore(analysis.aestheticTags, profile.aestheticTags, weight: 3)

        return (profile, min(max(score, 54), 94))
    }

    private func overlapScore(_ lhs: String?, _ rhs: String, weight: Int) -> Int {
        let lhsTokens = Set(tokenize(lhs))
        let rhsTokens = Set(tokenize(rhs))
        guard !lhsTokens.isEmpty, !rhsTokens.isEmpty else {
            return 0
        }

        let overlap = lhsTokens.intersection(rhsTokens).count
        let denominator = max(lhsTokens.count, rhsTokens.count)
        return Int((Double(overlap) / Double(denominator) * Double(weight)).rounded())
    }

    private func tagOverlapScore(_ lhs: [String], _ rhs: [String], weight: Int) -> Int {
        let lhsTokens = Set(lhs.flatMap { tokenize($0) })
        let rhsTokens = Set(rhs.flatMap { tokenize($0) })
        guard !lhsTokens.isEmpty, !rhsTokens.isEmpty else {
            return 0
        }

        return lhsTokens.intersection(rhsTokens).count * weight
    }
}

extension CelebrityLookalikeSearchProviding {
    func rankedMatches(for analysis: CelebrityFacialAnalysis) -> [CelebrityMatch] {
        rankedMatches(for: analysis, limit: 5)
    }
}

enum CelebrityLookalikeScoring {
    static func formattedScore(_ score: Double?) -> Int {
        guard let score, score.isFinite else {
            return 74
        }

        let normalized: Double
        if score <= 1 {
            normalized = score * 100
        } else if score <= 10 {
            normalized = score * 10
        } else {
            normalized = score
        }

        return Int(min(max(normalized.rounded(), 0), 100))
    }

    static func similarityLabel(for score: Int) -> String {
        switch score {
        case 86...:
            "excellent"
        case 74..<86:
            "good"
        case 58..<74:
            "moderate"
        default:
            "needs improvement"
        }
    }

    static func styleRecommendation(for match: CelebrityMatch) -> String {
        let label = similarityLabel(for: match.similarity)
        switch label {
        case "excellent":
            return "Prioritize this as the lead reference for haircut, grooming density, and wardrobe contrast."
        case "good":
            return "Use this as a secondary reference, especially for proportions and colour palette."
        case "moderate":
            return "Borrow only the strongest shared cues instead of copying the full aesthetic."
        default:
            return "Treat this as loose inspiration and rely more on your scan-specific grooming plan."
        }
    }

    static func sharedTraitDescriptions(
        for analysis: CelebrityFacialAnalysis,
        profile: CelebrityReferenceProfile
    ) -> [String] {
        var traits: [String] = []

        if hasOverlap(analysis.faceShape, profile.faceShape) {
            traits.append("similar \(profile.faceShape) face frame")
        }

        if hasOverlap(analysis.jaw, profile.jaw) {
            traits.append("\(profile.jaw) jaw read")
        }

        if hasOverlap(analysis.cheekbones, profile.cheekbones) {
            traits.append("\(profile.cheekbones) cheekbone cue")
        }

        if hasOverlap(analysis.eyeArea, profile.eyeArea) {
            traits.append("\(profile.eyeArea) eye area")
        }

        if hasOverlap(analysis.colouring, profile.colouring) || hasOverlap(analysis.contrast, profile.contrast) {
            traits.append("\(profile.contrast) colouring direction")
        }

        let tagOverlap = Set(analysis.aestheticTags.flatMap { tokenize($0) })
            .intersection(Set(profile.aestheticTags.flatMap { tokenize($0) }))
        traits.append(contentsOf: tagOverlap.sorted().prefix(2).map { "\($0) aesthetic cue" })

        if traits.isEmpty {
            traits = ["balanced facial proportions", "style-reference overlap", "grooming inspiration"]
        }

        return Array(traits.prefix(5))
    }

    static func similarityDescription(userValue: String?, referenceValue: String, label: String) -> String {
        guard let userValue, !tokenize(userValue).isEmpty else {
            return "Reference \(label): \(referenceValue)"
        }

        return hasOverlap(userValue, referenceValue)
            ? "Strong \(label) overlap"
            : "Partial \(label) overlap"
    }

    static func colouringDescription(
        for analysis: CelebrityFacialAnalysis,
        profile: CelebrityReferenceProfile
    ) -> String {
        let colourOverlap = hasOverlap(analysis.colouring, profile.colouring)
        let contrastOverlap = hasOverlap(analysis.contrast, profile.contrast)

        if colourOverlap && contrastOverlap {
            return "Strong \(profile.contrast) palette overlap"
        }

        if colourOverlap || contrastOverlap {
            return "Partial \(profile.contrast) palette overlap"
        }

        return "Reference palette: \(profile.colouring)"
    }
}

struct CelebrityReferenceProfile: Hashable, Sendable {
    let name: String
    let faceShape: String
    let jaw: String
    let cheekbones: String
    let eyeArea: String
    let colouring: String
    let contrast: String
    let aestheticTags: [String]
    let styleNotes: String

    static let localMockProfiles: [CelebrityReferenceProfile] = [
        CelebrityReferenceProfile(
            name: "Henry Cavill",
            faceShape: "square oval",
            jaw: "defined broad",
            cheekbones: "prominent",
            eyeArea: "defined brows focused",
            colouring: "dark brown hair cool",
            contrast: "high contrast",
            aestheticTags: ["classic", "polished", "masculine", "tailored"],
            styleNotes: "Classic hair volume, clean neckline, and tailored dark neutrals translate the strongest style cues."
        ),
        CelebrityReferenceProfile(
            name: "Jacob Elordi",
            faceShape: "long oval rectangle",
            jaw: "soft angular",
            cheekbones: "high",
            eyeArea: "soft eyes relaxed brows",
            colouring: "brunette neutral",
            contrast: "medium contrast",
            aestheticTags: ["relaxed", "editorial", "minimal", "youthful"],
            styleNotes: "Relaxed texture, open collars, and quiet basics keep the reference elevated without feeling overbuilt."
        ),
        CelebrityReferenceProfile(
            name: "Zayn Malik",
            faceShape: "compact angular oval",
            jaw: "sharp defined",
            cheekbones: "high prominent",
            eyeArea: "sharp gaze defined brows",
            colouring: "dark hair deep",
            contrast: "high contrast",
            aestheticTags: ["edgy", "groomed", "street", "sharp"],
            styleNotes: "Sharper beard edges, matte hair texture, and darker wardrobe anchors fit this reference direction."
        ),
        CelebrityReferenceProfile(
            name: "Michael B. Jordan",
            faceShape: "square oval",
            jaw: "strong clean",
            cheekbones: "supported prominent",
            eyeArea: "warm focused",
            colouring: "warm deep",
            contrast: "medium high contrast",
            aestheticTags: ["athletic", "clean", "tailored", "polished"],
            styleNotes: "Crisp grooming, fitted basics, and a bright skin finish lean into the shared aesthetic."
        ),
        CelebrityReferenceProfile(
            name: "Dev Patel",
            faceShape: "oval angular",
            jaw: "slim defined",
            cheekbones: "angular high",
            eyeArea: "soft expressive",
            colouring: "dark warm",
            contrast: "warm deep contrast",
            aestheticTags: ["artful", "textured", "relaxed", "editorial"],
            styleNotes: "Tousled hair volume, warm textures, and softer tailoring make this reference useful for styling."
        ),
        CelebrityReferenceProfile(
            name: "Henry Golding",
            faceShape: "oval balanced",
            jaw: "clean defined",
            cheekbones: "balanced high",
            eyeArea: "clean bright",
            colouring: "dark neutral",
            contrast: "medium contrast",
            aestheticTags: ["refined", "polished", "minimal", "tailored"],
            styleNotes: "Refined grooming, neat hair shape, and structured basics create the strongest translation."
        )
    ]
}

private func sharedTraitDescriptions(
    for analysis: CelebrityFacialAnalysis,
    profile: CelebrityReferenceProfile
) -> [String] {
    CelebrityLookalikeScoring.sharedTraitDescriptions(for: analysis, profile: profile)
}

private func similarityDescription(userValue: String?, referenceValue: String, label: String) -> String {
    CelebrityLookalikeScoring.similarityDescription(
        userValue: userValue,
        referenceValue: referenceValue,
        label: label
    )
}

private func colouringDescription(
    for analysis: CelebrityFacialAnalysis,
    profile: CelebrityReferenceProfile
) -> String {
    CelebrityLookalikeScoring.colouringDescription(for: analysis, profile: profile)
}

private func hasOverlap(_ lhs: String?, _ rhs: String) -> Bool {
    let lhsTokens = Set(tokenize(lhs))
    let rhsTokens = Set(tokenize(rhs))
    return !lhsTokens.isDisjoint(with: rhsTokens)
}

private func tokenize(_ value: String?) -> [String] {
    guard let value else {
        return []
    }

    return tokenize(value)
}

private func tokenize(_ value: String) -> [String] {
    value
        .lowercased()
        .replacingOccurrences(of: "_", with: " ")
        .replacingOccurrences(of: "-", with: " ")
        .split { !$0.isLetter && !$0.isNumber }
        .map(String.init)
        .filter { $0.count > 1 }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
