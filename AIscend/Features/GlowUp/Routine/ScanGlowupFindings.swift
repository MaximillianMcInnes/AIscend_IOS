//
//  ScanGlowupFindings.swift
//  AIscend
//
//  Turns the face-scan backend's classification labels into glow-up actions.
//  Every rule below keys off a field and a literal value the current backend
//  actually returns (see the scan response contract: `data.front_profile`,
//  `data.side_profile`, `data.colouring`, `data.Scores`). Values are matched
//  exactly, including the backend's own spellings ("Asymetical", "razer sharp").
//
//  A finding only becomes a routine task through a `GlowupAction`: a verb-led
//  thing the user does, with how, when, done-when and an honest benefit. Photo
//  framing tips, one-off barber requests and "stop doing X" advice stay in the
//  finding's `note` (shown with the analysis), never as a checkbox. Nothing here
//  claims to change bone or fixed structure.
//
//  Deliberately not used:
//  - `side_profile.face.chin_projection`: the backend measures it against a line
//    that already ends at the chin, so it is effectively always "Projected".
//  - `side_profile.face.maxilla`: not produced by the active pipeline.
//  - `ratios.facial_thirds`: the public average is ~33.33 for every valid scan.
//  - numeric `jaw_width` / `bigonial_width`: raw landmark distances, not labels.
//

import Foundation

/// A concrete thing to do about a finding.
struct GlowupAction: Hashable, Sendable {
    /// Verb-led, e.g. "Re-edge your beard neckline".
    let title: String
    let howTo: String
    /// Overrides the cadence the task's frequency implies ("Each time you trim").
    let cadence: String?
    let doneWhen: String
    /// What it realistically changes, and what it doesn't.
    let benefit: String
    /// Routine grouping when it differs from the finding's (leanness under a jaw finding).
    let category: ScanRoutineTaskCategory?

    init(
        _ title: String,
        how: String,
        cadence: String? = nil,
        done: String,
        benefit: String,
        category: ScanRoutineTaskCategory? = nil
    ) {
        self.title = title
        self.howTo = how
        self.cadence = cadence
        self.doneWhen = done
        self.benefit = benefit
        self.category = category
    }

    /// Shared actions collapse into one task even when several findings trigger them.
    var dedupeKey: String { title.scanGlowupKey }

    func guidance(basis: String, frequency: ScanRoutineTaskFrequency) -> RoutineActionGuidance {
        RoutineActionGuidance(
            howTo: howTo,
            cadence: cadence ?? frequency.defaultCadenceText,
            basis: basis,
            doneWhen: doneWhen,
            benefit: benefit
        )
    }
}

/// One scan result that produced a glow-up action (or a strength worth keeping).
struct ScanGlowupFinding: Hashable, Sendable {
    enum Kind: String, Hashable, Sendable {
        /// Below target: can become daily/weekly tasks when it has an action.
        case improve
        /// Already in a good range: shown as a strength, no task.
        case keep
        /// Neutral information the user can act on (e.g. colour palette): insight only.
        case info
    }

    let feature: String
    /// The backend JSON path the value came from, e.g. `front_profile.eyes.eyebrow_tilt`.
    let path: String
    /// The backend's literal value, e.g. `negative`.
    let value: String
    let kind: Kind
    let category: ScanRoutineTaskCategory
    let priority: ScanRoutineTaskPriority
    /// The observation, in plain language.
    let insight: String
    /// Advice that isn't a recurring task (barber requests, photo framing, what to stop doing).
    let note: String?
    let daily: GlowupAction?
    let weekly: GlowupAction?
    /// The cadence the daily action runs on (`.am` for the morning skin baseline).
    let dailyFrequency: ScanRoutineTaskFrequency

    var dailyAction: String? { daily?.howTo }
    var weeklyAction: String? { weekly?.howTo }

    /// Something concrete to say about this finding, task or not.
    var tipText: String? { daily?.howTo ?? weekly?.howTo ?? note }

    /// Why a task from this finding exists: the observed value plus what it means.
    var basis: String {
        let observed = value.contains("/100")
            ? "\(feature) scored \(value) on your scan."
            : "Your scan read \(feature.lowercased()) as “\(value)”."
        return "\(observed) \(insight)"
    }

    /// Stable per-path-and-value key, so two findings from one field (e.g. different
    /// left and right brow types) never collide.
    var linkedFeature: String {
        "\(path).\(value.scanGlowupKey)"
    }

    var section: GlowupSectionKey {
        switch category {
        case .facialHarmony, .hair: .haircut
        case .eyes: .eyebrow
        case .lips: .lip
        case .jaw: .jaw
        case .sideProfile, .nose: .side
        case .skincareAM, .skincarePM, .skincareWeekly, .skincareInsights: .skin
        case .phenotype, .maintenance: .general
        }
    }

    /// The routine group a task from this finding belongs to. Facial harmony is an
    /// analysis category, so its framing actions are grouped under hair and beard.
    func taskCategory(for action: GlowupAction) -> ScanRoutineTaskCategory {
        if let category = action.category { return category }
        return category == .facialHarmony ? .hair : category
    }
}

extension ScanRoutineTaskFrequency {
    var defaultCadenceText: String {
        switch self {
        case .am: "Every morning"
        case .pm: "Every evening"
        case .daily: "Every day"
        case .weekly: "Once a week, on a day you pick"
        case .insight: "When it's useful"
        }
    }
}

enum ScanGlowupFindings {
    /// All findings for a scan, in priority order (high first), improvements before strengths.
    static func findings(in payload: ScanPayload) -> [ScanGlowupFinding] {
        let labelFindings = labelRules.flatMap { $0.findings(in: payload) }
        let all = labelFindings + seasonalPaletteFindings(in: payload) + skinScoreFindings(in: payload)
        return all.enumerated()
            .sorted { lhs, rhs in
                let l = (kindRank(lhs.element.kind), priorityRank(lhs.element.priority), lhs.offset)
                let r = (kindRank(rhs.element.kind), priorityRank(rhs.element.priority), rhs.offset)
                return l < r
            }
            .map(\.element)
    }

    /// The current action for a saved task, found from the field and value it was generated
    /// from (`linkedFeature`) and its cadence. Used to upgrade tasks saved by older versions.
    static func currentAction(
        linkedFeature: String,
        frequency: ScanRoutineTaskFrequency
    ) -> (finding: ScanGlowupFinding, action: GlowupAction)? {
        for rule in labelRules {
            for value in rule.values {
                let finding = rule.finding(value: value)
                guard finding.linkedFeature == linkedFeature else { continue }
                let action = frequency == .weekly ? finding.weekly : finding.daily
                return action.map { (finding, $0) }
            }
        }
        return nil
    }

    private static func kindRank(_ kind: ScanGlowupFinding.Kind) -> Int {
        switch kind {
        case .improve: 0
        case .info: 1
        case .keep: 2
        }
    }

    private static func priorityRank(_ priority: ScanRoutineTaskPriority) -> Int {
        switch priority {
        case .high: 0
        case .medium: 1
        case .low: 2
        }
    }
}

