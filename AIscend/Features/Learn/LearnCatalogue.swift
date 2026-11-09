//
//  LearnCatalogue.swift
//  AIscend
//
//  Cendi's lessons: short, sourced explanations grouped into topic areas.
//  The topic areas are an editorial way to organise the app, not a scientific
//  model or ranking of attractiveness (see Docs/LearnAndPremiumDiscovery.md).
//
//  Content rules:
//  - Every factual health or outcome claim cites a source below, and every
//    source was fetched and checked against the lesson text on 2026-11-03.
//    Don't add a citation without opening the page.
//  - Technique and safety lessons are always free. Premium lessons only go
//    deeper on optional style planning.
//  - Future lessons have no body until the material is written and reviewed.
//

import Foundation

// MARK: - Sources

enum LearnSources {
    /// Checked on 2026-11-03 for the lessons that cite them.
    static let all: [GlowPlanSource] = [
        GlowPlanSource(id: "aad_face_washing", title: "American Academy of Dermatology: Face washing 101", url: "https://www.aad.org/public/everyday-care/skin-care-basics/care/face-washing-101"),
        GlowPlanSource(id: "nhs_sun_safety", title: "NHS: Sunscreen and sun safety", url: "https://www.nhs.uk/live-well/seasonal-health/sunscreen-and-sun-safety/")
    ]
    + GlowPlanSources.all
    + SleepAdviceSource.all.map { GlowPlanSource(id: $0.id, title: "\($0.publisher): \($0.title)", url: $0.url.absoluteString) }

    static func sources(_ ids: [String]) -> [GlowPlanSource] {
        ids.compactMap { id in all.first { $0.id == id } }
    }
}

// MARK: - Model

enum LearnPillar: String, CaseIterable, Identifiable, Codable, Sendable {
    case foundations
    case skin
    case smile
    case face
    case grooming
    case hair

    var id: String { rawValue }

    var title: String {
        switch self {
        case .foundations: "Sleep & movement"
        case .skin: "Skin"
        case .smile: "Smile & oral care"
        case .face: "Face, posture & photos"
        case .grooming: "Grooming & style"
        case .hair: "Hair care"
        }
    }

    var summary: String {
        switch self {
        case .foundations: "The everyday basics that support how you feel."
        case .skin: "Gentle cleansing and sun protection."
        case .smile: "Brushing, cleaning between teeth and check-ups."
        case .face: "What the evidence says, and fair progress photos."
        case .grooming: "Safe colouring and planning a change you'll keep."
        case .hair: "A hair-care guide is being prepared."
        }
    }

    var symbol: String {
        switch self {
        case .foundations: "moon.zzz.fill"
        case .skin: "drop.fill"
        case .smile: "mouth.fill"
        case .face: "face.smiling"
        case .grooming: "scissors"
        case .hair: "comb.fill"
        }
    }

    /// The focus areas (Preferences › Goals) this topic is relevant to, used only to order lessons.
    var focusAreas: Set<AnalysisGoal> {
        switch self {
        case .foundations: [.overallAttractiveness]
        case .skin: [.skin]
        case .smile: [.overallAttractiveness]
        case .face: [.jawline, .symmetry]
        case .grooming: [.hair, .eyes]
        case .hair: [.hair]
        }
    }
}

enum LearnAccess: String, Codable, Sendable {
    case free
    case premium
}

enum LearnStatus: String, Codable, Sendable {
    case ready
    /// Planned, with no content yet. Kept out of Release builds (App Review 2.1).
    case future
}

/// What kind of claim the lesson makes, shown on the lesson so users can weigh it.
enum LearnEvidence: String, Codable, Sendable {
    case healthGuidance
    case safety
    case styleTip

    var label: String {
        switch self {
        case .healthGuidance: "Health guidance"
        case .safety: "Safety"
        case .styleTip: "Style tip, not health advice"
        }
    }
}

/// Where a lesson's practical action can be done in the app.
enum LearnLink: String, Codable, Sendable {
    case sleep
    case glowPlan
    case routine

    var title: String {
        switch self {
        case .sleep: "Open Sleep"
        case .glowPlan: "Open Glow-Up plan"
        case .routine: "Open today's routine"
        }
    }
}

struct LearnCheck: Hashable, Sendable {
    let question: String
    let options: [String]
    let answerIndex: Int
    let explanation: String
}

struct LearnLesson: Identifiable, Hashable, Sendable {
    let id: String
    let pillar: LearnPillar
    let title: String
    let minutes: Int
    var access: LearnAccess = .free
    var status: LearnStatus = .ready
    var evidence: LearnEvidence = .healthGuidance
    let objective: String
    let explanation: [String]
    let example: String
    let action: String
    var link: LearnLink?
    var limits: String?
    var sourceIDs: [String] = []
    var check: LearnCheck?
    /// A Premium feature that can genuinely help after this lesson.
    var offer: LearnOffer?

