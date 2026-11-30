//
//  SkinCareGuideRoutine.swift
//  AIscend
//
//  The skin care routine builder's engine. Routines follow the founder's skin
//  care guide: skin health first (cleanse, moisturise, SPF), then at most a
//  couple of actives picked from the user's skin signals, layered thinnest to
//  thickest. Every rule shown to the user links a source that was opened and
//  checked on 30 Nov 2026 (never the guide itself).
//

import Foundation

// MARK: - Sources

enum SkinCareSources {
    static let checkedOn = "30 Nov 2026"

    static let faceWashing = GlowPlanSource(id: "aad_face_washing", title: "American Academy of Dermatology: Face washing 101", url: "https://www.aad.org/public/everyday-care/skin-care-basics/care/face-washing-101")
    static let productOrder = GlowPlanSource(id: "aad_product_order", title: "American Academy of Dermatology: Should I apply my skin care products in a certain order?", url: "https://www.aad.org/public/everyday-care/skin-care-basics/care/apply-skin-care-certain-order")
    static let thinToThick = GlowPlanSource(id: "cc_product_order", title: "Cleveland Clinic: How to order your skin care routine", url: "https://health.clevelandclinic.org/proper-skin-care-product-order")
    static let doubleCleanse = GlowPlanSource(id: "cc_double_cleansing", title: "Cleveland Clinic: Double cleansing explained", url: "https://health.clevelandclinic.org/double-cleansing-explained")
    static let skinPH = GlowPlanSource(id: "pubmed_skin_ph", title: "Lambers et al. (2006): Natural skin surface pH is on average below 5, Int J Cosmet Sci", url: "https://pubmed.ncbi.nlm.nih.gov/18489300/")
    static let applySunscreen = GlowPlanSource(id: "aad_apply_sunscreen", title: "American Academy of Dermatology: How to apply sunscreen", url: "https://www.aad.org/public/everyday-care/sun-protection/shade-clothing-sunscreen/how-to-apply-sunscreen")
    static let nhsSunscreen = GlowPlanSource(id: "nhs_sun_safety", title: "NHS: Sunscreen and sun safety", url: "https://www.nhs.uk/live-well/seasonal-health/sunscreen-and-sun-safety/")
    static let moisturizer = GlowPlanSource(id: "aad_pick_moisturizer", title: "American Academy of Dermatology: How to pick the right moisturizer for your skin", url: "https://www.aad.org/public/everyday-care/skin-care-basics/dry/pick-moisturizer")
    static let retinoid = GlowPlanSource(id: "aad_retinoid_retinol", title: "American Academy of Dermatology: Retinoid or retinol?", url: "https://www.aad.org/public/everyday-care/skin-care-secrets/anti-aging/retinoid-retinol")
    static let antiAgingTips = GlowPlanSource(id: "aad_maximize_results", title: "American Academy of Dermatology: How to maximize results from anti-aging skin care products", url: "https://www.aad.org/public/everyday-care/skin-care-secrets/anti-aging/maximize-anti-aging-products")
    static let acneTreatment = GlowPlanSource(id: "aad_acne_treatment", title: "American Academy of Dermatology: Acne diagnosis and treatment", url: "https://www.aad.org/public/diseases/acne/derm-treat/treat")
    static let nhsAcne = GlowPlanSource(id: "nhs_acne_treatment", title: "NHS: Acne treatment", url: "https://www.nhs.uk/conditions/acne/treatment/")
    static let aha = GlowPlanSource(id: "fda_aha", title: "U.S. FDA: Alpha hydroxy acids", url: "https://www.fda.gov/cosmetics/cosmetic-ingredients/alpha-hydroxy-acids")
    static let niacinamideBarrier = GlowPlanSource(id: "pubmed_niacinamide_barrier", title: "Tanno et al. (2000): Nicotinamide increases ceramide biosynthesis and improves the skin barrier, Br J Dermatol", url: "https://pubmed.ncbi.nlm.nih.gov/10971324/")
    static let niacinamideRosacea = GlowPlanSource(id: "pubmed_niacinamide_rosacea", title: "Draelos et al. (2005): Niacinamide moisturizer improves skin barrier in rosacea, Cutis", url: "https://pubmed.ncbi.nlm.nih.gov/16209160/")
    static let vitaminC = GlowPlanSource(id: "pubmed_vitamin_c_skin", title: "Pullar et al. (2017): The roles of vitamin C in skin health, Nutrients", url: "https://pubmed.ncbi.nlm.nih.gov/28805671/")
    static let beautyPremium = GlowPlanSource(id: "nber_beauty_labor_market", title: "Hamermesh & Biddle: Beauty and the labor market, NBER Working Paper 4518", url: "https://www.nber.org/papers/w4518")
    static let firstImpressions = GlowPlanSource(id: "pubmed_first_impressions", title: "Willis & Todorov (2006): First impressions after a 100-ms exposure to a face, Psychol Sci", url: "https://pubmed.ncbi.nlm.nih.gov/16866745/")
    static let skinAppearance = GlowPlanSource(id: "pubmed_skin_condition_appearance", title: "Samson et al. (2010): Visible skin condition and perception of facial appearance, Int J Cosmet Sci", url: "https://pubmed.ncbi.nlm.nih.gov/19889046/")
}

