//
//  KnowledgeCatalogue+Structure.swift
//  AIscend
//
//  From topics 01 (ratios, photo standards, colouring), 02 (dimorphism, voice) and
//  05 (structure, angularity). Bone, height and ratios set by bone are taught, never
//  tasks. Fat loss, debloat, neck and jaw training live in other groups; this group
//  only points to them. Held back: primal screaming (R-21), mint pastilles, hair dye,
//  coloured contacts, lip care and colour season (skinTeeth/hairGrooming own them), hyoid/chin-tuck drills (lowerFace owns topic 15).
//

import Foundation

extension KnowledgeCatalogue {
    static let structure: [KnowledgeTask] = [
        // MARK: Photos and ratios (harmony)

        KnowledgeTask(
            id: "structure.back-camera-photos",
            group: .structure,
            title: "Shoot from further away",
            cendiLine: "Close selfies stretch your face. Step back and your real proportions show.",
            steps: [
                "Use the back camera, not the selfie camera.",
                "Stand about 1.5–2 m away, or zoom to 2x from closer.",
                "Hold the phone at eye level with your head level.",
                "Compare it with a close selfie: that gap is the lens, not you."
            ],
            minutes: 3, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony],
            metricKeys: ["fwhr", "midface_ratio", "eye_separation_ratio", "face_length", "nose_width_ratio"],
            goals: [.confidence],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/01-attractiveness-framework.md#what-lens-distortion-does",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "structure.weekly-photo-set",
            group: .structure,
            title: "Take your weekly photo set",
            cendiLine: "Same light, same angles, every week. That's how you'll see your real progress.",
            steps: [
                "Same spot, same time of day, soft light from the front.",
                "Head level: ear canal in line with your lower eye rim.",
                "Neutral face; shoot front, both profiles and both 3/4 views.",
                "Back camera, same distance and zoom every time."
            ],
            minutes: 5, cadence: .weekly, slot: .morning,
            pillars: [.harmony, .symmetry, .angularity],
            metricKeys: ["facial_thirds", "fwhr", "jaw_frontal_angle", "gonial_angle"],
            goals: [.confidence, .leanerFace],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/01-attractiveness-framework.md#photo-standards-for-tracking-from-the-nose-guide",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "structure.best-light",
            group: .structure,
            title: "Find your best light",
            cendiLine: "Light from slightly above and in front brings out your cheekbones and jaw.",
            steps: [
                "Face a window or lamp a little above eye level.",
                "Turn slowly and watch the shadow form under your cheekbones.",
                "Avoid flat flash and light from below.",
                "Note the spot and time that work and reuse them."
            ],
            minutes: 5, cadence: .oneOff, slot: .anytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/01-attractiveness-framework.md#taking-better-photos",
            reviewIDs: [],
            caution: "Great for photos you share. For progress photos, keep soft front light so changes are real."
        ),
        KnowledgeTask(
            id: "structure.pose-jaw",
            group: .structure,
            title: "Pose with your chin forward",
            cendiLine: "Pushing your face slightly forward and down tightens your jawline in photos.",
            steps: [
                "Stand tall and turn your head slightly off-centre.",
                "Push your face forward a little, then tip your chin slightly down.",
                "Take a burst and keep the sharpest shot."
            ],
            minutes: 2, cadence: .oneOff, slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_frontal_angle", "gonial_angle"],
            goals: [.sharperJaw, .confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/01-attractiveness-framework.md#taking-better-photos",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "structure.know-your-levers",
            group: .structure,
            title: "Learn which ratios can move",
            cendiLine: "Some of your ratios are bone, some are presentation. Focus where you can win.",
            steps: [
                "Open your ratios from your latest scan.",
                "Mark which are set by bone and which change with photos, grooming or leanness.",
                "Pick one you can move and add its task to your plan."
            ],
            minutes: 3, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony, .dimorphism, .angularity],
            metricKeys: ["fwhr", "midface_ratio", "facial_thirds"],
            goals: [.confidence],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/01-attractiveness-framework.md#the-five-ratios",
            reviewIDs: ["R-01", "R-23"],
            caution: nil
        ),

