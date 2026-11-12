//
//  CareSessions.swift
//  AIscend
//
//  Follow-along care and movement sessions: the shared step model, the
//  reviewed content and the review status of drafts that are not published.
//  Every published instruction traces to a source listed on its session;
//  sources say whether they back the technique or a claimed outcome.
//

import Foundation

// MARK: - Model

struct CareSessionSource: Identifiable, Hashable, Sendable {
    enum Backs: String, Sendable {
        /// How to do it: technique, timing, positioning.
        case technique
        /// What it does. Only cited where the source states the effect.
        case outcome

        var label: String {
            switch self {
            case .technique: "Backs the technique"
            case .outcome: "Backs the stated benefit"
            }
        }
    }

    let id: String
    let title: String
    let url: String
    /// Checked against the live page on this date.
    let checked: String
    let backs: [Backs]
    /// What this source is cited for, in plain words. Never "endorses this routine".
    let usedFor: String
}

struct CareSessionStep: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let purpose: String
    let instructions: [String]
    /// SF Symbol used as a simple cue. The text alternative carries the technique.
    let demoSymbol: String
    let demoDescription: String
    /// Seconds for one timed hold or block. Nil when timing isn't useful.
    var timerSeconds: Int?
    /// Timed holds repeated this many times (5 s hold × 3, say).
    var repetitions = 1
    var tips: [String] = []
    var cautions: [String] = []
}

enum CareSessionCategory: String, Sendable {
    case oralCare
    case mobility

    var title: String {
        switch self {
        case .oralCare: "Oral care"
        case .mobility: "Movement"
        }
    }
}

struct CareSession: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let category: CareSessionCategory
    /// One line, phrased as support ("This supports…"), never a promised result.
    let purpose: String
    let preparation: [String]
    let steps: [CareSessionStep]
    let stopConditions: [String]
    let sources: [CareSessionSource]
    /// Optional add-on rather than a universal recommendation.
    var isOptional = false
    var cendiIntro: String

    var estimatedSeconds: Int {
        max(steps.reduce(0) { $0 + ($1.timerSeconds ?? 20) * $1.repetitions }, 60)
    }
}

/// A session idea from draft notes that has not passed content review.
struct CareSessionReview: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let draftSource: String
    let whyUnavailable: String
    let reviewNeeded: [String]
}

// MARK: - Sources

