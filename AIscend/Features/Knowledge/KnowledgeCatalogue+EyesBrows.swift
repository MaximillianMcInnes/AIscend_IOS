//
//  KnowledgeCatalogue+EyesBrows.swift
//  AIscend
//
//  From topics 08 (eye area), 09 (brows, lashes, sclera) and 10 (nose: education +
//  presentation only). Bone, eye colour and nose shape are taught, never tasks.
//  Held back on purpose: coloured contacts and redness drops, tape lifts, trimming
//  inner-corner lashes, minoxidil/lash serums (R-08, R-09), hydroquinone (R-14),
//  topical "lipofilling" (R-06).
//

import Foundation

extension KnowledgeCatalogue {
    static let eyesBrows: [KnowledgeTask] = [
        // MARK: Brows

        KnowledgeTask(
            id: "brows.grow-out",
            group: .eyesBrows,
            title: "Let your brows grow in",
            cendiLine: "Fuller brows give you more to shape and a stronger eye area. Give them a few weeks.",
            steps: [
                "Put the tweezers away for 4–6 weeks.",
                "Brush brows up each morning so new hairs lie neatly.",
                "Note thin spots and the tail; that's where to fill later."
            ],
            minutes: 1, cadence: .oneOff, slot: .anytime,
            pillars: [.dimorphism, .miscellaneous],
            metricKeys: ["eyebrow_thickness", "eyebrow_tilt"],
            goals: [.grooming, .eyeArea],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#grooming",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "brows.shape-straight",
            group: .eyesBrows,
            title: "Shape a straighter brow",
            cendiLine: "A flatter, level brow makes your eyes read sharper and more focused.",
            steps: [
                "Brush brows up and find where the arch dips down.",
                "Pluck only clear strays below that line, one at a time, in daylight.",
                "Keep the tail level with or above the inner end.",
                "Never thin the lower edge or take a blade to the outer brow."
            ],
            minutes: 10, cadence: .weekly, slot: .evening,
            pillars: [.dimorphism, .harmony],
            metricKeys: ["eyebrow_tilt", "canthal_tilt", "eyebrow_low_setedness"],
            goals: [.grooming, .eyeArea],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#grooming",
            reviewIDs: [],
            caution: "A level brow can offset a downturned eye tilt in how it reads; it doesn't change the tilt itself."
        ),
        KnowledgeTask(
            id: "brows.brush-and-set",
            group: .eyesBrows,
            title: "Brush and set your brows",
            cendiLine: "Thirty seconds of brushing makes your brows look denser and neat all day.",
            steps: [
                "Brush brows up and slightly out with a spoolie.",
                "Set them with a little clear brow gel or wax.",
                "Use less than you think; it should look natural."
            ],
            minutes: 1, cadence: .daily, slot: .morning,
            pillars: [.dimorphism, .miscellaneous],
            metricKeys: ["eyebrow_thickness", "eyebrow_tilt"],
            goals: [.grooming, .eyeArea],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#grooming",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "brows.fill-gaps",
            group: .eyesBrows,
            title: "Fill thin spots with pencil",
            cendiLine: "Short, hair-like strokes fill the gaps so your brows read thick and even.",
            steps: [
                "Pick a brow pencil one shade darker than your brows.",
                "Draw short, light strokes in the direction of growth.",
                "Fill gaps and carry the tail to your outer eye corner.",
                "Brush through to soften any hard lines."
            ],
            minutes: 3, cadence: .daily, slot: .morning,
            pillars: [.dimorphism, .symmetry, .miscellaneous],
            metricKeys: ["eyebrow_thickness", "eyebrow_symmetry"],
            goals: [.grooming, .eyeArea],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#growing-brows",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "brows.balance-check",
            group: .eyesBrows,
            title: "Check your brows for balance",
            cendiLine: "Matching brows make your whole face look more even at a glance.",
            steps: [
                "Take a straight-on photo in daylight and flip it.",
                "Compare start points, arch and tail height side by side.",
                "Even them out with a few hairs or pencil, not big changes.",
                "Save the photo as your template for when hairs grow back."
            ],
            minutes: 5, cadence: .weekly, slot: .anytime,
            pillars: [.symmetry, .harmony],
            metricKeys: ["eyebrow_symmetry", "eyebrow_tilt"],
            goals: [.grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#grooming",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "brows.start-and-end",
            group: .eyesBrows,
            title: "Map your brow start and end",
            cendiLine: "Brows that start and end in the right place balance how your eyes are spaced.",
            steps: [
                "Hold a pencil straight up from the edge of your nostril: your brow starts there.",
                "Angle it from the nostril past your outer eye corner: the tail should reach it.",
                "Tidy strays between the brows; fill a short tail with pencil."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony, .dimorphism],
            metricKeys: ["eye_separation_ratio", "eye_spacing", "intercanthal_nasal_width_ratio", "eyebrow_tilt"],
            goals: [.grooming, .eyeArea],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#eyebrows",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "brows.tint-darker",
            group: .eyesBrows,
            title: "Tint pale brows darker",
            cendiLine: "If your brows are light, a shade darker makes them read fuller and frames your eyes.",
            steps: [
                "Do the box's patch test 48 hours before.",
                "Coat the skin around your brows with petroleum jelly.",
                "Apply a brow tint as the box says and wipe it off on time.",
                "Repeat when it fades, usually every 2–4 weeks."
            ],
            minutes: 15, cadence: .oneOff, slot: .evening,
            pillars: [.dimorphism, .miscellaneous],
            metricKeys: ["eyebrow_thickness"],
            goals: [.grooming, .eyeArea],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#personal-experience-log-post-a",
            reviewIDs: [],
            caution: "Use a tint made for brows, not hair or beard dye. Keep it out of your eyes and stop if skin stings or itches. Leave lash tinting to a salon."
        ),
        KnowledgeTask(
            id: "brows.castor-oil",
            group: .eyesBrows,
            title: "Brush castor oil into brows",
            cendiLine: "A cheap nightly habit some people find helps sparse brows look fuller.",
            steps: [
                "Wash and dry your brows at night.",
                "Put a drop of castor oil on a clean spoolie.",
                "Brush it through thin areas and wipe off any excess.",
                "Judge it after 8 weeks against your brow photos."
            ],
            minutes: 2, cadence: .daily, slot: .evening,
            pillars: [.dimorphism, .miscellaneous],
            metricKeys: ["eyebrow_thickness"],
            goals: [.grooming],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#growing-brows",
            reviewIDs: ["R-08", "R-09"],
            caution: "Evidence is anecdotal. Patch test first and keep oil out of your eyes. Don't put hair-loss or lash-growth drugs on your face without a doctor."
        ),

        // MARK: Lashes

        KnowledgeTask(
            id: "lashes.curl",
            group: .eyesBrows,
            title: "Curl your lashes",
            cendiLine: "Curled lashes catch the light and make your eyes look more open and defined.",
            steps: [
                "Start with clean, dry lashes and a clean curler.",
                "Clamp gently at the base for 5 seconds, then mid-lash for 3.",
                "Curl before any mascara, never after."
            ],
            minutes: 1, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea, .grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#eyelashes",
            reviewIDs: [],
            caution: "Don't heat the curler. Stop if it pinches your eyelid skin."
        ),
        KnowledgeTask(
            id: "lashes.brush-define",
            group: .eyesBrows,
            title: "Brush and define your lashes",
            cendiLine: "Separated, darker-looking lashes help your eyes stand out at a glance.",
            steps: [
                "Brush lashes from the root outward with a clean spoolie.",
                "Comb one coat of clear or brown-black mascara through each lash.",
                "Wipe the spoolie clean and replace mascara every 3 months."
            ],
            minutes: 1, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea, .grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#eyelashes",
            reviewIDs: [],
            caution: nil
        ),

        // MARK: Eye shape and expression

        KnowledgeTask(
            id: "eyes.squinch-practice",
            group: .eyesBrows,
            title: "Practise a soft squinch",
            cendiLine: "A slight lift of your lower lids reads focused and confident in photos.",
            steps: [
                "Look into your phone camera with a relaxed face.",
                "Lift your lower lids slightly, like spotting something far off.",
                "Keep your brows and forehead still; don't squint shut.",
                "Take a few shots and keep the one that looks natural."
            ],
            minutes: 2, cadence: .weekly, slot: .anytime,
            pillars: [.harmony, .dimorphism],
            metricKeys: ["eye_aspect_ratio", "palpebral_fissure_length"],
            goals: [.eyeArea, .confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#squinching-orbicularis-oculi-training",
            reviewIDs: ["R-16"],
            caution: "This is an expression for photos, not a workout. Long daily squinch training showed no change in one log and may add lines."
        ),
        KnowledgeTask(
            id: "eyes.relax-forehead",
            group: .eyesBrows,
            title: "Relax your forehead",
            cendiLine: "Catching yourself raising your brows keeps your eye area calm and low-set.",
            steps: [
                "Set 3 phone reminders across the day.",
                "At each one, check whether your brows are lifted.",
                "Let your forehead go smooth and soften your gaze.",
                "Watch for it on video calls and while reading."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.dimorphism, .harmony],
            metricKeys: ["eyebrow_low_setedness", "brow_height_eye_distance", "eyebrow_setness"],
            goals: [.eyeArea],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#personal-experience-log-post-a",
            reviewIDs: ["R-16"],
            caution: "One person's log noted brows sitting slightly lower. Brow height is mostly bone, so expect a calmer look, not a new brow position."
        ),
        KnowledgeTask(
            id: "eyes.frames-for-spacing",
            group: .eyesBrows,
            title: "Choose frames for eye spacing",
            cendiLine: "The right bridge on your glasses can balance how close or wide your eyes look.",
            steps: [
                "Check your eye spacing in your scan.",
                "Close-set: pick a clear or thin metal bridge and slightly wider frames.",
                "Wide-set: pick a darker, bolder bridge, such as a keyhole.",
                "Try them on with the back camera before buying."
            ],
            minutes: 10, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony],
            metricKeys: ["eye_separation_ratio", "eye_spacing", "intercanthal_nasal_width_ratio"],
            goals: [.eyeArea, .grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/08-eye-area-under-eyes.md#eye-shape-spacing-and-scleral-show",
            reviewIDs: [],
            caution: "Only if you wear glasses. Your prescription and comfort come first."
        ),

        // MARK: Under-eyes and sclera

        KnowledgeTask(
            id: "eyes.cold-spoon-depuff",
            group: .eyesBrows,
            title: "Cool your under-eyes",
            cendiLine: "A minute of cold calms morning puffiness so your eyes look fresher.",
            steps: [
                "Chill two spoons or a gel eye mask overnight.",
                "Rest them under your eyes for 1–2 minutes.",
                "Pat dry, then apply eye cream or sunscreen."
            ],
            minutes: 2, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea, .debloat],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#personal-experience-log-post-a",
            reviewIDs: [],
            caution: "The effect is temporary. Never press ice straight onto skin; wrap it, and stop if it stings."
        ),
        KnowledgeTask(
            id: "eyes.under-eye-cream",
            group: .eyesBrows,
            title: "Pat on an under-eye cream",
            cendiLine: "Steady care for thin under-eye skin helps it look smoother and brighter.",
            steps: [
                "Moisturise first, then take a rice-grain amount of eye cream.",
                "Tap it along the bone around your eye, not on the eyelid.",
                "Use a retinol eye cream only at night, 2–3 nights a week at first.",
                "Follow with sunscreen the next morning."
            ],
            minutes: 2, cadence: .daily, slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea, .clearSkin],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/08-eye-area-under-eyes.md#improving-under-eye-colour-and-skin",
            reviewIDs: ["R-14"],
            caution: "Stop if the skin reddens or peels. Skip lightening agents like hydroquinone near the eyes, and ask a pharmacist or doctor about prescription retinoids."
        ),
        KnowledgeTask(
            id: "eyes.spf-eye-area",
            group: .eyesBrows,
            title: "Take sunscreen to your eye area",
            cendiLine: "Sun protection keeps your under-eyes from darkening and ageing early.",
            steps: [
                "Dot sunscreen along the bone under your eyes, not on the lids.",
                "Blend gently with your ring finger.",
                "Add sunglasses on bright days."
            ],
            minutes: 1, cadence: .daily, slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea, .clearSkin],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/08-eye-area-under-eyes.md#improving-under-eye-colour-and-skin",
            reviewIDs: [],
            caution: "If sunscreen stings your eyes, try a mineral one and rinse with water if it gets in."
        ),
        KnowledgeTask(
            id: "eyes.conceal-dark-circles",
            group: .eyesBrows,
            title: "Conceal dark circles lightly",
            cendiLine: "A light touch of concealer evens out shadows so you look rested in photos.",
            steps: [
                "Match a concealer to your skin, not lighter.",
                "Dab a tiny amount on the darkest spot only.",
                "Blend outward with a fingertip until the edges vanish."
            ],
            minutes: 2, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea, .grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/08-eye-area-under-eyes.md#dark-circles-from-thin-skin",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "eyes.screen-breaks",
            group: .eyesBrows,
            title: "Rest your eyes 20-20-20",
            cendiLine: "Regular screen breaks keep your eyes clearer and less tired-looking.",
            steps: [
                "Every 20 minutes on a screen, look 20 feet away for 20 seconds.",
                "Blink fully a few times.",
                "Don't rub your eyes; use lubricating drops if they feel dry."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.eyeArea],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/09-brows-lashes-eye-colour.md#whiter-sclera",
            reviewIDs: [],
            caution: "Skip daily redness-relief drops; they can cause rebound redness. Lasting redness, pain or yellow whites of the eyes need a doctor."
        ),

        // MARK: Nose (presentation only)

        KnowledgeTask(
            id: "nose.see-in-context",
            group: .eyesBrows,
            title: "See your nose in context",
            cendiLine: "Most noses look bigger in selfies than in life. Let's see yours fairly first.",
            steps: [
                "Take a front photo with the back camera from about 1.5 m, in soft front light.",
                "Compare your nose width with the gap between your inner eye corners.",
                "Check your chin and profile too; they change how big a nose looks.",
                "Judge it from this photo, never a close selfie."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony],
            metricKeys: ["intercanthal_nasal_width_ratio", "nose_width_ratio"],
            goals: [.confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/10-nose.md#the-biggest-nose-myth",
            reviewIDs: [],
            caution: "Nose shape and size are set by bone and cartilage. If it bothers you or affects your breathing, talk to a qualified professional."
        )
    ]
}
