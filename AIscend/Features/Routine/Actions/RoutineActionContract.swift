//
//  RoutineActionContract.swift
//  AIscend
//
//  What a routine checkbox has to carry before the app will show it.
//
//  An analysis category ("Facial harmony") or an outcome ("Improve your jawline") is
//  not a task: nobody can tick it off, and it invites promises the app can't keep.
//  Every generated, fallback or migrated task goes through `RoutineActionValidator`;
//  anything that fails is dropped (new plans) or retired (saved plans) instead of shown.
//

import Foundation

/// The five answers every routine action gives the user.
struct RoutineActionGuidance: Codable, Hashable, Sendable {
    /// What to do, specific enough to start without asking.
    var howTo: String
    /// When, or how often ("Each morning after washing", "Once a week, same day").
    var cadence: String
    /// The scan observation or user goal this answers.
    var basis: String
    /// What counts as done for this cadence.
    var doneWhen: String
    /// What it can realistically change, including what it can't.
    var benefit: String

    var firestorePayload: [String: Any] {
        [
            "howTo": howTo,
            "cadence": cadence,
            "basis": basis,
            "doneWhen": doneWhen,
            "benefit": benefit
        ]
    }

    init(howTo: String, cadence: String, basis: String, doneWhen: String, benefit: String) {
        self.howTo = howTo
        self.cadence = cadence
        self.basis = basis
        self.doneWhen = doneWhen
        self.benefit = benefit
    }

    init?(firestore value: Any?) {
        guard let map = value as? [String: Any],
              let howTo = map["howTo"] as? String,
              let cadence = map["cadence"] as? String,
              let basis = map["basis"] as? String,
              let doneWhen = map["doneWhen"] as? String,
              let benefit = map["benefit"] as? String
        else { return nil }
        self.init(howTo: howTo, cadence: cadence, basis: basis, doneWhen: doneWhen, benefit: benefit)
    }
}

enum RoutineActionKind: Sendable {
    /// A verb-led action ("Re-edge your beard neckline").
    case action
    /// A step from the user's own saved product routine; the title is the product they chose.
    case productStep
}

struct RoutineActionViolation: Hashable, Sendable, CustomStringConvertible {
    enum Rule: String, Sendable {
        /// No how / when / why / done / benefit.
        case missingGuidance
        /// A guidance field is empty or too thin to act on.
        case incompleteGuidance
        /// An outcome or analysis category phrased as a task ("Improve facial harmony").
        case vagueOutcome
        /// Only a feature or category name ("Jawline Daily").
        case featureNameOnly
        /// Doesn't start with something the user does.
        case notAnAction
        /// Turns raising a score into a checkbox.
        case scoreTarget
        /// Claims to change bone or fixed facial structure.
        case structuralClaim
        /// Promises a guaranteed or permanent result.
        case overpromise
    }

    let rule: Rule
    let detail: String

    var description: String { "\(rule.rawValue): \(detail)" }
}

enum RoutineActionValidator {
    static func violations(
        title: String,
        guidance: RoutineActionGuidance?,
        kind: RoutineActionKind = .action
    ) -> [RoutineActionViolation] {
        var found: [RoutineActionViolation] = []
        let normalizedTitle = normalize(title)

        if normalizedTitle.isEmpty {
            return [RoutineActionViolation(rule: .notAnAction, detail: "empty title")]
        }

        for pattern in vagueOutcomePatterns where matches(normalizedTitle, pattern) {
            found.append(RoutineActionViolation(rule: .vagueOutcome, detail: title))
            break
        }

        if featureNames.contains(strippingCadenceWords(normalizedTitle)) {
            found.append(RoutineActionViolation(rule: .featureNameOnly, detail: title))
        }

        if kind == .action, !startsWithAction(normalizedTitle) {
            found.append(RoutineActionViolation(rule: .notAnAction, detail: title))
        }

        if matches(normalizedTitle, scoreTargetPattern) {
            found.append(RoutineActionViolation(rule: .scoreTarget, detail: title))
        }

        guard let guidance else {
            found.append(RoutineActionViolation(rule: .missingGuidance, detail: title))
            return found
        }

        let fields: [(String, String)] = [
            ("howTo", guidance.howTo),
            ("cadence", guidance.cadence),
            ("basis", guidance.basis),
            ("doneWhen", guidance.doneWhen),
            ("benefit", guidance.benefit)
        ]
        for (name, value) in fields where value.trimmingCharacters(in: .whitespacesAndNewlines).count < minimumFieldLength {
            found.append(RoutineActionViolation(rule: .incompleteGuidance, detail: name))
        }
        if normalize(guidance.doneWhen) == normalize(guidance.howTo) {
            found.append(RoutineActionViolation(rule: .incompleteGuidance, detail: "doneWhen repeats howTo"))
        }

        let claimText = [title, guidance.howTo, guidance.benefit].joined(separator: ". ")
        for sentence in sentences(in: claimText) where !isNegated(sentence) {
            if structuralClaimPatterns.contains(where: { matches(sentence, $0) }) {
                found.append(RoutineActionViolation(rule: .structuralClaim, detail: sentence))
            }
            if matches(sentence, overpromisePattern) {
                found.append(RoutineActionViolation(rule: .overpromise, detail: sentence))
            }
        }

        return found
    }

    static func isValid(
        title: String,
        guidance: RoutineActionGuidance?,
        kind: RoutineActionKind = .action
    ) -> Bool {
        violations(title: title, guidance: guidance, kind: kind).isEmpty
    }

    // MARK: Rules

    private static let minimumFieldLength = 8

