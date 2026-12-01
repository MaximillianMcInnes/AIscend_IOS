//
//  SkinCareRoutinePlanner.swift
//  AIscend
//
//  Builds the morning / evening skin care routine from the latest face scan.
//  Every rule keys off a value the scan actually returns (skin score, acne level
//  and skin features when present, jaw definition, face shape, cheekbones, eye
//  and lip labels), and every step carries the reason it is there, how much to
//  use, technique beats and its own timer phases for the guided session.
//  Without a scan it returns the general routine under the same step ids, so
//  completion and streaks carry over when the routine becomes personalised.
//

import Foundation

/// A feature from the scan that the routine targets.
struct SkinCareFocus: Identifiable, Hashable {
    let id: String
    let title: String
    /// What the scan read, e.g. "Jaw definition: normal".
    let reading: String
    let symbol: String

    /// Why this read is a problem, for the guide's problem → solution walkthrough.
    var problem: String {
        switch id {
        case "clarity": "Oil and breakouts drag skin quality down in every photo."
        case "redness": "Redness reads as irritation and makes tone look uneven."
        case "tone": "Dark spots break up an even, healthy-looking tone."
        case "texture": "Rough texture and lines scatter light and dull the skin."
        case "jawline": "Overnight puffiness softens your jaw edge."
        case "cheekbones": "Puffiness hides the line under your cheekbones."
        case "eyes": "A puffy, tired under-eye drags the whole eye area down."
        case "lips": "Lips that blend into the skin lose their definition."
        default: "Skin quality drifts without daily protection."
        }
    }

    /// The outcome to work towards, phrased as something to do.
    var goal: String {
        switch id {
        case "clarity": "Clear oil and calm breakouts"
        case "redness": "Calm redness"
        case "tone": "Fade dark spots"
        case "texture": "Smooth out texture"
        case "jawline": "Depuff your jaw edge"
        case "cheekbones": "Sharpen your cheekbone line"
        case "eyes": "Brighten tired under-eyes"
        case "lips": "Define your lips"
        default: "Protect what you have"
        }
    }
}

/// Everything the guided session needs to teach and time one step.
struct SkinCareStepGuide: Equatable {
    let amount: String?
    let why: String
    /// The focus this step serves, nil for core steps every routine has.
    let focusID: String?
    let howTo: [String]
    let timer: SkinCareStepTimerPlan
    let isOptional: Bool
}

struct SkinCarePlannedStep: Equatable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    /// Minutes after the routine starts, for the step's clock label.
    let offsetMinutes: Int
    let guide: SkinCareStepGuide
}

/// Which evenings run an active and which are recovery nights.
struct SkinCareNightPlan: Equatable {
    /// Calendar weekday (1 = Sunday) → the active that night, nil for recovery.
    let activeByWeekday: [Int: String]
    let tonightWeekday: Int

    var tonightActive: String? { activeByWeekday[tonightWeekday] ?? nil }
}

struct SkinCareRoutineBrief: Equatable {
    let isPersonalised: Bool
    let headline: String
    let summary: String
    let focuses: [SkinCareFocus]
    let layeringRule: String
    let nightPlan: SkinCareNightPlan?
    let safetyNote: String

    /// Changes whenever the steps change, so the guide re-shows for a new routine.
    let signature: String
}

struct SkinCareRoutinePlan: Equatable {
    let period: SkinCareSessionPeriod
    let steps: [SkinCarePlannedStep]
    let brief: SkinCareRoutineBrief
}

enum SkinCareRoutinePlanner {
    static func plan(
        for period: SkinCareSessionPeriod,
        payload: ScanPayload?,
        date: Date = .now,
        calendar: Calendar = .current
    ) -> SkinCareRoutinePlan {
        let signals = payload.map(FaceSkinSignals.init) ?? FaceSkinSignals()
        let weekday = calendar.component(.weekday, from: date)
        let nightPlan = signals.hasData ? makeNightPlan(for: signals, tonight: weekday) : nil

        let drafts = period == .morning
            ? morningSteps(signals)
            : eveningSteps(signals, nightPlan: nightPlan)

        var offset = 0
        let steps = drafts.map { draft -> SkinCarePlannedStep in
            let step = SkinCarePlannedStep(
                id: draft.id,
                title: draft.title,
                detail: draft.detail,
                symbol: draft.symbol,
                accent: draft.accent,
                offsetMinutes: offset,
                guide: draft.guide
            )
            offset += max(1, Int((Double(draft.guide.timer.totalSeconds) / 60).rounded(.up)))
            return step
        }

        let focuses = signals.focuses
        let brief = SkinCareRoutineBrief(
            isPersonalised: signals.hasData,
            headline: signals.hasData ? "Built from your face scan" : "General routine",
            summary: summary(for: period, signals: signals, focuses: focuses, nightPlan: nightPlan),
            focuses: focuses,
            layeringRule: period == .morning
                ? "Cleanse, then thinnest to thickest: serums before cream, SPF always last."
                : "Clean skin first, actives on dry skin, then seal everything in with moisturiser.",
            nightPlan: nightPlan,
            safetyNote: "New active? Patch-test behind the ear for two nights first. This is general skin care, not medical advice. See a GP or dermatologist for painful, cystic or persistent breakouts.",
            signature: steps.map { "\($0.id):\($0.title)" }.joined(separator: "|")
        )

        return SkinCareRoutinePlan(period: period, steps: steps, brief: brief)
    }

