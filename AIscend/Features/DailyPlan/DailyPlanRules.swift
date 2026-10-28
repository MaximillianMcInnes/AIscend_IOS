//
//  DailyPlanRules.swift
//  AIscend
//
//  Deterministic recommendation rules. Each rule looks only at supported
//  observations and the user's own answers, and either recommends something,
//  asks one question it needs first, or explains why it is held back.
//
//  Ground rules baked into every rule:
//  - No claims that sleep, water, exercises or posture change bone structure,
//    eye spacing or fixed proportions.
//  - No diagnoses, prescription treatments or cosmetic procedures.
//  - Styling is offered as an aesthetic option, never as correcting a defect.
//  - New skincare actives only after checking current products and sensitivity,
//    and never stacked with another exfoliant or retinoid.
//

import Foundation

enum PlanRuleOutcome {
    case recommend(PlanRecommendation)
    case ask(PlanQuestionID, unlocks: String)
    case heldBack(String)
    case notApplicable
}

struct PlanRuleContext {
    let inputs: PlanInputs
    let observations: [String: PlanObservation]

    var preferences: PlanPreferences { inputs.preferences }

    func face(_ field: String) -> PlanObservation? {
        observations[PlanObservationBuilder.faceObservationID(field)]
    }

    func faceValueKey(_ field: String) -> String? {
        face(field)?.rawValue.scanGlowupKey
    }

    /// Reliable skin observations at or above a 0-10 concern threshold, worst first.
    func skin(_ keys: [String], atLeast threshold: Double) -> [PlanObservation] {
        keys.compactMap { observations[PlanObservationBuilder.skinObservationID($0)] }
            .filter { (Double($0.rawValue) ?? 0) >= threshold }
            .sorted { (Double($0.rawValue) ?? 0) > (Double($1.rawValue) ?? 0) }
    }

    func profile(_ id: String) -> PlanObservation? { observations[id] }

    /// Gate for adding a new skincare active.
    func gateNewActive(_ active: SkinActive, unlocks title: String) -> PlanRuleOutcome? {
        guard let actives = preferences.currentActives else {
            return .ask(.currentActives, unlocks: title)
        }
        guard let sensitivity = preferences.sensitivity else {
            return .ask(.sensitivity, unlocks: title)
        }
        if actives.contains(active) {
            return .heldBack("Already using \(active.shortTitle).")
        }
        if active.isExfoliatingOrRetinoid, actives.contains(.prescriptionRetinoid) {
            return .heldBack("You use a prescribed retinoid. Adding another exfoliant or retinoid risks irritation; ask your prescriber before adding anything.")
        }
        if active.isExfoliatingOrRetinoid, let existing = actives.first(where: \.isExfoliatingOrRetinoid) {
            return .heldBack("You already use \(existing.shortTitle). Stacking a second exfoliant or retinoid raises irritation risk.")
        }
        if sensitivity == .sensitive, active == .glycolicOrLacticAcid || active == .retinol {
            return .heldBack("Held back because your skin reacts easily.")
        }
        return nil
    }
}

private func evidence(_ observation: PlanObservation) -> PlanEvidence {
    PlanEvidence(observationID: observation.id, summary: "\(observation.label): \(observation.value)")
}

private func lowestConfidence(_ observations: [PlanObservation]) -> PlanConfidence {
    let analysis = observations.filter { $0.source == .faceScan || $0.source == .skinScan }
    return (analysis.isEmpty ? observations : analysis).map(\.confidence).min() ?? .moderate
}

private func confidenceNote(_ observations: [PlanObservation]) -> String {
    let confidence = lowestConfidence(observations)
    let inferred = observations.contains { $0.kind == .inferred }
    let base: String
    switch confidence {
    case .high: base = "Clearly detected in your scan."
    case .moderate: base = "Read from a single photo, so treat it as a good estimate rather than a measurement."
    case .low: base = "Tentative: photo quality or lighting made this reading uncertain."
    }
    return inferred ? base + " Part of this is an inference, not a direct measurement." : base
}