    /// Outcomes, analysis categories and "work on X" phrasings. Checked on the title only.
    private static let vagueOutcomePatterns: [String] = [
        #"\b(facial )?harmony\b"#,
        #"^(do(?! \d)|improve|work on|fix|enhance|boost|optimi[sz]e|maximi[sz]e|increase|raise|refine|perfect|upgrade|level up|focus on|target|prioriti[sz]e|better|sharpen|define|balance)\b.*\b(appearance|attractiveness|looks?|proportions?|jaw ?line|jaw|face|facial|symmetry|presentation|framing|aesthetics?|features?|profile|skin|skin ?care|glow ?up|thirds|cheekbones?|chin|eyes?|lips?|nose)\b"#,
        #"^do (your )?(skin ?care|routine|grooming)\b"#,
        #"\b(presentation cue|highest[ -]payoff|compounding habit|look better|be more attractive|glow ?up)\b"#
    ]

    /// Raising a score is a result, not something to tick off.
    private static let scoreTargetPattern =
        #"\b(improve|raise|increase|boost|hit|reach|get|push)\b.*\b(score|rating|points|/100)\b"#

    /// Affirmative claims that a routine changes bone or fixed structure.
    private static let structuralClaimPatterns: [String] = [
        #"\bmew(ing)?\b"#,
        #"\b(reshape|remodel|restructure)\b.*\b(jaw|face|skull|chin|nose|cheekbones?|bone|maxilla)\b"#,
        #"\b(grow|widen|lengthen|enlarge|expand|move)\b.*\b(jaw ?bone|jaw|chin|cheekbones?|maxilla|palate|skull|bone)\b"#,
        #"\bchange\b.*\b(bone|skull|jaw ?bone|face shape|bone structure)\b"#,
        #"\bjaw ?(exerciser|exercise|workout)s?\b"#,
        #"\bfacial (exercise|yoga|workout)s?\b"#,
        #"\b(mastic|jawline) gum\b"#
    ]

    private static let overpromisePattern = #"\b(guarantee[ds]?|permanent(ly)?|100%|forever)\b"#

    /// Feature and category names that can't be a task on their own, with or without a cadence.
    private static let featureNames: Set<String> = [
        "facial harmony", "harmony", "symmetry", "facial symmetry", "jaw", "jawline", "jaw line",
        "jaw definition", "side jaw definition", "chin", "chin length", "chin width", "chin shape",
        "jaw taper", "ramus", "lower jaw", "gonial angle", "bite", "facial convexity",
        "skincare", "skin care", "skin", "skin quality", "eyes", "eyes & brows", "eye spacing",
        "eye shape", "brows", "brow colour", "brow tilt", "brow position", "brow shape",
        "brow symmetry", "canthal tilt", "lips", "lip balance", "mouth width", "lip fullness",
        "cupid's bow", "lip colour", "nose", "nose width", "nose length", "nose symmetry",
        "nose bump", "nose shape", "brow ridge", "hair", "hair & beard", "side profile",
        "phenotype", "maintenance", "appearance", "proportions", "face shape",
        "facial width-to-height", "face length", "cheekbones", "cheekbone prominence",
        "facial thirds", "philtrum balance", "contrast", "undertone", "colour season",
        "lower-third presentation", "side-profile presentation", "eye-area presentation",
        "overall presentation"
    ].reduce(into: Set<String>()) { $0.insert(normalize($1)) }

    private static let cadenceWords: Set<String> = [
        "daily", "weekly", "am", "pm", "morning", "evening", "routine", "plan", "check",
        "focus", "work", "insight", "task"
    ]

    /// First words of a title that name something the user does.
    private static let actionVerbs: Set<String> = [
        "apply", "ask", "avoid", "balm", "book", "brush", "buff", "build", "check", "choose",
        "clean", "cleanse", "clear", "comb", "compare", "complete", "curl", "cut", "drink",
        "eat", "fill", "get", "go", "hold", "keep", "leave", "level", "log", "map", "match",
        "moisturise", "moisturize", "open", "pat", "photo-check", "photograph", "pick", "plan",
        "prep", "preview", "put", "re-edge", "read", "remove", "rescan", "reset", "review",
        "rinse", "scan", "set", "shape", "shave", "shoot", "skip", "sleep", "stand", "start",
        "style", "swap", "take", "taper", "tidy", "tint", "trim", "try", "tweeze", "use",
        "walk", "wash", "wear", "weigh", "write", "stretch", "spend", "stop", "silence",
        "refill", "stack", "turn", "dim", "prepare", "lay"
    ]

    private static func startsWithAction(_ normalizedTitle: String) -> Bool {
        let words = normalizedTitle.split(separator: " ").map(String.init)
        guard let first = words.first else { return false }
        if actionVerbs.contains(first) { return true }
        // "Do 2 sets of 10 chin tucks" is specific; "Do skincare" is not.
        if first == "do", let next = words.dropFirst().first, next.first?.isNumber == true {
            return true
        }
        return false
    }

    // MARK: Text helpers

    private static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: #"[^a-z0-9'&/%+\- ]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func strippingCadenceWords(_ normalizedTitle: String) -> String {
        normalizedTitle
            .split(separator: " ")
            .map(String.init)
            .filter { !cadenceWords.contains($0) }
            .joined(separator: " ")
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func sentences(in text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet(charactersIn: ".;!?\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// "It won't change bone shape" states a limit; it isn't a claim.
    private static func isNegated(_ sentence: String) -> Bool {
        matches(sentence, #"\b(not|never|no|won't|can't|cannot|doesn't|don't|isn't|without)\b"#)
    }
}