    // MARK: Morning

    private static func morningSteps(_ s: FaceSkinSignals) -> [StepDraft] {
        var steps: [StepDraft] = []

        // 1. Cleanse
        let cleanserName: String
        let cleanserWhy: String
        if !s.hasData {
            cleanserName = "Gentle cleanse"
            cleanserWhy = "Resets oil and sleep buildup so everything after it absorbs evenly."
        } else if s.isOily || s.breakoutLevel >= 1 {
            cleanserName = "Gel cleanser"
            cleanserWhy = "Your scan shows \(s.oilReason). A gel cleanser clears overnight oil without stripping."
        } else if s.isDry || s.hasRedness {
            cleanserName = "Cream cleanse or water rinse"
            cleanserWhy = "Your scan shows \(s.hasRedness ? "redness" : "dry skin"). A cream cleanser, or just lukewarm water, keeps the barrier intact."
        } else {
            cleanserName = "Gentle cleanse"
            cleanserWhy = "Resets oil and sleep buildup so your serum and SPF sit evenly."
        }
        steps.append(StepDraft(
            id: "fallback-am-cleanse",
            title: cleanserName,
            detail: "Lukewarm water, 60 seconds of massage, pat dry.",
            symbol: "drop.fill",
            accent: .sky,
            guide: SkinCareStepGuide(
                amount: "1 pump or a grape-sized squeeze",
                why: cleanserWhy,
                focusID: s.isOily || s.breakoutLevel >= 1 ? "clarity" : nil,
                howTo: [
                    "Wet your face with lukewarm water, not hot.",
                    "Work the cleanser in small circles: forehead, nose, chin, jaw.",
                    "Don't skip the sides of the nose and the hairline.",
                    "Rinse, then pat dry with a clean towel. No rubbing."
                ],
                timer: SkinCareStepTimerPlan(productName: cleanserName, phases: [
                    .init(kind: .massage, seconds: 60, instruction: "Massage in small circles for a full minute.", label: "Massage"),
                    .init(kind: .washOff, seconds: 20, instruction: "Rinse with lukewarm water and pat dry.")
                ]),
                isOptional: false
            )
        ))

        // 2. De-puff (jaw / face shape / eye bags)
        if s.needsDepuff {
            steps.append(StepDraft(
                id: "face-am-depuff",
                title: "Cold rinse + jaw de-puff",
                detail: "Cold splash, then lymphatic sweeps along the jaw and neck.",
                symbol: "snowflake",
                accent: .sky,
                guide: SkinCareStepGuide(
                    amount: nil,
                    why: s.depuffReason,
                    focusID: "jawline",
                    howTo: [
                        "Splash cold water on your face ten times.",
                        "Knuckles under the chin, glide along the jawbone to just below the ear.",
                        "Ten slow strokes per side. Firm, not painful.",
                        "Flat palms from below the ears down the neck to the collarbones."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "De-puff", phases: [
                        .init(kind: .cool, seconds: 20, instruction: "Splash cold water on your face ten times.", label: "Cold splash"),
                        .init(kind: .massage, seconds: 40, instruction: "Knuckles from chin to ear along the jawbone, ten strokes per side.", label: "Jaw sweep", demonstration: .sweep),
                        .init(kind: .massage, seconds: 25, instruction: "Palms from below the ears down to the collarbones.", label: "Neck drain", demonstration: .sweep)
                    ]),
                    isOptional: false
                )
            ))
        }

        // 3. Serum
        let serum = s.morningSerum
        steps.append(StepDraft(
            id: "fallback-am-treat",
            title: serum.title,
            detail: serum.detail,
            symbol: "sparkles",
            accent: .sky,
            guide: SkinCareStepGuide(
                amount: "3–4 drops",
                why: serum.why,
                focusID: serum.focusID,
                howTo: [
                    "A few drops on your fingertips.",
                    "Gently press it over the face and neck. Don't scrub.",
                    "Skip the eyelids.",
                    "Let it sink in before the next layer."
                ],
                timer: SkinCareStepTimerPlan(productName: serum.title, phases: [
                    .init(kind: .apply, seconds: 25, instruction: "Gently press it in with your fingertips.", demonstration: .pressIn),
                    .init(kind: .wait, seconds: 45, instruction: "Let it absorb before the next layer.")
                ]),
                isOptional: !s.hasData
            )
        ))

        // 4. Eye area
        if s.eyeFocus {
            steps.append(eyeStep(id: "face-am-eye", title: s.eyeProductAM, why: s.eyeReason, evening: false))
        }

        // 5. Moisturiser
        let moisturiser = s.moisturiser(evening: false)
        steps.append(StepDraft(
            id: "fallback-am-moisturise",
            title: moisturiser.title,
            detail: moisturiser.detail,
            symbol: "shield.lefthalf.filled",
            accent: .mint,
            guide: SkinCareStepGuide(
                amount: "Pea-sized, almond-sized if dry",
                why: moisturiser.why,
                focusID: nil,
                howTo: [
                    "Dot it on forehead, cheeks, nose and chin.",
                    "Smooth it down gently, then down the neck. Don't rub it in.",
                    "Give it a minute so SPF doesn't pill on top."
                ],
                timer: SkinCareStepTimerPlan(productName: moisturiser.title, phases: [
                    .init(kind: .apply, seconds: 30, instruction: "Dot it on, then smooth it down gently.", demonstration: .dotSpread),
                    .init(kind: .wait, seconds: 60, instruction: "Let it settle so your SPF goes on smooth.")
                ]),
                isOptional: false
            )
        ))

        // 6. SPF
        steps.append(StepDraft(
            id: "fallback-am-spf",
            title: s.isOily ? "SPF 50 fluid (matte)" : "SPF 30+ broad spectrum",
            detail: "Last step, every day, even indoors near windows.",
            symbol: "sun.max.fill",
            accent: .dawn,
            guide: SkinCareStepGuide(
                amount: "At least 1 teaspoon for your face",
                why: s.hasData
                    ? "UV is the biggest driver of uneven tone, texture and early lines. It protects every gain your next scan measures\(s.hasPigment ? ", and dark spots fade far faster when UV can't re-darken them" : "")."
                    : "UV is the biggest driver of uneven tone, texture and early lines.",
                focusID: s.hasPigment ? "tone" : nil,
                howTo: [
                    "At least 1 teaspoon for your face: about the length of your index and middle fingers.",
                    "Spread it evenly over the whole face.",
                    "Then ears, hairline and the sides of the neck.",
                    "Reapply every 2 hours if you're outside."
                ],
                timer: SkinCareStepTimerPlan(productName: "SPF", phases: [
                    .init(kind: .apply, seconds: 45, instruction: "At least 1 teaspoon for your face, then ears and neck.", demonstration: .sunscreen),
                    .init(kind: .wait, seconds: 90, instruction: "Let it set. Head out in about 15 minutes.")
                ]),
                isOptional: false
            )
        ))

        // 7. Lips
        if s.lipFocus {
            steps.append(StepDraft(
                id: "face-am-lips",
                title: s.lipsPale ? "Tinted SPF lip balm" : "SPF lip balm",
                detail: "Defines and protects the lip line all day.",
                symbol: "mouth.fill",
                accent: .dawn,
                guide: SkinCareStepGuide(
                    amount: "One even layer",
                    why: s.lipReason,
                    focusID: "lips",
                    howTo: [
                        "Apply from the centre out to each corner.",
                        "Trace the edge of the lip line for definition.",
                        "Top up after eating or drinking."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Lip balm", phases: [
                        .init(kind: .apply, seconds: 15, instruction: "Centre out, then trace the lip line.", demonstration: .lips)
                    ]),
                    isOptional: false
                )
            ))
        }