/// Colours that suit each colour season (mirrors the glow-up findings table).
let planSeasonalPalettes: [String: (wear: String, avoid: String)] = [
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

enum DailyPlanRules {
    static let skinConcernThreshold = 4.0

    static let all: [(id: String, evaluate: (PlanRuleContext) -> PlanRuleOutcome)] = [
        ("skin.acne", acne),
        ("skin.redness.calm", rednessCalm),
        ("skin.sunscreen", sunscreen),
        ("skin.barrier.moisture", barrierMoisture),
        ("skin.oil.control", oilControl),
        ("skin.tone.niacinamide", toneNiacinamide),
        ("skin.texture.exfoliant", textureExfoliant),
        ("skin.undereye", underEye),
        ("skin.basics", skinBasics),
        ("skin.labs_scan", skinLabsScan),
        ("groom.brows.lift", browLift),
        ("groom.brows.tint", browTint),
        ("groom.brows.symmetry", browSymmetry),
        ("style.haircut", haircut),
        ("style.brow_spacing", browSpacing),
        ("style.facial_hair", facialHair),
        ("style.glasses", glasses),
        ("style.colour", colourSeason),
        ("style.scan_retake", scanRetake),
        ("habit.sleep.winddown", sleepWindDown),
        ("habit.sleep.wake", sleepWake),
        ("habit.water.spread", waterSpread),
        ("starter.skin.basics", starterSkinBasics),
        ("starter.face_scan", starterFaceScan)
    ]

    // MARK: - Skin

    static func acne(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let acne = c.skin(["acne"], atLeast: skinConcernThreshold).first else { return .notApplicable }
        let title = "Treat breakouts with one product"
        guard let actives = c.preferences.currentActives else { return .ask(.currentActives, unlocks: title) }
        guard let sensitivity = c.preferences.sensitivity else { return .ask(.sensitivity, unlocks: title) }
        let evidenceList = [acne] + [c.profile("profile.actives"), c.profile("profile.sensitivity")].compactMap { $0 }
        let referral = "If spots are deep, painful or leave dark marks or scars, a GP or dermatologist can help. This plan doesn't replace that."

        if actives.contains(.prescriptionRetinoid) {
            return .recommend(
                PlanRecommendation(
                    id: "skin.acne", track: .skinGrooming,
                    title: "Support your prescribed acne routine",
                    evidence: evidenceList.map(evidence),
                    confidence: lowestConfidence([acne]), confidenceNote: confidenceNote([acne]),
                    whyRelevant: "Your Skin Labs scan picked up visible breakouts, and you already use a prescribed retinoid, so the safest step is consistency, not another product.",
                    action: "Use your prescribed treatment exactly as directed. Change your pillowcase twice a week and avoid picking or squeezing spots.",
                    cadence: .daily, frequency: "Every day; pillowcase on Sunday and Wednesday",
                    expectedBenefit: "Fewer irritated or infected spots while your treatment works.",
                    limits: "These habits support your treatment; they don't replace it or speed it up.",
                    reviewAfterDays: 56,
                    reviewNote: "Retake a Skin Labs scan in 8 weeks in the same light.",
                    progressMeasure: "Days without picking; new spots counted each Sunday.",
                    cost: .free, costNote: "Free", minutesPerSession: 1,
                    contraindications: [referral], askFor: nil, introducesActive: nil,
                    tags: ["acne"], goalLinks: [.skin, .overallAttractiveness], isStarter: false, usefulness: 0.7
                )
            )
        }

        if let current = [SkinActive.salicylicAcid, .benzoylPeroxide, .azelaicAcid].first(where: actives.contains) {
            return .recommend(
                PlanRecommendation(
                    id: "skin.acne", track: .skinGrooming,
                    title: "Give your \(current.shortTitle) a fair trial",
                    evidence: evidenceList.map(evidence),
                    confidence: lowestConfidence([acne]), confidenceNote: confidenceNote([acne]),
                    whyRelevant: "Breakouts were visible in your skin scan and you already use \(current.shortTitle), which targets them. Adding a second acne product usually adds irritation, not speed.",
                    action: "Keep using \(current.shortTitle) on the same schedule every week, and don't add another acne product for 8 weeks.",
                    cadence: .daily, frequency: "Same schedule as now",
                    expectedBenefit: "Acne products typically need 6-8 weeks of steady use to show what they can do.",
                    limits: "If nothing has changed after 8 consistent weeks, that's when to change approach, ideally with a pharmacist or GP.",
                    reviewAfterDays: 56,
                    reviewNote: "Compare a Skin Labs scan at week 8 with this one.",
                    progressMeasure: "Weeks used without gaps; new spots counted each Sunday.",
                    cost: .free, costNote: "Uses what you have", minutesPerSession: 1,
                    contraindications: [referral], askFor: nil, introducesActive: nil,
                    tags: ["acne"], goalLinks: [.skin, .overallAttractiveness], isStarter: false, usefulness: 0.75
                )
            )
        }

        let active: SkinActive = sensitivity == .sensitive ? .benzoylPeroxide : .salicylicAcid
        if let gate = c.gateNewActive(active, unlocks: title) { return gate }
        let action: String
        let frequency: String
        var contraindications = [
            "Start it in a week when you're not adding any other new skincare.",
            referral
        ]
        if active == .benzoylPeroxide {
            action = "On clean, dry skin, apply a 2.5% benzoyl peroxide wash to breakout areas, leave it for 60 seconds, then rinse. Moisturise afterwards."
            frequency = "Every other evening; daily after 2 weeks if your skin is comfortable"
            contraindications.insert("Benzoyl peroxide bleaches towels, pillowcases and clothing. Use a white towel.", at: 0)
        } else {
            action = "After cleansing in the evening, apply a thin layer of a 2% salicylic acid (BHA) leave-on to breakout areas, then moisturise."
            frequency = "3 evenings a week; nightly after 2 weeks if there's no stinging or peeling"
            contraindications.insert("Skip it on any night your skin stings or peels, and don't use it with a retinoid on the same night.", at: 0)
        }
        return .recommend(
            PlanRecommendation(
                id: "skin.acne", track: .skinGrooming,
                title: title,
                evidence: evidenceList.map(evidence),
                confidence: lowestConfidence([acne]), confidenceNote: confidenceNote([acne]),
                whyRelevant: "Your Skin Labs scan detected visible breakouts. You don't use an acne active yet, so one well-chosen product is the most direct lever." + (sensitivity == .sensitive ? " Because your skin reacts easily, this uses a short-contact wash." : ""),
                action: action,
                cadence: .daily, frequency: frequency,
                expectedBenefit: "Fewer new breakouts over 6-8 weeks for many people.",
                limits: "It won't clear existing marks quickly, and some people see a short purging phase in weeks 2-4.",
                reviewAfterDays: 56,
                reviewNote: "Judge it at week 8, not before. Retake a Skin Labs scan in the same light.",
                progressMeasure: "New spots counted each Sunday in the same mirror and light; aim for a downward trend by week 8.",
                cost: .low, costNote: "One product (budget options are widely available)", minutesPerSession: 2,
                contraindications: contraindications, askFor: nil, introducesActive: active,
                tags: ["acne", "exfoliant"], goalLinks: [.skin, .overallAttractiveness], isStarter: false, usefulness: 0.9
            )
        )
    }

    static func rednessCalm(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let redness = c.skin(["redness", "rosacea_like_redness", "eczema_like_irritation"], atLeast: skinConcernThreshold)
        guard let top = redness.first else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "skin.redness.calm", track: .skinGrooming,
                title: "Calm visible redness with a simpler routine",
                evidence: redness.map(evidence),
                confidence: lowestConfidence([top]), confidenceNote: confidenceNote([top]),
                whyRelevant: "Your skin scan picked up visible redness or irritation. The quickest way to see whether your routine is contributing is to strip it back.",
                action: "For 14 days, wash with lukewarm water and a fragrance-free cleanser, use a fragrance-free moisturiser, and pause scrubs, acids and toners.",
                cadence: .daily, frequency: "Morning and evening for 14 days",
                expectedBenefit: "If products were irritating your skin, redness often settles within two weeks.",
                limits: "AIScend can't tell why skin looks red. If redness persists, burns, comes with bumps or flares with food, heat or alcohol, see a GP.",
                reviewAfterDays: 14,
                reviewNote: "On day 14, compare a photo in the same light with today's.",
                progressMeasure: "Days on the simplified routine; same-light photo on day 1 and day 14.",
                cost: .free, costNote: "Usually uses what you have", minutesPerSession: 3,
                contraindications: ["Don't start a new active product during these 14 days."],
                askFor: nil, introducesActive: nil,
                tags: ["pause_exfoliants"], goalLinks: [.skin, .overallAttractiveness], isStarter: false, usefulness: 0.8
            )
        )
    }

    static func sunscreen(_ c: PlanRuleContext) -> PlanRuleOutcome {
        var triggers = c.skin(
            ["pigmentation", "hyperpigmentation", "uneven_pigmentation", "sun_spots", "wrinkles", "crows_feet", "forehead_lines"],
            atLeast: 3
        )
        if triggers.isEmpty, let score = c.observations["face.Scores.skin"],
           let value = Double(score.rawValue), value < 70 {
            triggers = [score]
        }
        guard !triggers.isEmpty else { return .notApplicable }
        let title = "Make SPF the last step every morning"
        guard let usesSunscreen = c.preferences.usesDailySunscreen else { return .ask(.dailySunscreen, unlocks: title) }
        guard !usesSunscreen else { return .heldBack("You already wear sunscreen most mornings.") }
        let shown = Array(triggers.prefix(2))
        return .recommend(
            PlanRecommendation(
                id: "skin.sunscreen", track: .skinGrooming,
                title: title,
                evidence: (shown + [c.profile("profile.sunscreen")].compactMap { $0 }).map(evidence),
                confidence: lowestConfidence(shown), confidenceNote: confidenceNote(shown),
                whyRelevant: "Your scan picked up \(shown.map { $0.label.lowercased() }.joined(separator: " and ")), which daylight makes more visible over time, and you said sunscreen isn't a daily habit yet.",
                action: "After moisturiser, apply a broad-spectrum SPF 30+ to face, ears and neck: about two finger-lengths. Reapply if you're outside for more than 2 hours.",
                cadence: .daily, frequency: "Every morning, including cloudy days",
                expectedBenefit: "Prevents further sun-driven darkening and lines, and helps existing marks fade instead of deepening.",
                limits: "Existing spots and lines fade slowly, if at all, from sunscreen alone. This is about preventing more.",
                reviewAfterDays: 56,
                reviewNote: "Compare same-light photos or a Skin Labs scan at week 8.",
                progressMeasure: "Mornings applied out of 7; aim for 6.",
                cost: .low, costNote: "One sunscreen (budget options are widely available)", minutesPerSession: 1,
                contraindications: ["If a sunscreen stings, switch to a mineral (zinc oxide) formula."],
                askFor: nil, introducesActive: nil,
                tags: ["sunscreen"], goalLinks: [.skin, .overallAttractiveness], isStarter: false, usefulness: 0.9
            )
        )
    }

    static func barrierMoisture(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let dry = c.skin(["dryness", "hydration", "oiliness_dry"], atLeast: skinConcernThreshold)
        guard let top = dry.first else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "skin.barrier.moisture", track: .skinGrooming,
                title: "Moisturise onto damp skin",
                evidence: dry.map(evidence),
                confidence: lowestConfidence([top]), confidenceNote: confidenceNote([top]),
                whyRelevant: "Your skin scan read your skin as dry or low in surface moisture. Moisturiser applied to damp skin holds water in better than on dry skin.",
                action: "Within a minute of washing, while skin is still damp, apply moisturiser to face and neck. At night, use a slightly thicker layer if your skin feels tight.",
                cadence: .daily, frequency: "Morning and evening",
                expectedBenefit: "Less tightness and flaking within 1-2 weeks, and a smoother look.",
                limits: "Drinking more water doesn't directly fix dry-looking skin. Moisturiser and a gentle cleanser do more.",
                reviewAfterDays: 14,
                reviewNote: "Check tightness after washing on day 14.",
                progressMeasure: "Mornings and evenings done; note tightness 1-3 each Sunday.",
                cost: .low, costNote: "One moisturiser (budget options are widely available)", minutesPerSession: 1,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["moisturiser"], goalLinks: [.skin], isStarter: false, usefulness: 0.7
            )
        )
    }

    static func oilControl(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let oil = c.skin(["oiliness", "pores"], atLeast: 5)
        guard let top = oil.first else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "skin.oil.control", track: .skinGrooming,
                title: "Control midday shine without over-washing",
                evidence: oil.map(evidence),
                confidence: lowestConfidence([top]), confidenceNote: confidenceNote([top]),
                whyRelevant: "Your skin scan picked up visible oil or pores. Over-washing tends to make shine rebound, so this keeps it to twice a day.",
                action: "Wash your face no more than twice a day and use a light gel moisturiser. Midday, press a blotting paper on shiny areas instead of washing again.",
                cadence: .daily, frequency: "Every day",
                expectedBenefit: "Less shine in photos by midday.",
                limits: "Pore size is largely genetic. This reduces shine, not pore size.",
                reviewAfterDays: 21,
                reviewNote: "Compare a midday photo in week 3 with today.",
                progressMeasure: "Days you stuck to two washes.",
                cost: .low, costNote: "Blotting papers and a gel moisturiser (budget options are widely available)", minutesPerSession: 1,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["oil"], goalLinks: [.skin], isStarter: false, usefulness: 0.55
            )
        )
    }

    static func toneNiacinamide(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let tone = c.skin(["pigmentation", "hyperpigmentation", "uneven_pigmentation", "sun_spots"], atLeast: skinConcernThreshold)
        guard let top = tone.first else { return .notApplicable }
        let title = "Trial niacinamide for uneven tone"
        if let gate = c.gateNewActive(.niacinamide, unlocks: title) { return gate }
        if c.preferences.currentActives?.contains(.vitaminC) == true {
            return .heldBack("You already use vitamin C for tone. Give it time before adding another.")
        }
        return .recommend(
            PlanRecommendation(
                id: "skin.tone.niacinamide", track: .skinGrooming,
                title: title,
                evidence: ([top] + [c.profile("profile.actives")].compactMap { $0 }).map(evidence),
                confidence: lowestConfidence([top]), confidenceNote: confidenceNote([top]),
                whyRelevant: "Your skin scan detected uneven tone or dark spots. Niacinamide is one of the gentlest tone ingredients and doesn't clash with sunscreen.",
                action: "Each morning after cleansing, apply 2-3 drops of a 4-5% niacinamide serum, then moisturiser and sunscreen.",
                cadence: .experiment, frequency: "Every morning for 8 weeks",
                expectedBenefit: "A modest, gradual evening of tone for some people.",
                limits: "Without daily sunscreen, any gain is usually undone. Deep or long-standing marks may not shift.",
                reviewAfterDays: 56,
                reviewNote: "Decide at week 8 whether to keep it, using a same-light photo.",
                progressMeasure: "Mornings used; same-light photo at weeks 0, 4 and 8.",
                cost: .low, costNote: "One serum (budget options are widely available)", minutesPerSession: 1,
                contraindications: ["Stop if it causes flushing or stinging.", "Add it only once sunscreen is a daily habit."],
                askFor: nil, introducesActive: .niacinamide,
                tags: ["tone_serum"], goalLinks: [.skin], isStarter: false, usefulness: 0.55
            )
        )
    }

    static func textureExfoliant(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let texture = c.skin(["texture"], atLeast: 5)
        guard let top = texture.first else { return .notApplicable }
        let title = "Trial a gentle exfoliant for texture"
        if let gate = c.gateNewActive(.glycolicOrLacticAcid, unlocks: title) { return gate }
        return .recommend(
            PlanRecommendation(
                id: "skin.texture.exfoliant", track: .skinGrooming,
                title: title,
                evidence: ([top] + [c.profile("profile.actives"), c.profile("profile.sensitivity")].compactMap { $0 }).map(evidence),
                confidence: lowestConfidence([top]), confidenceNote: confidenceNote([top]),
                whyRelevant: "Your skin scan picked up uneven texture, and you don't use an exfoliant or retinoid yet.",
                action: "On two non-consecutive evenings a week, apply a 5% lactic acid or mandelic acid product after cleansing, then moisturise.",
                cadence: .experiment, frequency: "2 evenings a week for 6 weeks",
                expectedBenefit: "Skin can feel and look smoother within a few weeks.",
                limits: "It won't change scarring or deep pores.",
                reviewAfterDays: 42,
                reviewNote: "Decide at week 6 whether to keep it.",
                progressMeasure: "Evenings used; texture in a close-up daylight photo at week 0 and 6.",
                cost: .low, costNote: "One product (budget options are widely available)", minutesPerSession: 1,
                contraindications: ["Don't use on the same night as any other acid or retinoid.", "Wear sunscreen the next morning."],
                askFor: nil, introducesActive: .glycolicOrLacticAcid,
                tags: ["exfoliant"], goalLinks: [.skin], isStarter: false, usefulness: 0.5
            )
        )
    }

    static func underEye(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let underEye = c.skin(["dark_circles", "under_eye"], atLeast: 5)
        guard let top = underEye.first else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "skin.undereye", track: .skinGrooming,
                title: "Test whether puffiness responds to cold and sleep",
                evidence: ([top] + [c.profile("tracking.sleep_average")].compactMap { $0 }).map(evidence),
                confidence: .low,
                confidenceNote: "The darkness under your eyes was detected, but its cause can't be read from a photo. Linking it to sleep or puffiness is a tentative inference.",
                whyRelevant: "Your skin scan picked up visible under-eye darkness. Some of it can be puffiness, which responds to cold and steady sleep; some is pigment or anatomy, which doesn't.",
                action: "On mornings your eyes look puffy, hold a cold compress or chilled spoon under each eye for 1-2 minutes. Log your sleep the same morning.",
                cadence: .experiment, frequency: "Mornings you notice puffiness, for 2 weeks",
                expectedBenefit: "Less morning puffiness if fluid is part of the picture. Concealer is the fastest reversible option for colour.",
                limits: "Dark circles from pigment or the shape of the under-eye area won't change with cold, sleep or water.",
                reviewAfterDays: 14,
                reviewNote: "After 2 weeks, check whether puffy mornings line up with short nights.",
                progressMeasure: "Puffy mornings out of 7, next to your logged sleep.",
                cost: .free, costNote: "Free", minutesPerSession: 2,
                contraindications: ["Don't press ice directly on skin."],
                askFor: nil, introducesActive: nil,
                tags: ["undereye"], goalLinks: [.eyes, .skin], isStarter: false, usefulness: 0.4
            )
        )
    }

    static func skinBasics(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard c.inputs.skinScan == nil,
              let score = c.observations["face.Scores.skin"], let value = Double(score.rawValue), value < 70
        else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "skin.basics", track: .skinGrooming,
                title: "Lock in a three-step skin baseline",
                evidence: [evidence(score)],
                confidence: min(score.confidence, .moderate), confidenceNote: confidenceNote([score]),
                whyRelevant: "Your face scan gave a lower overall skin estimate, but it can't say which concern is behind it. A consistent baseline is the safe starting point until a Skin Labs scan narrows it down.",
                action: "Morning: rinse or gentle cleanser, moisturiser, then SPF 30+. Night: gentle cleanser and moisturiser. Nothing else for now.",
                cadence: .daily, frequency: "Morning and evening",
                expectedBenefit: "A stable base that makes any later, targeted product easier to judge.",
                limits: "A baseline won't target a specific concern; that needs the detail from a skin scan.",
                reviewAfterDays: 28,
                reviewNote: "After 4 weeks, run a Skin Labs scan to target the main concern.",
                progressMeasure: "Mornings and evenings done out of 14 each week.",
                cost: .low, costNote: "Cleanser, moisturiser, SPF: three budget basics if you have none", minutesPerSession: 3,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["sunscreen", "baseline"], goalLinks: [.skin, .overallAttractiveness], isStarter: false, usefulness: 0.75
            )
        )
    }

    static func skinLabsScan(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard c.inputs.skinScan == nil,
              let score = c.observations["face.Scores.skin"], let value = Double(score.rawValue), value < 75
        else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "skin.labs_scan", track: .skinGrooming,
                title: "Run a Skin Labs scan in daylight",
                evidence: [evidence(score)],
                confidence: .moderate, confidenceNote: confidenceNote([score]),
                whyRelevant: "Your face scan only gives an overall skin estimate. A Skin Labs scan identifies which concern (breakouts, redness, dryness, tone) is behind it, so the plan can target it.",
                action: "Face a window in daylight, no makeup or filters, hair off your face, and run a Skin Labs scan.",
                cadence: .oneOff, frequency: "Once",
                expectedBenefit: "Skin recommendations based on specific readings instead of a general estimate.",
                limits: "A photo can't diagnose skin conditions; it measures how things look.",
                reviewAfterDays: nil,
                reviewNote: "Your plan updates automatically after the scan.",
                progressMeasure: "Scan completed.",
                cost: .free, costNote: "Free", minutesPerSession: 3,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["skin_scan"], goalLinks: [.skin], isStarter: false, usefulness: 0.6
            )
        )
    }

    // MARK: - Grooming

    static func browLift(_ c: PlanRuleContext) -> PlanRuleOutcome {
        var found: [PlanObservation] = []
        if c.faceValueKey(PlanFaceField.browTilt) == "negative", let tilt = c.face(PlanFaceField.browTilt) { found.append(tilt) }
        if c.faceValueKey(PlanFaceField.browPosition) == "low", let position = c.face(PlanFaceField.browPosition) { found.append(position) }
        guard !found.isEmpty else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "groom.brows.lift", track: .skinGrooming,
                title: "Brush your brows up and out",
                evidence: found.map(evidence),
                confidence: lowestConfidence(found), confidenceNote: confidenceNote(found),
                whyRelevant: "Your face scan read your brows as \(found.map { $0.value.lowercased() }.joined(separator: " and ")). Setting the hairs upward makes the brow line look more lifted.",
                action: "Each morning, brush brows upward and slightly outward with a clear brow gel (30 seconds). Once, trim only the long hairs that hang below the brow line.",
                cadence: .daily, frequency: "Every morning; trim once, then every 3-4 weeks",
                expectedBenefit: "Brows read more lifted and the eye area more open in photos.",
                limits: "It changes how the hairs sit, not the brow bone or eye shape.",
                reviewAfterDays: 7,
                reviewNote: "After a week, compare a straight-on photo with one from today.",
                progressMeasure: "Mornings done out of 7.",
                cost: .low, costNote: "Clear brow gel (budget options are widely available)", minutesPerSession: 1,
                contraindications: ["Don't pluck the tails or above the brow; that's where the lift comes from."],
                askFor: nil, introducesActive: nil,
                tags: ["brow_daily"], goalLinks: [.eyes, .overallAttractiveness], isStarter: false, usefulness: 0.65
            )
        )
    }

    static func browTint(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let colour = c.face(PlanFaceField.browColour),
              ["blond", "lightbrown"].contains(colour.rawValue.scanGlowupKey)
        else { return .notApplicable }
        guard colour.confidence != .low else {
            return .heldBack("Brow colour reading is uncertain because of lighting.")
        }
        return .recommend(
            PlanRecommendation(
                id: "groom.brows.tint", track: .skinGrooming,
                title: "Try a tinted brow gel for a week",
                evidence: [evidence(colour)],
                confidence: colour.confidence, confidenceNote: confidenceNote([colour]),
                whyRelevant: "Your brows read as light, which frames the eyes more softly. A tinted gel previews a stronger frame without commitment.",
                action: "Each morning for 7 days, brush a tinted brow gel one shade darker than your brows through them. Take a straight-on photo on day 1 and day 7.",
                cadence: .experiment, frequency: "Every morning for 7 days",
                expectedBenefit: "A clearer frame around the eyes, if you like the look.",
                limits: "Purely cosmetic and washes off. Keep it only if you prefer it.",
                reviewAfterDays: 7,
                reviewNote: "Compare day 1 and day 7 photos and decide.",
                progressMeasure: "Photo comparison on day 7.",
                cost: .low, costNote: "Tinted brow gel (budget options are widely available)", minutesPerSession: 1,
                contraindications: ["Patch test on your inner arm first if you have sensitive skin."],
                askFor: nil, introducesActive: nil,
                tags: ["brow_tint"], goalLinks: [.eyes], isStarter: false, usefulness: 0.4
            )
        )
    }

    static func browSymmetry(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let symmetry = c.face(PlanFaceField.browSymmetry),
              ["veryasymetical", "asymetical"].contains(symmetry.rawValue.scanGlowupKey)
        else { return .notApplicable }
        guard symmetry.confidence != .low else {
            return .heldBack("Brow symmetry can't be judged reliably from a tilted or blurry photo.")
        }
        return .recommend(
            PlanRecommendation(
                id: "groom.brows.symmetry", track: .skinGrooming,
                title: "Match your brows in one careful tidy",
                evidence: [evidence(symmetry)],
                confidence: symmetry.confidence, confidenceNote: confidenceNote([symmetry]),
                whyRelevant: "Your face scan read a difference between your left and right brows. Uneven grooming often makes a small natural difference look bigger.",
                action: "In a straight-on photo, compare where each brow starts, peaks and ends. Remove only stray hairs from the fuller or longer side to match the other. Never thin the brow body.",
                cadence: .oneOff, frequency: "Once; recheck every 4 weeks",
                expectedBenefit: "Brows that read as a matched pair.",
                limits: "It evens grooming, not the brow bone or the eyes themselves. Most faces are slightly asymmetric, and that's normal.",
                reviewAfterDays: 28,
                reviewNote: "Recheck in a straight-on photo in 4 weeks as hairs regrow.",
                progressMeasure: "Done once; photo check in 4 weeks.",
                cost: .free, costNote: "Tweezers", minutesPerSession: 10,
                contraindications: ["If unsure, ask a brow technician to shape them. Over-plucking takes months to grow back."],
                askFor: "At a brow bar: \"Tidy only, keep the shape, match left and right.\"", introducesActive: nil,
                tags: ["brow_shape"], goalLinks: [.eyes, .symmetry], isStarter: false, usefulness: 0.5
            )
        )
    }

    // MARK: - Styling

    static func haircut(_ c: PlanRuleContext) -> PlanRuleOutcome {
        var used: [PlanObservation] = []
        var height = 0
        var fringe = false
        var foreheadClear = false
        var effects: [String] = []

        if let shape = c.face(PlanFaceField.faceShape) {
            switch shape.rawValue.scanGlowupKey {
            case "round":
                height += 1; used.append(shape); effects.append("height on top lengthens a round outline")
            case "triangular":
                height += 1; used.append(shape); effects.append("volume up top balances a wider jaw")
            case "oblong", "rectangular":
                height -= 1; used.append(shape); effects.append("fuller sides and less height keep a long outline from reading longer")
            case "diamond":
                fringe = true; used.append(shape); effects.append("fullness at the forehead balances wider cheekbones")
            default:
                break
            }
        }
        if let length = c.face(PlanFaceField.faceLength) {
            switch length.rawValue.scanGlowupKey {
            case "facetoolong": height -= 1; used.append(length)
            case "facetooshort": height += 1; used.append(length)
            default: break
            }
        }
        if let thirds = c.face(PlanFaceField.facialThirds) {
            switch thirds.rawValue.scanGlowupKey {
            case "upperfacetoolarge":
                fringe = true; used.append(thirds); effects.append("a fringe softens a taller forehead")
            case "upperfacetoosmall":
                foreheadClear = true; used.append(thirds); effects.append("keeping the forehead clear lengthens a shorter upper third")
            default: break
            }
        }
        guard !used.isEmpty else { return .notApplicable }
        if used.contains(where: { $0.confidence == .low }) {
            return .heldBack("Face shape and proportions came from an angled or partly covered photo. Retake your face scan straight-on before choosing a haircut from it.")
        }

        let top: String
        switch height {
        case 1...:
            top = "Keep the sides short (low or mid taper) and leave 5-8 cm of textured length on top, styled upward."
        case ...(-1):
            top = "Keep the sides scissor-cut and a little fuller (no skin fade), and the top no longer than about 5 cm, styled forward or to the side rather than up."
        default:
            top = "A medium taper with moderate textured length on top works; avoid extremes in height."
        }
        var front = ""
        if fringe && !foreheadClear {
            front = " Leave enough at the front to sit 1-3 cm over the forehead."
        } else if foreheadClear && !fringe {
            front = " Keep the front off the forehead."
        }
        let askFor = "\"" + top + front + "\""
        return .recommend(
            PlanRecommendation(
                id: "style.haircut", track: .styling,
                title: "Ask your barber for a cut matched to your proportions",
                evidence: used.map(evidence),
                confidence: lowestConfidence(used), confidenceNote: confidenceNote(used),
                whyRelevant: "This is an optional styling choice. Your face scan read your " + used.map { $0.label.lowercased() }.joined(separator: ", ") + ", and " + (effects.isEmpty ? "balanced proportions suit most cuts" : effects.joined(separator: "; ")) + ".",
                action: "At your next haircut, show your barber this: " + top + front,
                cadence: .oneOff, frequency: "At your next cut; maintain every 4-6 weeks",
                expectedBenefit: "Changes how your outline reads in photos and in person. Easy to grow out if you don't like it.",
                limits: "A haircut changes framing, not bone structure or face shape.",
                reviewAfterDays: 21,
                reviewNote: "Once it settles (2-3 weeks), compare a straight-on photo with your last scan photo.",
                progressMeasure: "Haircut booked and done; photo comparison at week 3.",
                cost: .moderate, costNote: "Your usual haircut price", minutesPerSession: 45,
                contraindications: [],
                askFor: askFor, introducesActive: nil,
                tags: ["haircut"], goalLinks: [.hair, .overallAttractiveness], isStarter: false, usefulness: 0.8
            )
        )
    }

    static func browSpacing(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let spacing = c.face(PlanFaceField.eyeSpacing) else { return .notApplicable }
        let key = spacing.rawValue.scanGlowupKey
        guard key == "toofarapart" || key == "tooclose" else { return .notApplicable }
        guard spacing.confidence != .low else {
            return .heldBack("Eye spacing can't be judged reliably from an angled photo.")
        }
        let wide = key == "toofarapart"
        return .recommend(
            PlanRecommendation(
                id: "style.brow_spacing", track: .styling,
                title: wide ? "Let your inner brows grow in" : "Keep a clean gap between your brows",
                evidence: [evidence(spacing)],
                confidence: spacing.confidence, confidenceNote: confidenceNote([spacing]),
                whyRelevant: "An optional styling tweak. Your face scan read your " + spacing.value.lowercased() + ". Where the brows start changes how close-set or wide-set the eyes look.",
                action: wide
                    ? "Stop plucking at the inner ends of your brows and let them start in line with, or slightly inside, your inner eye corners."
                    : "Clear the hairs between your brows so each brow starts directly above the inner corner of the eye.",
                cadence: .oneOff, frequency: wide ? "Stop now; takes 4-8 weeks to grow in" : "Once, then tidy weekly",
                expectedBenefit: wide ? "Draws the eye area visually inward." : "Opens up the space between the eyes.",
                limits: "Eye spacing itself doesn't change. This only changes the frame around it.",
                reviewAfterDays: wide ? 42 : 14,
                reviewNote: "Compare straight-on photos.",
                progressMeasure: wide ? "Weeks without plucking the inner brow." : "Gap tidied; maintained weekly.",
                cost: .free, costNote: "Free", minutesPerSession: wide ? 0 : 5,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["brow_shape"], goalLinks: [.eyes], isStarter: false, usefulness: 0.45
            )
        )
    }

    static func facialHair(_ c: PlanRuleContext) -> PlanRuleOutcome {
        var used: [PlanObservation] = []
        var lengthen = false
        var shorten = false
        if let chin = c.face(PlanFaceField.chinLength) {
            switch chin.rawValue.scanGlowupKey {
            case "tooshort": lengthen = true; used.append(chin)
            case "toolong": shorten = true; used.append(chin)
            default: break
            }
        }
        if let thirds = c.face(PlanFaceField.facialThirds) {
            switch thirds.rawValue.scanGlowupKey {
            case "lowerthirdtoosmall": lengthen = true; used.append(thirds)
            case "lowerthirdtoolong": shorten = true; used.append(thirds)
            default: break
            }
        }
        guard !used.isEmpty, lengthen != shorten else { return .notApplicable }
        let title = lengthen ? "Shape facial hair to add length at the chin" : "Keep chin hair the shortest part"
        guard let preference = c.preferences.facialHair else { return .ask(.facialHair, unlocks: title) }
        switch preference {
        case .cleanShaven: return .heldBack("You prefer to stay clean-shaven.")
        case .cantGrow: return .heldBack("You said facial hair doesn't grow much for you.")
        case .stubble, .beard: break
        }
        if used.contains(where: { $0.confidence == .low }) {
            return .heldBack("Chin proportions came from an angled photo. Retake your scan straight-on first.")
        }
        let beard = preference == .beard
        let action: String
        if lengthen {
            action = beard
                ? "When trimming, leave the chin 5-10 mm longer than the cheeks and taper the sides shorter toward the ears."
                : "When trimming stubble, set the chin guard 2-3 mm longer than the cheeks."
        } else {
            action = beard
                ? "Trim the chin first and keep it the shortest part of the beard; carry the fullness on the cheeks. Skip goatee styles."
                : "Keep chin stubble the same length as or slightly shorter than your cheeks, and skip goatee styles."
        }
        return .recommend(
            PlanRecommendation(
                id: "style.facial_hair", track: .styling,
                title: title,
                evidence: (used + [c.profile("profile.facial_hair")].compactMap { $0 }).map(evidence),
                confidence: lowestConfidence(used), confidenceNote: confidenceNote(used),
                whyRelevant: "An optional styling choice. Your face scan read your " + used.map { $0.value.lowercased() }.joined(separator: " and ") + ", and you wear " + (beard ? "a beard" : "stubble") + ", so where you leave length changes how the lower face reads.",
                action: action,
                cadence: .weekly, frequency: "At each trim, about every 5-7 days",
                expectedBenefit: lengthen ? "The lower face reads a little longer." : "The lower face reads a little shorter and more balanced.",
                limits: "Facial hair changes outline, not the jaw or chin underneath.",
                reviewAfterDays: 14,
                reviewNote: "After two trims, compare front and side photos.",
                progressMeasure: "Trims done this way; photo comparison after two weeks.",
                cost: .free, costNote: "Your trimmer", minutesPerSession: 10,
                contraindications: [],
                askFor: beard ? "At the barber: \"" + action + "\"" : nil, introducesActive: nil,
                tags: ["facial_hair"], goalLinks: [.jawline, .overallAttractiveness], isStarter: false, usefulness: 0.6
            )
        )
    }

    static func glasses(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let shape = c.face(PlanFaceField.faceShape) else { return .notApplicable }
        let frames: String
        switch shape.rawValue.scanGlowupKey {
        case "round": frames = "rectangular or square frames with defined corners, about as wide as your face's widest point"
        case "square": frames = "round or oval frames with thinner rims"
        case "oblong", "rectangular": frames = "deeper frames (taller lenses) with a strong top line; avoid small, narrow frames"
        case "diamond": frames = "oval or browline frames; avoid narrow frames"
        case "triangular": frames = "browline or top-heavy frames that add width at brow level"
        case "oval": frames = "most shapes; pick frames as wide as the widest part of your face"
        default: return .notApplicable
        }
        let title = "Pick frames that suit your face shape"
        guard let wearsGlasses = c.preferences.wearsGlasses else { return .ask(.glasses, unlocks: title) }
        guard wearsGlasses else { return .heldBack("You don't wear glasses.") }
        guard shape.confidence != .low else {
            return .heldBack("Face shape came from an angled photo. Retake your scan straight-on first.")
        }
        return .recommend(
            PlanRecommendation(
                id: "style.glasses", track: .styling,
                title: title,
                evidence: [shape, c.profile("profile.glasses")].compactMap { $0 }.map(evidence),
                confidence: shape.confidence, confidenceNote: confidenceNote([shape]),
                whyRelevant: "An optional styling choice. Your face scan read a " + shape.rawValue.lowercased() + " outline, and frames that contrast with it tend to look balanced.",
                action: "Next time you choose frames, try " + frames + ". Photograph yourself in 2-3 options before choosing.",
                cadence: .oneOff, frequency: "Next time you buy frames",
                expectedBenefit: "Frames that frame your face rather than echo its outline.",
                limits: "A guideline, not a rule. Pick what you like wearing.",
                reviewAfterDays: nil,
                reviewNote: "Compare the photos side by side before buying.",
                progressMeasure: "2-3 frame photos compared.",
                cost: .moderate, costNote: "Only when you next replace glasses", minutesPerSession: 20,
                contraindications: [],
                askFor: "At the optician: \"I'm looking for " + frames + ".\"", introducesActive: nil,
                tags: ["glasses"], goalLinks: [.eyes, .overallAttractiveness], isStarter: false, usefulness: 0.4
            )
        )
    }

    static func colourSeason(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let season = c.face(PlanFaceField.colourSeason),
              let palette = planSeasonalPalettes.first(where: { $0.key.scanGlowupKey == season.rawValue.scanGlowupKey })
        else { return .notApplicable }
        guard season.confidence != .low else {
            return .heldBack("Colour season is unreliable when the scan lighting is uneven.")
        }
        return .recommend(
            PlanRecommendation(
                id: "style.colour", track: .styling,
                title: "Test colours near your face",
                evidence: [evidence(season)],
                confidence: .low,
                confidenceNote: "Colour season is an estimate from skin, hair and eye colour in one photo, so treat it as a starting point to test.",
                whyRelevant: "An optional styling experiment. Your scan estimated " + palette.key + " colouring, which usually suits " + palette.value.wear + ".",
                action: "Twice this week, wear one of these near your face: " + palette.value.wear + ". Take a photo in daylight each time and compare it with something in " + palette.value.avoid + ".",
                cadence: .experiment, frequency: "Twice this week",
                expectedBenefit: "You find out which colours make your skin look clearer in photos.",
                limits: "Colour analysis from a photo is approximate. Your own photo comparison is the real test.",
                reviewAfterDays: 7,
                reviewNote: "Compare the daylight photos at the end of the week.",
                progressMeasure: "Two comparison photos taken.",
                cost: .free, costNote: "Uses clothes you own", minutesPerSession: 5,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["colour"], goalLinks: [.overallAttractiveness], isStarter: false, usefulness: 0.35
            )
        )
    }

    static func scanRetake(_ c: PlanRuleContext) -> PlanRuleOutcome {
        let uncertain = PlanFaceField.poseSensitive.compactMap { c.face($0) }.filter { $0.confidence == .low }
        guard !uncertain.isEmpty else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "style.scan_retake", track: .styling,
                title: "Retake your face scan straight-on",
                evidence: uncertain.prefix(3).map(evidence),
                confidence: .moderate,
                confidenceNote: "Photo quality is known from the scan itself.",
                whyRelevant: "Some readings from your last scan were affected by head angle or framing, so the plan isn't building styling advice on them yet.",
                action: "Face a window, hold the phone at eye level at arm's length, keep your chin level and expression neutral, hair off your forehead, then rescan.",
                cadence: .oneOff, frequency: "Once",
                expectedBenefit: "Reliable proportion readings, so haircut and styling options can be suggested with confidence.",
                limits: "A better photo improves the reading, not your face.",
                reviewAfterDays: nil,
                reviewNote: "Your plan updates automatically after the scan.",
                progressMeasure: "Scan retaken.",
                cost: .free, costNote: "Free", minutesPerSession: 3,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["face_scan"], goalLinks: [.hair, .overallAttractiveness, .symmetry], isStarter: false, usefulness: 0.55
            )
        )
    }

    // MARK: - General wellbeing habits

    static func sleepWindDown(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let bed = c.inputs.plannedBedMinutes, let schedule = c.profile("profile.sleep_schedule") else {
            return .heldBack("No planned bedtime yet. Set one in your sleep card.")
        }
        let short = c.inputs.sleepRunsShort
        let windDown = PlanClock.label(bed - 30)
        let evidenceList = [schedule, c.profile("profile.sleep_goal"), short ? c.profile("tracking.sleep_average") : nil].compactMap { $0 }
        return .recommend(
            PlanRecommendation(
                id: "habit.sleep.winddown", track: .wellbeing,
                title: "Start winding down at \(windDown)",
                evidence: evidenceList.map(evidence),
                confidence: .high,
                confidenceNote: "Based on the bedtime you set" + (short ? " and your own sleep logs." : "."),
                whyRelevant: short
                    ? "A general habit. Your logged nights are running under your \(PlanClock.duration(c.inputs.sleepGoalMinutes)) goal, and a fixed wind-down time is the simplest lever."
                    : "A general habit that protects the bedtime you chose.",
                action: "At \(windDown), put your phone on charge away from your bed and dim the lights. Aim to be in bed by \(PlanClock.label(bed)).",
                cadence: .daily, frequency: "Every night",
                expectedBenefit: "More consistent sleep supports energy, mood, and how rested your eyes look in the morning.",
                limits: "Sleep doesn't change facial structure, eye spacing or bone. Its visible effect is mostly on puffiness and how alert you look.",
                reviewAfterDays: 14,
                reviewNote: "After 2 weeks, compare your logged average with your goal.",
                progressMeasure: "Nights in bed by \(PlanClock.label(bed)), from your morning check-ins.",
                cost: .free, costNote: "Free", minutesPerSession: 2,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["sleep_winddown"], goalLinks: [], isStarter: false, usefulness: short ? 0.85 : 0.5
            )
        )
    }

    static func sleepWake(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard c.inputs.wakeTimeIsIrregular, let wake = c.inputs.plannedWakeMinutes,
              let spread = c.profile("tracking.wake_spread")
        else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "habit.sleep.wake", track: .wellbeing,
                title: "Keep your wake time within 30 minutes",
                evidence: [spread, c.profile("profile.sleep_schedule")].compactMap { $0 }.map(evidence),
                confidence: .high, confidenceNote: "Based on your own sleep logs.",
                whyRelevant: "A general habit. Your logged wake times vary a lot, and a steady wake time is what makes a bedtime stick.",
                action: "Set one alarm for \(PlanClock.label(wake)) every day, including weekends, and get daylight within 30 minutes of waking.",
                cadence: .daily, frequency: "Every morning",
                expectedBenefit: "Falling asleep at your planned time gets easier within 1-2 weeks.",
                limits: "A general wellbeing habit. It has no effect on facial features.",
                reviewAfterDays: 14,
                reviewNote: "Check your wake-time spread in 2 weeks.",
                progressMeasure: "Mornings within 30 minutes of \(PlanClock.label(wake)).",
                cost: .free, costNote: "Free", minutesPerSession: 1,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["sleep_wake"], goalLinks: [], isStarter: false, usefulness: 0.6
            )
        )
    }

    static func waterSpread(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard let goal = c.profile("profile.water_goal") else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "habit.water.spread", track: .wellbeing,
                title: "Spread water across the day",
                evidence: [evidence(goal)],
                confidence: .high, confidenceNote: "Based on the water goal set for you.",
                whyRelevant: "A general habit. Steady drinking is easier to keep up than catching up in the evening.",
                action: "Have a glass with each meal and one mid-afternoon, and log each one on your home screen.",
                cadence: .daily, frequency: "With meals and mid-afternoon",
                expectedBenefit: "Reaching your goal without large catch-up amounts late in the day.",
                limits: "Water supports general health. It won't change face shape, 'debloat' your jawline or fix dry skin on its own.",
                reviewAfterDays: 7,
                reviewNote: "Check how many days you reached your goal this week.",
                progressMeasure: "Days at your water goal out of 7.",
                cost: .free, costNote: "Free", minutesPerSession: 1,
                contraindications: ["If a doctor has told you to limit fluids, follow their advice and lower your goal."],
                askFor: nil, introducesActive: nil,
                tags: ["water_goal"], goalLinks: [], isStarter: false, usefulness: 0.45
            )
        )
    }

    // MARK: - Starter plan

    static func starterSkinBasics(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard !c.inputs.hasAnalysis else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "starter.skin.basics", track: .skinGrooming,
                title: "Start a simple morning and night routine",
                evidence: [],
                confidence: .moderate,
                confidenceNote: "General guidance, not based on your face. A scan would make this specific.",
                whyRelevant: "Starter step: a cleanse, moisturise and sunscreen routine is a safe base for almost everyone while there's no scan to work from.",
                action: "Morning: rinse or gentle cleanser, moisturiser, SPF 30+. Night: gentle cleanser, moisturiser.",
                cadence: .daily, frequency: "Morning and evening",
                expectedBenefit: "A consistent base that makes later, targeted changes easier to judge.",
                limits: "General advice. It doesn't target anything specific to your skin.",
                reviewAfterDays: 14,
                reviewNote: "Run a Skin Labs scan to personalise this.",
                progressMeasure: "Mornings and evenings done.",
                cost: .low, costNote: "Uses basics you may already have", minutesPerSession: 3,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["sunscreen", "baseline"], goalLinks: [.skin], isStarter: true, usefulness: 0.6
            )
        )
    }

    static func starterFaceScan(_ c: PlanRuleContext) -> PlanRuleOutcome {
        guard c.inputs.faceScan == nil else { return .notApplicable }
        return .recommend(
            PlanRecommendation(
                id: "starter.face_scan", track: .styling,
                title: "Take a face scan in good light",
                evidence: [],
                confidence: .moderate,
                confidenceNote: "A setup step, not analysis.",
                whyRelevant: "Starter step: without a scan, the plan can't suggest anything specific to your features.",
                action: "Face a window, hold the phone at eye level at arm's length, keep a neutral expression with hair off your forehead, and run a face scan.",
                cadence: .oneOff, frequency: "Once",
                expectedBenefit: "A plan built on your actual features instead of general habits.",
                limits: "The scan reads how your face looks in one photo; it's an estimate, not a diagnosis.",
                reviewAfterDays: nil,
                reviewNote: "Your plan updates automatically after the scan.",
                progressMeasure: "Scan completed.",
                cost: .free, costNote: "Free", minutesPerSession: 3,
                contraindications: [],
                askFor: nil, introducesActive: nil,
                tags: ["face_scan"], goalLinks: [.overallAttractiveness, .hair, .eyes, .jawline, .skin, .symmetry], isStarter: true, usefulness: 0.7
            )
        )
    }
}