enum CareSources {
    static let nhsTeethClean = CareSessionSource(
        id: "nhs-teeth-clean",
        title: "NHS: How to keep your teeth clean",
        url: "https://www.nhs.uk/live-well/healthy-teeth-and-gums/how-to-keep-your-teeth-clean/",
        checked: "3 Nov 2026",
        backs: [.technique, .outcome],
        usedFor: "Brush twice a day for about 2 minutes, at least 1,350 ppm fluoride toothpaste for adults, spit don't rinse, floss before brushing, interdental brushes as an alternative, mouthwash at a different time. Also that regular flossing may reduce gum disease, decay and bad breath."
    )
    static let adaBrushing = CareSessionSource(
        id: "ada-brushing",
        title: "American Dental Association (MouthHealthy): Brushing your teeth",
        url: "https://www.mouthhealthy.org/all-topics-a-z/brushing-your-teeth",
        checked: "3 Nov 2026",
        backs: [.technique],
        usedFor: "Soft-bristled brush, 45-degree angle to the gums, short tooth-wide strokes, outer, inner and chewing surfaces, upright strokes behind the front teeth, replace the brush every 3–4 months."
    )
    static let adaFlossing = CareSessionSource(
        id: "ada-flossing",
        title: "American Dental Association (MouthHealthy): Flossing",
        url: "https://www.mouthhealthy.org/all-topics-a-z/flossing",
        checked: "3 Nov 2026",
        backs: [.technique],
        usedFor: "Floss once a day, about 18 inches of floss, C-shape against each tooth, never snap into the gums. Water flossers can help people who find other tools hard to use, or who have braces or bridges."
    )
    static let nhsWhitening = CareSessionSource(
        id: "nhs-whitening",
        title: "NHS: Teeth whitening",
        url: "https://www.nhs.uk/tests-and-treatments/teeth-whitening/",
        checked: "3 Nov 2026",
        backs: [.technique],
        usedFor: "Whitening chemicals should only be used or sold by dental professionals; dentist home kits are worn for around 2 to 6 weeks; salon, pharmacy and online kits may not work as well and may harm teeth and gums; side effects."
    )
    static let nhsGumDisease = CareSessionSource(
        id: "nhs-gum-disease",
        title: "NHS: Gum disease",
        url: "https://www.nhs.uk/conditions/gum-disease/",
        checked: "12 Nov 2026",
        backs: [.technique],
        usedFor: "Gums bleeding when you brush or floss is a symptom; see a dentist."
    )
    static let nhsFlexibility = CareSessionSource(
        id: "nhs-flexibility",
        title: "NHS: Flexibility exercises",
        url: "https://www.nhs.uk/live-well/exercise/flexibility-exercises/",
        checked: "3 Nov 2026",
        backs: [.technique],
        usedFor: "Neck rotation (5-second hold, 3 each side) and neck stretch (5-second hold, 3 each side), build up slowly, at least twice a week."
    )
    static let nhsSitting = CareSessionSource(
        id: "nhs-sitting",
        title: "NHS: Sitting exercises",
        url: "https://www.nhs.uk/live-well/exercise/sitting-exercises/",
        checked: "3 Nov 2026",
        backs: [.technique],
        usedFor: "Solid chair without arms or wheels, chest stretch (hold 5–10 s, 5 times), upper-body twist (hold 5 s, 5 each side), stretch only as far as is comfortable, check with a GP if unsure."
    )
    static let nhsNeckPain = CareSessionSource(
        id: "nhs-neck-pain",
        title: "NHS: Neck pain",
        url: "https://www.nhs.uk/conditions/neck-pain/",
        checked: "12 Nov 2026",
        backs: [.technique],
        usedFor: "Sit upright, roll your shoulders back gently and bring your neck back; keep your neck moving. When to see a GP: pain or stiffness that lasts a few weeks, painkillers that haven't worked, worry, or pins and needles or a cold arm."
    )
    static let nhsLeedsChinTuck = CareSessionSource(
        id: "nhs-leeds-chin-tuck",
        title: "Leeds Community Healthcare NHS Trust: New and undiagnosed neck problems",
        url: "https://leedscommunityhealthcare.nhs.uk/our-services-a-z/musculoskeletal-msk/neck-problems/new-and-undiagnosed-neck-problems/",
        checked: "12 Nov 2026",
        backs: [.technique],
        usedFor: "Chin tuck: sit or stand tall, gently draw your head back to make a double chin with your eyes forward, hold 5 seconds, relax, repeat 10 times. The page is for people with new neck problems and gives no daily frequency."
    )
    static let nhsCalderdaleNeck = CareSessionSource(
        id: "nhs-calderdale-neck",
        title: "Calderdale and Huddersfield NHS Foundation Trust: Neck strength and stability exercises (physiotherapy hand-out)",
        url: "https://plr.cht.nhs.uk/download/1077/Neck%20Strength%20and%20stability%20Exercises%20A4",
        checked: "12 Nov 2026",
        backs: [.technique],
        usedFor: "Chin tuck cues: feet flat, shoulder blades gently back and down, draw the chin straight back, don't move your shoulders, you may feel a stretch at the back of the neck and the muscles at the front working."
    )
    static let nhsAyrshireNeck = CareSessionSource(
        id: "nhs-ayrshire-neck",
        title: "NHS Ayrshire & Arran: Neck pain exercises (MSK patient portal)",
        url: "https://www.nhsaaa.net/musculoskeletal-msk-service-patient-portal/neck-msk-patient-portal/neck-pain-exercises-msk-patient-portal/",
        checked: "12 Nov 2026",
        backs: [.technique],
        usedFor: "Safety only: stop and seek advice if an exercise makes you dizzy. Written for adults with neck pain."
    )
    static let nhsLymphoedema = CareSessionSource(
        id: "nhs-lymphoedema",
        title: "NHS: Lymphoedema treatment",
        url: "https://www.nhs.uk/conditions/lymphoedema/treatment/",
        checked: "3 Nov 2026",
        backs: [],
        usedFor: "Manual lymphatic drainage is usually carried out by a specialist therapist; simpler self-techniques are taught to patients as part of their treatment."
    )
}