// MARK: - Model

/// The three routine shapes from the guide. The user picks one as their "product style".
enum SkinCareRoutineTemplate: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case basic
    case withExtras
    case retinoidStarter

    var id: String { rawValue }

    var title: String {
        switch self {
        case .basic: "Just the basics"
        case .withExtras: "Basics + extras"
        case .retinoidStarter: "Retinoid starter"
        }
    }

    var detail: String {
        switch self {
        case .basic: "Cleanse, moisturise, SPF. Skin health first."
        case .withExtras: "The basics plus one or two actives picked for your skin."
        case .retinoidStarter: "The basics plus a retinoid at night, built up slowly."
        }
    }

    var symbol: String {
        switch self {
        case .basic: "drop.fill"
        case .withExtras: "flask.fill"
        case .retinoidStarter: "moon.stars.fill"
        }
    }
}

enum SkinCareStepKind: String, CaseIterable, Codable, Hashable, Sendable {
    case firstCleanse, cleanse, exfoliantAHA, exfoliantBHA, retinoid, vitaminC, niacinamide, hyaluronic, moisturiser, sunscreen

    /// Layering order, thinnest to thickest: cleansers, acids, retinoid, serums, moisturiser, SPF last.
    var layer: Int {
        switch self {
        case .firstCleanse: 0
        case .cleanse: 1
        case .retinoid: 2
        case .exfoliantAHA, .exfoliantBHA: 3
        case .vitaminC: 4
        case .niacinamide: 5
        case .hyaluronic: 6
        case .moisturiser: 7
        case .sunscreen: 8
        }
    }

    var title: String {
        switch self {
        case .firstCleanse: "First cleanse"
        case .cleanse: "Gentle cleanse"
        case .exfoliantAHA: "AHA exfoliant"
        case .exfoliantBHA: "BHA (salicylic acid)"
        case .retinoid: "Retinoid"
        case .vitaminC: "Vitamin C"
        case .niacinamide: "Niacinamide"
        case .hyaluronic: "Hyaluronic acid"
        case .moisturiser: "Moisturise"
        case .sunscreen: "SPF 30+"
        }
    }

    var symbol: String {
        switch self {
        case .firstCleanse: "drop.circle.fill"
        case .cleanse: "drop.fill"
        case .exfoliantAHA, .exfoliantBHA: "sparkles"
        case .retinoid: "moon.stars.fill"
        case .vitaminC: "sun.max.fill"
        case .niacinamide: "leaf.fill"
        case .hyaluronic: "humidity.fill"
        case .moisturiser: "hand.raised.fill"
        case .sunscreen: "sun.max.trianglebadge.exclamationmark.fill"
        }
    }
}

