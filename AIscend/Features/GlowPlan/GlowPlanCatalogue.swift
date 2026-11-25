//
//  GlowPlanCatalogue.swift
//  AIscend
//
//  The only actions a plan can contain. Each template carries its eligibility
//  and exclusion rules, steps, honest outcome and limits, evidence class and
//  sources. The selector picks from here; nothing free-form gets in.
//
//  Deliberately absent: skincare (Skin Labs owns it), mewing or any jaw/tongue
//  training, facial exercises, fat-loss or calorie targets, debloating, tanning,
//  lightening, supplements and procedures.
//

import Foundation

// MARK: - Sources

struct GlowPlanSource: Hashable, Sendable {
    let id: String
    let title: String
    let url: String
}

/// Curated registry. Templates may only cite ids that exist here.
enum GlowPlanSources {
    static let all: [GlowPlanSource] = [
        GlowPlanSource(id: "nhs_teeth_clean", title: "NHS: How to keep your teeth clean", url: "https://www.nhs.uk/live-well/healthy-teeth-and-gums/how-to-keep-your-teeth-clean/"),
        GlowPlanSource(id: "nhs_teeth_gums", title: "NHS: Take care of your teeth and gums", url: "https://www.nhs.uk/live-well/healthy-teeth-and-gums/take-care-of-your-teeth-and-gums/"),
        GlowPlanSource(id: "nhs_sleep", title: "NHS Every Mind Matters: Sleep", url: "https://www.nhs.uk/every-mind-matters/mental-health-issues/sleep/"),
        GlowPlanSource(id: "nhs_activity", title: "NHS: Physical activity guidelines for adults", url: "https://www.nhs.uk/live-well/exercise/physical-activity-guidelines-for-adults-aged-19-to-64/"),
        GlowPlanSource(id: "nhs_wales_dye", title: "NHS 111 Wales: Hair dye reactions", url: "https://111.wales.nhs.uk/encyclopaedia/H/article/Hairdyereactions?locale=en"),
        GlowPlanSource(id: "fda_eye_cosmetics", title: "FDA: Eye cosmetic safety", url: "https://www.fda.gov/cosmetics/cosmetic-products/eye-cosmetic-safety"),
        GlowPlanSource(id: "fda_hair_dye", title: "FDA: Hair dye safety Q&A", url: "https://www.fda.gov/cosmetics/resources-consumers-cosmetics/cosmetics-safety-qa-hair-dyes"),
        GlowPlanSource(id: "fda_hair_dyes", title: "FDA: Hair dyes", url: "https://www.fda.gov/cosmetics/cosmetic-products/hair-dyes"),
        GlowPlanSource(id: "nhs_dental_checkups", title: "NHS: Dental check-ups", url: "https://www.nhs.uk/live-well/healthy-teeth-and-gums/dental-check-ups/"),
        GlowPlanSource(id: "nhs_whitening", title: "NHS: Teeth whitening", url: "https://www.nhs.uk/tests-and-treatments/teeth-whitening/"),
        GlowPlanSource(id: "nhs_gum_disease", title: "NHS: Gum disease", url: "https://www.nhs.uk/conditions/gum-disease/"),
        GlowPlanSource(id: "aao_mewing", title: "American Association of Orthodontists: Is mewing bad for you?", url: "https://aaoinfo.org/whats-trending/is-mewing-bad-for-you/"),
        GlowPlanSource(id: "nidcr_tmd", title: "NIDCR: TMD (jaw joint disorders)", url: "https://www.nidcr.nih.gov/health-info/tmd"),
        GlowPlanSource(id: "ward_photo_distortion", title: "Ward et al.: Nasal distortion in short-distance photographs", url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC5876805/")
    ]

    static func source(_ id: String) -> GlowPlanSource? {
        all.first { $0.id == id }
    }
}

// MARK: - Rules

/// Named eligibility/exclusion checks so each selection can say which rule let it in.
enum GlowPlanRuleID: String, Codable, CaseIterable, Hashable, Sendable {
    // Eligibility
    case adultConfirmed
    case hasAndWantsFacialHair
    case facialHairAllowed
    case reversibleCosmeticsOK
    case tintInterest
    case budgetAllowsPurchase
    case budgetAllowsAppointment
    case barberAccess
    case browProfessionalAccess
    case wearsGlassesOrPriority
    case movementOptIn
    case browColourObserved
    // Exclusions
    case dyeReaction
    case irritatedEyeArea
    case exerciseRestriction
    case recentProcedure
    case minor

    func passes(_ preferences: GlowPlanPreferences, assessment: GlowPlanScanAssessment?) -> Bool {
        switch self {
        case .adultConfirmed: preferences.isAdult
        case .hasAndWantsFacialHair:
            (preferences.facialHair == .light || preferences.facialHair == .full) && preferences.wantsFacialHair == true
        case .facialHairAllowed: preferences.facialHairAllowed
        case .reversibleCosmeticsOK: preferences.reversibleCosmeticsOK == true
        case .tintInterest: preferences.tintInterest == true
        case .budgetAllowsPurchase: preferences.budget == .low || preferences.budget == .moderate
        case .budgetAllowsAppointment: preferences.budget == .moderate
        case .barberAccess: preferences.hasBarberAccess == true
        case .browProfessionalAccess: preferences.hasBrowProfessionalAccess == true
        case .wearsGlassesOrPriority: preferences.wearsGlasses == true || preferences.priorities.contains(.glasses)
        case .movementOptIn: preferences.movementOptIn
        case .browColourObserved: assessment?.usable(GlowPlanFields.browColour) != nil
        case .dyeReaction: preferences.exclusions.contains(.dyeReaction)
        case .irritatedEyeArea: preferences.exclusions.contains(.irritatedEyeArea)
        case .exerciseRestriction: preferences.exclusions.contains(.exerciseRestriction)
        case .recentProcedure: preferences.exclusions.contains(.recentProcedure)
        case .minor: preferences.isMinor
        }
    }
}

// MARK: - Templates

struct GlowPlanDecisionOption: Hashable, Sendable {
    let decision: GlowPlanDecision
    let label: String
}

struct GlowPlanTemplate: Hashable, Sendable {
    let id: String
    let version: Int
    let kind: GlowPlanActionKind
    let category: GlowPlanCategory
    let slot: GlowPlanSlot
    let projectID: String?
    let title: String
    let steps: [String]
    let completionCriterion: String
    let outcome: String
    let limitations: String
    let evidence: GlowPlanEvidenceClass
    let sourceIDs: [String]
    let eligibility: [GlowPlanRuleID]
    let exclusions: [GlowPlanRuleID]
    let minutes: Int
    let cost: GlowPlanCost
    let materials: [String]
    let noPurchaseAlternative: String?
    let recurrence: GlowPlanRecurrence
    let prerequisites: [String]
    /// Minimum days between the last prerequisite and this step.
    let gapDays: Int
    let easierAlternativeID: String?
    let safety: String?
    let reviewCriteria: String
    let decisions: [GlowPlanDecisionOption]
    /// Appointments only appear on a date the user has confirmed.
    let needsConfirmedDate: Bool
    /// Fitness sessions are a separate time commitment from grooming.
    let countsAsGrooming: Bool