        return steps
    }

    // MARK: Evening

    private static func eveningSteps(_ s: FaceSkinSignals, nightPlan: SkinCareNightPlan?) -> [StepDraft] {
        var steps: [StepDraft] = []

        // 1. Cleanse (double cleanse once there's a personalised AM with SPF)
        if s.hasData {
            steps.append(StepDraft(
                id: "fallback-pm-cleanse",
                title: "Double cleanse",
                detail: "Oil or balm first to melt SPF, then your gentle cleanser.",
                symbol: "drop.fill",
                accent: .sky,
                guide: SkinCareStepGuide(
                    amount: "1 pump oil, then a grape-sized squeeze",
                    why: "SPF and the day's oil don't come off with one wash. A clean base is what lets tonight's treatment actually reach the skin.",
                    focusID: nil,
                    howTo: [
                        "Cleansing oil or balm on DRY skin, massage 45 seconds.",
                        "Add a splash of water: it turns milky. Rinse.",
                        "Second cleanse with your gentle cleanser on damp skin.",
                        "Rinse and pat completely dry."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Double cleanse", phases: [
                        .init(kind: .massage, seconds: 45, instruction: "Oil or balm on dry skin. Massage to melt SPF.", label: "Oil cleanse"),
                        .init(kind: .washOff, seconds: 15, instruction: "Splash water until milky, then rinse.", label: "Emulsify"),
                        .init(kind: .massage, seconds: 40, instruction: "Gentle cleanser on damp skin, small circles.", label: "2nd cleanse"),
                        .init(kind: .washOff, seconds: 20, instruction: "Rinse and pat completely dry.")
                    ]),
                    isOptional: false
                )
            ))
        } else {
            steps.append(StepDraft(
                id: "fallback-pm-cleanse",
                title: "Evening cleanse",
                detail: "Remove sweat, sunscreen and day buildup.",
                symbol: "drop.fill",
                accent: .sky,
                guide: SkinCareStepGuide(
                    amount: "Grape-sized squeeze",
                    why: "Sunscreen and the day's oil sit on the skin until you wash them off.",
                    focusID: nil,
                    howTo: [
                        "Lukewarm water, then cleanser in small circles.",
                        "Spend extra time around the nose and hairline.",
                        "Rinse and pat dry."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Evening cleanse", phases: [
                        .init(kind: .massage, seconds: 60, instruction: "Massage in small circles for a full minute.", label: "Massage"),
                        .init(kind: .washOff, seconds: 20, instruction: "Rinse with lukewarm water and pat dry.")
                    ]),
                    isOptional: false
                )
            ))
        }

        // 2. Treatment or recovery
        steps.append(treatmentStep(s, nightPlan: nightPlan))

        // 3. Eye area
        if s.eyeFocus || s.hasEyeWrinkles {
            steps.append(eyeStep(id: "face-pm-eye", title: s.eyeProductPM, why: s.eyeReason, evening: true))
        }

        // 4. Moisturiser
        let moisturiser = s.moisturiser(evening: true)
        steps.append(StepDraft(
            id: "fallback-pm-repair",
            title: moisturiser.title,
            detail: moisturiser.detail,
            symbol: "leaf.fill",
            accent: .mint,
            guide: SkinCareStepGuide(
                amount: nightPlan?.tonightActive != nil ? "Almond-sized: actives night" : "Pea-to-almond sized",
                why: moisturiser.why,
                focusID: nil,
                howTo: [
                    "Dot it on forehead, cheeks, nose and chin.",
                    "Smooth it down gently, then down the neck. Don't rub it in.",
                    "A slightly thicker layer around the nose and mouth on actives nights."
                ],
                timer: SkinCareStepTimerPlan(productName: moisturiser.title, phases: [
                    .init(kind: .apply, seconds: 30, instruction: "Dot it on, then smooth it down gently.", demonstration: .dotSpread),
                    .init(kind: .wait, seconds: 30, instruction: "Let it settle.")
                ]),
                isOptional: false
            )
        ))

        // 5. Sculpt massage (needs the moisturiser's slip)
        if s.sculptFocus {
            steps.append(StepDraft(
                id: "face-pm-sculpt",
                title: "Massage along your jaw and cheeks",
                detail: "Two minutes of gentle drainage massage over your moisturiser.",
                symbol: "hand.raised.fingers.spread.fill",
                accent: .mint,
                guide: SkinCareStepGuide(
                    amount: "Over moisturiser, or 2 drops of face oil",
                    why: s.sculptReason,
                    focusID: s.cheekbonesFlat ? "cheekbones" : "jawline",
                    howTo: [
                        "Knuckles under the chin, glide along the jaw to the ear.",
                        "Fingertips beside the nose, sweep out under the cheekbone to the temple.",
                        "Finish with palms down the sides of the neck.",
                        "Slow strokes, light pressure. It should never hurt."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Drainage massage", phases: [
                        .init(kind: .massage, seconds: 40, instruction: "Knuckles chin to ear, ten slow strokes per side.", label: "Jawline", demonstration: .sweep),
                        .init(kind: .massage, seconds: 40, instruction: "Nose to temple, under the cheekbone.", label: "Cheekbones", demonstration: .sweep),
                        .init(kind: .massage, seconds: 25, instruction: "Palms down the neck to the collarbones.", label: "Neck drain", demonstration: .sweep)
                    ]),
                    isOptional: false
                )
            ))
        }

        // 6. Lips overnight
        if s.lipFocus {
            steps.append(StepDraft(
                id: "face-pm-lips",
                title: "Overnight lip mask",
                detail: "A thick layer of balm to repair while you sleep.",
                symbol: "mouth.fill",
                accent: .mint,
                guide: SkinCareStepGuide(
                    amount: "Thick layer",
                    why: s.lipReason,
                    focusID: "lips",
                    howTo: [
                        "Apply a generous layer, past the lip line.",
                        "Leave it on overnight. Don't lick it off.",
                        "Wipe any flakes off gently in the morning."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Lip mask", phases: [
                        .init(kind: .apply, seconds: 15, instruction: "A thick layer, just past the lip line.", demonstration: .lips)
                    ]),
                    isOptional: false
                )
            ))
        }

        return steps
    }

    private static func treatmentStep(_ s: FaceSkinSignals, nightPlan: SkinCareNightPlan?) -> StepDraft {
        guard s.hasData, let nightPlan else {
            return StepDraft(
                id: "fallback-pm-treat",
                title: "Targeted treatment (optional)",
                detail: "Where a retinoid, exfoliant or spot treatment fits if you already use one.",
                symbol: "moon.stars.fill",
                accent: .mint,
                guide: SkinCareStepGuide(
                    amount: "Pea-sized",
                    why: "Actives work best on clean, dry skin, before moisturiser. Skip this if you don't use one yet.",
                    focusID: nil,
                    howTo: [
                        "Make sure your face is completely dry.",
                        "About a pea-sized amount, dotted then spread thinly.",
                        "Keep away from the eye corners and mouth."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Treatment", phases: [
                        .init(kind: .apply, seconds: 30, instruction: "About a pea-sized amount, spread thinly on dry skin.", demonstration: .peaSize),
                        .init(kind: .wait, seconds: 120, instruction: "Let it absorb before moisturiser.")
                    ]),
                    isOptional: true
                )
            )
        }

        guard let active = nightPlan.tonightActive else {
            return StepDraft(
                id: "fallback-pm-treat",
                title: "Recovery night: hydrating serum",
                detail: "No actives tonight. Hydrate and let the barrier rebuild.",
                symbol: "leaf.circle.fill",
                accent: .mint,
                guide: SkinCareStepGuide(
                    amount: "3–4 drops on damp skin",
                    why: "Actives work better with rest nights in between. Recovery nights stop irritation from building up, which is what keeps you consistent.",
                    focusID: nil,
                    howTo: [
                        "Mist or splash so the skin is slightly damp.",
                        "Gently apply a hyaluronic acid or centella serum with your fingertips.",
                        "No exfoliants or retinoids tonight."
                    ],
                    timer: SkinCareStepTimerPlan(productName: "Hydrating serum", phases: [
                        .init(kind: .apply, seconds: 25, instruction: "Gently press it into slightly damp skin.", demonstration: .pressIn),
                        .init(kind: .wait, seconds: 45, instruction: "Let it sink in.")
                    ]),
                    isOptional: false
                )
            )
        }

        let treatment = SkinCareActive(rawValue: active) ?? .retinol
        return StepDraft(
            id: "fallback-pm-treat",
            title: treatment.title,
            detail: treatment.detail,
            symbol: "moon.stars.fill",
            accent: .mint,
            guide: SkinCareStepGuide(
                amount: treatment.amount,
                why: s.reason(for: treatment),
                focusID: treatment.focusID,
                howTo: treatment.howTo,
                timer: SkinCareStepTimerPlan(productName: treatment.title, phases: [
                    .init(kind: .apply, seconds: 30, instruction: treatment.applyInstruction,
                          demonstration: treatment == .retinol ? .peaSize : nil),
                    .init(kind: .wait, seconds: treatment.waitSeconds, instruction: treatment.waitInstruction, label: "Absorb")
                ]),
                isOptional: false
            )
        )
    }

    private static func eyeStep(id: String, title: String, why: String, evening: Bool) -> StepDraft {
        StepDraft(
            id: id,
            title: title,
            detail: "Ring finger, gentle pats along the bone. No tugging.",
            symbol: "eye.fill",
            accent: evening ? .mint : .sky,
            guide: SkinCareStepGuide(
                amount: "A small amount",
                why: why,
                focusID: "eyes",
                howTo: [
                    "A small amount on your ring finger: it's the weakest finger, so it won't pull.",
                    "Gently pat along the bone under the eye, inner to outer corner.",
                    "No pulling or tugging.",
                    "Stay off the lash line."
                ],
                timer: SkinCareStepTimerPlan(productName: title, phases: [
                    .init(kind: .apply, seconds: 30, instruction: "Ring finger, gentle pats along the bone, inner to outer corner.", label: "Pat in", demonstration: .eyes),
                    .init(kind: .wait, seconds: 30, instruction: "Let it absorb. Eyes closed, relax the brow.")
                ]),
                isOptional: false
            )
        )
    }

    // MARK: Night plan

    private static func makeNightPlan(for s: FaceSkinSignals, tonight: Int) -> SkinCareNightPlan {
        // Calendar weekdays: 1 Sun, 2 Mon … 7 Sat.
        let actives = s.eveningActives
        let nights: [Int]
        if s.breakoutLevel >= 2 && !s.hasRedness {
            nights = [2, 3, 5, 6, 7]
        } else if s.hasRedness || s.isDry {
            nights = [2, 5]
        } else {
            nights = [2, 4, 6]
        }

        var schedule: [Int: String] = [:]
        for (index, night) in nights.enumerated() where !actives.isEmpty {
            schedule[night] = actives[index % actives.count].rawValue
        }
        return SkinCareNightPlan(activeByWeekday: schedule, tonightWeekday: tonight)
    }

    // MARK: Summary

    private static func summary(
        for period: SkinCareSessionPeriod,
        signals: FaceSkinSignals,
        focuses: [SkinCareFocus],
        nightPlan: SkinCareNightPlan?
    ) -> String {
        guard signals.hasData else {
            return "A safe baseline for any skin type. Scan your face and AIscend tailors every step to what it finds."
        }
        let targets = focuses.prefix(3).map { $0.title.lowercased() }
        let targetText = targets.isEmpty ? "keeping your skin where it is" : ListFormatter.localizedString(byJoining: targets)
        if period == .evening, let nightPlan {
            let tonight = nightPlan.tonightActive.flatMap(SkinCareActive.init(rawValue:))?.shortName
            return tonight.map { "Tonight is a \($0) night. This routine targets \(targetText)." }
                ?? "Tonight is a recovery night. This routine targets \(targetText)."
        }
        return "Your scan picked these steps to target \(targetText)."
    }
}