struct SkinCareGuideStep: Identifiable, Hashable, Sendable {
    enum Time: String, Hashable, Sendable { case morning, evening }

    let kind: SkinCareStepKind
    let time: Time
    let product: String
    let keyIngredient: String
    let howTo: String
    let frequency: String
    let why: String
    let sources: [GlowPlanSource]
    /// The skin signal that earned this step, if any.
    let reason: String?

    var id: String { "\(time.rawValue)-\(kind.rawValue)" }
}

struct SkinCareGuideRule: Identifiable, Hashable, Sendable {
    let id: String
    let text: String
    let sources: [GlowPlanSource]
}

// MARK: - Products

/// Picks from the guide's product lists, one per budget tier.
enum SkinCareGuideProducts {
    struct Pick: Hashable, Sendable {
        let product: String
        let keyIngredient: String
    }

    static func pick(_ kind: SkinCareStepKind, price: SkinCarePriceFocus, breakoutProne: Bool, tretinoin: Bool) -> Pick {
        switch kind {
        case .firstCleanse:
            // Oil cleansers can set off breakouts in acne-prone skin; micellar water does the same job.
            if breakoutProne { return Pick(product: "Fragrance-free micellar water", keyIngredient: "Micellar water") }
            return tiered(price,
                          Pick(product: "The Body Shop Camomile Sumptuous Cleansing Butter", keyIngredient: "Cleansing balm"),
                          Pick(product: "Pixi + Caroline Hirons Double Cleanse", keyIngredient: "Cleansing balm"),
                          Pick(product: "Emma Hardie Moringa Cleansing Balm", keyIngredient: "Cleansing balm"))
        case .cleanse:
            return tiered(price,
                          Pick(product: "CeraVe Hydrating Facial Cleanser", keyIngredient: "Ceramides, hyaluronic acid"),
                          Pick(product: "La Roche-Posay Toleriane Dermo Cleanser", keyIngredient: "Gentle cream cleanser"),
                          Pick(product: "Dermalogica UltraCalming Cleanser", keyIngredient: "Gentle gel-cream cleanser"))
        case .exfoliantAHA:
            return tiered(price,
                          Pick(product: "The Ordinary Glycolic Acid 7% Toning Solution", keyIngredient: "Glycolic acid"),
                          Pick(product: "Pixi Glow Tonic", keyIngredient: "Glycolic acid"),
                          Pick(product: "First Aid Beauty Facial Radiance Pads", keyIngredient: "Glycolic + lactic acid"))
        case .exfoliantBHA:
            return tiered(price,
                          Pick(product: "The Ordinary Salicylic Acid 2% Solution", keyIngredient: "Salicylic acid 2%"),
                          Pick(product: "Paula's Choice Skin Perfecting 2% BHA Lotion Exfoliant", keyIngredient: "Salicylic acid 2%"),
                          Pick(product: "Paula's Choice Skin Perfecting 2% BHA Liquid Exfoliant", keyIngredient: "Salicylic acid 2%"))
        case .retinoid:
            if tretinoin { return Pick(product: "Your prescribed tretinoin", keyIngredient: "Tretinoin (prescription)") }
            return tiered(price,
                          Pick(product: "The Ordinary Retinol 0.5% in Squalane", keyIngredient: "Retinol 0.5%"),
                          Pick(product: "Indeed Labs Retinol Reface", keyIngredient: "Retinol + gentle retinoid ester"),
                          Pick(product: "SkinCeuticals Retinol 0.3", keyIngredient: "Retinol 0.3%"))
        case .vitaminC:
            return tiered(price,
                          Pick(product: "The Ordinary Vitamin C Suspension 23% + HA Spheres 2%", keyIngredient: "Vitamin C"),
                          Pick(product: "Clinique Fresh Pressed Daily Booster with Pure Vitamin C 10%", keyIngredient: "Vitamin C 10%"),
                          Pick(product: "Drunk Elephant C-Firma Day Serum", keyIngredient: "Vitamin C + ferulic acid + vitamin E"))
        case .niacinamide:
            return tiered(price,
                          Pick(product: "The Ordinary Niacinamide 10% + Zinc 1%", keyIngredient: "Niacinamide 10%"),
                          Pick(product: "Alpha-H Vitamin B Serum", keyIngredient: "Niacinamide"),
                          Pick(product: "Paula's Choice 10% Niacinamide Booster", keyIngredient: "Niacinamide 10%"))
        case .hyaluronic:
            return tiered(price,
                          Pick(product: "The Ordinary Hyaluronic Acid 2% + B5", keyIngredient: "Hyaluronic acid"),
                          Pick(product: "Hada Labo Gokujyun Hyaluronic Lotion", keyIngredient: "Hyaluronic acid"),
                          Pick(product: "Drunk Elephant B-Hydra Intensive Hydration Serum", keyIngredient: "Hyaluronic acid + B5"))
        case .moisturiser:
            return tiered(price,
                          Pick(product: "CeraVe PM Facial Moisturising Lotion", keyIngredient: "Ceramides, niacinamide"),
                          Pick(product: "La Roche-Posay Toleriane Double Repair Moisturiser", keyIngredient: "Ceramides, niacinamide"),
                          Pick(product: "First Aid Beauty Ultra Repair Cream", keyIngredient: "Colloidal oatmeal, ceramides"))
        case .sunscreen:
            return tiered(price,
                          Pick(product: "The Ordinary UV Filters SPF 45 Serum", keyIngredient: "Broad-spectrum SPF 45"),
                          Pick(product: "La Roche-Posay Anthelios UVMune 400 SPF50+", keyIngredient: "Broad-spectrum SPF 50+"),
                          Pick(product: "Heliocare 360° Water Gel SPF50+", keyIngredient: "Broad-spectrum SPF 50+"))
        }
    }