// MARK: - Catalogue

enum CareSessionCatalogue {
    static let brushing = CareSession(
        id: "oral.brush",
        title: "Brush your teeth",
        category: .oralCare,
        purpose: "Twice-daily brushing with fluoride toothpaste is standard NHS advice. This session paces you so every surface gets brushed.",
        preparation: [
            "A soft-bristled toothbrush, manual or electric. Either works if you reach every surface.",
            "Fluoride toothpaste. The NHS says adults should use at least 1,350 ppm fluoride (it's on the tube)."
        ],
        steps: [
            CareSessionStep(
                id: "set",
                title: "Get the angle right",
                purpose: "The angle and short strokes are how the brush reaches the gum line.",
                instructions: [
                    "Hold the bristles at about 45 degrees to your gums.",
                    "Use short, gentle strokes about one tooth wide."
                ],
                demoSymbol: "mouth",
                demoDescription: "Brush tilted at 45 degrees so the bristles point toward where tooth meets gum."
            ),
            quadrant("upper-right", "Upper right"),
            quadrant("upper-left", "Upper left"),
            quadrant("lower-left", "Lower left"),
            quadrant("lower-right", "Lower right"),
            CareSessionStep(
                id: "finish",
                title: "Spit, don't rinse",
                purpose: "Leaving the toothpaste's fluoride on your teeth keeps its protective effect.",
                instructions: [
                    "Spit out the extra toothpaste.",
                    "Don't rinse with water straight away. Rinsing washes the fluoride off."
                ],
                demoSymbol: "drop",
                demoDescription: "Spit out the foam and leave the thin layer of toothpaste on your teeth.",
                tips: [
                    "Using a fluoride mouthwash? The NHS suggests a different time, like after lunch, not straight after brushing.",
                    "Replace your brush every 3 to 4 months, or sooner if the bristles fray."
                ]
            )
        ],
        stopConditions: ["Brush gently. If brushing hurts or your gums bleed often, ask a dentist."],
        sources: [CareSources.nhsTeethClean, CareSources.adaBrushing],
        cendiIntro: "Two minutes, four sections. I'll keep time, you keep the brush moving."
    )

    /// AIscend splits the NHS's "about 2 minutes" into four 30-second sections. It's a
    /// pacing aid, said as such on screen, not a separate guideline.
    private static func quadrant(_ id: String, _ name: String) -> CareSessionStep {
        CareSessionStep(
            id: id,
            title: name,
            purpose: "30 seconds here so the whole mouth gets its share of the 2 minutes.",
            instructions: [
                "Brush the outer, inner and chewing surfaces of the \(name.lowercased()) teeth.",
                "For the inside of the front teeth, tilt the brush upright and make a few up-and-down strokes."
            ],
            demoSymbol: "circle.grid.cross",
            demoDescription: "The \(name.lowercased()) quarter of your mouth: outside, inside and the tops of the teeth.",
            timerSeconds: 30,
            tips: ["The four 30-second sections are AIscend's pacing aid for the NHS's \"about 2 minutes\"."]
        )
    }

