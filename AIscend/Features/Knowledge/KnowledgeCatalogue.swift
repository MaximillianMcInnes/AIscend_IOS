//
//  KnowledgeCatalogue.swift
//  AIscend
//
//  Routine tasks distilled from `aiscend-knowledge/` (the cleaned notes document).
//  Each task says which scan pillars, ratios and goals it serves, so the Today plan
//  can pick tasks for a user's weakest areas. Foundation-only on purpose: a content
//  file type-checks on its own with
//  `swiftc -typecheck AIscend/Features/Knowledge/*.swift`.
//

import Foundation

/// The five pillars from topic 01. The scan scores harmony, symmetry, dimorphism and
/// angularity; miscellaneous covers colouring and health indicators (skin, hair, eyes, teeth).
enum FacePillar: String, CaseIterable, Codable, Hashable, Sendable {
    case harmony
    case symmetry
    case dimorphism
    case angularity
    case miscellaneous
}

/// What the user can realistically move. Bone structure in adults is `fixed`: we teach,
/// we never promise change.
enum KnowledgeChangeability: String, Codable, Hashable, Sendable {
    /// A habit can change it over weeks (body fat, skin, sleep, posture, neck, grooming).
    case trainable
    /// Styling changes how it reads, not the feature itself (haircut, brows, beard, glasses).
    case presentation
    /// Genetics or adult bone. Education only.
    case fixed
}

/// How well the claim behind a task holds up. `limited` must be said out loud in the
/// copy (e.g. mewing and chewing for adult bone change, see review-needed.md R-xx).
enum KnowledgeEvidence: String, Codable, Hashable, Sendable {
    case established
    case mixed
    case limited
}

enum KnowledgeGoal: String, CaseIterable, Codable, Hashable, Sendable {
    case leanerFace
    case sharperJaw
    case eyeArea
    case clearSkin
    case hair
    case grooming
    case teeth
    case posture
    case fitness
    case debloat
    case sleep
    case confidence
}

enum KnowledgeCadence: String, Codable, Hashable, Sendable {
    case daily
    case weekly
    case oneOff
}

enum KnowledgeSlot: String, Codable, Hashable, Sendable {
    case morning
    case daytime
    case evening
    case anytime
}

/// Which knowledge-base topic files a catalogue group was built from.
enum KnowledgeGroup: String, CaseIterable, Codable, Hashable, Sendable {
    case eyesBrows          // 08, 09, 10 (nose: education + presentation only)
    case lowerFace          // 13, 14, 15
    case skinTeeth          // 16, 17
    case hairGrooming       // 11, 12, 01 colouring
    case bodyComposition    // 06, 07
    case sleepMindset       // 03, 04
    case structure          // 01 ratios, 02, 05
}

struct KnowledgeTask: Identifiable, Hashable, Sendable {
    /// Stable, dotted, lowercase: `eyes.cold-spoon-depuff`. Never rename once shipped.
    let id: String
    let group: KnowledgeGroup
    /// Verb first, at most 32 characters: "Cool your under-eyes".
    let title: String
    /// Cendi's one-line why, second person, at most 90 characters, no medical claims.
    let cendiLine: String
    /// 1 to 4 short steps.
    let steps: [String]
    let minutes: Int
    let cadence: KnowledgeCadence
    let slot: KnowledgeSlot
    let pillars: [FacePillar]
    /// Scan ratio keys this task serves, e.g. `canthal_tilt`, `fwhr`, `jaw_frontal_angle`.
    /// Empty for general habits.
    let metricKeys: [String]
    let goals: [KnowledgeGoal]
    let changeability: KnowledgeChangeability
    let evidence: KnowledgeEvidence
    /// Safety content (sunscreen, sleep apnea signs, when to see a doctor) is always free.
    let isSafety: Bool
    /// Source in the knowledge base: `topics/08-eye-area-under-eyes.md#under-eye-colour`.
    let source: String
    /// review-needed.md items this task touches, e.g. ["R-12"].
    let reviewIDs: [String]
    /// Shown under the steps when set: limits, who should skip it, when to see a professional.
    let caution: String?
}

enum KnowledgeCatalogue {
    /// Every task. Each group lives in its own `KnowledgeCatalogue+<Group>.swift`.
    static let all: [KnowledgeTask] = eyesBrows + lowerFace + skinTeeth + hairGrooming
        + bodyComposition + sleepMindset + structure

    static func task(_ id: String) -> KnowledgeTask? { all.first { $0.id == id } }

    /// Problems with the catalogue, empty when it is valid. Checked by the unit tests.
    static func validationProblems(_ tasks: [KnowledgeTask] = all) -> [String] {
        var problems: [String] = []
        var seen = Set<String>()
        for t in tasks {
            if !seen.insert(t.id).inserted { problems.append("\(t.id): duplicate id") }
            if t.id != t.id.lowercased() || t.id.contains(" ") { problems.append("\(t.id): id must be lowercase, no spaces") }
            if t.title.isEmpty || t.title.count > 32 { problems.append("\(t.id): title must be 1-32 characters") }
            if t.cendiLine.isEmpty || t.cendiLine.count > 90 { problems.append("\(t.id): cendiLine must be 1-90 characters") }
            if !(1...4).contains(t.steps.count) { problems.append("\(t.id): needs 1-4 steps") }
            if !(1...90).contains(t.minutes) { problems.append("\(t.id): minutes must be 1-90") }
            if t.pillars.isEmpty && t.goals.isEmpty { problems.append("\(t.id): tag at least one pillar or goal") }
            if !t.source.hasPrefix("topics/") { problems.append("\(t.id): source must point into topics/") }
            if t.changeability == .fixed { problems.append("\(t.id): a task can't target a fixed feature; teach it in a lesson instead") }
            if t.evidence == .limited && t.caution == nil { problems.append("\(t.id): limited evidence needs a caution") }
            let text = " " + ([t.title, t.cendiLine, t.caution ?? ""] + t.steps).joined(separator: " ").lowercased()
            for word in [" cure", "guaranteed", "permanently", "% of people"] where text.contains(word) {
                problems.append("\(t.id): avoid \"\(word)\"")
            }
            if text.range(of: #"top \d"#, options: .regularExpression) != nil { problems.append("\(t.id): no \"Top N%\" claims") }
        }
        return problems
    }
}