// MARK: - Actives

enum SkinCareActive: String {
    case bha
    case retinol
    case azelaic
    case prescribed

    var title: String {
        switch self {
        case .bha: "BHA 2% (salicylic acid)"
        case .retinol: "Retinol 0.2–0.3%"
        case .azelaic: "Azelaic acid 10%"
        case .prescribed: "Your prescribed treatment"
        }
    }

    var shortName: String {
        switch self {
        case .bha: "BHA"
        case .retinol: "retinol"
        case .azelaic: "azelaic acid"
        case .prescribed: "treatment"
        }
    }

    var detail: String {
        switch self {
        case .bha: "Clears inside pores. Thin layer on dry skin."
        case .retinol: "Speeds cell turnover for smoother, clearer skin."
        case .azelaic: "Calms redness and evens tone without stinging."
        case .prescribed: "Use exactly as your GP or dermatologist directed."
        }
    }

    var amount: String {
        switch self {
        case .bha: "2–3 drops or one swipe"
        case .retinol, .azelaic: "Pea-sized for the whole face"
        case .prescribed: "As prescribed"
        }
    }

    var focusID: String {
        switch self {
        case .bha: "clarity"
        case .retinol: "texture"
        case .azelaic: "tone"
        case .prescribed: "clarity"
        }
    }