    static let flossing = CareSession(
        id: "oral.floss",
        title: "Floss between your teeth",
        category: .oralCare,
        purpose: "Cleaning between teeth reaches where a brush can't. The NHS says regular flossing may reduce gum disease, tooth decay and bad breath.",
        preparation: [
            "Floss, or interdental brushes that fit the gaps snugly. The NHS lists both.",
            "The NHS says flossing is best done before brushing."
        ],
        steps: [
            CareSessionStep(
                id: "wrap",
                title: "Wrap the floss",
                purpose: "A firm grip gives you control so you don't snap it into the gums.",
                instructions: [
                    "Break off about 45 cm (18 inches).",
                    "Wind most of it round one middle finger and the rest round the other.",
                    "Hold it tightly between your thumbs and forefingers."
                ],
                demoSymbol: "hand.raised",
                demoDescription: "Floss wound round both middle fingers, a short taut length between thumbs and forefingers."
            ),
            CareSessionStep(
                id: "guide",
                title: "Curve it round each tooth",
                purpose: "The C-shape cleans the side of the tooth just under the gum line.",
                instructions: [
                    "Guide the floss between two teeth with a gentle rubbing motion. Never snap it into the gums.",
                    "At the gum line, curve it into a C against one tooth and slide it gently into the space between gum and tooth.",
                    "Rub the side of the tooth with up-and-down strokes, then do the neighbouring tooth."
                ],
                demoSymbol: "arrow.up.and.down",
                demoDescription: "Floss curved in a C around one tooth, moving up and down along its side."
            ),
            CareSessionStep(
                id: "all",
                title: "Every gap, back teeth too",
                purpose: "The back of the last molars is easy to miss.",
                instructions: [
                    "Work round every gap, top and bottom.",
                    "Include the back of your last tooth on each side."
                ],
                demoSymbol: "checklist",
                demoDescription: "Move along the mouth gap by gap until every space has been cleaned."
            )
        ],
        stopConditions: [
            "Floss gently. The ADA says flossing too hard can damage the tissue between your teeth, and to talk with your dentist if cleaning between your teeth still hurts.",
            "Gums that bleed when you brush or floss are a reason to see a dentist. The NHS lists it as a sign of gum disease."
        ],
        sources: [CareSources.nhsTeethClean, CareSources.adaFlossing, CareSources.nhsGumDisease],
        isOptional: true,
        cendiIntro: "Before brushing tonight. Slow and gentle beats fast here."
    )

    static let waterFlossing = CareSession(
        id: "oral.waterFloss",
        title: "Water flosser",
        category: .oralCare,
        purpose: "An alternative way to clean between teeth. The ADA says it can help if other tools are hard to use, or with braces or bridges. It isn't needed as well as floss.",
        preparation: [
            "Your water flosser and its instruction booklet. Pressure settings and tip technique differ between devices."
        ],
        steps: [
            CareSessionStep(
                id: "setup",
                title: "Set it up as the manual says",
                purpose: "Each device has its own fill, tip and pressure guidance.",
                instructions: [
                    "Fill and fit the tip following your device's instructions.",
                    "Start on the setting the manual recommends for new users."
                ],
                demoSymbol: "book.closed",
                demoDescription: "Open your flosser's manual at the 'how to use' page before you start."
            ),
            CareSessionStep(
                id: "clean",
                title: "Clean between every tooth",
                purpose: "The goal is the same as floss: every gap, top and bottom.",
                instructions: [
                    "Follow the manual's tip placement and work round every gap between your teeth.",
                    "Include the back of the last teeth on each side."
                ],
                demoSymbol: "drop.triangle",
                demoDescription: "Work gap by gap along the top teeth, then the bottom teeth."
            )
        ],
        stopConditions: ["Stop if it hurts, and ask a dentist which setting suits you."],
        sources: [CareSources.adaFlossing],
        isOptional: true,
        cendiIntro: "Your flosser's manual knows its settings better than I do. I'll just keep you on track."
    )

    /// Timing comes only from the user's own product instructions. No generic schedule.
    static func whitening(productMinutes: Int?) -> CareSession {
        CareSession(
            id: "oral.whitening",
            title: "Teeth whitening",
            category: .oralCare,
            purpose: "Only on the days and for the time your product's instructions or your dentist set. AIscend doesn't set a whitening schedule.",
            preparation: [
                "The NHS says whitening chemicals should only be used or sold by dental professionals, and that salon, pharmacy or online kits may not work as well and may harm teeth and gums.",
                "Have your product's instructions to hand."
            ],
            steps: [
                CareSessionStep(
                    id: "apply",
                    title: "Follow your product's directions",
                    purpose: "Wear time and frequency belong to the product and your dentist.",
                    instructions: [
                        "Apply exactly as your instructions say.",
                        productMinutes.map { "Timer set to the \($0) minutes you entered from your instructions." }
                            ?? "Add the wear time from your instructions in Activities to get a timer."
                    ],
                    demoSymbol: "doc.text",
                    demoDescription: "Read your kit's instructions and follow its wear time.",
                    timerSeconds: productMinutes.map { $0 * 60 }
                )
            ],
            stopConditions: [
                "The NHS lists sensitivity to cold or sweet things, sore gums or throat and white patches on the gums as side effects. Stop and speak to your dentist if they happen."
            ],
            sources: [CareSources.nhsWhitening],
            isOptional: true,
            cendiIntro: "Your kit's instructions are the boss here. I'll just hold the timer."
        )
    }