    var sources: [GlowPlanSource] { LearnSources.sources(sourceIDs) }
}

// MARK: - Premium offers

/// An offer for one real Premium feature. Copy must describe what the feature does today.
struct LearnOffer: Hashable, Sendable {
    let id: String
    let feature: AIScendPremiumFeature
    let cendiLine: String
    let includes: [String]
    let free: String
    let notPromised: String

    static let glowPlanSmile = LearnOffer(
        id: "glow_plan_smile",
        feature: .glowUpRoutine,
        cendiLine: "If you want help keeping this going, the Glow-Up plan can schedule it with you.",
        includes: [
            "A day-by-day plan built from your face scan and the priorities you pick in its setup.",
            "Pick smile care as a priority and it adds a step to check when your dental check-up is due.",
            "Weekly and monthly maintenance, each step with its reason."
        ],
        free: "Free: the starter plan already has morning and evening brushing, a grooming tidy and weekly and monthly check-ins.",
        notPromised: "It can't assess your teeth from a photo or promise any change in how your smile looks. That's your dentist's job."
    )

}

// MARK: - Lessons

enum LearnCatalogue {
    static let lessons: [LearnLesson] = [
        // Sleep & movement
        LearnLesson(
            id: "sleep.rhythm", pillar: .foundations, title: "Keep a steady sleep rhythm", minutes: 2,
            objective: "Know how much sleep is recommended and the habit with the clearest guidance behind it.",
            explanation: [
                "The CDC says adults (18–60) need 7 or more hours a day, and teens (13–17) need 8–10.",
                "Both the NHS and the CDC say to go to bed and get up at similar times every day, including days off.",
                "The NHS also suggests putting phones and laptops away for an hour before bed."
            ],
            example: "Wake at 7:00 and aiming for 8 hours? Start winding down around 22:30 so you're in bed by 23:00.",
            action: "Pick one wake-up time and keep it for the next 7 days, weekend included.",
            link: .sleep,
            limits: "If trouble sleeping lasts for months or makes daily life hard, the NHS says to see a GP.",
            sourceIDs: ["cdc-about-sleep", "nhs-sleep-tips", "nhs-insomnia"],
            check: LearnCheck(
                question: "Which habit does the guidance put first for a steadier rhythm?",
                options: ["Sleeping in at weekends to catch up", "Getting up at a similar time every day"],
                answerIndex: 1,
                explanation: "A regular wake-up time, days off included, is in both the NHS and CDC tips."
            )
        ),
        LearnLesson(
            id: "move.weekly", pillar: .foundations, title: "How much movement a week", minutes: 2,
            objective: "Know the adult activity guideline and how to fit it into a normal week.",
            explanation: [
                "The NHS recommends at least 150 minutes of moderate activity a week, or 75 minutes of vigorous activity.",
                "On top of that, do strengthening activities that work all the major muscle groups on at least 2 days.",
                "Spread it over 4 to 5 days, or every day, and break up long periods of sitting."
            ],
            example: "Five brisk 30-minute walks make 150 minutes. Add two short bodyweight sessions and the week is covered.",
            action: "Add a 10-minute brisk walk to today.",
            link: .routine,
            limits: "Exercise supports overall health. It can't target fat in one place, like your face.",
            sourceIDs: ["nhs_activity"],
            check: LearnCheck(
                question: "How many days a week of strengthening does the NHS suggest?",
                options: ["At least 2", "Only if you skip cardio"],
                answerIndex: 0,
                explanation: "Strengthening on at least 2 days, in addition to the 150 moderate minutes."
            )
        ),

        // Skin
        LearnLesson(
            id: "skin.cleanse", pillar: .skin, title: "Wash your face without irritating it", minutes: 2,
            objective: "Learn a gentle face-washing technique you can use morning and night.",
            explanation: [
                "The American Academy of Dermatology suggests washing twice a day and after sweating.",
                "Use lukewarm water and apply cleanser with your fingertips. Washcloths and mesh sponges can irritate skin.",
                "Don't scrub. Rinse, then pat dry with a soft towel, and moisturise if your skin feels dry or itchy."
            ],
            example: "Tonight: lukewarm water, cleanser with fingertips, rinse, pat dry, moisturiser if your skin feels tight.",
            action: "Next wash, swap any scrubbing or washcloth for fingertips only.",
            link: .routine,
            sourceIDs: ["aad_face_washing"],
            check: LearnCheck(
                question: "What should you apply cleanser with?",
                options: ["A washcloth, to get skin really clean", "Your fingertips"],
                answerIndex: 1,
                explanation: "Fingertips. The AAD notes washcloths and sponges can irritate skin."
            )
        ),
        LearnLesson(
            id: "skin.sun", pillar: .skin, title: "Sun protection basics", minutes: 3, evidence: .safety,
            objective: "Know what to look for on a sunscreen label and how to use it properly.",
            explanation: [
                "The NHS says to choose SPF 30 or higher for UVB and at least 4-star UVA protection.",
                "Apply generously: a thin layer protects less. Reapply every 2 hours and straight after swimming, sweating or towel drying.",
                "Don't rely on sunscreen alone: in the UK the sun is strongest between 11am and 3pm from March to October, so use shade and clothing too."
            ],
            example: "Heading out for an afternoon? Apply about 30 minutes before, again just before you leave, then every 2 hours.",
            action: "Check your sunscreen label for SPF 30+ and 4 or 5 UVA stars.",
            sourceIDs: ["nhs_sun_safety"],
            check: LearnCheck(
                question: "How often should you reapply when you're out in the sun?",
                options: ["Every 2 hours, and after water or sweating", "Once in the morning is enough"],
                answerIndex: 0,
                explanation: "Every 2 hours, and straight after being in water, sweating or towel drying."
            )
        ),

        // Smile & oral care
        LearnLesson(
            id: "smile.brushing", pillar: .smile, title: "Brushing that actually works", minutes: 2,
            objective: "Brush the way NHS guidance recommends, including the step that keeps fluoride working.",
            explanation: [
                "Brush twice a day for about 2 minutes, with one of those last thing before bed.",
                "Adults should use toothpaste with at least 1,350ppm fluoride. It's printed on the tube.",
                "Spit out the excess but don't rinse with water: rinsing washes away the fluoride left on your teeth. Use fluoride mouthwash at a different time, like after lunch.",
                "Electric and manual brushes are equally good if you clean every surface."
            ],
            example: "Tonight: 2 minutes, every surface, spit, and skip the rinse.",
            action: "Check your toothpaste says at least 1,350ppm fluoride, then brush tonight without rinsing.",
            link: .glowPlan,
            sourceIDs: ["nhs_teeth_clean"],
            check: LearnCheck(
                question: "What should you do straight after brushing?",
                options: ["Rinse well with water", "Spit, but don't rinse"],
                answerIndex: 1,
                explanation: "Rinsing removes the concentrated fluoride that keeps protecting your teeth."
            ),
            offer: .glowPlanSmile
        ),
        LearnLesson(
            id: "smile.between", pillar: .smile, title: "Cleaning between your teeth", minutes: 2,
            objective: "Pick a way to clean between your teeth and know when to do it.",
            explanation: [
                "The NHS suggests flossing before you brush. It may reduce gum disease and tooth decay.",
                "Interdental or single-tufted brushes can be used instead, especially where there are gaps between teeth.",
                "Avoid wooden toothpicks: they can damage your gums."
            ],
            example: "Before your evening brush: floss or a small interdental brush between each pair of teeth.",
            action: "Clean between your teeth once tonight, before you brush.",
            link: .glowPlan,
            limits: "If your gums are often sore or bleed, ask your dentist which tool and size suit you.",
            sourceIDs: ["nhs_teeth_clean"],
            offer: .glowPlanSmile
        ),
        LearnLesson(
            id: "smile.checkups", pillar: .smile, title: "Why regular check-ups matter", minutes: 1,
            objective: "Know why check-ups are worth keeping, and what an app can't tell you.",
            explanation: [
                "The NHS advises regular dental check-ups and not putting them off: problems found early are easier to treat.",
                "Your dentist is the person to ask about gaps, bite, colour or anything that hurts."
            ],
            example: "Not sure when you last went? Most practices can tell you, and when they'd like to see you again.",
            action: "Find out when your next check-up is due, and book it if it is.",
            link: .glowPlan,
            limits: "AIscend can't judge teeth or gum health from a selfie.",
            sourceIDs: ["nhs_teeth_gums"],
            offer: .glowPlanSmile
        ),

        // Face, posture & photos
        LearnLesson(
            id: "face.mewing", pillar: .face, title: "Mewing: what the evidence says", minutes: 2, evidence: .safety,
            objective: "Understand what is and isn't known about mewing before you try it.",
            explanation: [
                "The American Association of Orthodontists says there's no current research showing mewing benefits the jawline or oral health.",
                "Face shape depends on genetics, bone growth and muscle development. Tongue position alone won't reshape the jaw or straighten teeth.",
                "Uneven tongue pressure could shift teeth, and may contribute to bite problems or jaw (TMJ) pain."
            ],
            example: "Pressing hard with your tongue for hours? That's the kind of DIY pressure the AAO warns about.",
            action: "If you're concerned about your jaw or bite, write down your questions for a dentist or orthodontist.",
            limits: "Jaw pain or clicking that doesn't settle is for a dentist or doctor to check.",
            sourceIDs: ["aao_mewing"],
            check: LearnCheck(
                question: "According to the AAO, what does research show about mewing reshaping the jaw?",
                options: ["There's no current research showing it does", "It works if you do it daily"],
                answerIndex: 0,
                explanation: "The AAO found no current research showing a benefit, and notes possible risks."
            )
        ),
        LearnLesson(
            id: "face.photos", pillar: .face, title: "Take fair progress photos", minutes: 2, evidence: .styleTip,
            objective: "Take photos you can compare honestly over time.",
            explanation: [
                "Close-up selfies distort your face. A study by Ward and colleagues compared photos taken at about 30 cm (12 inches) and 1.5 m (5 feet): the close-up distorts the nose.",
                "Changes in distance, light or angle can look like changes in your face. Keep them the same each time."
            ],
            example: "Same window, phone at eye level, timer or a friend at the same distance, neutral face.",
            action: "Take today's progress photo by a window, phone at eye level, at the same distance as last time.",
            link: .routine,
            sourceIDs: ["ward_photo_distortion"]
        ),

        // Grooming & style
        LearnLesson(
            id: "grooming.dye", pillar: .grooming, title: "Hair dye: patch test first", minutes: 2, evidence: .safety,
            objective: "Know how to patch test, and what to do if dye causes a reaction.",
            explanation: [
                "NHS 111 Wales says to always patch test before using a permanent or semi-permanent dye, even your usual brand.",
                "Dab a little behind your ear or on your inner elbow, let it dry, and follow the pack's timing. Don't use it if you react.",
                "PPD, common in darker dyes, causes most reactions. Black henna tattoos can raise the risk of a later reaction.",
                "A severe allergic reaction is an emergency: call 999 (or your local emergency number)."
            ],
            example: "Dyeing on Saturday? Check the pack now so the patch test happens as early as it says.",
            action: "Before your next dye, do a patch test using the timing on the pack.",
            sourceIDs: ["nhs_wales_dye"],
            check: LearnCheck(
                question: "Using your regular brand again. Do you still need a patch test?",
                options: ["Yes, every time", "No, only for new brands"],
                answerIndex: 0,
                explanation: "NHS 111 Wales says always, even if it's your regular brand."
            )
        ),
        LearnLesson(
            id: "grooming.barberBrief", pillar: .grooming, title: "Brief a barber for the cut you want", minutes: 3,
            access: .premium, evidence: .styleTip,
            objective: "Turn the cut you have in mind into a brief a barber can work from.",
            explanation: [
                "Find two reference photos of cuts on hair like yours: similar texture, thickness and hairline.",
                "Write three lines: what to keep, what to change, and how much daily styling you'll really do.",
                "At the appointment, ask how to style it day to day and when a trim is likely to be due. Review it a few days later, once it has settled."
            ],
            example: "\"Keep the length on top. Tidy the sides with a scissor fade. Two minutes of styling, no blow-dry.\"",
            action: "Save two reference photos of cuts on hair like yours.",
            link: .glowPlan,
            limits: "A brief, not a guarantee. Barbers adapt to your hair on the day."
        ),

        // Hair care: waiting for reviewed material.
        LearnLesson(
            id: "hair.guide", pillar: .hair, title: "Hair-care guide", minutes: 0, status: .future,
            objective: "Planned: washing, conditioning and scalp care basics.",
            explanation: [], example: "", action: ""
        )
    ]

    /// Lessons a user can see. Future lessons only show in Debug builds.
    static var visibleLessons: [LearnLesson] {
        #if DEBUG
        lessons
        #else
        lessons.filter { $0.status == .ready }
        #endif
    }

    static func lesson(_ id: String) -> LearnLesson? {
        lessons.first { $0.id == id }
    }

    /// Topics in the user's focus areas come first; catalogue order otherwise.
    static func pillars(focus: [AnalysisGoal]) -> [LearnPillar] {
        let focusSet = Set(focus)
        let visible = LearnPillar.allCases.filter { pillar in visibleLessons.contains { $0.pillar == pillar } }
        return visible.filter { !$0.focusAreas.isDisjoint(with: focusSet) } + visible.filter { $0.focusAreas.isDisjoint(with: focusSet) }
    }
}