    private static func tiered(_ price: SkinCarePriceFocus, _ cheap: Pick, _ mid: Pick, _ high: Pick) -> Pick {
        switch price {
        case .affordable: cheap
        case .balanced: mid
        case .premium: high
        }
    }
}

// MARK: - Builder

struct SkinCareGuideRoutineBuilder {
    /// What the skin signals point to, strongest first.
    enum Signal: Hashable, Sendable {
        case breakouts, dullTexture, pigmentation, redness, dryness, lines
    }

    /// Concern score out of 10 (higher is worse) from which a metric shapes the routine.
    static let concernThreshold = 4.0

    static func signals(from metrics: [SkinMetric]) -> [Signal] {
        var seen = Set<Signal>()
        return metrics
            // A scan reports every metric; only the ones that are at least a moderate concern count.
            .filter { $0.isReliable && ($0.concernDisplayScore ?? 0) >= concernThreshold }
            .sorted { ($0.concernDisplayScore ?? 0) > ($1.concernDisplayScore ?? 0) }
            .compactMap { metric -> Signal? in
                switch metric.type {
                // Oil balance sits at 5; below it trends dry, above it oily.
                case .oiliness: (metric.rawSeverityScore ?? 5) < 5 ? .dryness : .breakouts
                case .acne, .pores, .milia: .breakouts
                case .texture: .dullTexture
                case .hyperpigmentation, .sunSpots, .pigmentation, .unevenPigmentation: .pigmentation
                case .redness, .rosaceaLikeRedness, .eczemaLikeIrritation: .redness
                case .hydration, .dryness: .dryness
                case .wrinkles, .foreheadLines, .crowFeet, .nasolabialFolds: .lines
                case .darkCircles, .underEye, .unknown: nil
                }
            }
            .filter { seen.insert($0).inserted }
    }