// MARK: - Questions

enum PlanQuestionCatalog {
    static func question(_ id: PlanQuestionID, unlocks title: String) -> PlanQuestion {
        switch id {
        case .currentActives:
            return PlanQuestion(
                id: id,
                prompt: "Which of these do you already use on your face?",
                reason: "Before suggesting \"\(title)\", the plan checks your current products so it never stacks two strong actives.",
                options: SkinActive.allCases.map { PlanQuestionOption(id: $0.rawValue, title: $0.title) }
                    + [PlanQuestionOption(id: "none", title: "None of these")],
                allowsMultiple: true,
                unlocksRecommendationTitle: title
            )
        case .sensitivity:
            return PlanQuestion(
                id: id,
                prompt: "Does your skin sting, flush or peel easily with new products?",
                reason: "This decides how gentle \"\(title)\" needs to be.",
                options: [
                    PlanQuestionOption(id: "sensitive", title: "Yes, it reacts easily"),
                    PlanQuestionOption(id: "notSensitive", title: "No, not usually")
                ],
                allowsMultiple: false,
                unlocksRecommendationTitle: title
            )
        case .dailySunscreen:
            return PlanQuestion(
                id: id,
                prompt: "Do you already wear sunscreen most mornings?",
                reason: "So the plan doesn't suggest something you already do.",
                options: [
                    PlanQuestionOption(id: "yes", title: "Yes, most mornings"),
                    PlanQuestionOption(id: "no", title: "Not yet")
                ],
                allowsMultiple: false,
                unlocksRecommendationTitle: title
            )
        case .facialHair:
            return PlanQuestion(
                id: id,
                prompt: "How do you like to wear facial hair?",
                reason: "\"\(title)\" only makes sense if it fits how you want to look.",
                options: FacialHairPreference.allCases.map { PlanQuestionOption(id: $0.rawValue, title: $0.title) },
                allowsMultiple: false,
                unlocksRecommendationTitle: title
            )
        case .glasses:
            return PlanQuestion(
                id: id,
                prompt: "Do you wear glasses?",
                reason: "Frame suggestions only show if they're useful to you.",
                options: [
                    PlanQuestionOption(id: "yes", title: "Yes"),
                    PlanQuestionOption(id: "no", title: "No")
                ],
                allowsMultiple: false,
                unlocksRecommendationTitle: title
            )
        }
    }

    /// Applies an answer to preferences. Returns false for an invalid selection.
    static func apply(_ selection: Set<String>, to question: PlanQuestionID, preferences: inout PlanPreferences) -> Bool {
        guard !selection.isEmpty else { return false }
        switch question {
        case .currentActives:
            if selection.contains("none") {
                preferences.currentActives = []
            } else {
                let actives = Set(selection.compactMap(SkinActive.init(rawValue:)))
                guard !actives.isEmpty else { return false }
                preferences.currentActives = actives
            }
        case .sensitivity:
            guard let value = selection.first.flatMap(SkinSensitivity.init(rawValue:)) else { return false }
            preferences.sensitivity = value
        case .dailySunscreen:
            preferences.usesDailySunscreen = selection.contains("yes")
        case .facialHair:
            guard let value = selection.first.flatMap(FacialHairPreference.init(rawValue:)) else { return false }
            preferences.facialHair = value
        case .glasses:
            preferences.wearsGlasses = selection.contains("yes")
        }
        return true
    }
}