// MARK: - Shared actions

/// Repeated on purpose so findings that share a cause (soft jaw, flat cheekbones,
/// soft side profile) collapse into one task instead of three copies.
enum GlowupSharedAction {
    static let walkSteps = GlowupAction(
        "Walk 8,000+ steps",
        how: "Get to at least 8,000 steps today; Apple Health counts them. If you carry extra body fat and want to lose it, also eat about 300–500 kcal under maintenance with protein at every meal. Skip the deficit if you're under 18, underweight, or have a history of disordered eating.",
        done: "Your step count passes 8,000 today.",
        benefit: "Over weeks, lower body fat lets jaw and cheekbone edges show more. It won't change bone shape, and does little if you're already lean.",
        category: .maintenance
    )
    static let weeklyWeighIn = GlowupAction(
        "Weigh in and take a front and side photo",
        how: "Same morning each week, before eating: weigh yourself, then take one front and one side photo in the same light. If you're cutting, aim for about 0.5% of bodyweight a week; faster tends to make the face look drawn.",
        cadence: "Once a week, same morning",
        done: "Weight logged and both photos taken.",
        benefit: "Shows whether the change is actually happening, so you can adjust before your next scan.",
        category: .maintenance
    )
    static let eveningSaltAlcohol = GlowupAction(
        "Keep salt and alcohol low after 7 pm",
        how: "Skip salty takeaways, crisps and alcohol in the evening, drink water through the day, and give yourself 7–9 hours in bed.",
        cadence: "Every evening",
        done: "No salty food or alcohol after 7 pm today.",
        benefit: "Less overnight water retention, so the jaw edge reads sharper the next morning. It's a day-to-day effect.",
        category: .maintenance
    )
    static let beardNeckline = GlowupAction(
        "Re-edge your beard neckline",
        how: "Trim the neckline 1–2 finger-widths above the Adam's apple, then clean up both sides so they match. Clean-shaven? Shave the neck instead.",
        cadence: "Every 5–7 days",
        done: "Neckline trimmed and both sides level.",
        benefit: "Separates jaw from neck so the jaw line isn't blurred by stubble. Visible the same day.",
        category: .jaw
    )
    static let progressPhoto = GlowupAction(
        "Take your matched progress photo",
        how: "Face a window, phone at eye level, arm's length or the 2x lens, neutral expression. Use the same spot and time of day as last week.",
        cadence: "Once a week, same day",
        done: "One front photo taken in the same setup as last week.",
        benefit: "Keeps week-to-week comparisons and your next scan fair, so you see real change rather than lighting changes.",
        category: .maintenance
    )
    static let chinTucks = GlowupAction(
        "Do 2 sets of 10 chin tucks",
        how: "Sit or stand tall, glide your chin straight back (not down), hold 3 seconds, release. Through the day, keep your ears stacked over your shoulders.",
        done: "Both sets done today.",
        benefit: "Trains neck posture so your chin sits further forward in side photos. It doesn't move or reshape the jaw bone.",
        category: .sideProfile
    )
    static let lipBalm = GlowupAction(
        "Balm your lips morning and night",
        how: "Dampen your lips, then apply an occlusive balm or petrolatum. Use an SPF lip balm when you're outdoors.",
        cadence: "Morning and before bed",
        done: "Balm applied both times today.",
        benefit: "Hydrated, smooth lips reflect more light and read fuller within days. Lip size doesn't change.",
        category: .lips
    )
    static let lipBuff = GlowupAction(
        "Gently buff your lips",
        how: "Wet a soft toothbrush and buff your lips for 10–15 seconds, then apply balm straight away. Skip it if they're cracked or sore.",
        cadence: "Once a week",
        done: "Lips buffed and balmed once this week.",
        benefit: "Removes flaky skin so lips look smoother and balm works better.",
        category: .lips
    )
    static let styleHeightTightSides = GlowupAction(
        "Style height on top, keep the sides flat",
        how: "Blow-dry the top upward, work in a little matte paste or clay, and push it up into a textured crop or quiff. Keep the sides flat; skip heavy fringes and puffy beard sides that add width.",
        cadence: "Each morning when you style your hair",
        done: "Hair styled with height on top and flat sides before you go out.",
        benefit: "Makes the face read longer and narrower in photos the same day. Your face shape itself doesn't change.",
        category: .hair
    )
    static let styleFullerSides = GlowupAction(
        "Style moderate volume on top, fuller sides",
        how: "Keep top volume moderate (no tall quiff) and let the side hair sit full rather than slicked flat. A light textured fringe brushed forward shortens the face visually.",
        cadence: "Each morning when you style your hair",
        done: "Hair styled with a moderate top and fuller sides.",
        benefit: "Reduces how long the face reads in photos; reversible any day.",
        category: .hair
    )
    static let chinLongerThanCheeks = GlowupAction(
        "Trim your cheeks shorter than your chin",
        how: "When you trim, leave chin hair 2–3 mm longer than the cheeks and shape it so the beard is longest at the bottom of the chin.",
        cadence: "Each time you trim, about weekly",
        done: "Beard trimmed with the chin left longer than the cheeks.",
        benefit: "Adds a little visual length and forward projection to the lower face; fully reversible.",
        category: .jaw
    )
    static let chinShortest = GlowupAction(
        "Trim your chin hair shortest",
        how: "Trim the chin first, shorter than the cheeks, then match the sides to it. Skip goatee shapes and carry beard fullness on the cheeks instead.",
        cadence: "Each time you trim, about weekly",
        done: "Beard trimmed with the chin as the shortest part.",
        benefit: "Keeps a long lower face or chin from reading longer; reversible.",
        category: .jaw
    )
    static let levelGroomingLines = GlowupAction(
        "Level your brows, beard line and parting",
        how: "Take one straight-on photo in even light. Check that brows, beard line and hair parting sit level on both sides, then trim only the longer or higher side. Never grow the other side to match.",
        cadence: "Once a week",
        done: "Photo checked and any uneven side trimmed.",
        benefit: "Uneven grooming lines exaggerate asymmetry; matched lines make the face read more even in photos. It doesn't change bone asymmetry.",
        category: .hair
    )
    static let brushBrowsUp = GlowupAction(
        "Brush your brows up and out with gel",
        how: "Brush clear brow gel up and outward so the tail hairs don't hang below the brow line. Trim any long hairs that hang onto the lid.",
        cadence: "Each morning",
        done: "Brows brushed and set with gel today.",
        benefit: "Lifts the brow line so the eye area reads more open and less tired; same-day and reversible.",
        category: .eyes
    )
    static let curlLashes = GlowupAction(
        "Curl your upper lashes",
        how: "Clamp a lash curler at the base of the upper lashes for 5 seconds, then halfway along for 3 seconds. Don't rub your eyes through the day.",
        cadence: "Each morning",
        done: "Lashes curled this morning.",
        benefit: "Opens the eye visually and lifts the outer corner for the day.",
        category: .eyes
    )
    static let matchBrows = GlowupAction(
        "Match your brows to the shorter side",
        how: "In a straight-on photo, mark each brow's start (above the nose wing) and end (on the line from nose wing to outer eye corner) with a pencil. Trim or tweeze only the longer or higher side.",
        cadence: "Once a week",
        done: "Both brows checked in a photo and the uneven side tidied.",
        benefit: "Brows are the easiest facial asymmetry to even out; the difference shows in photos straight away.",
        category: .eyes
    )
    static let moustacheClearOfLips = GlowupAction(
        "Trim your moustache clear of your lips",
        how: "Trim the moustache so it sits just above the lip line, with the outline of the top lip and the corners of the mouth visible.",
        cadence: "Every few days, or when it reaches the lip",
        done: "Moustache trimmed above the lip line.",
        benefit: "Shows the whole top lip and cupid's bow, so the mouth reads fuller and more defined.",
        category: .lips
    )
}