    /// The template Cendi suggests: basics when there is nothing to go on or the skin is
    /// irritated, a retinoid for lines, otherwise targeted extras.
    static func recommendedTemplate(for signals: [Signal]) -> SkinCareRoutineTemplate {
        guard let first = signals.first else { return .basic }
        // Retinoids aren't for red, inflamed or dry skin.
        if signals.contains(.redness) || first == .dryness { return .basic }
        return first == .lines ? .retinoidStarter : .withExtras
    }

    /// At most two extras so the routine stays doable.
    static func extras(for signals: [Signal]) -> [SkinCareStepKind] {
        var picks: [SkinCareStepKind] = []
        func add(_ kind: SkinCareStepKind) {
            let isAcid = kind == .exfoliantAHA || kind == .exfoliantBHA
            let hasAcid = picks.contains(.exfoliantAHA) || picks.contains(.exfoliantBHA)
            guard picks.count < 2, !picks.contains(kind), !(isAcid && hasAcid) else { return }
            picks.append(kind)
        }
        for signal in signals {
            switch signal {
            case .breakouts: add(.exfoliantBHA)
            case .dullTexture, .lines: add(.exfoliantAHA)
            case .pigmentation: add(.vitaminC)
            case .redness: add(.niacinamide)
            case .dryness: add(.hyaluronic)
            }
        }
        // Red, irritated skin skips acids altogether.
        if signals.contains(.redness) { picks.removeAll { $0 == .exfoliantAHA || $0 == .exfoliantBHA } }
        // Nothing to go on: the two gentlest extras.
        for fallback in [SkinCareStepKind.niacinamide, .hyaluronic] where picks.count < 2 { add(fallback) }
        return picks
    }

    let preferences: SkinCareRoutinePreferences

