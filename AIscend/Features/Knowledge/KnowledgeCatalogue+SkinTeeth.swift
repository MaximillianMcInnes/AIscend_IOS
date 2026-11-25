//
//  KnowledgeCatalogue+SkinTeeth.swift
//  AIscend
//
//  Skin and oral-care habits from topics 16 and 17. Complements the Skin Labs planner
//  (`DailyPlanRules`), which owns the scan-triggered actives (acne wash/BHA, niacinamide,
//  exfoliant or retinol): these tasks are the everyday baseline around them and reuse its
//  gates (one new active at a time, never two exfoliants or retinoids, SPF the next morning).
//  Prescription treatments (tretinoin, isotretinoin) are never tasks, only "see a dermatologist".
//

import Foundation

extension KnowledgeCatalogue {
    static let skinTeeth: [KnowledgeTask] = skinCare + oralCare

    private static let skinCare: [KnowledgeTask] = [
        KnowledgeTask(
            id: "skin.evening-cleanse",
            group: .skinTeeth,
            title: "Wash off the day",
            cendiLine: "Clean pores overnight means calmer, clearer skin when you wake up.",
            steps: [
                "Wash your face with lukewarm water and a gentle, alcohol-free cleanser.",
                "Massage it in for about 30 seconds, then rinse.",
                "Pat dry and moisturise while your skin is still a little damp."
            ],
            minutes: 3, cadence: .daily, slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: ["acne", "pores", "oiliness", "texture"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/16-skincare.md#basic-daily-routine",
            reviewIDs: [],
            caution: "Skip scrubs and hot water on skin that stings or flakes."
        ),
        KnowledgeTask(
            id: "skin.morning-moisturise",
            group: .skinTeeth,
            title: "Rinse and moisturise",
            cendiLine: "Hydrated skin looks smoother and catches the light better in photos.",
            steps: [
                "Rinse with water, or use your gentle cleanser if you're oily.",
                "Apply moisturiser to face and neck while skin is still damp.",
                "Give it a minute to sink in before sunscreen."
            ],
            minutes: 2, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: ["hydration", "dryness", "texture"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/16-skincare.md#the-trinity-of-skincare",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.daily-spf",
            group: .skinTeeth,
            title: "Put on sunscreen",
            cendiLine: "This one step protects every bit of progress your skin makes.",
            steps: [
                "After moisturiser, apply a broad-spectrum SPF 30 or higher.",
                "Use about two finger-lengths for face, ears and neck.",
                "A moisturiser with SPF counts on busy mornings."
            ],
            minutes: 1, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: ["sun_spots", "pigmentation", "uneven_pigmentation", "wrinkles"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/16-skincare.md#sunscreen",
            reviewIDs: ["R-30"],
            caution: "Every skin tone needs it. If a sunscreen stings, switch to a mineral (zinc oxide) formula."
        ),
        KnowledgeTask(
            id: "skin.reapply-spf-outdoors",
            group: .skinTeeth,
            title: "Top up SPF when you're outside",
            cendiLine: "Long days outdoors are where spots and lines sneak in. You've got this.",
            steps: [
                "Outside for more than 2 hours? Reapply sunscreen to face, ears and neck.",
                "Reapply after swimming or heavy sweating.",
                "Add a cap or shade in strong midday sun."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: ["sun_spots", "pigmentation"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/16-skincare.md#sunscreen",
            reviewIDs: ["R-30"],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.lip-balm",
            group: .skinTeeth,
            title: "Balm your lips",
            cendiLine: "Soft, unchapped lips make your whole smile look healthier.",
            steps: [
                "Apply a plain lip balm in the morning; one with SPF if you'll be outside.",
                "Apply again before bed."
            ],
            minutes: 1, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/16-skincare.md#basic-daily-routine",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.hands-off-spots",
            group: .skinTeeth,
            title: "Leave your spots alone",
            cendiLine: "Not picking today means fewer marks to fade next month.",
            steps: [
                "Don't squeeze or pick spots, whiteheads or scabs.",
                "If you catch yourself touching your face, wash your hands.",
                "Treat spots with your routine instead and let them settle."
            ],
            minutes: 1, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: ["acne", "hyperpigmentation"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/16-skincare.md#what-causes-bad-skin",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.rinse-after-sweat",
            group: .skinTeeth,
            title: "Rinse off after you sweat",
            cendiLine: "Washing sweat off fast keeps your pores from clogging after training.",
            steps: [
                "After a workout or a hot day, rinse your face or shower soon after.",
                "Use your gentle cleanser, not a harsh scrub.",
                "Moisturise afterwards."
            ],
            minutes: 3, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: ["acne", "pores", "oiliness"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/16-skincare.md#the-trinity-of-skincare",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.check-ingredients",
            group: .skinTeeth,
            title: "Check what's in your products",
            cendiLine: "Knowing your products stops you doubling up and irritating your skin.",
            steps: [
                "Look up each product you use on incidecoder.com.",
                "Note any exfoliating acids (glycolic, lactic, salicylic) and retinoids.",
                "Keep to one of those at a time, and swap drying alcohol-heavy products."
            ],
            minutes: 10, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: ["redness", "dryness"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/16-skincare.md#sunscreen",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.patch-test-new",
            group: .skinTeeth,
            title: "Patch-test a new product",
            cendiLine: "Two careful days now saves you a week of angry skin later.",
            steps: [
                "Dab a little of the new product behind your ear or on your inner arm.",
                "Wait 24 to 48 hours.",
                "No redness or itch? Start it on your face every other day.",
                "Wait 2 weeks before adding anything else new."
            ],
            minutes: 2, cadence: .oneOff, slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: ["redness", "rosacea_like_redness", "eczema_like_irritation"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/16-skincare.md#products",
            reviewIDs: [],
            caution: "Burning, swelling or a rash means stop and wash it off. See a doctor if it doesn't settle."
        ),
        KnowledgeTask(
            id: "skin.gentle-exfoliate",
            group: .skinTeeth,
            title: "Exfoliate gently once a week",
            cendiLine: "Clearing dead skin weekly makes your skin feel smoother to touch.",
            steps: [
                "Pick one evening a week, after cleansing.",
                "Use a gentle exfoliating product as the label says, then rinse.",
                "Moisturise, and wear sunscreen the next morning."
            ],
            minutes: 5, cadence: .weekly, slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: ["texture", "pores"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/16-skincare.md#the-trinity-of-skincare",
            reviewIDs: [],
            caution: "Skip it if you already use an acid, retinol or a prescribed retinoid, or if your skin is sensitive, red or broken."
        ),
        KnowledgeTask(
            id: "skin.vitamin-c-morning",
            group: .skinTeeth,
            title: "Try a vitamin C serum",
            cendiLine: "A morning antioxidant backs up your sunscreen and brightens your skin.",
            steps: [
                "Patch-test first.",
                "After cleansing, apply a few drops of a vitamin C serum (C with E and ferulic is a stable mix).",
                "Follow with moisturiser and sunscreen.",
                "Store it closed and away from light; brown serum has gone off."
            ],
            minutes: 2, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: ["pigmentation", "uneven_pigmentation", "wrinkles"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/16-skincare.md#topicals",
            reviewIDs: [],
            caution: "Add it only once sunscreen is daily, and not in the same fortnight as another new active. Stop if it stings."
        ),
        KnowledgeTask(
            id: "skin.lower-sugar-swap",
            group: .skinTeeth,
            title: "Swap one sugary snack",
            cendiLine: "Fewer sugar spikes can mean fewer breakouts over the next few weeks.",
            steps: [
                "Pick one sugary drink or snack you have most days.",
                "Swap it for something lower in sugar, like fruit with yoghurt or nuts.",
                "Keep the swap for 4 weeks and watch your skin."
            ],
            minutes: 2, cadence: .daily, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: ["acne"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/16-skincare.md#acne-treatment",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.balanced-skin-foods",
            group: .skinTeeth,
            title: "Build a skin-supporting meal",
            cendiLine: "Regular balanced meals give your skin the building blocks it needs.",
            steps: [
                "Include a protein food and a fruit or vegetable rich in vitamin C.",
                "Add a varied source of healthy fats, grains or other carbohydrates that suits you.",
                "Choose food first instead of high-dose collagen or vitamin supplements."
            ],
            minutes: 5, cadence: .daily, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: ["acne", "texture"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/16-skincare.md#diet-for-skin",
            reviewIDs: ["R-28", "R-33", "R-34"],
            caution: "Food supports general skin health but does not treat acne or replace medical care. Avoid megadosing vitamin A or other supplements."
        ),
        KnowledgeTask(
            id: "skin.weekly-photo",
            group: .skinTeeth,
            title: "Take your skin photo",
            cendiLine: "Same light, same angle. You'll see changes you'd never notice in a mirror.",
            steps: [
                "Face a window in daylight, no filter, hair off your face.",
                "Take one front photo with the back camera at arm's length.",
                "Compare it with last month's, not yesterday's."
            ],
            minutes: 2, cadence: .weekly, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: ["acne", "texture", "redness", "pigmentation"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/01-attractiveness-framework.md#taking-better-photos",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "skin.see-dermatologist",
            group: .skinTeeth,
            title: "Know when to see a dermatologist",
            cendiLine: "Some skin needs a pro. Getting help early is the fastest route to clear.",
            steps: [
                "Book a GP or dermatologist if spots are deep, painful or leave scars.",
                "Also go if redness, a rash or a changing mole won't settle.",
                "Bring your skin photos and a list of the products you use."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: ["acne", "rosacea_like_redness", "eczema_like_irritation"],
            goals: [.clearSkin],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/16-skincare.md#acne-treatment",
            reviewIDs: ["R-35"],
            caution: "Prescription creams, tablets, peels, lasers and microneedling for scars are a doctor's call. Never buy them from unverified sellers."
        )
    ]

    private static let oralCare: [KnowledgeTask] = [
        KnowledgeTask(
            id: "teeth.brush-twice",
            group: .skinTeeth,
            title: "Brush for two full minutes",
            cendiLine: "Two honest minutes keeps your smile bright and your breath fresh.",
            steps: [
                "Brush in the morning before eating and again before bed.",
                "Use fluoride toothpaste and cover inner, outer and chewing surfaces.",
                "Spit, don't rinse, so the fluoride stays on your teeth."
            ],
            minutes: 2, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/17-teeth-oral-care.md#daily-oral-care",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.soft-brush",
            group: .skinTeeth,
            title: "Brush softer, not harder",
            cendiLine: "Gentle brushing protects your gum line, so your smile stays even.",
            steps: [
                "Use a soft-bristled brush.",
                "Hold it lightly and angle it towards the gum, sweeping away from it.",
                "Replace the brush or head every 3 months, or when bristles splay."
            ],
            minutes: 1, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/17-teeth-oral-care.md#gum-health",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.floss-daily",
            group: .skinTeeth,
            title: "Floss before bed",
            cendiLine: "Flossing is the half of cleaning your brush can't reach. Gums will thank you.",
            steps: [
                "Floss or use interdental brushes between every tooth.",
                "Curve the floss around each tooth and slide it just under the gum.",
                "A little bleeding at first is common; it settles as gums calm down."
            ],
            minutes: 2, cadence: .daily, slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/17-teeth-oral-care.md#daily-oral-care",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.tongue-scrape",
            group: .skinTeeth,
            title: "Scrape your tongue",
            cendiLine: "Ten seconds for fresher breath. Easy win before any close conversation.",
            steps: [
                "After brushing, place a tongue scraper at the back of your tongue.",
                "Pull it forward gently 3 to 5 times, rinsing between strokes."
            ],
            minutes: 1, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/17-teeth-oral-care.md#daily-oral-care",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.rinse-after-meals",
            group: .skinTeeth,
            title: "Rinse after you eat",
            cendiLine: "A quick rinse after coffee or food keeps stains and acid off your teeth.",
            steps: [
                "After a meal, coffee or a fizzy drink, swish with water.",
                "Sugar-free xylitol gum for a few minutes is a good extra.",
                "Wait about 30 minutes before brushing."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/17-teeth-oral-care.md#daily-oral-care",
            reviewIDs: ["R-24"],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.whitening-strips",
            group: .skinTeeth,
            title: "Check before whitening",
            cendiLine: "A dental check helps you whiten without gambling with your enamel or gums.",
            steps: [
                "Ask a dentist whether whitening is appropriate for your teeth, gums and dental work.",
                "If they agree, use only a regulated peroxide product and follow its label exactly.",
                "Never use chlorine-dioxide strips or stronger and longer sessions than directed.",
                "Stop and contact your dentist if you develop pain or gum irritation."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/17-teeth-oral-care.md#4-whitening-strips-eg-crest-3d",
            reviewIDs: [],
            caution: "Bleaching can cause sensitivity, irritate gums and damage enamel when misused. Fillings, crowns and veneers will not whiten."
        ),
        KnowledgeTask(
            id: "teeth.skip-charcoal",
            group: .skinTeeth,
            title: "Swap charcoal for fluoride",
            cendiLine: "Charcoal can wear your enamel. Fluoride paste protects the shine you have.",
            steps: [
                "If you use a charcoal toothpaste or powder, finish with it.",
                "Switch to a regular fluoride toothpaste.",
                "For whitening, use peroxide strips instead."
            ],
            minutes: 1, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/17-teeth-oral-care.md#5-activated-charcoal",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.oil-pulling",
            group: .skinTeeth,
            title: "Try oil pulling",
            cendiLine: "An optional extra some people like for fresher-feeling teeth.",
            steps: [
                "Swish a teaspoon of coconut oil for 5 to 10 minutes.",
                "Spit it into the bin, not the sink.",
                "Then brush as normal."
            ],
            minutes: 10, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/17-teeth-oral-care.md#2-oil-pulling",
            reviewIDs: [],
            caution: "Whitening claims come from user reports, not solid studies. It never replaces brushing or flossing. Don't swallow the oil."
        ),
        KnowledgeTask(
            id: "teeth.dental-cleaning",
            group: .skinTeeth,
            title: "Book a dental cleaning",
            cendiLine: "A pro clean every 6 months lifts stains brushing can't touch.",
            steps: [
                "Book a check-up and cleaning with a dentist or hygienist.",
                "Ask about anything bothering you: crowding, gum line, stains.",
                "Set a reminder for 6 months' time."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/17-teeth-oral-care.md#daily-oral-care",
            reviewIDs: ["R-37"],
            caution: "Straightening, aligners and cosmetic dental work are for a dentist or orthodontist to plan, never DIY."
        ),
        KnowledgeTask(
            id: "teeth.gum-check",
            group: .skinTeeth,
            title: "Check your gums",
            cendiLine: "Healthy pink gums frame your teeth. Catching problems early keeps it simple.",
            steps: [
                "In good light, look for red, swollen or receding gums.",
                "If they still bleed after 2 weeks of daily flossing, see a dentist.",
                "Loose teeth or gum pain: book a dentist soon."
            ],
            minutes: 2, cadence: .weekly, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/17-teeth-oral-care.md#gum-health",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "teeth.grinding-check",
            group: .skinTeeth,
            title: "Ask about a night guard",
            cendiLine: "If you grind at night, a guard protects your teeth and gum line.",
            steps: [
                "Notice if you wake with a sore jaw, headaches or worn-looking teeth.",
                "If so, tell your dentist and ask whether a night guard suits you."
            ],
            minutes: 2, cadence: .oneOff, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/17-teeth-oral-care.md#gum-health",
            reviewIDs: [],
            caution: "Get a guard fitted by a dentist rather than relying on a generic one long term."
        )
    ]
}