// MARK: - Label rules

private struct LabelRule {
    let feature: String
    let path: [String]
    let values: [String]
    let kind: ScanGlowupFinding.Kind
    let category: ScanRoutineTaskCategory
    let priority: ScanRoutineTaskPriority
    let insight: String
    let note: String?
    let daily: GlowupAction?
    let weekly: GlowupAction?

    init(
        _ feature: String,
        _ path: [String],
        _ values: [String],
        kind: ScanGlowupFinding.Kind = .improve,
        category: ScanRoutineTaskCategory,
        priority: ScanRoutineTaskPriority = .low,
        insight: String,
        note: String? = nil,
        daily: GlowupAction? = nil,
        weekly: GlowupAction? = nil
    ) {
        self.feature = feature
        self.path = path
        self.values = values
        self.kind = kind
        self.category = category
        self.priority = priority
        self.insight = insight
        self.note = note
        self.daily = daily
        self.weekly = weekly
    }

    func findings(in payload: ScanPayload) -> [ScanGlowupFinding] {
        guard let raw = payload.scanGlowupString(at: path) else {
            return []
        }

        // `eyebrow_type` is "<left> / <right>" when the brows differ; check each side.
        let candidates = [raw] + raw.components(separatedBy: "/").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let matched = values.filter { value in
            candidates.contains { $0.scanGlowupKey == value.scanGlowupKey }
        }

        return matched.map(finding(value:))
    }

    func finding(value: String) -> ScanGlowupFinding {
        ScanGlowupFinding(
            feature: feature,
            path: path.joined(separator: "."),
            value: value,
            kind: kind,
            category: category,
            priority: priority,
            insight: insight,
            note: note,
            daily: kind == .improve ? daily : nil,
            weekly: kind == .improve ? weekly : nil,
            dailyFrequency: .daily
        )
    }
}

private let face = ["front_profile", "face"]
private let eyes = ["front_profile", "eyes"]
private let lips = ["front_profile", "lips"]
private let jaw = ["front_profile", "jaw_area"]
private let side = ["side_profile", "face"]
private let nose = ["side_profile", "nose"]
private let colouring = ["colouring"]