    var applyInstruction: String {
        switch self {
        case .bha: "Thin layer on fully dry skin, focus on the T-zone."
        case .retinol: "Pea-sized, dot on forehead, cheeks and chin, then spread."
        case .azelaic: "Pea-sized, spread thinly over the whole face."
        case .prescribed: "Apply exactly as directed."
        }
    }

    var waitSeconds: Int {
        switch self {
        case .retinol, .prescribed: 4 * 60
        case .bha, .azelaic: 2 * 60
        }
    }

    var waitInstruction: String {
        switch self {
        case .retinol: "Let it absorb. Brush your teeth while you wait."
        default: "Let it absorb before moisturiser."
        }
    }

    var howTo: [String] {
        switch self {
        case .bha:
            [
                "Skin must be completely dry, or it stings more.",
                "Thin layer, extra on the nose, chin and forehead.",
                "Avoid the eyes and the corners of the mouth.",
                "Tingling is normal. Burning means rinse it off."
            ]
        case .retinol:
            [
                "Completely dry skin. Dermatologists suggest waiting 20–30 minutes after washing.",
                "About a pea-sized amount for the whole face, dot then spread thin.",
                "Keep clear of eye corners, nostrils and lip edges.",
                "Flaky or tight? Put moisturiser on first (the sandwich method)."
            ]
        case .azelaic:
            [
                "Pea-sized, spread in a thin, even layer.",
                "Fine to use on red or blotchy patches.",
                "A brief itch the first week is normal."
            ]
        case .prescribed:
            [
                "Follow the amount and frequency on your prescription.",
                "Don't stack other exfoliants or retinoids on top."
            ]
        }
    }
}