    static let neckMobility = CareSession(
        id: "neck.mobility",
        title: "Gentle neck mobility",
        category: .mobility,
        purpose: "Two NHS flexibility exercises to keep your neck moving. This is gentle mobility, not strength training or treatment for neck pain.",
        preparation: [
            "Sit upright on a solid, stable chair, ideally without arms or wheels.",
            "Shoulders down, looking straight ahead."
        ],
        steps: [
            rotation("left"),
            rotation("right"),
            stretch(towards: "right", holding: "left"),
            stretch(towards: "left", holding: "right")
        ],
        stopConditions: [
            "Only move as far as is comfortable. Stop if it hurts.",
            "See a GP if neck pain doesn't go away after a few weeks, or you get pins and needles or a cold arm."
        ],
        sources: [CareSources.nhsFlexibility, CareSources.nhsNeckPain],
        cendiIntro: "Slow and small. Comfortable range only, nothing forced."
    )

    static let chinTucks = CareSession(
        id: "neck.posture",
        title: "Chin tucks",
        category: .mobility,
        purpose: "A gentle chin-tuck exercise from NHS physiotherapy handouts for neck problems. It's a movement practice, not treatment for neck pain, and no source here says it changes your jawline, face or profile.",
        preparation: [
            "A supportive chair with your feet flat on the floor, or stand tall.",
            "Nothing else needed. Skip it if you have neck pain that worries you and ask a GP or physiotherapist first."
        ],
        steps: [
            CareSessionStep(
                id: "set",
                title: "Sit or stand tall",
                purpose: "A steady start so the movement comes from your head and neck, not your shoulders.",
                instructions: [
                    "Sit or stand tall with your feet flat on the floor.",
                    "Gently draw your shoulder blades back and down.",
                    "Keep your eyes forward."
                ],
                demoSymbol: "figure.stand",
                demoDescription: "Upright, eyes forward, shoulder blades gently back and down."
            ),
            CareSessionStep(
                id: "tuck",
                title: "Chin tuck",
                purpose: "The NHS exercise sheets use this movement: draw the chin straight back, hold, relax.",
                instructions: [
                    "Gently draw your head straight back, as if making a double chin, eyes still forward.",
                    "Hold for 5 seconds, then relax and return to the start.",
                    "Keep your shoulders still. You may feel a stretch at the back of your neck."
                ],
                demoSymbol: "arrow.backward",
                demoDescription: "The head glides straight back with the chin level, like closing a filing-cabinet drawer.",
                timerSeconds: 5,
                repetitions: 10,
                tips: ["One NHS leaflet suggests imagining the top drawer of a filing cabinet closing."],
                cautions: ["Gentle only. Stop if it hurts or you feel dizzy."]
            )
        ],
        stopConditions: [
            "Stop if it hurts, or if you feel dizzy, and ask a GP or physiotherapist before trying again.",
            "See a GP if neck pain or stiffness doesn't go away after a few weeks, painkillers haven't worked, you're worried, or you have pins and needles or a cold arm."
        ],
        sources: [CareSources.nhsLeedsChinTuck, CareSources.nhsCalderdaleNeck, CareSources.nhsNeckPain, CareSources.nhsAyrshireNeck],
        isOptional: true,
        cendiIntro: "Ten small tucks, five seconds each. Gentle is the whole point."
    )

    private static func rotation(_ side: String) -> CareSessionStep {
        CareSessionStep(
            id: "rotate-\(side)",
            title: "Turn to the \(side)",
            purpose: "Neck rotation from the NHS flexibility exercises.",
            instructions: [
                "Slowly turn your head towards your \(side) shoulder as far as is comfortable.",
                "Hold for 5 seconds, then return to looking straight ahead."
            ],
            demoSymbol: side == "left" ? "arrow.turn.up.left" : "arrow.turn.up.right",
            demoDescription: "Head turns slowly towards the \(side) shoulder, chin level, shoulders still.",
            timerSeconds: 5,
            repetitions: 3,
            tips: ["Breathe normally. Keep your shoulders down."]
        )
    }