private let labelRules: [LabelRule] = [
    // MARK: Face shape -> haircut
    LabelRule(
        "Face shape", face + ["face_shape"], ["Round"],
        category: .hair, priority: .medium,
        insight: "Round faces have similar width and length with soft angles. Height on top with tight sides lengthens the outline.",
        note: "At your next cut (every 3–4 weeks) ask for a low or mid taper with 5–10 cm of textured length on top. Keep any stubble fuller at the chin than the cheeks.",
        daily: GlowupSharedAction.styleHeightTightSides
    ),
    LabelRule(
        "Face shape", face + ["face_shape"], ["Rectangular", "Oblong"],
        category: .hair, priority: .medium,
        insight: "A long face looks longer with tall hair and skin-tight sides. Side fullness and some forehead coverage balance the length.",
        note: "At the barber ask for scissor-cut sides (no skin fade) and a lower, forward-textured top. Keep any beard short at the chin and fuller on the cheeks.",
        daily: GlowupSharedAction.styleFullerSides
    ),
    LabelRule(
        "Face shape", face + ["face_shape"], ["Diamond"],
        category: .hair,
        insight: "Diamond faces are widest at the cheekbones, with a narrower forehead and chin. Fullness at forehead and chin level balances them.",
        note: "Ask for medium-length sides and a fuller fringe. Chin stubble adds width to a narrow chin.",
        daily: GlowupAction(
            "Style a textured fringe or side-swept top",
            how: "Brush the front forward or to one side so it covers part of the forehead, and keep some length at the sides. Very tight sides make the cheekbones look wider.",
            cadence: "Each morning when you style your hair",
            done: "Hair styled with forehead coverage and medium-length sides.",
            benefit: "Balances width at the cheekbones with fullness at forehead level in photos; reversible."
        )
    ),
    LabelRule(
        "Face shape", face + ["face_shape"], ["Triangular"],
        category: .hair,
        insight: "The jaw is wider than the forehead. Volume up top balances the base.",
        note: "Ask for a fuller top and keep only the sides below the temples short. Keep the beard tight on the jaw.",
        daily: GlowupAction(
            "Style volume on top and at the temples",
            how: "Blow-dry the top and temple area upward for volume and keep the jaw area light. Avoid a wide, bushy beard along the jawline.",
            cadence: "Each morning when you style your hair",
            done: "Hair styled with volume on top and at the temples.",
            benefit: "Adds width up top to balance a wider jaw in photos; reversible."
        )
    ),
    LabelRule(
        "Face shape", face + ["face_shape"], ["Oval", "Square"], kind: .keep,
        category: .hair,
        insight: "This outline suits most cuts. Short-to-medium hair with clean sides shows it best; avoid long hair hiding the jaw."
    ),

    // MARK: Proportions -> hair, beard and leanness
    LabelRule(
        "Facial width-to-height", face + ["FWHR"], ["too wide"],
        category: .facialHarmony, priority: .medium,
        insight: "Your face reads wide for its mid-face height (FWHR above 2.5). Lower facial fat and narrow-looking hair framing reduce the width read.",
        daily: GlowupSharedAction.styleHeightTightSides,
        weekly: GlowupSharedAction.weeklyWeighIn
    ),
    LabelRule(
        "Facial width-to-height", face + ["FWHR"], ["too narrow"],
        category: .facialHarmony,
        insight: "Your face reads narrow for its height (FWHR below 1.6). Side volume and cheek stubble add visual width.",
        note: "At the barber ask for scissor-over-comb sides instead of a zero fade, and try a side part.",
        daily: GlowupAction(
            "Style your hair with fuller sides",
            how: "Let side hair keep some volume instead of skin-tight sides, and keep short boxed stubble (2–3 mm) on the cheeks if you grow facial hair.",
            cadence: "Each morning when you style your hair",
            done: "Hair styled with visible side volume.",
            benefit: "Adds visual width to a narrow face in photos; reversible.",
            category: .hair
        )
    ),
    LabelRule(
        "Face length", face + ["width_height"], ["face too long"],
        category: .facialHarmony, priority: .medium,
        insight: "Your face height is large relative to width (above 1.8). Tall hairstyles exaggerate it.",
        daily: GlowupSharedAction.styleFullerSides,
        weekly: GlowupAction(
            "Compare a fringe photo with last week's",
            how: "Style a textured fringe or side-swept top once this week, take a front photo in your usual setup, and put it next to last week's.",
            cadence: "Once a week",
            done: "Fringe photo taken and compared.",
            benefit: "Shows whether forehead coverage balances your face length before you change your cut.",
            category: .hair
        )
    ),
    LabelRule(
        "Face length", face + ["width_height"], ["face too short"],
        category: .facialHarmony, priority: .medium,
        insight: "Your face height is small relative to width (below 1.2). Height on top and chin length add vertical balance.",
        daily: GlowupSharedAction.styleHeightTightSides,
        weekly: GlowupSharedAction.chinLongerThanCheeks
    ),
    LabelRule(
        "Cheekbones", face + ["cheekbones"], ["low set", "medium set"],
        category: .facialHarmony,
        insight: "Your cheekbones sit lower on the face. The bone won't move, but lower facial fat and top-front lighting make them read higher.",
        note: "For photos, face a window or have the light slightly above you; it casts the under-cheekbone shadow.",
        daily: GlowupSharedAction.walkSteps
    ),
    LabelRule(
        "Cheekbone prominence", face + ["cheekbone_prominence"], ["flat"],
        category: .facialHarmony, priority: .medium,
        insight: "Cheek width is close to eye width, so the cheekbones read flat. This is mostly a soft-tissue and lighting effect.",
        daily: GlowupSharedAction.walkSteps,
        weekly: GlowupAction(
            "Trim your sideburns short",
            how: "Trim sideburns to about mid-ear and keep side hair tight above the cheekbones so the cheek line isn't covered.",
            cadence: "Once a week",
            done: "Sideburns trimmed this week.",
            benefit: "Uncovers the cheekbone line so it reads more clearly; reversible.",
            category: .hair
        )
    ),
    LabelRule(
        "Facial thirds", face + ["facial_thirds"], ["upper face too large"],
        category: .hair, priority: .medium,
        insight: "Your forehead third is larger than the others. Hair that covers part of the forehead rebalances the thirds.",
        note: "Ask the barber for a crop or fringe that sits 1–3 cm over the forehead.",
        daily: GlowupAction(
            "Style your hair forward over the forehead",
            how: "Brush the front forward into a textured fringe or forward crop that covers 1–3 cm of the forehead. Avoid slicked-back styles.",
            cadence: "Each morning when you style your hair",
            done: "Hair styled forward, covering part of the forehead.",
            benefit: "Rebalances a large forehead third in photos; reversible."
        )
    ),
    LabelRule(
        "Facial thirds", face + ["facial_thirds"], ["upper face too small"],
        category: .hair, priority: .medium,
        insight: "Your forehead third is smaller than the others. Showing more forehead lengthens it visually.",
        note: "Ask for a quiff or brushed-back top and keep the hairline edges tidy.",
        daily: GlowupAction(
            "Style your hair up or back off the forehead",
            how: "Push the front up or back with a little product so the forehead is visible. Avoid heavy fringes.",
            cadence: "Each morning when you style your hair",
            done: "Hair styled off the forehead.",
            benefit: "Makes a small forehead third read larger in photos; reversible."
        )
    ),
    LabelRule(
        "Facial thirds", face + ["facial_thirds"], ["midface too long"],
        category: .facialHarmony, priority: .medium,
        insight: "The middle third (brows to nose base) is long relative to the others.",
        daily: GlowupAction(
            "Keep short, even upper-lip stubble",
            how: "Trim upper-lip hair to an even 1–3 mm, or a neat short moustache, and avoid very tall hairstyles. Skip this if you don't grow facial hair.",
            cadence: "Whenever you trim, most mornings",
            done: "Upper-lip hair trimmed to an even length.",
            benefit: "Breaks up a long midface so it reads shorter in photos; reversible.",
            category: .hair
        ),
        weekly: GlowupAction(
            "Compare a clean-shaven and a stubble photo",
            how: "Take one front photo clean-shaven and one with light stubble, in the same setup, and keep the look that balances your face better.",
            cadence: "Once, then whenever you change your facial hair",
            done: "Both photos taken and compared.",
            benefit: "Tells you which look suits your proportions instead of guessing.",
            category: .hair
        )
    ),
    LabelRule(
        "Facial thirds", face + ["facial_thirds"], ["midface too small"],
        category: .facialHarmony,
        insight: "The middle third is short relative to the others.",
        daily: GlowupAction(
            "Shave your upper lip clean",
            how: "Shave or trim the upper lip fully so stubble there doesn't shorten the midface further.",
            cadence: "Whenever stubble shows, most mornings",
            done: "Upper lip clean-shaven today.",
            benefit: "Stops a short midface reading even shorter in photos; reversible.",
            category: .hair
        ),
        weekly: GlowupSharedAction.progressPhoto
    ),
    LabelRule(
        "Facial thirds", face + ["facial_thirds"], ["lower third too long"],
        category: .facialHarmony, priority: .medium,
        insight: "The lower third (nose base to chin) is long relative to the others.",
        weekly: GlowupSharedAction.chinShortest
    ),
    LabelRule(
        "Facial thirds", face + ["facial_thirds"], ["lower third too small"],
        category: .facialHarmony, priority: .medium,
        insight: "The lower third is short relative to the others. Chin hair adds vertical length.",
        weekly: GlowupSharedAction.chinLongerThanCheeks
    ),
    LabelRule(
        "Facial symmetry", face + ["facial_symmetry"], ["Poor", "Terrible"],
        category: .facialHarmony, priority: .medium,
        insight: "Symmetry was rated low. Bone asymmetry isn't something a routine changes, but uneven grooming lines make it look worse.",
        weekly: GlowupSharedAction.levelGroomingLines
    ),
    LabelRule(
        "Facial symmetry", face + ["facial_symmetry"], ["Average"],
        category: .facialHarmony,
        insight: "Symmetry is average. Matching your grooming lines is the quickest visible gain.",
        weekly: GlowupSharedAction.levelGroomingLines
    ),
    LabelRule(
        "Facial symmetry", face + ["facial_symmetry"], ["Perfect", "Great", "Good"], kind: .keep,
        category: .facialHarmony,
        insight: "Symmetry is a strength. Keep grooming lines matched so it stays that way in photos."
    ),
    LabelRule(
        "Philtrum balance", face + ["philtrum"], ["too long", "too short"],
        category: .lips,
        insight: "The chin-to-philtrum balance is outside the ideal range (ideal 1.2–2.5). Upper-lip grooming changes how this area reads.",
        daily: GlowupAction(
            "Tidy your upper-lip hair",
            how: "Either shave the upper lip clean or trim the moustache to one even length. Patchy stubble there exaggerates the gap between nose and lip.",
            cadence: "Most mornings",
            done: "Upper lip shaved or evenly trimmed today.",
            benefit: "Makes the nose-to-lip area read more balanced; reversible."
        )
    ),
    LabelRule(
        "Nose width", face + ["nose_width"], ["Too wide"],
        category: .nose,
        insight: "Your nose is wide relative to face width (above 0.21). Close-up phone lenses widen the nose noticeably.",
        note: "Take selfies at arm's length or with the 2x lens, and keep the inner brows full; over-plucked inner brows make the nose read wider."
    ),
    LabelRule(
        "Nose length", face + ["nose_length"], ["too long"],
        category: .nose,
        insight: "Your nose is long relative to midface height (above 0.65). Camera angle changes how long it looks.",
        note: "Keep the camera at eye level with your chin level; looking down at the phone makes the nose look longer."
    ),
    LabelRule(
        "Nose length", face + ["nose_length"], ["too short"],
        category: .nose,
        insight: "Your nose is short relative to midface height (below 0.45).",
        note: "Keep your chin level in photos. Chin-up angles expose the nostrils and shorten the nose further."
    ),
    LabelRule(
        "Nose symmetry", face + ["nose_symmetry"], ["asymmetrical"],
        category: .nose,
        insight: "The left and right sides of the nose differ. Side lighting deepens the uneven shadow.",
        note: "Use straight-on, even light (face a window) for photos."
    ),

    // MARK: Eyes and brows
    LabelRule(
        "Eye spacing", eyes + ["eye_spacing"], ["too far apart"],
        category: .eyes,
        insight: "Your eyes are set wide for your face width. Brow starts closer to the centre pull the eye area together.",
        note: "Stop plucking the inner brow heads and let them start in line with, or slightly inside, the inner eye corner.",
        weekly: GlowupAction(
            "Tidy stray brow hairs, leave the inner starts",
            how: "Tweeze only stray hairs clearly above or below the brow body. Leave the inner starts alone so they can grow toward the centre.",
            cadence: "Once a week",
            done: "Strays removed; inner brow starts untouched.",
            benefit: "Brow starts closer to the centre pull the eye area together; regrowth takes 4–8 weeks."
        )
    ),
    LabelRule(
        "Eye spacing", eyes + ["eye_spacing"], ["too close"],
        category: .eyes,
        insight: "Your eyes are set close for your face width. A clean gap between the brows opens the eye area.",
        weekly: GlowupAction(
            "Clear the hairs between your brows",
            how: "Tweeze only the hairs in the gap so each brow starts directly above the inner eye corner. Never thin the brow body itself.",
            cadence: "Once a week",
            done: "Gap between the brows cleared this week.",
            benefit: "Opens the eye area; visible straight away and reversible as hair regrows."
        )
    ),
    LabelRule(
        "Eye shape", eyes + ["eye_length_height_ratio"], ["too tall"],
        category: .eyes,
        insight: "Your eye opening is tall for its length (ratio below 3), so the eyes read round.",
        note: "Straighter brows with a soft, low arch suit round eyes; high arches make them look rounder."
    ),
    LabelRule(
        "Eye shape", eyes + ["eye_length_height_ratio"], ["too long"],
        category: .eyes,
        insight: "Your eye opening is narrow for its length (ratio above 4). Puffy lids narrow it further.",
        daily: GlowupSharedAction.curlLashes,
        weekly: GlowupSharedAction.progressPhoto
    ),
    LabelRule(
        "Brow colour", eyes + ["eyebrows_colour"], ["blond", "light brown"],
        category: .eyes,
        insight: "Light brows frame the eyes less strongly.",
        note: "A professional brow tint every 4–6 weeks does the same job for longer.",
        daily: GlowupAction(
            "Apply tinted brow gel",
            how: "Brush a tinted brow gel 1–2 shades darker than your brows through them, against the growth first, then back into place.",
            cadence: "Each morning",
            done: "Tinted gel applied today.",
            benefit: "Frames the eyes more strongly the same day; washes off."
        )
    ),
    LabelRule(
        "Brow tilt", eyes + ["eyebrow_tilt"], ["negative"],
        category: .eyes, priority: .high,
        insight: "Your brows slope down toward the outer ends (more than 2 degrees), which reads tired or stern.",
        daily: GlowupSharedAction.brushBrowsUp,
        weekly: GlowupAction(
            "Remove strays under your brow tails",
            how: "Tweeze only hairs clearly below the line of the brow tail, then take a before and after photo. Don't reshape the brow itself.",
            cadence: "Once a week",
            done: "Strays under both tails removed and photographed.",
            benefit: "A cleaner tail line reads more lifted; reversible as hair regrows."
        )
    ),
    LabelRule(
        "Brow tilt", eyes + ["eyebrow_tilt"], ["positive"], kind: .keep,
        category: .eyes,
        insight: "Your brows lift toward the outer ends. Don't pluck the tails; they carry that lift."
    ),
    LabelRule(
        "Brow position", eyes + ["eyebrow_setness"], ["Low"],
        category: .eyes, priority: .medium,
        insight: "Your brows sit close to the upper lid, which can make the eyes look hooded.",
        note: "Sleep, allergies and late salt make the lids heavier; check them in your weekly photo.",
        daily: GlowupSharedAction.brushBrowsUp,
        weekly: GlowupSharedAction.progressPhoto
    ),
    LabelRule(
        "Brow position", eyes + ["eyebrow_setness"], ["High"],
        category: .eyes,
        insight: "Your brows sit high above the eye. A fuller underside brings the frame down.",
        note: "Stop plucking the underside of your brows and let the lower hairs grow in.",
        weekly: GlowupAction(
            "Preview a lower brow with pencil",
            how: "Lightly fill the lower edge of each brow with a brow pencil, take a front photo, and compare it with your usual look.",
            cadence: "Once, while the underside grows in",
            done: "Pencil preview photographed and compared.",
            benefit: "Shows you a lower brow before you commit to growing it in; washes off."
        )
    ),
    LabelRule(
        "Brow shape", eyes + ["eyebrow_type"], ["High-Arch Brows"],
        category: .eyes, priority: .medium,
        insight: "A high arch can look surprised or over-groomed.",
        note: "Stop plucking under the arch and let the hairs above it grow in so the brow flattens toward straighter.",
        weekly: GlowupAction(
            "Photo-check your brow arch",
            how: "Take a straight-on photo and compare the arch with last week's while the hairs under it grow in. Don't pluck under the arch.",
            cadence: "Once a week",
            done: "Brow photo taken and compared with last week.",
            benefit: "Tracks the grow-out so you don't pluck it back too early; it takes 4–8 weeks."
        )
    ),
    LabelRule(
        "Brow shape", eyes + ["eyebrow_type"], ["Rounded Brows"],
        category: .eyes,
        insight: "Rounded brows read soft. A subtle angle adds definition.",
        weekly: GlowupAction(
            "Trim under the outer third of your brows",
            how: "Trim or tweeze a few hairs under the outer third so each brow peaks about two-thirds along. Take a little at a time.",
            cadence: "Once a week",
            done: "Outer thirds tidied so both brows peak at the same point.",
            benefit: "Adds a soft angle that reads more defined; reversible as hair regrows."
        )
    ),
    LabelRule(
        "Brow shape", eyes + ["eyebrow_type"], ["Thick Brows"],
        category: .eyes,
        insight: "Thick brows are an asset. Keep them tidy, not thinner.",
        daily: GlowupSharedAction.brushBrowsUp,
        weekly: GlowupAction(
            "Trim brow hairs past the top line",
            how: "Brush brows straight up and snip only the hairs that extend past the top line of the brow. Don't thin the body.",
            cadence: "Once a week",
            done: "Long hairs trimmed back to the top line.",
            benefit: "Keeps thick brows looking groomed without losing their fullness."
        )
    ),
    LabelRule(
        "Brow shape", eyes + ["eyebrow_type"], ["Straight Brows", "Arched Brows"], kind: .keep,
        category: .eyes,
        insight: "Your brow shape works. Keep it and just tidy strays."
    ),
    LabelRule(
        "Brow symmetry", eyes + ["eyebrow_symmetry"], ["Very Asymetical", "Asymetical"],
        category: .eyes, priority: .medium,
        insight: "Your brows differ in length, height or curve. Brows are the easiest facial asymmetry to fix.",
        weekly: GlowupSharedAction.matchBrows
    ),
    LabelRule(
        "Brow symmetry", eyes + ["eyebrow_symmetry"], ["slightly Asymetical"],
        category: .eyes,
        insight: "Your brows are nearly symmetrical. Small trims keep them matched.",
        weekly: GlowupSharedAction.matchBrows
    ),
    LabelRule(
        "Canthal tilt", eyes + ["canthal_tilt"], ["negative"],
        category: .eyes, priority: .medium,
        insight: "Your outer eye corners sit lower than the inner corners. The bone can't change, but lash and brow direction lift the read.",
        daily: GlowupSharedAction.curlLashes,
        weekly: GlowupSharedAction.progressPhoto
    ),
    LabelRule(
        "Canthal tilt", eyes + ["canthal_tilt"], ["positive"], kind: .keep,
        category: .eyes,
        insight: "Your outer eye corners sit higher than the inner corners. Brow tails brushed up keep that lift visible."
    ),

    // MARK: Lips
    LabelRule(
        "Lip balance", lips + ["size"], ["top lip too thin"],
        category: .lips,
        insight: "Your top lip is much thinner than the bottom lip (ratio 1.35 or more).",
        daily: GlowupSharedAction.lipBalm,
        weekly: GlowupSharedAction.moustacheClearOfLips
    ),
    LabelRule(
        "Lip balance", lips + ["size"], ["bottom lip too thin"],
        category: .lips,
        insight: "Your bottom lip is thin relative to the top lip (ratio 0.85 or less).",
        daily: GlowupSharedAction.lipBalm,
        weekly: GlowupSharedAction.lipBuff
    ),
    LabelRule(
        "Mouth width", lips + ["width"], ["too narrow"],
        category: .lips,
        insight: "Your mouth is narrow relative to your nose width (below 1.25).",
        weekly: GlowupSharedAction.moustacheClearOfLips
    ),
    LabelRule(
        "Lip fullness", lips + ["fullness"], ["Thin", "Semi-Full"],
        category: .lips, priority: .medium,
        insight: "Hydrated, smooth lips reflect more light and read fuller. It's the fastest non-surgical lip change.",
        daily: GlowupSharedAction.lipBalm,
        weekly: GlowupSharedAction.lipBuff
    ),
    LabelRule(
        "Lip fullness", lips + ["fullness"], ["Full"], kind: .keep,
        category: .lips,
        insight: "Lip proportions are in range. Hydration and SPF balm keep them that way."
    ),
    LabelRule(
        "Cupid's bow", lips + ["cupids_bow"], ["subtle"],
        category: .lips,
        insight: "Your cupid's bow is shallow. Keeping it uncovered and defined helps the upper lip read.",
        weekly: GlowupSharedAction.moustacheClearOfLips
    ),
    LabelRule(
        "Lip colour", lips + ["colour"], ["Pale Pink", "Nude Pink", "Nude Beige", "Beige Brown", "Light Peach", "Peachy Nude"],
        category: .lips,
        insight: "Pale lips blend into the skin and lose definition.",
        daily: GlowupAction(
            "Apply a tinted lip balm",
            how: "Use a tinted or SPF lip balm close to your natural lip colour; one coat in the morning and again after eating.",
            cadence: "Each morning",
            done: "Tinted balm applied today.",
            benefit: "Adds definition so the lips don't blend into the skin; washes off."
        )
    ),
    LabelRule(
        "Lip colour", lips + ["colour"], ["Burgundy", "Plum", "Brownish Rose", "Brick"],
        category: .lips,
        insight: "Darker lip colour is often pushed further by sun exposure and smoking.",
        daily: GlowupAction(
            "Apply SPF lip balm before going out",
            how: "Put on an SPF 15+ lip balm before you go outside and reapply every 2 hours in the sun.",
            cadence: "Each day you go outside",
            done: "SPF lip balm on before you went out today.",
            benefit: "Stops sun exposure darkening the lips further. It won't lighten them quickly."
        )
    ),

    // MARK: Jaw
    LabelRule(
        "Jaw definition", jaw + ["visibility"], ["poor", "terrible"],
        category: .jaw, priority: .high,
        insight: "Your jaw edge reads soft from the front. Body fat and water retention are the biggest things you can change.",
        daily: GlowupSharedAction.walkSteps,
        weekly: GlowupSharedAction.weeklyWeighIn
    ),
    LabelRule(
        "Jaw definition", jaw + ["visibility"], ["normal"],
        category: .jaw, priority: .medium,
        insight: "Your jaw definition is average. Small changes in bloat and grooming show quickly.",
        daily: GlowupSharedAction.eveningSaltAlcohol,
        weekly: GlowupSharedAction.beardNeckline
    ),
    LabelRule(
        "Jaw definition", jaw + ["visibility"], ["great", "razer sharp"], kind: .keep,
        category: .jaw,
        insight: "Your jaw definition is a strength. Keep the neckline clean so it stays visible."
    ),
    LabelRule(
        "Chin length", jaw + ["chin_length"], ["too short"],
        category: .jaw, priority: .medium,
        insight: "Your chin is short relative to the philtrum (below 1.8). Chin hair adds vertical length.",
        weekly: GlowupSharedAction.chinLongerThanCheeks
    ),
    LabelRule(
        "Chin length", jaw + ["chin_length"], ["too long"],
        category: .jaw,
        insight: "Your chin is long relative to the philtrum (above 2.55).",
        weekly: GlowupSharedAction.chinShortest
    ),
    LabelRule(
        "Chin width", jaw + ["chin_width"], ["too narrow"],
        category: .jaw,
        insight: "Your chin is narrow relative to face width (below 0.30).",
        weekly: GlowupAction(
            "Trim a boxed shape at your chin corners",
            how: "When you trim, leave stubble a little fuller at the two corners of the chin and square off the bottom edge.",
            cadence: "Each time you trim, about weekly",
            done: "Beard trimmed with fuller, squared chin corners.",
            benefit: "Makes a narrow chin read wider and squarer; reversible."
        )
    ),
    LabelRule(
        "Chin width", jaw + ["chin_width"], ["too wide"],
        category: .jaw,
        insight: "Your chin is wide relative to face width (above 0.65).",
        weekly: GlowupAction(
            "Taper your beard toward the chin centre",
            how: "Trim the beard slightly shorter toward the centre of the chin than at the sides so the chin doesn't read heavy.",
            cadence: "Each time you trim, about weekly",
            done: "Beard tapered shorter at the chin centre.",
            benefit: "Makes a wide chin read narrower; reversible."
        )
    ),
    LabelRule(
        "Chin shape", jaw + ["chin"], ["too round"],
        category: .jaw, priority: .medium,
        insight: "Your chin outline reads round. Beard lines and neck posture can make it read more defined.",
        weekly: GlowupAction(
            "Trim your beard flat under the chin",
            how: "Trim the beard flat across the bottom of the chin and keep the jaw corners sharp instead of rounded.",
            cadence: "Each time you trim, about weekly",
            done: "Beard trimmed flat under the chin with sharp corners.",
            benefit: "Gives a round chin a more defined outline; reversible."
        )
    ),
    LabelRule(
        "Jaw taper", jaw + ["jaw_to_bigonial_classification"], ["markedly_tapered", "tapered"],
        category: .jaw,
        insight: "Your jaw narrows sharply from the jaw angles toward the chin. Fuller stubble at the angles adds width back.",
        weekly: GlowupAction(
            "Leave your beard fuller at the jaw angles",
            how: "When you trim, take the chin area shorter and leave the hair at the back corners of the jaw a few millimetres longer.",
            cadence: "Each time you trim, about weekly",
            done: "Beard trimmed fuller at the jaw angles than at the chin.",
            benefit: "Adds visual width at the back of the jaw; reversible."
        )
    ),

    // MARK: Side profile
    LabelRule(
        "Ramus", side + ["ramus"], ["Short ramus"],
        category: .sideProfile,
        insight: "The vertical jaw line under your ear reads short in profile. Keeping the beard fuller along the back of the jaw helps it read longer.",
        weekly: GlowupSharedAction.beardNeckline
    ),
    LabelRule(
        "Ramus", side + ["ramus"], ["Tall ramus"], kind: .keep,
        category: .sideProfile,
        insight: "A tall ramus is a strong structural trait. Keep the neckline clean so it shows."
    ),
    LabelRule(
        "Lower jaw", side + ["mandible"], ["recessed"],
        category: .sideProfile, priority: .medium,
        insight: "Your lower jaw sits back in profile. Neck posture and chin hair change how far forward it reads; the bone itself doesn't move.",
        daily: GlowupSharedAction.chinTucks,
        weekly: GlowupSharedAction.chinLongerThanCheeks
    ),
    LabelRule(
        "Lower jaw", side + ["mandible"], ["forward-grown"], kind: .keep,
        category: .sideProfile,
        insight: "Your lower jaw projects well in profile."
    ),
    LabelRule(
        "Gonial angle", side + ["gonial_angle"], ["gonial angle too large"],
        category: .sideProfile, priority: .medium,
        insight: "Your jaw angle is wide (above 133 degrees), so the jaw-to-neck transition reads soft.",
        daily: GlowupSharedAction.walkSteps,
        weekly: GlowupSharedAction.beardNeckline
    ),
    LabelRule(
        "Gonial angle", side + ["gonial_angle"], ["gonial angle too low", "ideal"], kind: .keep,
        category: .sideProfile,
        insight: "Your jaw angle is sharp. Keep the neckline clean so it shows."
    ),
    LabelRule(
        "Bite", side + ["over / under bite"], ["Overbite tendency", "Underbite tendency"],
        category: .sideProfile,
        insight: "Your lip position suggests a bite tendency. A scan can't diagnose a bite; only a dentist can.",
        note: "If you have jaw pain, clicking or uneven tooth wear, book a dentist or orthodontist check."
    ),
    LabelRule(
        "Side jaw definition", side + ["jaw_visibility"], ["mid", "poor"],
        category: .sideProfile, priority: .high,
        insight: "Your jaw edge reads soft in profile. Body fat, bloat and posture are what you can change.",
        daily: GlowupSharedAction.walkSteps,
        weekly: GlowupSharedAction.weeklyWeighIn
    ),
    LabelRule(
        "Side jaw definition", side + ["jaw_visibility"], ["good"],
        category: .sideProfile,
        insight: "Your jaw definition in profile is good. Small bloat changes are what you'll see week to week.",
        daily: GlowupSharedAction.eveningSaltAlcohol,
        weekly: GlowupSharedAction.beardNeckline
    ),
    LabelRule(
        "Side jaw definition", side + ["jaw_visibility"], ["great", "super sharp"], kind: .keep,
        category: .sideProfile,
        insight: "Your jaw definition in profile is a strength."
    ),
    LabelRule(
        "Facial convexity", side + ["facial_convexity"], ["convex"],
        category: .sideProfile, priority: .medium,
        insight: "Your profile curves outward (angle below 165 degrees): the chin sits back relative to the nose base.",
        daily: GlowupSharedAction.chinTucks,
        weekly: GlowupSharedAction.chinLongerThanCheeks
    ),
    LabelRule(
        "Facial convexity", side + ["facial_convexity"], ["concave"],
        category: .sideProfile,
        insight: "Your profile curves inward (angle above 175 degrees): the chin sits forward relative to the nose base.",
        note: "Keep your chin level in photos rather than tilted up.",
        weekly: GlowupSharedAction.chinShortest
    ),
    LabelRule(
        "Facial convexity", side + ["facial_convexity"], ["straight"], kind: .keep,
        category: .sideProfile,
        insight: "Your profile line is straight (165–175 degrees), the balanced range."
    ),
    LabelRule(
        "Nose bump", nose + ["nose_bump"], ["Present", "Mild"],
        category: .nose,
        insight: "There's a bump on your nose bridge in profile. Lighting and angle change how visible it is.",
        note: "In photos use soft front light and a slight 3/4 angle; hard side light deepens the bump's shadow."
    ),
    LabelRule(
        "Nose shape", nose + ["nose_shape"], ["Hooked"],
        category: .nose,
        insight: "Your nose tip points downward in profile.",
        note: "Keep your chin level in side photos; looking down makes the tip read more hooked."
    ),
    LabelRule(
        "Nose shape", nose + ["nose_shape"], ["Upturned"],
        category: .nose,
        insight: "Your nose tip points upward in profile.",
        note: "Keep your chin level in photos; chin-up angles expose the nostrils."
    ),
    LabelRule(
        "Nose shape", nose + ["nose_shape"], ["Straight"], kind: .keep,
        category: .nose,
        insight: "A straight nose is a balanced profile trait."
    ),
    LabelRule(
        "Brow ridge", nose + ["brow_ridge_prominence"], ["Non-prominent"],
        category: .eyes,
        insight: "Your brow ridge is flat in profile. Full brows and top-front light add the shadow that makes it read stronger.",
        note: "Keep your brows full (don't thin them) and shoot photos with the light slightly above eye level."
    ),

    // MARK: Colouring -> style
    LabelRule(
        "Contrast", colouring + ["contrast"], ["high"], kind: .info,
        category: .phenotype,
        insight: "High contrast between your skin, hair and eyes. High-contrast outfits (navy and white, black and white) look sharpest on you."
    ),
    LabelRule(
        "Contrast", colouring + ["contrast"], ["medium"], kind: .info,
        category: .phenotype,
        insight: "Medium contrast. Pair a mid-dark piece with a mid-light one (navy and light grey, olive and cream) rather than stark black and white."
    ),
    LabelRule(
        "Contrast", colouring + ["contrast"], ["low"], kind: .info,
        category: .phenotype,
        insight: "Low contrast. Tonal outfits (shades of one colour) suit you; stark black and white overpowers your face."
    ),
    LabelRule(
        "Undertone", colouring + ["undertone"], ["warm"], kind: .info,
        category: .phenotype,
        insight: "Warm undertone. Gold or brass accessories, earth tones, and cream instead of stark white."
    ),
    LabelRule(
        "Undertone", colouring + ["undertone"], ["cool"], kind: .info,
        category: .phenotype,
        insight: "Cool undertone. Silver accessories, blues and greys, and crisp white."
    ),
    LabelRule(
        "Undertone", colouring + ["undertone"], ["neutral"], kind: .info,
        category: .phenotype,
        insight: "Neutral undertone. Both gold and silver work; off-white and soft navy are safe bases."
    )
]

