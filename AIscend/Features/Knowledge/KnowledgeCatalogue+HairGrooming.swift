//
//  KnowledgeCatalogue+HairGrooming.swift
//  AIscend
//
//  Hair, scalp, facial hair and colour choices from topics 11, 12 and the colouring part
//  of 01. Haircut and beard tasks change framing (how the thirds, width and jaw read), not
//  the face underneath. Hair-loss drugs are never tasks: finasteride, dutasteride and oral
//  minoxidil are prescription, and topical minoxidil is held back to a doctor conversation
//  (lifelong daily use, irritation, and the face-use conflict in review-needed R-08).
//

import Foundation

extension KnowledgeCatalogue {
    static let hairGrooming: [KnowledgeTask] = scalpHair + haircut + facialHair + colour

    private static let scalpHair: [KnowledgeTask] = [
        KnowledgeTask(
            id: "hair.wash-condition",
            group: .hairGrooming,
            title: "Wash your scalp, condition ends",
            cendiLine: "Clean roots and soft ends make your hair look thicker and healthier.",
            steps: [
                "Shampoo the scalp, not the lengths, 2 to 4 times a week.",
                "Condition the mid-lengths and ends every wash.",
                "Rinse well and pat dry; skip very hot water."
            ],
            minutes: 5, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.hair],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/01-attractiveness-framework.md#the-miscellaneous-pillar-colouring-and-health-indicators",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "hair.anti-dandruff-wash",
            group: .hairGrooming,
            title: "Treat flakes with the right wash",
            cendiLine: "A calm, flake-free scalp is the best base for the hair you have.",
            steps: [
                "If your scalp flakes or itches, use an anti-dandruff shampoo (ketoconazole or zinc).",
                "Lather into the scalp and leave it on for 3 to 5 minutes, then rinse.",
                "Use it 2 or 3 times a week; condition the ends afterwards."
            ],
            minutes: 5, cadence: .weekly, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.hair],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/11-hair-hair-loss.md#treatments-that-work-per-the-guide",
            reviewIDs: [],
            caution: "It helps flaking; its effect on hair loss is weak. It can dry hair. Round patches of loss or a sore scalp need a doctor."
        ),
        KnowledgeTask(
            id: "hair.ease-traction",
            group: .hairGrooming,
            title: "Loosen tight styles and caps",
            cendiLine: "Less pulling at the roots protects your hairline over the long run.",
            steps: [
                "Swap tight ponytails, braids or buns for looser versions.",
                "Don't wear a tight cap or headband all day.",
                "Detangle gently from the ends up."
            ],
            minutes: 1, cadence: .daily, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.hair],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/11-hair-hair-loss.md#why-people-go-bald",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "hair.shade-scalp",
            group: .hairGrooming,
            title: "Shade your scalp in strong sun",
            cendiLine: "Your scalp burns too. A cap keeps it and your hair in better shape.",
            steps: [
                "In strong sun, wear a loose cap or hat.",
                "If your hair is thin or very short, sunscreen the parting or scalp."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.hair],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/11-hair-hair-loss.md#why-people-go-bald",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "hair.shed-count",
            group: .hairGrooming,
            title: "Check your shower shed",
            cendiLine: "A quick weekly count tells you the truth about your hair, not the mirror.",
            steps: [
                "Put a hair catcher over the shower drain on wash day.",
                "Count roughly how many hairs it caught.",
                "Under about 40 to 70 is usually stable. Note the number each week."
            ],
            minutes: 2, cadence: .weekly, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.hair],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/11-hair-hair-loss.md#how-to-tell-if-youre-balding",
            reviewIDs: [],
            caution: "Shedding 80 to 100 hairs a day is normal across the day. A rising count over weeks is a reason to see a doctor, not to panic."
        ),
        KnowledgeTask(
            id: "hair.hairline-photo",
            group: .hairGrooming,
            title: "Photograph your hairline",
            cendiLine: "Monthly photos show real change, so you can act early or relax.",
            steps: [
                "Pull your hair back in the same daylight each month.",
                "Take a front photo and one of each temple with the back camera.",
                "Compare with 3 and 6 months ago."
            ],
            minutes: 3, cadence: .weekly, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: ["facial_thirds"],
            goals: [.hair],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/11-hair-hair-loss.md#temple-points--the-most-important-hairline-feature",
            reviewIDs: [],
            caution: "Some corner recession is normal for adult men. Many teens who think they're receding just have a larger forehead."
        ),
        KnowledgeTask(
            id: "hair.doctor-hair-loss",
            group: .hairGrooming,
            title: "See a doctor about thinning",
            cendiLine: "With hair loss, early beats everything. A doctor can show you your options.",
            steps: [
                "Book a GP or dermatologist if your temples or crown are thinning or your shed count keeps rising.",
                "Bring your hairline photos and shed counts.",
                "Ask which treatments suit you and their side effects."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.hair],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/11-hair-hair-loss.md#treatments-that-work-per-the-guide",
            reviewIDs: ["R-40"],
            caution: "Hair-loss medicines (including over-the-counter minoxidil) need daily use long term and have side effects. Decide with a doctor, not a forum."
        )
    ]

    private static let haircut: [KnowledgeTask] = [
        KnowledgeTask(
            id: "hair.cut-for-thirds",
            group: .hairGrooming,
            title: "Get a cut that balances thirds",
            cendiLine: "The right fringe or lift evens out your face's proportions instantly.",
            steps: [
                "Taller forehead: ask for length at the front that sits 1 to 3 cm over it.",
                "Shorter forehead: keep the front up and off the forehead.",
                "Show your barber 2 or 3 photos of the look before the cut.",
                "Keep it up every 4 to 6 weeks."
            ],
            minutes: 45, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony, .miscellaneous],
            metricKeys: ["facial_thirds", "face_length"],
            goals: [.hair, .grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/11-hair-hair-loss.md#square-hairline-and-facial-thirds",
            reviewIDs: [],
            caution: "A haircut changes framing, not bone structure. Easy to grow out if you don't like it."
        ),
        KnowledgeTask(
            id: "hair.sides-tight-top-texture",
            group: .hairGrooming,
            title: "Tighten the sides of your cut",
            cendiLine: "Neater sides make your jaw and cheekbones the widest thing people see.",
            steps: [
                "Ask for shorter, tidy sides with textured length on top.",
                "Avoid long, bulky sides that hide your jaw.",
                "If your face reads long, keep the top moderate rather than tall."
            ],
            minutes: 45, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony, .dimorphism],
            metricKeys: ["fwhr", "face_length", "lower_third_dominance"],
            goals: [.hair, .sharperJaw],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#how-to-actually-improve-your-jaw-no-cope-thread",
            reviewIDs: [],
            caution: "This changes how width reads in photos, not the face itself."
        ),
        KnowledgeTask(
            id: "hair.tidy-neck-sideburns",
            group: .hairGrooming,
            title: "Tidy your neckline and sideburns",
            cendiLine: "A clean outline between cuts keeps you looking freshly done.",
            steps: [
                "Set two mirrors so you can see the back of your head.",
                "Turn the clipper upside down and shave downward in slow strokes, skin stretched up.",
                "Round the corners in an arc and don't go higher than your barber's line.",
                "Trim sideburns: comb forward and trim, comb back and trim."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.grooming],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/12-facial-hair-grooming.md#shaving-the-back-of-your-own-neck-byrdie",
            reviewIDs: [],
            caution: "You can always take more off, never put it back. Ask for help with the nape if you can."
        ),
        KnowledgeTask(
            id: "hair.clean-clippers",
            group: .hairGrooming,
            title: "Clean your clippers",
            cendiLine: "Clean blades cut sharper and are kinder to your skin.",
            steps: [
                "Brush out hair after each use.",
                "Wipe the blades with disinfectant and let them dry.",
                "Oil the blades if your clipper's manual says to."
            ],
            minutes: 3, cadence: .weekly, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.grooming],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/12-facial-hair-grooming.md#shaving-the-back-of-your-own-neck-byrdie",
            reviewIDs: [],
            caution: nil
        )
    ]

    private static let facialHair: [KnowledgeTask] = [
        KnowledgeTask(
            id: "groom.stubble-length",
            group: .hairGrooming,
            title: "Keep stubble at your length",
            cendiLine: "Heavy stubble is a look people rate highly, and it shows off your jaw.",
            steps: [
                "Pick a stubble length you like (heavy stubble is about 10 days of growth).",
                "Trim the whole beard to that guard length each week.",
                "Keep it short enough that your jawline still shows."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.dimorphism, .angularity],
            metricKeys: ["lower_third_dominance", "jaw_frontal_angle"],
            goals: [.grooming, .sharperJaw],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/12-facial-hair-grooming.md#designer-stubble",
            reviewIDs: ["R-11"],
            caution: "Skip it if you prefer clean-shaven. Preferences vary and the studies are surveys, not rules."
        ),
        KnowledgeTask(
            id: "groom.beard-outline",
            group: .hairGrooming,
            title: "Line up your neck and cheeks",
            cendiLine: "A clean neckline makes your jaw look sharper straight away.",
            steps: [
                "Use clear shaving gel so you can see the edges.",
                "Set the neckline about a finger or two above your Adam's apple, curving to behind the ears.",
                "Shave below it and fade the hair just above it a little shorter.",
                "Tidy stray hairs above the cheek line."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_frontal_angle"],
            goals: [.grooming, .sharperJaw],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#how-to-actually-improve-your-jaw-no-cope-thread",
            reviewIDs: [],
            caution: "Don't set the neckline on the jaw itself; it makes the jaw look smaller."
        ),
        KnowledgeTask(
            id: "groom.beard-chin-balance",
            group: .hairGrooming,
            title: "Shape chin hair for balance",
            cendiLine: "Where you leave length changes how your lower face reads.",
            steps: [
                "Short chin or lower third: leave the chin a few mm longer than the cheeks.",
                "Long chin or lower third: keep the chin the shortest part; skip goatees.",
                "Taper the sides shorter towards the ears.",
                "Compare front and side photos after two trims."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.harmony, .dimorphism],
            metricKeys: ["chin_length", "facial_thirds", "lower_third_dominance"],
            goals: [.grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/02-dimorphism-archetypes-voice.md#eyebrows-hair-colour-facial-and-body-hair",
            reviewIDs: [],
            caution: "Facial hair changes outline, not the jaw or chin underneath."
        ),
        KnowledgeTask(
            id: "groom.patchy-keep-short",
            group: .hairGrooming,
            title: "Keep patchy growth short",
            cendiLine: "Short and even beats long and patchy. It reads cleaner every time.",
            steps: [
                "Trim everything to the length of your thinnest area.",
                "Keep the outline neat so gaps look intentional.",
                "Check again in a few months; beards keep filling in through your 20s."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.grooming],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/12-facial-hair-grooming.md#growing-facial-hair",
            reviewIDs: ["R-08"],
            caution: "Beard density is mostly genetic. Products sold to grow facial hair are experimental; talk to a doctor before trying any."
        ),
        KnowledgeTask(
            id: "groom.beard-oil",
            group: .hairGrooming,
            title: "Oil your beard",
            cendiLine: "Soft beard, no itch, no flakes. It looks better and feels better.",
            steps: [
                "After washing, put 2 or 3 drops of beard oil in your palms.",
                "Work it into the skin under the beard, then through the hair.",
                "Comb or brush into shape."
            ],
            minutes: 2, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/12-facial-hair-grooming.md#tools",
            reviewIDs: [],
            caution: nil
        )
    ]

    private static let colour: [KnowledgeTask] = [
        KnowledgeTask(
            id: "style.colour-near-face",
            group: .hairGrooming,
            title: "Test colours near your face",
            cendiLine: "The right colour by your face makes your skin look clearer instantly.",
            steps: [
                "Hold two tops of different colours under your chin by a window.",
                "Take a photo in each.",
                "Keep the one where your skin looks clearer and eyes look brighter."
            ],
            minutes: 5, cadence: .oneOff, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: ["seasonal_colour", "skin_tone", "undertone", "contrast"],
            goals: [.grooming, .confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/01-attractiveness-framework.md#finding-your-colour-type",
            reviewIDs: ["R-39"],
            caution: "Colour seasons are a styling guide, not a rating of your skin tone."
        ),
        KnowledgeTask(
            id: "style.three-colour-outfit",
            group: .hairGrooming,
            title: "Wear a three-colour outfit",
            cendiLine: "Simple colour makes you look put-together, and people focus on your face.",
            steps: [
                "Use no more than three colours, counting neutrals.",
                "Include one neutral: white, grey, navy or black.",
                "Pair the others as neighbours or opposites on the colour wheel."
            ],
            minutes: 5, cadence: .weekly, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: ["seasonal_colour"],
            goals: [.grooming, .confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/01-attractiveness-framework.md#the-five-laws-of-ideal-coloring",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "style.hair-dye-patch-test",
            group: .hairGrooming,
            title: "Patch-test before you dye",
            cendiLine: "If you want deeper or even colour, a safe test first keeps it stress-free.",
            steps: [
                "Start with semi-permanent colour, close to your natural shade.",
                "Do the patch test on the box 48 hours before.",
                "No reaction? Follow the instructions exactly, away from brows and eyes."
            ],
            minutes: 20, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: ["hair_colour", "contrast"],
            goals: [.hair, .grooming],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/12-facial-hair-grooming.md#hair-dye-fashionbeans-aug-2026",
            reviewIDs: ["R-39"],
            caution: "Itching, swelling or a rash means don't use it. Check the product is made for where you're using it (scalp or beard)."
        )
    ]
}