    private static func stretch(towards side: String, holding hand: String) -> CareSessionStep {
        let other = hand == "left" ? "right" : "left"
        return CareSessionStep(
            id: "stretch-\(side)",
            title: "Tilt to the \(side)",
            purpose: "Neck stretch from the NHS flexibility exercises.",
            instructions: [
                "Hold your \(hand) shoulder down with your \(other) hand.",
                "Slowly tilt your head to the \(side). Hold for 5 seconds, then come back up."
            ],
            demoSymbol: "person.fill.turn.\(side == "left" ? "left" : "right")",
            demoDescription: "Ear moves towards the \(side) shoulder while the other shoulder is held down.",
            timerSeconds: 5,
            repetitions: 3
        )
    }

    static func session(id: String, whiteningMinutes: Int?) -> CareSession? {
        switch id {
        case brushing.id: brushing
        case flossing.id: flossing
        case waterFlossing.id: waterFlossing
        case "oral.whitening": whitening(productMinutes: whiteningMinutes)
        case neckMobility.id: neckMobility
        case chinTucks.id: chinTucks
        default: nil
        }
    }

    // MARK: Awaiting review

    /// Drafts in `FacialTrainingExerciseLibrary` (unsourced, written 10 May 2026) that
    /// stay unavailable as self-guided sessions. Re-reviewed 12 Nov 2026: the chin tuck
    /// is now published (`chinTucks`); the three below were held.
    static let awaitingReview: [CareSessionReview] = [
        CareSessionReview(
            id: "face.massage",
            title: "Facial massage",
            draftSource: "\"Facial relaxation\" draft: three one-line cues, no pressure, timing or sources.",
            whyUnavailable: "The only NHS facial massage routine found is a trust leaflet for people recovering from facial weakness or palsy. The NHS jaw-disorder page says only to massage painful jaw muscles, with no technique. Neither covers a general self-massage routine, and no reviewed source supports changes in face shape, puffiness or skin. It could only be offered as a relaxation practice, with no aesthetic claims.",
            reviewNeeded: [
                "A clinician-authored technique for general use: hand placement, direction, pressure and duration.",
                "Cautions for broken or irritated skin, active acne, recent procedures or fillers.",
                "Claims limited to how it feels, backed by a source."
            ]
        ),
        CareSessionReview(
            id: "face.lymphatic",
            title: "Lymphatic drainage",
            draftSource: "\"Lymphatic massage guidance\" draft: light sweeps under the jaw and down the neck.",
            whyUnavailable: "The only NHS technique found is a lymphoedema clinic's leaflet (West Suffolk NHS Foundation Trust, review date August 2023, now passed) for people with lymphoedema. It says the massage moves extra fluid out of areas that are swollen or at risk, warns against it with any infection in the area, and points to the clinic. It makes no claim about puffiness or \"detox\" in healthy faces, and the NHS lymphoedema page says manual lymphatic drainage is usually done by a specialist therapist. Stays unavailable.",
            reviewNeeded: [
                "Not suitable as self-guided content. Anyone with swelling should see a GP or lymphoedema service."
            ]
        ),
        CareSessionReview(
            id: "neck.strength",
            title: "Neck strengthening",
            draftSource: "Drafts include a weighted neck curl (dumbbells or harness), neck extension against resistance and side neck raises, unlocked by week.",
            whyUnavailable: "The NHS neck-strengthening leaflets found are for patients under a physiotherapist: North Cheshire and Mersey's says you should have had instruction from your physiotherapist before starting and tells patients to expect pain in one exercise, which a stop-if-it-hurts session can't carry. Nothing found backs the drafts' weighted curls, harness loads or week-based unlocks. The unloaded chin tuck is published separately.",
            reviewNeeded: [
                "A physiotherapist-reviewed programme with starting load, progression rules and screening questions.",
                "Removal of automatic week-based increases."
            ]
        ),
        CareSessionReview(
            id: "neck.wall",
            title: "Wall posture hold",
            draftSource: "\"Wall posture hold\" draft.",
            whyUnavailable: "No NHS or other reputable page opened in this review describes a wall hold with timings, so it isn't included. Claims about the side profile and jawline aren't supported either.",
            reviewNeeded: [
                "A public, reviewed source for the position, holds and cautions.",
                "Copy limited to posture practice, no appearance claims."
            ]
        )
    ]
}