// MARK: - Seasonal palette

private let seasonalPalettes: [String: (wear: String, avoid: String)] = [
    "Bright Spring": ("coral, turquoise, warm red, kelly green, golden yellow", "dusty muted tones and all-black outfits"),
    "Light Spring": ("peach, light aqua, camel, ivory, light coral", "black and very dark, heavy colours"),
    "True Autumn": ("rust, olive, mustard, camel, warm brown", "icy pastels, pure white and black"),
    "Dark Autumn": ("chocolate brown, forest green, burgundy, deep teal, aubergine", "pastels and light icy colours"),
    "Bright Winter": ("pure white, black, royal blue, emerald, true red", "muted earth tones and beige"),
    "True Winter": ("black, white, navy, cool red, sapphire, charcoal", "orange, camel and warm browns"),
    "Light Summer": ("powder blue, lavender, soft rose, light grey, mint", "black, orange and heavy dark colours"),
    "True Summer": ("slate blue, soft navy, rose, cool grey, raspberry", "orange, mustard and warm browns"),
    "Soft Summer": ("dusty blue, sage, mauve, taupe, soft grey", "bright saturated colours and stark black and white")
]

private func seasonalPaletteFindings(in payload: ScanPayload) -> [ScanGlowupFinding] {
    guard let season = payload.scanGlowupString(at: colouring + ["seasonal_colour"]),
          let palette = seasonalPalettes.first(where: { $0.key.scanGlowupKey == season.scanGlowupKey })
    else {
        return []
    }

    return [
        ScanGlowupFinding(
            feature: "Colour season",
            path: "colouring.seasonal_colour",
            value: palette.key,
            kind: .improve,
            category: .phenotype,
            priority: .low,
            insight: "\(palette.key): wear \(palette.value.wear). Avoid \(palette.value.avoid) near your face.",
            note: nil,
            daily: nil,
            weekly: GlowupAction(
                "Plan two outfits in your colour season",
                how: "Pick two outfits for this week with a \(palette.key) colour at the collar or chest (\(palette.value.wear)). Swap out anything near your face in \(palette.value.avoid).",
                cadence: "Once a week",
                done: "Two outfits chosen with a \(palette.key) colour near your face.",
                benefit: "Colours that suit your colouring make skin look more even in photos. They don't change your features."
            ),
            dailyFrequency: .daily
        )
    ]
}