        // MARK: Presence (dimorphism)

        KnowledgeTask(
            id: "structure.stand-full-height",
            group: .structure,
            title: "Stand at your full height",
            cendiLine: "Your height is set, but slouching hides some of it. Stand tall and own the room.",
            steps: [
                "Feet under hips, weight even.",
                "Grow tall through the crown of your head, ears over shoulders.",
                "Shoulders back and down, chest open, chin level.",
                "Reset it each time you walk through a doorway."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.posture, .confidence],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/02-dimorphism-archetypes-voice.md#height",
            reviewIDs: ["R-11", "R-27"],
            caution: nil
        ),
        KnowledgeTask(
            id: "structure.voice-warmup",
            group: .structure,
            title: "Warm up a relaxed, low voice",
            cendiLine: "A relaxed voice sits lower on its own. You'll sound calmer and more grounded.",
            steps: [
                "Breathe slowly into your belly a few times.",
                "Swallow, then hum a low, comfortable \"mmm\" for a minute.",
                "Say a sentence at that same easy pitch before you talk to anyone."
            ],
            minutes: 2, cadence: .daily, slot: .morning,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/02-dimorphism-archetypes-voice.md#how-to-deepen-your-voice-non-surgical",
            reviewIDs: ["R-11", "R-21"],
            caution: "This relaxes your voice; it can't change your voice box. Never force a pitch that strains. Hoarseness lasting over 3 weeks needs a doctor."
        ),
        KnowledgeTask(
            id: "structure.speak-from-belly",
            group: .structure,
            title: "Read aloud from your belly",
            cendiLine: "Speaking from your diaphragm gives your voice more depth and carry.",
            steps: [
                "Hand on your stomach, read a paragraph aloud.",
                "Let your belly move as you breathe, not your shoulders.",
                "Slow down and let sentences end lower, not rising."
            ],
            minutes: 3, cadence: .daily, slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/02-dimorphism-archetypes-voice.md#how-to-deepen-your-voice-non-surgical",
            reviewIDs: ["R-21"],
            caution: "Evidence for lowering pitch this way is limited. Stop if your throat feels tight or sore, and skip shouting or screaming drills."
        ),
        KnowledgeTask(
            id: "structure.beard-for-jaw",
            group: .structure,
            title: "Match your beard to your jaw",
            cendiLine: "The right beard length shows off your jaw instead of hiding it.",
            steps: [
                "Look at your jaw in a front photo from your weekly set.",
                "Defined jaw: keep short, heavy stubble shaped to its angles.",
                "Softer jaw: grow a little more length along the chin, sides kept tight.",
                "Keep the neckline clean so the jaw edge stays sharp."
            ],
            minutes: 10, cadence: .weekly, slot: .evening,
            pillars: [.dimorphism, .angularity],
            metricKeys: ["jaw_frontal_angle", "bigonial_width"],
            goals: [.grooming, .sharperJaw],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/02-dimorphism-archetypes-voice.md#eyebrows-hair-colour-facial-and-body-hair",
            reviewIDs: [],
            caution: nil
        ),

        // MARK: Angularity (pointer; fat-loss tasks live in bodyComposition)

        KnowledgeTask(
            id: "structure.lean-out-start",
            group: .structure,
            title: "Start a steady lean-out",
            cendiLine: "Less face fat is your biggest lever for angularity. Let's start at a steady pace.",
            steps: [
                "Open your body plan and set a steady fat-loss pace.",
                "Re-check with your weekly photo set; face fat often lags your body.",
                "Aim for a range you can hold, not the leanest possible."
            ],
            minutes: 3, cadence: .oneOff, slot: .anytime,
            pillars: [.angularity, .harmony],
            metricKeys: ["jaw_frontal_angle", "gonial_angle"],
            goals: [.leanerFace, .sharperJaw, .fitness],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/05-facial-structure-angularity.md#softmaxxing-what-you-can-change",
            reviewIDs: ["R-32"],
            caution: "Very low body fat held long-term can hurt sleep, mood and hormones and hollow your under-eyes. Talk to a doctor first if you have a health condition."
        )
    ]
}