// MARK: - Signals

/// The skin-relevant reads from one face scan.
private struct FaceSkinSignals {
    var hasData = false
    var skinScore: Double?
    var eyesScore: Double?
    var acneLevel: String?
    var skinFeatures: Set<String> = []
    var jawDefinition: String?
    var faceShape: String?
    var cheekbonesFlat = false
    var canthalNegative = false
    var lipColour: String?
    var lipSize: String?

    init() {}

    init(payload: ScanPayload) {
        func first(_ paths: [[String]]) -> String? {
            for path in paths {
                if let value = payload.scanRoutineStrings(at: path).first?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !value.isEmpty {
                    return value
                }
            }
            return nil
        }

        skinScore = payload.result.scores.skin
        eyesScore = payload.result.scores.eyes
        acneLevel = first([["Acne_level"], ["acne_level"], ["acneLevel"], ["front_profile", "skin", "acne_level"]])?.lowercased()
        for path in [["Skin_features"], ["skin_features"], ["skinFeatures"], ["front_profile", "skin", "features"]] {
            for feature in payload.scanRoutineStrings(at: path) {
                skinFeatures.insert(Self.normalized(feature))
            }
        }
        jawDefinition = first([["front_profile", "jaw_area", "visibility"]])?.lowercased()
        faceShape = first([["front_profile", "face", "face_shape"]])
        cheekbonesFlat = first([["front_profile", "face", "cheekbone_prominence"]])?.lowercased() == "flat"
        canthalNegative = first([["front_profile", "eyes", "canthal_tilt"]])?.lowercased() == "negative"
        lipColour = first([["front_profile", "lips", "colour"]])
        lipSize = first([["front_profile", "lips", "size"]])?.lowercased()

        hasData = skinScore != nil || acneLevel != nil || !skinFeatures.isEmpty
            || jawDefinition != nil || faceShape != nil || lipColour != nil
    }