    func build(metrics: [SkinMetric]) -> BuiltSkinCareRoutine {
        let signals = Self.signals(from: metrics)
        let template = preferences.template
        let tretinoin = template == .retinoidStarter && preferences.tretinoin == .prescribed
        let breakoutProne = signals.contains(.breakouts)

        var morning: [SkinCareStepKind] = [.cleanse, .moisturiser, .sunscreen]
        var evening: [SkinCareStepKind] = [.firstCleanse, .cleanse, .moisturiser]
        switch template {
        case .basic:
            break
        case .withExtras:
            for kind in Self.extras(for: signals) {
                // Vitamin C and hyaluronic acid are morning serums; acids and niacinamide go on at night.
                if kind == .vitaminC || kind == .hyaluronic { morning.append(kind) } else { evening.append(kind) }
            }
        case .retinoidStarter:
            // Retinoid nights stay simple: no acids alongside it until the skin has adjusted.
            evening.append(.retinoid)
        }

        let steps = morning.sorted { $0.layer < $1.layer }.map { step($0, .morning, signals: signals, breakoutProne: breakoutProne, tretinoin: tretinoin) }
            + evening.sorted { $0.layer < $1.layer }.map { step($0, .evening, signals: signals, breakoutProne: breakoutProne, tretinoin: tretinoin) }

        return BuiltSkinCareRoutine(
            preferences: preferences,
            recommendations: steps.map(Self.recommendation),
            focusLabels: steps.compactMap(\.reason).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } },
            warnings: warnings(signals: signals),
            tretinoinPlan: tretinoin ? .standard : nil,
            guideSteps: steps,
            rules: rules(for: template, steps: steps)
        )
    }

    private func step(
        _ kind: SkinCareStepKind,
        _ time: SkinCareGuideStep.Time,
        signals: [Signal],
        breakoutProne: Bool,
        tretinoin: Bool
    ) -> SkinCareGuideStep {
        let pick = SkinCareGuideProducts.pick(kind, price: preferences.priceFocus, breakoutProne: breakoutProne, tretinoin: tretinoin)
        let content = Self.content(for: kind, time: time, breakoutProne: breakoutProne, tretinoin: tretinoin)
        return SkinCareGuideStep(
            kind: kind,
            time: time,
            product: pick.product,
            keyIngredient: pick.keyIngredient,
            howTo: content.howTo,
            frequency: content.frequency,
            why: content.why,
            sources: content.sources,
            reason: Self.reason(for: kind, signals: signals)
        )
    }

    private static func reason(for kind: SkinCareStepKind, signals: [Signal]) -> String? {
        switch kind {
        case .exfoliantBHA where signals.contains(.breakouts): "Breakouts & pores"
        case .exfoliantAHA where signals.contains(.dullTexture): "Texture"
        case .exfoliantAHA where signals.contains(.lines): "Fine lines"
        case .vitaminC where signals.contains(.pigmentation): "Even tone"
        case .niacinamide where signals.contains(.redness): "Redness"
        case .hyaluronic where signals.contains(.dryness): "Hydration"
        default: nil
        }
    }

    private static func content(
        for kind: SkinCareStepKind,
        time: SkinCareGuideStep.Time,
        breakoutProne: Bool,
        tretinoin: Bool
    ) -> (howTo: String, frequency: String, why: String, sources: [GlowPlanSource]) {
        switch kind {
        case .firstCleanse:
            return (
                breakoutProne
                    ? "Sweep micellar water over dry skin with a cotton pad to lift sunscreen and makeup."
                    : "Massage the balm into dry skin for 20–30 seconds, then rinse with lukewarm water.",
                "Evenings you wore SPF or makeup",
                breakoutProne
                    ? "Micellar water lifts the day's sunscreen and makeup first, without an oil cleanser that can set off breakouts."
                    : "An oil-based first cleanse breaks down sunscreen and makeup so your second cleanse can actually clean.",
                [SkinCareSources.doubleCleanse]
            )
        case .cleanse:
            return (
                "Lukewarm water, a blueberry-sized amount, fingertips for 20–30 seconds, then pat dry with a clean towel.",
                time == .morning ? "Every morning" : "Every evening",
                "Gentle, non-stripping cleansers keep your barrier intact. Skin's surface is naturally acidic (about pH 4.7), and soaps push it up.",
                [SkinCareSources.faceWashing, SkinCareSources.skinPH]
            )
        case .exfoliantAHA:
            return (
                "Right after cleansing, on dry skin. Skip it on days you shave or if it stings.",
                "2–3 evenings a week to start",
                "AHAs exfoliate the surface for smoother-looking skin, and they make skin more sensitive to the sun, so SPF is a must.",
                [SkinCareSources.aha]
            )
        case .exfoliantBHA:
            return (
                "Right after cleansing, on dry skin. Skip it if it stings.",
                "2–3 evenings a week to start",
                "Salicylic acid opens clogged pores and helps whiteheads and spots.",
                [SkinCareSources.acneTreatment]
            )
        case .retinoid:
            return (
                tretinoin
                    ? "Exactly as prescribed, on clean, fully dry skin. Moisturise straight after if it stings."
                    : "A thin layer on clean, dry skin. If it stings, put moisturiser on straight after (buffering).",
                tretinoin ? "As your prescriber set" : "1 night a week to start, then build up",
                "Retinoids work at night and irritate if rushed. Start slow, moisturise, and wear SPF every day. Not for pregnancy or very red skin.",
                [SkinCareSources.retinoid] + (tretinoin ? [SkinCareSources.nhsAcne] : [])
            )
        case .vitaminC:
            return (
                "A few drops on clean skin, before moisturiser and SPF.",
                "Every morning",
                "Vitamin C is an antioxidant your skin uses against UV damage, so it goes on in the morning under SPF.",
                [SkinCareSources.vitaminC]
            )
        case .niacinamide:
            return (
                "A few drops after cleansing (and after any acid), before moisturiser.",
                "Every evening",
                "Niacinamide helps your skin make ceramides, strengthening the barrier, and suits redness-prone skin.",
                [SkinCareSources.niacinamideBarrier, SkinCareSources.niacinamideRosacea]
            )
        case .hyaluronic:
            return (
                "On slightly damp skin, then moisturiser on top to seal it in.",
                "Every morning",
                "Hyaluronic acid draws water into skin. Layer thin to thick so your moisturiser goes over it.",
                [SkinCareSources.moisturizer, SkinCareSources.thinToThick]
            )
        case .moisturiser:
            return (
                "A thin layer over face and neck.",
                time == .morning ? "Every morning" : "Every evening",
                "Moisturiser traps water in your skin. Ceramides in it help keep skin hydrated.",
                [SkinCareSources.moisturizer, SkinCareSources.antiAgingTips]
            )
        case .sunscreen:
            return (
                "Last step every morning. At least 1 teaspoon for your face, plus neck and ears. Reapply when outdoors.",
                "Every morning, even when cloudy",
                "Broad-spectrum SPF 30 or higher (in the UK, look for 4 or 5 star UVA) is the base of every routine.",
                [SkinCareSources.applySunscreen, SkinCareSources.nhsSunscreen]
            )
        }
    }

    private func rules(for template: SkinCareRoutineTemplate, steps: [SkinCareGuideStep]) -> [SkinCareGuideRule] {
        var rules = [
            SkinCareGuideRule(
                id: "skin_health_first",
                text: "Skin health first: cleanse, moisturise and SPF every day. Actives come after.",
                sources: [SkinCareSources.productOrder, SkinCareSources.antiAgingTips]
            ),
            SkinCareGuideRule(
                id: "thin_to_thick",
                text: "Layer thinnest to thickest: cleanser, treatments, serums, moisturiser, then SPF last in the morning.",
                sources: [SkinCareSources.thinToThick, SkinCareSources.productOrder]
            ),
            SkinCareGuideRule(
                id: "one_at_a_time",
                text: "Add one new product at a time and patch test it on your inner forearm for a few days first.",
                sources: [SkinCareSources.antiAgingTips]
            )
        ]
        if template == .retinoidStarter {
            rules.append(SkinCareGuideRule(
                id: "retinoid_alone",
                text: "On retinoid nights, skip AHAs and BHAs. Using several actives at once irritates skin. Use acids in the morning, or leave them out.",
                sources: [SkinCareSources.antiAgingTips, SkinCareSources.retinoid]
            ))
            rules.append(SkinCareGuideRule(
                id: "prescription_retinoids",
                text: "Prescription retinoids like tretinoin come from a doctor or dermatologist, not online.",
                sources: [SkinCareSources.nhsAcne, SkinCareSources.retinoid]
            ))
        }
        rules.append(SkinCareGuideRule(
            id: "give_it_time",
            text: "Give it time: most products take at least six weeks, sometimes three months.",
            sources: [SkinCareSources.antiAgingTips]
        ))
        return rules
    }

    private func warnings(signals: [Signal]) -> [String] {
        var values = ["Patch test new products and add one change at a time.", "Stop a product that keeps stinging or burning (ask first if it was prescribed)."]
        if signals.contains(.redness) {
            values.append("Your skin shows redness, so this routine skips acids and retinoids. See a dermatologist if it persists.")
        }
        if preferences.template == .retinoidStarter {
            values.append("Don't use retinoids if you're pregnant, trying for a baby or breastfeeding.")
        }
        return values
    }

    /// Steps as catalog-shaped recommendations, so saving and Routine tracking keep working.
    private static func recommendation(_ step: SkinCareGuideStep) -> SkinCareRoutineRecommendation {
        SkinCareRoutineRecommendation(
            item: SkinCareCatalogItem(
                feature: step.kind.rawValue,
                scanScore: "",
                priceTier: "",
                product: step.product,
                keyIngredients: step.keyIngredient,
                indicativePrice: "",
                routineSlot: step.time == .morning ? "AM" : "PM",
                frequency: step.frequency,
                ingredientStyle: "",
                notes: step.howTo
            ),
            matchedConcern: step.reason ?? step.kind.title,
            schedule: step.time == .morning ? .morning : .evening
        )
    }
}