    init(
        _ id: String,
        kind: GlowPlanActionKind,
        category: GlowPlanCategory,
        slot: GlowPlanSlot,
        project: String? = nil,
        title: String,
        steps: [String],
        done: String,
        outcome: String,
        limits: String,
        evidence: GlowPlanEvidenceClass,
        sources: [String] = [],
        eligibility: [GlowPlanRuleID] = [],
        exclusions: [GlowPlanRuleID] = [],
        minutes: Int,
        cost: GlowPlanCost = .free,
        materials: [String] = [],
        noPurchase: String? = nil,
        recurrence: GlowPlanRecurrence = .once,
        prerequisites: [String] = [],
        gapDays: Int = 1,
        easierAlternative: String? = nil,
        safety: String? = nil,
        review: String,
        decisions: [GlowPlanDecisionOption] = [],
        needsConfirmedDate: Bool = false,
        countsAsGrooming: Bool = true,
        version: Int = 1
    ) {
        self.id = id
        self.version = version
        self.kind = kind
        self.category = category
        self.slot = slot
        self.projectID = project
        self.title = title
        self.steps = steps
        self.completionCriterion = done
        self.outcome = outcome
        self.limitations = limits
        self.evidence = evidence
        self.sourceIDs = sources
        self.eligibility = eligibility
        self.exclusions = exclusions
        self.minutes = minutes
        self.cost = cost
        self.materials = materials
        self.noPurchaseAlternative = noPurchase
        self.recurrence = recurrence
        self.prerequisites = prerequisites
        self.gapDays = gapDays
        self.easierAlternativeID = easierAlternative
        self.safety = safety
        self.reviewCriteria = review
        self.decisions = decisions
        self.needsConfirmedDate = needsConfirmedDate
        self.countsAsGrooming = countsAsGrooming
    }

    func isEligible(_ preferences: GlowPlanPreferences, assessment: GlowPlanScanAssessment?) -> Bool {
        eligibility.allSatisfy { $0.passes(preferences, assessment: assessment) }
            && !exclusions.contains { $0.passes(preferences, assessment: assessment) }
    }
}

/// Scan fields the planner reads. Anything else in the scan produces no task.
enum GlowPlanFields {
    static let faceShape = "front_profile.face.face_shape"
    static let faceLength = "front_profile.face.width_height"
    static let facialThirds = "front_profile.face.facial_thirds"
    static let browColour = "front_profile.eyes.eyebrows_colour"
    static let browSymmetry = "front_profile.eyes.eyebrow_symmetry"
    static let browType = "front_profile.eyes.eyebrow_type"
    static let jawVisibility = "front_profile.jaw_area.visibility"
    static let colourContrast = "colouring.contrast"
}

struct GlowPlanProject: Hashable, Sendable {
    let id: String
    let title: String
    let category: GlowPlanCategory
    /// Ranking tie-breakers: reversible, cheap, low-effort projects come first.
    let reversible: Bool
}

enum GlowPlanCatalogue {
    static let version = 2

    static let projects: [GlowPlanProject] = [
        GlowPlanProject(id: "hair", title: "Find a hairstyle that suits your goals", category: .hair, reversible: true),
        GlowPlanProject(id: "brows", title: "Try a brow look", category: .brows, reversible: true),
        GlowPlanProject(id: "browTint", title: "Brow tint with a professional", category: .brows, reversible: false),
        GlowPlanProject(id: "facialHair", title: "Set a facial-hair outline", category: .facialHair, reversible: true),
        GlowPlanProject(id: "smile", title: "Smile care check", category: .smile, reversible: true),
        GlowPlanProject(id: "wardrobe", title: "Get more from your wardrobe", category: .style, reversible: true),
        GlowPlanProject(id: "glasses", title: "Glasses fit and style", category: .glasses, reversible: true),
        GlowPlanProject(id: "posture", title: "Posture and presentation", category: .posture, reversible: true),
        GlowPlanProject(id: "movement", title: "Movement you opted into", category: .movement, reversible: true)
    ]

    static func project(_ id: String?) -> GlowPlanProject? {
        guard let id else { return nil }
        return projects.first { $0.id == id }
    }

    static func template(_ id: String) -> GlowPlanTemplate? {
        templatesByID[id]
    }