// MARK: - Skin score

/// The face scan only returns a model skin score; acne and texture detail come from
/// the separate skin analysis. A low score points to the skin care session (the
/// actual cleanse/moisturise/SPF steps) and a weekly photo, not a vague "do skincare" task.
private func skinScoreFindings(in payload: ScanPayload) -> [ScanGlowupFinding] {
    guard let skin = payload.result.scores.skin else {
        return []
    }

    let label = "\(Int(skin.rounded()))/100"
    if skin >= 75 {
        return [
            ScanGlowupFinding(
                feature: "Skin quality",
                path: "Scores.skin",
                value: label,
                kind: .keep,
                category: .skincareInsights,
                priority: .low,
                insight: "Skin quality scored \(label). Daily SPF and moisturiser keep it there.",
                note: nil,
                daily: nil,
                weekly: nil,
                dailyFrequency: .am
            )
        ]
    }

    return [
        ScanGlowupFinding(
            feature: "Skin quality",
            path: "Scores.skin",
            value: label,
            kind: .improve,
            category: .skincareAM,
            priority: skin < 60 ? .high : .medium,
            insight: "A consistent cleanse, moisturise and SPF routine is the base every other skin change builds on.",
            note: "Follow the morning and evening steps in your Skin care session, and run a skin analysis for acne and texture specifics.",
            daily: nil,
            weekly: GlowupAction(
                "Take a daylight skin close-up",
                how: "Face a window in daylight, no filter, and take one close-up of each cheek and your forehead from the same distance as last time.",
                cadence: "Once a week, same time of day",
                done: "Three close-ups taken in daylight this week.",
                benefit: "Shows whether redness, texture and breakouts are actually improving, which a mirror can't.",
                category: .maintenance
            ),
            dailyFrequency: .am
        )
    ]
}

// MARK: - Payload lookup

extension ScanPayload {
    func scanGlowupString(at path: [String]) -> String? {
        guard let first = path.first else { return nil }

        var current: [String: ScanJSONValue]
        switch first.scanGlowupKey {
        case "frontprofile": current = frontProfile
        case "sideprofile": current = sideProfile
        default: current = raw
        }
        let components = first.scanGlowupKey == "frontprofile" || first.scanGlowupKey == "sideprofile"
            ? Array(path.dropFirst())
            : path

        for (index, component) in components.enumerated() {
            let value = current[component]
                ?? current.first { $0.key.scanGlowupKey == component.scanGlowupKey }?.value
            guard let value else { return nil }

            if index == components.count - 1 {
                guard !value.isScanPlaceholder, let text = value.stringValue else { return nil }
                return text
            }
            guard let object = value.objectValue else { return nil }
            current = object
        }
        return nil
    }
}

extension String {
    /// Case-, space- and punctuation-insensitive key for matching backend labels.
    var scanGlowupKey: String {
        lowercased().replacingOccurrences(of: #"[^a-z0-9]+"#, with: "", options: .regularExpression)
    }
}