    private static func normalized(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: #"[\s_-]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private func has(_ feature: String) -> Bool { skinFeatures.contains(feature) }

    // Skin

    var breakoutLevel: Int {
        switch acneLevel {
        case "severe acne": 3
        case "moderate acne": 2
        case "minor breakout": 1
        default: 0
        }
    }

    var isOily: Bool { has("oily skin") || has("blackheads") || has("large pores on face") || has("sebaceous filaments") }
    var isDry: Bool { has("dry skin") }
    var hasRedness: Bool { has("face redness") }
    var hasPigment: Bool { has("dark spots on face") }
    var hasTexture: Bool { has("rough texture on face") || has("dull skin") }
    var hasLines: Bool { has("forehead wrinkles") || has("under eye wrinkles") }
    var hasEyeWrinkles: Bool { has("under eye wrinkles") }
    var hasRazorBumps: Bool { has("razor bumps") }
    var lowSkinScore: Bool { (skinScore ?? 100) < 70 }

    var oilReason: String {
        if breakoutLevel >= 1, let acneLevel { return acneLevel }
        if has("blackheads") { return "blackheads" }
        if has("large pores on face") { return "visible pores" }
        return "oily skin"
    }

    var morningSerum: (title: String, detail: String, why: String, focusID: String?) {
        guard hasData else {
            return ("Antioxidant serum (optional)",
                    "Vitamin C or niacinamide on damp skin.",
                    "Antioxidants buffer daily UV and pollution stress. Optional if you're keeping things simple.",
                    nil)
        }
        if hasRedness {
            return ("Niacinamide 5% serum",
                    "Calms redness and strengthens the barrier.",
                    "Your scan picked up redness. Niacinamide calms it and strengthens the barrier without stinging.",
                    "redness")
        }
        if isOily || breakoutLevel >= 1 {
            return ("Niacinamide 10% serum",
                    "Regulates oil and the look of pores.",
                    "Your scan shows \(oilReason). Niacinamide cuts surface oil and calms breakout redness through the day.",
                    "clarity")
        }
        if hasPigment || hasTexture {
            return ("Vitamin C serum",
                    "Brightens and evens tone under SPF.",
                    "Your scan flagged \(hasPigment ? "dark spots" : "dull, uneven texture"). Vitamin C under SPF brightens and fades marks over 6–8 weeks.",
                    hasPigment ? "tone" : "texture")
        }
        if isDry {
            return ("Hyaluronic acid serum",
                    "Pulls water into the skin. Apply on damp skin.",
                    "Your scan shows dry skin. Hyaluronic acid on damp skin plumps and smooths fine dryness lines.",
                    nil)
        }
        if let skinScore, skinScore < 70 {
            return ("Niacinamide 5% serum",
                    "Evens tone and refines texture.",
                    "Skin quality scored \(Int(skinScore.rounded()))/100. Niacinamide is the gentlest all-round upgrade for tone and texture.",
                    "clarity")
        }
        return ("Vitamin C serum",
                "Keeps skin bright and protected.",
                "Your skin quality is already strong. Vitamin C helps keep it that way under SPF.",
                nil)
    }

    func moisturiser(evening: Bool) -> (title: String, detail: String, why: String) {
        if hasRedness || isDry {
            return ("Ceramide barrier cream",
                    "Fragrance-free, rebuilds the skin barrier.",
                    "Your scan shows \(hasRedness ? "redness" : "dry skin"). Ceramides repair the barrier, which is what calms both.")
        }
        if isOily || breakoutLevel >= 1 {
            return (evening ? "Light gel-cream" : "Oil-free gel moisturiser",
                    "Hydrates without clogging pores.",
                    "Oily skin still needs water. Skipping moisturiser makes skin produce more oil. Gel textures won't clog.")
        }
        return (evening ? "Barrier moisturiser" : "Lightweight moisturiser",
                evening ? "Seals in everything underneath overnight." : "Hydrates before SPF.",
                evening ? "Locks in tonight's serum and supports overnight repair." : "Keeps the barrier supported and gives your SPF an even base.")
    }

    var eveningActives: [SkinCareActive] {
        if breakoutLevel >= 3 { return [.prescribed] }
        // Reactive skin gets only the gentlest active.
        if hasRedness { return [.azelaic] }
        // Several actives rotate across the treatment nights, never stacked.
        var actives: [SkinCareActive] = []
        if hasPigment { actives.append(.azelaic) }
        if isOily || breakoutLevel >= 1 || hasRazorBumps { actives.append(.bha) }
        if hasTexture || hasLines || lowSkinScore || actives.isEmpty { actives.append(.retinol) }
        return actives
    }

    func reason(for active: SkinCareActive) -> String {
        switch active {
        case .bha:
            return "Your scan shows \(hasRazorBumps && breakoutLevel == 0 && !isOily ? "razor bumps" : oilReason). BHA dissolves the oil inside pores, which is where breakouts and bumps start."
        case .retinol:
            if hasLines { return "Your scan picked up fine lines. Retinol is the most proven topical for smoothing them over 8–12 weeks." }
            if let skinScore, skinScore < 70 {
                return "Skin quality scored \(Int(skinScore.rounded()))/100. Retinol speeds cell turnover, the single biggest lever for clarity and texture."
            }
            return "Retinol speeds cell turnover for smoother texture and clearer skin over 8–12 weeks."
        case .azelaic:
            return "Your scan flagged \(hasRedness ? "redness" : "dark spots"). Azelaic acid calms redness and fades marks while being gentle enough for reactive skin."
        case .prescribed:
            return "Your scan read severe acne. That needs a GP or dermatologist. Over-the-counter actives can't match prescription treatment."
        }
    }

    // Face

    var needsDepuff: Bool {
        guard hasData else { return false }
        let softJaw = ["poor", "terrible", "normal"].contains(jawDefinition ?? "")
        return softJaw || faceShape?.lowercased() == "round" || has("eye bags")
    }

    var depuffReason: String {
        if let jawDefinition, ["poor", "terrible", "normal"].contains(jawDefinition) {
            return "Your jaw definition read \"\(jawDefinition)\". Overnight fluid softens the jaw edge. Cold water plus lymphatic sweeps visibly tighten it for a few hours. Lower body fat is what changes it long term."
        }
        if faceShape?.lowercased() == "round" {
            return "Your face shape read round. Morning puffiness adds to the width; a cold rinse and drainage massage make the outline read sharper."
        }
        return "Your scan picked up eye bags. Cold and gentle drainage move overnight fluid out of the face."
    }

    var sculptFocus: Bool {
        guard hasData else { return false }
        return cheekbonesFlat || ["poor", "terrible"].contains(jawDefinition ?? "")
    }

    var sculptReason: String {
        if cheekbonesFlat {
            return "Your cheekbones read flat. Puffiness can hide the cheekbone line; a gentle drainage massage reduces it for a few hours. It doesn't change bone or fat."
        }
        return "Your jaw definition read \"\(jawDefinition ?? "soft")\". A nightly drainage massage reduces the puffiness that blurs the jaw edge by morning. It doesn't change bone or fat; lower body fat is what changes the jaw long term."
    }

    var eyeFocus: Bool {
        guard hasData else { return false }
        return has("eye bags") || has("dark circles on face") || has("under eye wrinkles")
            || canthalNegative || (eyesScore ?? 100) < 60
    }

    var eyeReason: String {
        if has("dark circles on face") { return "Your scan picked up dark circles. Caffeine and vitamin C brighten the under-eye over a few weeks." }
        if has("eye bags") { return "Your scan picked up eye bags. Caffeine tightens and de-puffs the under-eye." }
        if hasEyeWrinkles { return "Your scan picked up under-eye lines. A peptide eye cream hydrates and smooths the thinnest skin on your face." }
        if canthalNegative {
            return "Your canthal tilt read negative. Skin care can't move bone, but puffiness at the outer corners makes them read lower. Keeping the under-eye tight keeps them looking lifted."
        }
        return "Your eye area is your lowest-scoring zone. A fresh, de-puffed under-eye is the quickest visible change there."
    }

    var eyeProductAM: String {
        has("dark circles on face") ? "Caffeine + vitamin C eye serum" : "Caffeine eye serum"
    }

    var eyeProductPM: String {
        hasEyeWrinkles ? "Peptide eye cream" : "Hydrating eye cream"
    }

    // Lips

    var lipsPale: Bool {
        ["pale pink", "nude pink", "nude beige", "beige brown", "light peach", "peachy nude"]
            .contains(lipColour?.lowercased() ?? "")
    }

    var lipsDark: Bool {
        ["burgundy", "plum", "brownish rose", "brick"].contains(lipColour?.lowercased() ?? "")
    }

    var lipsThin: Bool { (lipSize ?? "").contains("too thin") }

    var lipFocus: Bool { hasData && (lipsPale || lipsDark || lipsThin) }

    var lipReason: String {
        if lipsPale { return "Your lip colour read \(lipColour ?? "pale"), which blends into the skin. A tint close to your natural colour adds definition, and SPF stops them drying out." }
        if lipsDark { return "Your lip colour read \(lipColour ?? "dark"). Sun exposure darkens lips further. Daily SPF balm keeps the tone even." }
        return "Your scan shows a thin \(lipSize?.contains("top") == true ? "top" : "bottom") lip. Hydrated lips look fuller and the edge reads sharper."
    }

    // Focus list for the guide

    var focuses: [SkinCareFocus] {
        guard hasData else { return [] }
        var list: [SkinCareFocus] = []
        if breakoutLevel >= 1 || isOily || lowSkinScore {
            let reading: String
            if let acneLevel, breakoutLevel >= 1 { reading = "Acne: \(acneLevel)" }
            else if isOily { reading = "Scan: \(oilReason)" }
            else { reading = "Skin quality \(Int((skinScore ?? 0).rounded()))/100" }
            list.append(SkinCareFocus(id: "clarity", title: "Skin clarity", reading: reading, symbol: "sparkles"))
        }
        if hasRedness {
            list.append(SkinCareFocus(id: "redness", title: "Redness", reading: "Scan: face redness", symbol: "flame"))
        }
        if hasPigment {
            list.append(SkinCareFocus(id: "tone", title: "Even tone", reading: "Scan: dark spots", symbol: "circle.lefthalf.filled"))
        }
        if hasTexture || hasLines {
            list.append(SkinCareFocus(id: "texture", title: "Smooth texture", reading: hasLines ? "Scan: fine lines" : "Scan: uneven texture", symbol: "square.stack.3d.down.forward"))
        }
        if needsDepuff || sculptFocus, !(jawDefinition == nil && faceShape?.lowercased() != "round") {
            list.append(SkinCareFocus(
                id: "jawline",
                title: "Jawline definition",
                reading: jawDefinition.map { "Jaw definition: \($0)" } ?? "Face shape: \(faceShape ?? "round")",
                symbol: "chevron.down"
            ))
        }
        if cheekbonesFlat {
            list.append(SkinCareFocus(id: "cheekbones", title: "Cheekbone contour", reading: "Cheekbones: flat", symbol: "triangle"))
        }
        if eyeFocus {
            let reading: String
            if has("dark circles on face") { reading = "Scan: dark circles" }
            else if has("eye bags") { reading = "Scan: eye bags" }
            else if canthalNegative { reading = "Canthal tilt: negative" }
            else { reading = "Eye score \(Int((eyesScore ?? 0).rounded()))/100" }
            list.append(SkinCareFocus(id: "eyes", title: "Eye area", reading: reading, symbol: "eye"))
        }
        if lipFocus {
            list.append(SkinCareFocus(
                id: "lips",
                title: "Lip definition",
                reading: lipColour.map { "Lip colour: \($0)" } ?? "Lips: \(lipSize ?? "thin")",
                symbol: "mouth"
            ))
        }
        if list.isEmpty, let skinScore {
            list.append(SkinCareFocus(id: "maintain", title: "Maintain skin quality", reading: "Skin quality \(Int(skinScore.rounded()))/100", symbol: "checkmark.seal"))
        }
        return list
    }
}

private struct StepDraft {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let guide: SkinCareStepGuide
}