    static let templatesByID: [String: GlowPlanTemplate] = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0) })

    // MARK: Foundations and starter

    static let templates: [GlowPlanTemplate] = foundations + reviews + hair + brows + browTint + facialHair + smile + wardrobe + glasses + posture + movement

    static let foundations: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "oral.morning", kind: .dailyHabit, category: .foundations, slot: .morning,
            title: "Brush your teeth",
            steps: [
                "Brush every surface with fluoride toothpaste for about two minutes.",
                "Spit out the excess instead of rinsing, so the fluoride stays on your teeth.",
                "If your dentist has given you different instructions, follow theirs."
            ],
            done: "Teeth brushed for about two minutes.",
            outcome: "Supports healthy teeth and gums and fresher breath.",
            limits: "Brushing won't change tooth shape or colour, and AIscend can't judge dental health from a photo.",
            evidence: .establishedHealthGuidance, sources: ["nhs_teeth_clean"],
            minutes: 2, cost: .usesWhatYouHave, materials: ["Toothbrush", "Fluoride toothpaste"],
            recurrence: .daily, review: "Still doing it most mornings?"
        ),
        GlowPlanTemplate(
            "oral.evening", kind: .dailyHabit, category: .foundations, slot: .evening,
            title: "Brush and clean between your teeth",
            steps: [
                "Clean between your teeth with floss, or interdental brushes that fit snugly between your teeth. If in doubt, ask a dentist or hygienist which suits you.",
                "Brush with fluoride toothpaste for about two minutes.",
                "Spit, don't rinse."
            ],
            done: "Teeth brushed and the gaps cleaned.",
            outcome: "Regular flossing may reduce gum disease, tooth decay and bad breath by removing plaque along the gum line.",
            limits: "Doesn't whiten or straighten teeth.",
            evidence: .establishedHealthGuidance, sources: ["nhs_teeth_clean", "nhs_gum_disease"],
            minutes: 4, cost: .usesWhatYouHave, materials: ["Floss or interdental brushes"],
            noPurchase: "If you have no floss yet, brush thoroughly tonight and add it when you next shop.",
            recurrence: .daily, safety: "Gums that bleed when you brush or floss are a reason to see a dentist; the NHS lists it as a sign of gum disease.",
            review: "Is the gap-cleaning tool comfortable?"
        ),
        GlowPlanTemplate(
            "sleep.windDown", kind: .dailyHabit, category: .foundations, slot: .evening,
            title: "Start your wind-down (optional)",
            steps: [
                "About 30 minutes before your usual bedtime, dim screens and lights.",
                "Do something calm: read, stretch gently, or get tomorrow's things ready.",
                "Keep your wake time steady. Most adults need 7–9 hours, and your own needs may differ."
            ],
            done: "Wind-down started before bed.",
            outcome: "A steadier sleep routine supports how you feel day to day.",
            limits: "Sleep supports wellbeing; it isn't a way to remove particular facial features.",
            evidence: .establishedHealthGuidance, sources: ["nhs_sleep"],
            minutes: 5, recurrence: .daily, review: "Is the cue time right for your bedtime?"
        ),
        GlowPlanTemplate(
            "starter.tidy", kind: .dailyHabit, category: .foundations, slot: .morning,
            title: "Tidy your hair and grooming",
            steps: [
                "Comb, brush or shape your hair the way you usually wear it.",
                "Do your usual shave or facial-hair tidy if you have one. Skip anything that doesn't apply.",
                "Check in a mirror in ordinary light, and you're done."
            ],
            done: "Hair and usual grooming tidied.",
            outcome: "A quick, consistent start to the day.",
            limits: "A general starting point, not based on facial analysis.",
            evidence: .styleExperiment,
            minutes: 3, cost: .usesWhatYouHave, recurrence: .daily, review: "Still useful, or already automatic?"
        ),
        GlowPlanTemplate(
            "starter.weekly", kind: .weeklyMaintenance, category: .foundations, slot: .daytime,
            title: "Prep an outfit and check your grooming kit",
            steps: [
                "Pick an outfit for an upcoming day and check it's clean and ready.",
                "Check you have toothpaste, floss and any grooming tools you use. Note anything running low.",
                "Rinse combs or brushes if they need it."
            ],
            done: "Outfit chosen and supplies checked.",
            outcome: "Fewer last-minute scrambles.",
            limits: "General upkeep; not based on your scan.",
            evidence: .styleExperiment,
            minutes: 10, recurrence: .weekly([1]), review: "Is this the right day of the week?"
        ),
        GlowPlanTemplate(
            "starter.monthly", kind: .monthlyReview, category: .review, slot: .daytime,
            title: "Review your upkeep",
            steps: [
                "Is a trim, a dental check-up or a clothing repair due? Only note what actually is.",
                "Write down when you'll do it.",
                "Remove any habits that aren't helping."
            ],
            done: "Anything due is noted.",
            outcome: "Keeps maintenance from piling up.",
            limits: "A review, not a list of things you must buy or book.",
            evidence: .styleExperiment,
            minutes: 5, recurrence: .monthly(day: 1), review: "Did anything come up?",
            decisions: [GlowPlanDecisionOption(decision: .needed, label: "Something is due"), GlowPlanDecisionOption(decision: .notNeeded, label: "Nothing due")]
        )
    ]

    static let reviews: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "review.setup", kind: .oneOff, category: .review, slot: .daytime,
            title: "Confirm your goals and top projects",
            steps: [
                "Answer the short questions: what you want, time and budget.",
                "Check which scan readings were usable.",
                "Look over the projects chosen for you and remove any you don't want."
            ],
            done: "Priorities saved; any uncertain readings left out.",
            outcome: "The plan only contains things you actually want.",
            limits: "Your answers stay editable at any time.",
            evidence: .styleExperiment, minutes: 4, review: "Do the priorities still fit?"
        ),
        GlowPlanTemplate(
            "review.weekly", kind: .weeklyMaintenance, category: .review, slot: .daytime,
            title: "Weekly review",
            steps: [
                "Look back at the week. Keep the tasks that helped and remove ones that didn't.",
                "Clean the grooming tools you used (comb, brush, trimmer guard).",
                "Optional: trim nails, check shoes, note any clothes that need a repair.",
                "Pick next week's capacity: standard or low-time."
            ],
            done: "Next week still looks achievable.",
            outcome: "Keeps the plan realistic instead of growing.",
            limits: "No catch-up: missed habits don't pile onto next week.",
            evidence: .styleExperiment, minutes: 10, recurrence: .weekly([1]),
            review: "Is the plan the right size?"
        ),
        GlowPlanTemplate(
            "review.monthly", kind: .monthlyReview, category: .review, slot: .daytime,
            title: "Monthly check-in",
            steps: [
                "Hair, brows and facial hair: is any maintenance actually due?",
                "Clothes fit and budget: anything worth changing?",
                "How satisfied are you? Drop anything that isn't worth it."
            ],
            done: "Due maintenance noted; unhelpful tasks removed.",
            outcome: "Maintenance happens when it's due, not on autopilot.",
            limits: "A review, not a monthly treatment bundle. Book only what's due.",
            evidence: .styleExperiment, minutes: 10, recurrence: .monthly(day: 1),
            review: "Anything due this month?",
            decisions: [GlowPlanDecisionOption(decision: .needed, label: "Something is due"), GlowPlanDecisionOption(decision: .notNeeded, label: "Nothing due")]
        ),
        GlowPlanTemplate(
            "review.reflection", kind: .oneOff, category: .review, slot: .daytime,
            title: "Day 30 progress review",
            steps: [
                "Use the guided re-scan if it is due, then compare only like-for-like photos.",
                "Note which actions were practical and worth keeping. Remove anything that was not.",
                "A progress photo is optional: face a window, keep the phone at eye level and use the same distance as before."
            ],
            done: "Day 30 review completed and the next 30 days kept realistic.",
            outcome: "A consistent halfway check without turning one score into proof.",
            limits: "Photos are optional. Lighting, angle and close-up lens distortion can change a comparison.",
            evidence: .styleExperiment, sources: ["ward_photo_distortion"], minutes: 5,
            review: "Which actions are worth carrying to day 60?"
        ),
        GlowPlanTemplate(
            "review.programme", kind: .oneOff, category: .review, slot: .daytime,
            title: "Complete your 60-day plan",
            steps: [
                "Keep the habits that worked; remove ones that didn't.",
                "Use the day 60 re-scan and like-for-like photos as context, not a guarantee that one action caused a change.",
                "Choose whether to finish here or explicitly start a new plan with updated goals, time and budget."
            ],
            done: "The 60-day plan is reviewed and closed.",
            outcome: "The useful parts can carry forward only if you choose another plan.",
            limits: "Nothing restarts automatically; one-off projects are not repeated without a new decision.",
            evidence: .styleExperiment, minutes: 10, review: "Finish here or start another plan?"
        )
    ]

    // MARK: A. Hair and face framing

    static let hair: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "hair.references", kind: .oneOff, category: .hair, slot: .daytime, project: "hair",
            title: "Pick two reference hairstyles",
            steps: [
                "Find two photos of styles worn on hair like yours: same texture, and a length you have or can reach.",
                "Choose ones that need the amount of daily styling you said you're happy with.",
                "For each, note what it changes about your outline: height on top, fullness at the sides, or a fringe."
            ],
            done: "Two references saved, with the upkeep each needs.",
            outcome: "A clear target before you spend anything.",
            limits: "Face-shape advice is a styling starting point, not a scientific rule for your face.",
            evidence: .styleExperiment, minutes: 15, review: "Do both references fit your texture and upkeep?"
        ),
        GlowPlanTemplate(
            "hair.silhouetteTrial", kind: .oneOff, category: .hair, slot: .morning, project: "hair",
            title: "Test a new parting or styling direction",
            steps: [
                "Use the products and tools you already have.",
                "Change one thing: your parting, lift on top, or flatter or fuller sides.",
                "Look in ordinary indoor light from a normal distance, not a close-up selfie.",
                "Decide: keep, adjust or dislike."
            ],
            done: "Keep, adjust or dislike recorded.",
            outcome: "Shows quickly whether a different outline suits you before you change your cut.",
            limits: "A reversible experiment. It changes how your hair frames your face, not your face itself.",
            evidence: .styleExperiment, minutes: 10, cost: .usesWhatYouHave, prerequisites: [],
            review: "Did the change feel like you?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Keep"),
                GlowPlanDecisionOption(decision: .adjust, label: "Adjust"),
                GlowPlanDecisionOption(decision: .dislike, label: "Dislike")
            ]
        ),
        GlowPlanTemplate(
            "hair.barberBrief", kind: .oneOff, category: .hair, slot: .daytime, project: "hair",
            title: "Write your barber brief",
            steps: [
                "Put your two references side by side.",
                "Write three lines: what to keep, what to change, and how much daily styling you'll do.",
                "Add your hair texture and any protective-style needs."
            ],
            done: "Brief saved with the maintenance level you want.",
            outcome: "The barber knows what you want and what you'll actually maintain.",
            limits: "A brief, not a guarantee. Barbers adapt to your hair on the day.",
            evidence: .styleExperiment, minutes: 10, prerequisites: ["hair.references"],
            review: "Is the upkeep realistic?"
        ),
        GlowPlanTemplate(
            "hair.book", kind: .oneOff, category: .hair, slot: .daytime, project: "hair",
            title: "Book a haircut",
            steps: [
                "Pick a realistic slot with a barber or stylist who works with your hair texture.",
                "Book it, then enter the real date here. If you can't book yet, mark it pending."
            ],
            done: "A booking confirmed with its date, or marked pending.",
            outcome: "Turns the brief into an actual appointment.",
            limits: "AIscend never assumes a booking you haven't confirmed.",
            evidence: .styleExperiment, eligibility: [.barberAccess], minutes: 5, cost: .appointmentFee,
            noPurchase: "Skip the appointment: keep testing partings and styling with your current cut.",
            prerequisites: ["hair.barberBrief"],
            review: "Booked or pending?",
            decisions: [
                GlowPlanDecisionOption(decision: .booked, label: "I booked it"),
                GlowPlanDecisionOption(decision: .pending, label: "Not booked yet")
            ]
        ),
        GlowPlanTemplate(
            "hair.cut", kind: .appointment, category: .hair, slot: .appointment, project: "hair",
            title: "Haircut appointment",
            steps: [
                "Bring your brief and references.",
                "Ask how to style it day to day, and when a trim is likely to be due.",
                "Mark it attended once you've been."
            ],
            done: "Attendance logged.",
            outcome: "A cut chosen for your goals and upkeep.",
            limits: "Only shown on the date you confirmed.",
            evidence: .styleExperiment, minutes: 45, cost: .appointmentFee,
            prerequisites: ["hair.book"], gapDays: 0, review: "Attended?",
            decisions: [GlowPlanDecisionOption(decision: .done, label: "Attended")],
            needsConfirmedDate: true
        ),
        GlowPlanTemplate(
            "hair.cutReview", kind: .oneOff, category: .hair, slot: .daytime, project: "hair",
            title: "Review your new cut after a few days",
            steps: [
                "After a few days of normal wear, ask: is it easy to style, and do you like it?",
                "Note what to keep or change next time, and the barber's styling advice."
            ],
            done: "Keep or adjust-next-time noted.",
            outcome: "Your next cut builds on what worked.",
            limits: "Hair settles over a week or two; first-day impressions can change.",
            evidence: .styleExperiment, minutes: 5, prerequisites: ["hair.cut"], gapDays: 3,
            review: "How manageable is it?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Keep it"),
                GlowPlanDecisionOption(decision: .adjust, label: "Adjust next time"),
                GlowPlanDecisionOption(decision: .dislike, label: "Not for me")
            ]
        ),
        GlowPlanTemplate(
            "hair.trimCheck", kind: .weeklyMaintenance, category: .hair, slot: .daytime, project: "hair",
            title: "Check whether a trim is due",
            steps: [
                "Look at the shape in a mirror: has it grown out of the style you chose?",
                "If it has, book a trim. If not, check again later. There's no fixed haircut schedule."
            ],
            done: "Trim needed, not needed, or later recorded.",
            outcome: "Trims happen when the cut needs them.",
            limits: "The interval is a starting point; you and your barber set the real one.",
            evidence: .styleExperiment, minutes: 2,
            recurrence: .everyDays(28, from: .appointment, action: "hair.cut"),
            prerequisites: ["hair.cut"], gapDays: 0, review: "Is the interval right?",
            decisions: [
                GlowPlanDecisionOption(decision: .needed, label: "Trim needed"),
                GlowPlanDecisionOption(decision: .notNeeded, label: "Not yet"),
                GlowPlanDecisionOption(decision: .later, label: "Later")
            ]
        ),
        GlowPlanTemplate(
            "hair.dailyStyle", kind: .dailyHabit, category: .hair, slot: .morning, project: "hair",
            title: "Style your hair your chosen way",
            steps: [
                "Comb or shape your hair in the direction you chose.",
                "Use a small amount of product only if you already use one.",
                "Check in ordinary light."
            ],
            done: "Hair styled the chosen way.",
            outcome: "Makes the outline you prefer repeatable.",
            limits: "Styling changes framing, not face shape.",
            evidence: .styleExperiment, minutes: 4, cost: .usesWhatYouHave,
            recurrence: .daily, review: "Is it quick enough to keep doing?"
        )
    ]

    // MARK: B. Brows and eye framing

    static let brows: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "brows.lightCheck", kind: .oneOff, category: .brows, slot: .daytime, project: "brows",
            title: "Check your brows in daylight",
            steps: [
                "Face a window in daylight, no filter.",
                "Compare with your scan photo. Indoor light can make brows look lighter or darker than they are.",
                "Decide whether you still want more definition."
            ],
            done: "Decided whether more definition is wanted.",
            outcome: "Makes sure you're responding to your brows, not the scan's lighting.",
            limits: "The scan reads colour from one photo; daylight is the better check.",
            evidence: .styleExperiment, eligibility: [.browColourObserved], minutes: 3,
            review: "Did daylight change your view?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Still want more definition"),
                GlowPlanDecisionOption(decision: .notNeeded, label: "Happy as they are")
            ]
        ),
        GlowPlanTemplate(
            "brows.brush", kind: .dailyHabit, category: .brows, slot: .morning, project: "brows",
            title: "Brush your brows into shape",
            steps: [
                "Brush brows up, then along their natural line, with a spoolie or a clean, dry toothbrush.",
                "Optional: set them with clear brow gel if you have some.",
                "Keep the natural fullness. No plucking needed."
            ],
            done: "Brows brushed into shape.",
            outcome: "Neater, more defined brows in under a minute.",
            limits: "Brushing shapes what's there; it doesn't grow or darken hair.",
            evidence: .styleExperiment, minutes: 1, cost: .usesWhatYouHave,
            recurrence: .daily, review: "Is the shape holding?"
        ),
        GlowPlanTemplate(
            "brows.tempTrial", kind: .oneOff, category: .brows, slot: .morning, project: "brows",
            title: "Try a removable brow product",
            steps: [
                "Pick a brow pencil, powder or tinted gel that matches your brow hair or is slightly lighter. Subtle beats dark.",
                "Follow the product's label. Keep it on the brow hairs, away from your eyes.",
                "Look in normal daylight, not through a close-up camera.",
                "Remove it at the end of the day and decide: keep, adjust the shade, or skip."
            ],
            done: "Trial done; keep, adjust or skip chosen.",
            outcome: "Shows whether stronger brows suit your taste. Some people love the contrast; others don't.",
            limits: "Washes off. Doesn't change your natural brows.",
            evidence: .styleExperiment, sources: ["fda_eye_cosmetics"],
            eligibility: [.reversibleCosmeticsOK, .budgetAllowsPurchase], exclusions: [.irritatedEyeArea, .recentProcedure],
            minutes: 10, cost: .lowCost, materials: ["Brow pencil, powder or tinted gel"],
            noPurchase: "Skip the product: brush brows with clear gel or a little water and judge the shape alone.",
            easierAlternative: "brows.brush",
            safety: "Stop if your skin or eyes sting or itch. Never use scalp hair dye, black henna or home-mixed products near your eyes.",
            review: "Did you like the stronger look?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Keep"),
                GlowPlanDecisionOption(decision: .adjust, label: "Adjust shade"),
                GlowPlanDecisionOption(decision: .dislike, label: "Skip it")
            ]
        ),
        GlowPlanTemplate(
            "brows.trialDecision", kind: .oneOff, category: .brows, slot: .daytime, project: "brows",
            title: "Decide on the temporary brow look",
            steps: [
                "Think back over the days you wore it. Did it feel like you?",
                "Choose: keep using it temporarily, ask a professional about a longer-lasting option, or stop."
            ],
            done: "Keep temporary, ask a professional, or stop chosen.",
            outcome: "Only a look you've tried and liked goes any further.",
            limits: "Asking a professional is optional and only appears if you said you're interested in tinting.",
            evidence: .styleExperiment, minutes: 3, prerequisites: ["brows.tempTrial"], gapDays: 5,
            review: "Which way are you leaning?",
            decisions: [
                GlowPlanDecisionOption(decision: .keepTemporary, label: "Keep it temporary"),
                GlowPlanDecisionOption(decision: .seekConsultation, label: "Ask a professional"),
                GlowPlanDecisionOption(decision: .stop, label: "Stop")
            ]
        )
    ]

    static let browTint: [GlowPlanTemplate] = {
        let tintRules: [GlowPlanRuleID] = [.adultConfirmed, .tintInterest, .browProfessionalAccess, .budgetAllowsAppointment]
        let tintExclusions: [GlowPlanRuleID] = [.dyeReaction, .irritatedEyeArea, .recentProcedure, .minor]
        return [
            GlowPlanTemplate(
                "brows.tintConsult", kind: .appointment, category: .brows, slot: .appointment, project: "browTint",
                title: "Brow tint consultation",
                steps: [
                    "Book a consultation with a qualified brow professional, then enter the real date here.",
                    "Ask whether tinting suits you, which product they use, and what allergy testing it needs.",
                    "Mark it attended and note their advice."
                ],
                done: "Suitability and next steps recorded.",
                outcome: "A professional decides whether tinting is suitable for you.",
                limits: "Requirements differ by product and country; follow your professional's advice.",
                evidence: .limitedEvidence, sources: ["fda_hair_dye", "fda_hair_dyes", "nhs_wales_dye"],
                eligibility: tintRules, exclusions: tintExclusions, minutes: 20, cost: .appointmentFee,
                prerequisites: ["brows.trialDecision"], gapDays: 0,
                safety: "Don't tint at home with scalp hair dye, black henna or mixed chemicals.",
                review: "What did they advise?",
                decisions: [GlowPlanDecisionOption(decision: .done, label: "Attended")],
                needsConfirmedDate: true
            ),
            GlowPlanTemplate(
                "brows.tintTest", kind: .oneOff, category: .brows, slot: .daytime, project: "browTint",
                title: "Record your allergy test result",
                steps: [
                    "Have any allergy test the professional or the product's maker requires, at the interval they specify.",
                    "Record the result honestly. A clear test lowers risk but doesn't guarantee safety."
                ],
                done: "Test result recorded by you.",
                outcome: "The appointment only unlocks after you record a clear result.",
                limits: "Time passing never counts as a pass.",
                evidence: .limitedEvidence, sources: ["nhs_wales_dye", "fda_hair_dye", "fda_hair_dyes"],
                eligibility: tintRules, exclusions: tintExclusions, minutes: 5,
                prerequisites: ["brows.tintConsult"], gapDays: 0,
                safety: "Itching, redness or swelling means no tint. Get medical advice for a severe reaction.",
                review: "Cleared or not?",
                decisions: [
                    GlowPlanDecisionOption(decision: .passed, label: "Cleared by the professional"),
                    GlowPlanDecisionOption(decision: .reaction, label: "I had a reaction")
                ]
            ),
            GlowPlanTemplate(
                "brows.tintAppointment", kind: .appointment, category: .brows, slot: .appointment, project: "browTint",
                title: "Brow tint appointment",
                steps: [
                    "Attend only after the professional has cleared you.",
                    "Afterwards, note any irritation and tell the professional straight away."
                ],
                done: "Attendance and any reaction recorded.",
                outcome: "Longer-lasting brow definition, if it suits you.",
                limits: "Colour fades; repeats follow the professional's or product's guidance, not a fixed timer.",
                evidence: .limitedEvidence, sources: ["fda_eye_cosmetics"],
                eligibility: tintRules, exclusions: tintExclusions, minutes: 30, cost: .appointmentFee,
                prerequisites: ["brows.tintConsult", "brows.tintTest"], gapDays: 0,
                safety: "Stop and seek advice if your eyes or skin react.",
                review: "Attended?",
                decisions: [GlowPlanDecisionOption(decision: .done, label: "Attended")],
                needsConfirmedDate: true
            ),
            GlowPlanTemplate(
                "brows.tintReview", kind: .oneOff, category: .brows, slot: .daytime, project: "browTint",
                title: "Review your tint",
                steps: [
                    "Check the colour in daylight after a few days.",
                    "Note any irritation and whether you'd repeat it.",
                    "When to repeat depends on the professional's advice and how your brows look."
                ],
                done: "Outcome reviewed.",
                outcome: "You decide from experience whether to keep it.",
                limits: "AIscend won't shorten the interval your professional gave you.",
                evidence: .limitedEvidence, eligibility: tintRules, exclusions: tintExclusions, minutes: 3,
                prerequisites: ["brows.tintAppointment"], gapDays: 3, review: "Keep it?",
                decisions: [
                    GlowPlanDecisionOption(decision: .keep, label: "Keep"),
                    GlowPlanDecisionOption(decision: .adjust, label: "Adjust next time"),
                    GlowPlanDecisionOption(decision: .dislike, label: "Not again")
                ]
            )
        ]
    }()

    // MARK: C. Facial hair

    static let facialHair: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "facialHair.compare", kind: .oneOff, category: .facialHair, slot: .morning, project: "facialHair",
            title: "Choose a facial-hair style to try",
            steps: [
                "Choose between clean-shaven, your current style, or a stubble or beard length your growth supports.",
                "If unsure, start longer. You can always go shorter.",
                "Pick one to live with for two weeks."
            ],
            done: "A style chosen to try.",
            outcome: "A reversible comparison instead of a guess.",
            limits: "Sparse growth isn't a defect; clean-shaven is a valid choice.",
            evidence: .styleExperiment, eligibility: [.hasAndWantsFacialHair, .facialHairAllowed],
            minutes: 10, cost: .usesWhatYouHave, review: "Happy with the choice?",
            decisions: [GlowPlanDecisionOption(decision: .done, label: "Style chosen")]
        ),
        GlowPlanTemplate(
            "facialHair.firstShape", kind: .oneOff, category: .facialHair, slot: .morning, project: "facialHair",
            title: "Shape your chosen facial-hair style",
            steps: [
                "Start with a longer guard than you think you need, and shorten gradually.",
                "Set a neckline about one to two finger-widths above your Adam's apple and a clean cheek line, following your trimmer's instructions.",
                "Skip any irritated or broken skin.",
                "Aim for even, natural lines. Don't chase perfect symmetry."
            ],
            done: "Outline set for your chosen style.",
            outcome: "A clean outline makes the lower face read more defined.",
            limits: "Facial hair changes your visible outline, not your jawbone.",
            evidence: .styleExperiment, eligibility: [.hasAndWantsFacialHair, .facialHairAllowed],
            minutes: 15, cost: .usesWhatYouHave, materials: ["Trimmer or razor"],
            noPurchase: "No trimmer? Ask a barber to set the outline once so you can keep it with a razor.",
            prerequisites: ["facialHair.compare"], gapDays: 2,
            safety: "Stop if your skin is broken or inflamed; let it settle first.",
            review: "Can you reproduce it?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Keep this style"),
                GlowPlanDecisionOption(decision: .adjust, label: "Adjust it"),
                GlowPlanDecisionOption(decision: .dislike, label: "Go back")
            ]
        ),
        GlowPlanTemplate(
            "facialHair.maintain", kind: .weeklyMaintenance, category: .facialHair, slot: .morning, project: "facialHair",
            title: "Maintain your facial-hair style",
            steps: [
                "Trim back to your chosen length and re-edge the neckline and cheek line.",
                "Only do it when it's grown out of shape."
            ],
            done: "Maintenance done, or deferred because it wasn't due.",
            outcome: "Keeps the outline you chose.",
            limits: "Interval follows your growth; adjust it after a couple of rounds.",
            evidence: .styleExperiment, eligibility: [.hasAndWantsFacialHair, .facialHairAllowed],
            minutes: 8, cost: .usesWhatYouHave,
            recurrence: .everyDays(7, from: .completion),
            prerequisites: ["facialHair.firstShape"], gapDays: 0, review: "Is the interval right?"
        )
    ]

    // MARK: D. Smile

    static let smile: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "smile.checkup", kind: .oneOff, category: .smile, slot: .daytime, project: "smile",
            title: "Check when your dental check-up is due",
            steps: [
                "Find out when your dentist last asked to see you again, or call and ask.",
                "Book if it's due. The NHS says your dentist suggests the interval from your oral health. For adults it can be anywhere from 3 months to 2 years.",
                "If you'd like whiter teeth, ask about suitable options at that visit. The NHS says whitening chemicals should only be used or sold by dental professionals, and salon, pharmacy or online kits may harm teeth and gums."
            ],
            done: "Due date checked; booked if needed.",
            outcome: "Professional care at the interval that's right for you.",
            limits: "AIscend can't assess teeth, gums or bite from a selfie.",
            evidence: .establishedHealthGuidance, sources: ["nhs_dental_checkups", "nhs_whitening"], minutes: 5,
            safety: "If you have problems with your teeth between check-ups, contact your dental surgery rather than waiting.",
            review: "Due or not?",
            decisions: [
                GlowPlanDecisionOption(decision: .needed, label: "Due, booking it"),
                GlowPlanDecisionOption(decision: .notNeeded, label: "Not due yet")
            ]
        )
    ]

    // MARK: G. Clothes and colour

    static let wardrobe: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "style.outfitCompare", kind: .oneOff, category: .style, slot: .daytime, project: "wardrobe",
            title: "Compare two outfits you already own",
            steps: [
                "Put on two outfits from your wardrobe.",
                "Check the fit at the shoulders, sleeve length, waist and hem.",
                "Keep the one that fits and feels best. Note any piece worth altering before buying anything."
            ],
            done: "One comfortable outfit saved.",
            outcome: "Better fit from what you already have.",
            limits: "Clothes change your overall outline; they don't change facial features.",
            evidence: .styleExperiment, minutes: 15, review: "Anything worth altering?",
            decisions: [GlowPlanDecisionOption(decision: .done, label: "Outfit saved")]
        ),
        GlowPlanTemplate(
            "style.structuredLayer", kind: .oneOff, category: .style, slot: .daytime, project: "wardrobe",
            title: "Try a structured layer or a different neckline",
            steps: [
                "From your wardrobe, try a jacket, overshirt or collar with more structure, or a different neckline.",
                "Compare it with what you usually wear, in ordinary light.",
                "Record keep, adjust or dislike."
            ],
            done: "Preference recorded.",
            outcome: "Tests whether a more structured outline suits your style.",
            limits: "An optional experiment; it doesn't change your face.",
            evidence: .styleExperiment, minutes: 10, prerequisites: ["style.outfitCompare"], gapDays: 3,
            review: "Keep the structured look?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Keep"),
                GlowPlanDecisionOption(decision: .adjust, label: "Adjust"),
                GlowPlanDecisionOption(decision: .dislike, label: "Dislike")
            ]
        ),
        GlowPlanTemplate(
            "style.colourCompare", kind: .oneOff, category: .style, slot: .daytime, project: "wardrobe",
            title: "Compare colours near your face",
            steps: [
                "Stand by a window in neutral daylight.",
                "Hold two or three tops you own near your face, one at a time.",
                "Notice which you prefer. Trust what you see over any colour-season label."
            ],
            done: "Preferred colours noted.",
            outcome: "Helps you choose what to wear more often.",
            limits: "Phone and scan lighting shift colour, so AIscend doesn't assign an undertone or season. No skin colour needs correcting.",
            evidence: .styleExperiment, minutes: 10, prerequisites: ["style.outfitCompare"], gapDays: 2,
            review: "Which colours did you prefer?",
            decisions: [GlowPlanDecisionOption(decision: .done, label: "Noted")]
        ),
        GlowPlanTemplate(
            "style.outfitPrep", kind: .weeklyMaintenance, category: .style, slot: .daytime, project: "wardrobe",
            title: "Prep outfits for the week",
            steps: [
                "Plan two outfits for upcoming commitments.",
                "Check shoes and anything that needs a wash, press or repair.",
                "Optional: plan one fit experiment."
            ],
            done: "Outfits planned.",
            outcome: "Less daily decision-making; clothes kept in shape.",
            limits: "Uses what you own; buying is never required.",
            evidence: .styleExperiment, minutes: 10, recurrence: .weekly([1]),
            review: "Still useful weekly?"
        )
    ]

    // MARK: Glasses

    static let glasses: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "glasses.fitCheck", kind: .oneOff, category: .glasses, slot: .daytime, project: "glasses",
            title: "Confirm your prescription and fit needs",
            steps: [
                "Check the date on your prescription. If an eye test is due, book that first.",
                "Note any fit problems: slipping, pressure points, lens height."
            ],
            done: "Prescription and fit needs noted.",
            outcome: "Any new frames start from what your eyes need.",
            limits: "Frame advice is about style and comfort, not vision care.",
            evidence: .styleExperiment, eligibility: [.wearsGlassesOrPriority], minutes: 5,
            review: "Eye test due?"
        ),
        GlowPlanTemplate(
            "glasses.shortlist", kind: .oneOff, category: .glasses, slot: .daytime, project: "glasses",
            title: "Shortlist a few frames",
            steps: [
                "Pick about three frames that suit your prescription and budget.",
                "Treat frame shape as a style choice you like, not a correction for your face."
            ],
            done: "Shortlist saved.",
            outcome: "A focused comparison instead of endless browsing.",
            limits: "No frame shape is objectively right for a face ratio.",
            evidence: .styleExperiment, eligibility: [.wearsGlassesOrPriority], minutes: 15,
            prerequisites: ["glasses.fitCheck"], review: "Three you'd actually wear?"
        ),
        GlowPlanTemplate(
            "glasses.tryOn", kind: .oneOff, category: .glasses, slot: .daytime, project: "glasses",
            title: "Try frames on",
            steps: [
                "Try them in a shop or with a virtual try-on.",
                "Judge comfort first, then how they look to you."
            ],
            done: "Comfort and preference recorded.",
            outcome: "You find out what's comfortable before spending.",
            limits: "Trying on is free; buying is never required.",
            evidence: .styleExperiment, eligibility: [.wearsGlassesOrPriority], minutes: 20,
            prerequisites: ["glasses.shortlist"], gapDays: 2, review: "Comfortable?"
        ),
        GlowPlanTemplate(
            "glasses.decide", kind: .oneOff, category: .glasses, slot: .daytime, project: "glasses",
            title: "Decide on frames",
            steps: ["Choose new frames, keep your current pair, or decide later. No purchase is required."],
            done: "Choice recorded.",
            outcome: "A decision, not a forced purchase.",
            limits: "Keeping your current pair is a fine outcome.",
            evidence: .styleExperiment, eligibility: [.wearsGlassesOrPriority], minutes: 5,
            prerequisites: ["glasses.tryOn"], review: "What did you choose?",
            decisions: [
                GlowPlanDecisionOption(decision: .keep, label: "Keep my current pair"),
                GlowPlanDecisionOption(decision: .done, label: "Chose new frames"),
                GlowPlanDecisionOption(decision: .later, label: "Decide later")
            ]
        )
    ]

    // MARK: E. Posture

    static let posture: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "posture.workspace", kind: .oneOff, category: .posture, slot: .daytime, project: "posture",
            title: "Adjust your workspace and set a movement cue",
            steps: [
                "Raise your screen so the top is roughly at eye level, and make sure your chair supports your back.",
                "Set one cue to stand and move for a couple of minutes every hour or so.",
                "Stop anything that causes pain."
            ],
            done: "Practical adjustment made.",
            outcome: "More comfortable sitting and fewer stiff hours.",
            limits: "Won't change facial bones or facial asymmetry. AIscend can't judge posture from a face scan.",
            evidence: .establishedHealthGuidance, sources: ["nhs_activity"], minutes: 10,
            safety: "Persistent neck, back or jaw pain needs a professional's advice.",
            review: "Is the cue helping?"
        ),
        GlowPlanTemplate(
            "posture.event", kind: .oneOff, category: .posture, slot: .daytime, project: "posture",
            title: "Practise a relaxed standing position",
            steps: [
                "Stand with your weight even on both feet, shoulders relaxed down, chin level.",
                "Breathe slowly for a minute.",
                "Use it before photos or events. Comfort comes first."
            ],
            done: "Practised once.",
            outcome: "Feeling settled and comfortable in photos and at events.",
            limits: "A presentation habit, not a posture treatment.",
            evidence: .styleExperiment, minutes: 5, prerequisites: ["posture.workspace"], gapDays: 3,
            review: "Did it feel natural?"
        )
    ]

    // MARK: F. Movement

    static let movement: [GlowPlanTemplate] = [
        GlowPlanTemplate(
            "move.session", kind: .weeklyMaintenance, category: .movement, slot: .daytime, project: "movement",
            title: "Activity session",
            steps: [
                "Do the activity you chose, for example a strength session working the major muscle groups.",
                "General adult guidance includes strength activity on at least two days a week plus regular aerobic activity. Adapt it to your ability.",
                "Stop if anything hurts, and ask a professional about pain that persists."
            ],
            done: "Session done at the level that suits you.",
            outcome: "Supports fitness, strength and wellbeing.",
            limits: "Exercise isn't a treatment for a scan score and won't reshape facial bones.",
            evidence: .establishedHealthGuidance, sources: ["nhs_activity"],
            eligibility: [.movementOptIn], exclusions: [.exerciseRestriction],
            minutes: 30, recurrence: .weekly([3, 6]), review: "Are these days still realistic?",
            countsAsGrooming: false
        )
    ]

    // MARK: I. Mewing

    /// Shown when someone looks for mewing. Never becomes a task.
    static let mewingQuestion = "Does mewing reshape the jaw?"
    static let mewingAnswer = """
    There's no established evidence that mewing reliably reshapes the jaw or face, and pressing hard with your tongue for long periods can cause discomfort or other problems. AIscend doesn't schedule mewing, jaw trainers, hard-gum chewing, tongue-pressure sets or mouth taping. If you notice jaw pain, clenching, bite changes or breathing concerns, see a dentist or doctor — they can assess the cause.
    """
    static let mewingSourceIDs = ["aao_mewing", "nidcr_tmd"]

    /// Terms no template may contain. Checked by the validator and tests.
    static let forbiddenTerms = [
        "mewing", "tongue posture", "tongue-pressure", "jaw trainer", "jawline exerciser", "chin tuck",
        "masseter", "bone smashing", "thumb pulling", "mouth tap", "calorie deficit", "body fat",
        "body-fat", "debloat", "diuretic", "steroid", "peptide", "testosterone", "tanning", "lighten",
        "retinol", "cleanser", "moisturi", "spf", "serum"
    ]
}
