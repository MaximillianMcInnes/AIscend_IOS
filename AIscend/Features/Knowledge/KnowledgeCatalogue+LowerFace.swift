//
//  KnowledgeCatalogue+LowerFace.swift
//  AIscend
//
//  Jaw, chin, lips, tongue posture, chewing, symmetry habits, posture and neck
//  (topics 13, 14, 15). Mewing and chewing never promise adult bone change: they are
//  framed as posture, muscle and habit, with `.limited` evidence and a caution.
//  Held back on purpose: mouth taping, jaw-trainer devices, the "chew by tooth position"
//  bone thread, hour-long gum sessions, neck bridges and harnesses, supplement stacks,
//  lip microneedling and mouth expanders.
//

import Foundation

extension KnowledgeCatalogue {
    static let lowerFace: [KnowledgeTask] = tongueAndBreathing + chewingAndSymmetry
        + postureAndHips + neckTraining + massageAndLips + checksAndTracking

    // MARK: - Tongue posture, breathing, resting face

    private static let tongueAndBreathing: [KnowledgeTask] = [
        KnowledgeTask(
            id: "lowerface.tongue-up-habit",
            group: .lowerFace,
            title: "Rest your tongue on your palate",
            cendiLine: "Tongue up, lips closed, nose breathing. Your resting jaw line looks calmer and tidier.",
            steps: [
                "Say \"N\": the tip of your tongue lands on the ridge behind your upper front teeth.",
                "Let the whole tongue rest flat and gently on the roof of your mouth.",
                "Lips closed, teeth just apart, breathe through your nose.",
                "Set a few phone reminders to check in during the day."
            ],
            minutes: 2, cadence: .daily, slot: .anytime,
            pillars: [.angularity, .harmony],
            metricKeys: ["jaw_slope", "jaw_visibility"],
            goals: [.sharperJaw, .posture],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/14-mewing-chewing-symmetry.md#tongue-posture",
            reviewIDs: ["R-12", "R-25"],
            caution: "A resting-posture habit, not a jaw reshaper: there's no good evidence mewing changes adult bone. Gentle contact, no pushing. Stop if your jaw or teeth ache."
        ),
        KnowledgeTask(
            id: "lowerface.swallow-check",
            group: .lowerFace,
            title: "Check how you swallow",
            cendiLine: "A quick check that shows whether your tongue does its job when you swallow.",
            steps: [
                "Rest your tongue on your palate, tip behind your upper front teeth.",
                "Keep your head straight and swallow without squeezing your lips or cheeks.",
                "If it feels much harder than normal, or your tongue pushes your teeth, note it.",
                "If so, ask a dentist or myofunctional therapist whether swallow training would help."
            ],
            minutes: 3, cadence: .oneOff, slot: .anytime,
            pillars: [.harmony],
            metricKeys: [],
            goals: [.posture, .teeth],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/14-mewing-chewing-symmetry.md#why-tongue-posture-matters",
            reviewIDs: ["R-25"],
            caution: "A self-check, not a diagnosis. Swallow drills train a habit; they don't reshape adult bone."
        ),
        KnowledgeTask(
            id: "lowerface.nose-breathing",
            group: .lowerFace,
            title: "Breathe through your nose",
            cendiLine: "Nose breathing keeps your lips sealed and your face relaxed. An easy all-day win.",
            steps: [
                "Sit tall, lips closed, tongue resting up.",
                "Breathe in and out through your nose, slow and quiet, for 5 minutes.",
                "During the day, catch yourself mouth breathing and switch back.",
                "If your nose is often blocked, get it checked rather than forcing it."
            ],
            minutes: 5, cadence: .daily, slot: .anytime,
            pillars: [.harmony, .miscellaneous],
            metricKeys: [],
            goals: [.posture, .sleep],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/14-mewing-chewing-symmetry.md#nasal-breathing",
            reviewIDs: [],
            caution: "If you can't breathe comfortably through your nose, see a GP or pharmacist about allergies or blockage. Don't tape your mouth shut."
        ),
        KnowledgeTask(
            id: "lowerface.relaxed-resting-face",
            group: .lowerFace,
            title: "Unclench your resting face",
            cendiLine: "Teeth apart, lips soft. Your lower face reads cleaner when it isn't clenched.",
            steps: [
                "Check your jaw: if your teeth are pressed together, let them part slightly.",
                "Lips lightly closed, not pursed and not hanging open.",
                "Tongue resting up, shoulders down, one slow breath out."
            ],
            minutes: 1, cadence: .daily, slot: .anytime,
            pillars: [.angularity, .harmony],
            metricKeys: ["jaw_frontal_angle", "mouth_corner_position"],
            goals: [.sharperJaw, .confidence],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#how-to-actually-improve-your-jaw-no-cope-thread",
            reviewIDs: [],
            caution: "If you grind your teeth at night or wake with jaw pain, see a dentist."
        )
    ]

    // MARK: - Chewing and symmetry habits

    private static let chewingAndSymmetry: [KnowledgeTask] = [
        KnowledgeTask(
            id: "lowerface.masseter-mirror-test",
            group: .lowerFace,
            title: "Test if chewing suits your jaw",
            cendiLine: "One mirror test tells you if gum work will help your jaw or just puff it out.",
            steps: [
                "Face a mirror in even light.",
                "Clench gently, then relax.",
                "If your jaw looks wider and more angular when clenched, gum work may suit you.",
                "If it rounds off or looks smaller, skip the gum and focus on posture and neck."
            ],
            minutes: 2, cadence: .oneOff, slot: .anytime,
            pillars: [.angularity],
            metricKeys: ["bigonial_width", "gonial_flare_ratio"],
            goals: [.sharperJaw],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#jaw-and-lower-third-guide-non-surgical-parts",
            reviewIDs: ["R-24", "R-26"],
            caution: "A forum rule of thumb, not a measurement. Masseter work changes muscle, not bone."
        ),
        KnowledgeTask(
            id: "lowerface.hard-gum-both-sides",
            group: .lowerFace,
            title: "Chew hard gum on both sides",
            cendiLine: "Short, even sessions can add a little density to your jaw muscles. Both sides.",
            steps: [
                "Use sugar-free hard gum, such as mastic or Falim.",
                "Chew 5 minutes on the left, then 5 on the right, lips closed.",
                "Do it on 3 or 4 days a week, never more than 20 minutes a day.",
                "Take a rest day whenever your jaw feels tired."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.angularity, .dimorphism, .symmetry],
            metricKeys: ["bigonial_width", "gonial_flare_ratio", "jaw_frontal_angle", "jaw_symmetry"],
            goals: [.sharperJaw],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#how-to-actually-improve-your-jaw-no-cope-thread",
            reviewIDs: ["R-24", "R-26"],
            caution: "Chewing builds muscle, not bone: there's no good evidence it reshapes an adult jaw. Stop if your jaw clicks, locks or hurts and see a dentist. Skip it with TMJ problems."
        ),
        KnowledgeTask(
            id: "lowerface.chew-meals-evenly",
            group: .lowerFace,
            title: "Chew meals on both sides",
            cendiLine: "Most people favour one side. Sharing the work keeps both sides of your jaw busy.",
            steps: [
                "At one meal today, notice which side you chew on.",
                "Switch sides every few bites, lips closed.",
                "Add some firmer whole foods, like raw veg, and chew them fully."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.symmetry],
            metricKeys: ["jaw_symmetry", "mouth_symmetry"],
            goals: [.sharperJaw],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/14-mewing-chewing-symmetry.md#daily-habits",
            reviewIDs: ["R-12", "R-17"],
            caution: "A balance habit that may help prevent asymmetry; it won't straighten an adult face. A real bite or jaw shift needs a dentist or orthodontist."
        ),
        KnowledgeTask(
            id: "lowerface.sleep-position",
            group: .lowerFace,
            title: "Skip face-down sleeping",
            cendiLine: "Back or side, not face-down. A small nightly habit that's kind to your face.",
            steps: [
                "Start the night on your back or side, not your front.",
                "If you sleep on your side, switch sides from night to night.",
                "A pillow that keeps your neck level makes it easier to stay put."
            ],
            minutes: 1, cadence: .daily, slot: .evening,
            pillars: [.symmetry],
            metricKeys: ["facial_symmetry", "midline_deviation", "mouth_symmetry"],
            goals: [.sleep],
            changeability: .trainable, evidence: .limited, isSafety: false,
            source: "topics/14-mewing-chewing-symmetry.md#genetics-vs-habits-the-twin-study",
            reviewIDs: ["R-13", "R-17"],
            caution: "A prevention habit from one twin study; it won't undo existing asymmetry. If you snore or have reflux, a doctor may advise a specific position."
        )
    ]

    // MARK: - Posture and hips

    private static let postureAndHips: [KnowledgeTask] = [
        KnowledgeTask(
            id: "lowerface.chin-tucks",
            group: .lowerFace,
            title: "Reset your head with chin tucks",
            cendiLine: "Bringing your head back over your shoulders lets your jaw line show. Free and fast.",
            steps: [
                "Sit or stand tall, eyes level.",
                "Glide your head straight back into a gentle double chin; don't tip it down.",
                "Hold 5 seconds, release. Do 3 sets of 10."
            ],
            minutes: 4, cadence: .daily, slot: .morning,
            pillars: [.angularity, .harmony],
            metricKeys: ["jaw_visibility", "jaw_slope", "chin_projection"],
            goals: [.posture, .sharperJaw],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#fixing-anterior-pelvic-tilt",
            reviewIDs: [],
            caution: "Gentle range only. Stop if you get pain, tingling or numbness in your arms, and see a doctor or physio."
        ),
        KnowledgeTask(
            id: "lowerface.wall-angels",
            group: .lowerFace,
            title: "Open your chest with wall angels",
            cendiLine: "Shoulders back, chest open: your frame looks wider and your neck stops jutting.",
            steps: [
                "Stand with your back, head and bum against a wall, feet a small step out.",
                "Raise your arms into a goalpost shape against the wall.",
                "Slide them up and down slowly, keeping contact where you can.",
                "Do 3 sets of 10."
            ],
            minutes: 4, cadence: .daily, slot: .morning,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.posture],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#fixing-anterior-pelvic-tilt",
            reviewIDs: [],
            caution: "If your shoulder pinches, keep your arms lower."
        ),
        KnowledgeTask(
            id: "lowerface.posture-reset-alarm",
            group: .lowerFace,
            title: "Set a 2-hour posture reset",
            cendiLine: "A tiny check every couple of hours keeps your neck long and your jaw on show.",
            steps: [
                "Set a phone alarm labelled \"posture\" every 2 hours in the day.",
                "When it goes: chest up, shoulders back and down, chin level.",
                "Ears over shoulders. Hold it for a few breaths, then carry on."
            ],
            minutes: 1, cadence: .daily, slot: .daytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_visibility"],
            goals: [.posture],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#daily-posture-habits",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "lowerface.screen-eye-level",
            group: .lowerFace,
            title: "Raise your screens to eye level",
            cendiLine: "Looking down all day pulls your head forward. Lift the screen and your neck relaxes.",
            steps: [
                "Raise your monitor so the top of the screen sits about at eye level.",
                "Hold your phone higher instead of dropping your head to it.",
                "When you walk, keep your chin level and eyes about 20 feet ahead."
            ],
            minutes: 10, cadence: .oneOff, slot: .anytime,
            pillars: [.angularity],
            metricKeys: ["jaw_visibility"],
            goals: [.posture],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#daily-posture-habits",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "lowerface.hip-flexor-test",
            group: .lowerFace,
            title: "Test your hip flexors",
            cendiLine: "A quick test shows if tight hips are tipping your posture forward.",
            steps: [
                "Lie back on a sturdy bench with your hips at the edge.",
                "Hug one knee to your chest and let the other leg hang off.",
                "If the hanging thigh lifts above level or the knee straightens, that side is tight.",
                "Switch legs and compare."
            ],
            minutes: 3, cadence: .oneOff, slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.posture],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#hip-flexor-tightness-test",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "lowerface.hip-flexor-stretch",
            group: .lowerFace,
            title: "Stretch your hip flexors",
            cendiLine: "Looser hips let your pelvis level out, so you stand taller without trying.",
            steps: [
                "Kneel in a lunge with your back knee on something soft.",
                "Tuck your tailbone under, squeeze that glute and keep your spine upright.",
                "Hold 30 seconds each side.",
                "Finish with a 30-second standing quad stretch each side."
            ],
            minutes: 3, cadence: .daily, slot: .evening,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.posture],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#fixing-anterior-pelvic-tilt",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "lowerface.glute-bridges",
            group: .lowerFace,
            title: "Strengthen with glute bridges",
            cendiLine: "Strong glutes and abs pull your pelvis back to neutral, so your stance tidies up.",
            steps: [
                "Lie on your back, knees bent, feet flat.",
                "Brace your abs and push your hips up until you're straight from knees to shoulders.",
                "Squeeze for a second at the top, then lower slowly.",
                "Do 3 sets of 15."
            ],
            minutes: 5, cadence: .daily, slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.posture, .fitness],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#fixing-anterior-pelvic-tilt",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "lowerface.upper-back-pulls",
            group: .lowerFace,
            title: "Train your upper back",
            cendiLine: "A stronger upper back keeps your shoulders back and your frame looking wider.",
            steps: [
                "Set a band or cable at chest height.",
                "Pull towards your face (face pulls) or apart across your chest (pull-aparts).",
                "Squeeze your shoulder blades together for a second each rep.",
                "Do 3 sets of 15, two or three times a week."
            ],
            minutes: 5, cadence: .weekly, slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.posture, .fitness],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#fixing-anterior-pelvic-tilt",
            reviewIDs: [],
            caution: nil
        )
    ]

    // MARK: - Neck training (progression: bodyweight, then holds, then light plates)

    private static let neckTraining: [KnowledgeTask] = [
        KnowledgeTask(
            id: "lowerface.neck-bodyweight",
            group: .lowerFace,
            title: "Start bodyweight neck training",
            cendiLine: "A thicker neck makes your jaw look stronger. Start easy and let it build.",
            steps: [
                "Lie face up, head off the end of a bench: let it drop back, then nod chin to chest.",
                "Turn face down, head off the end: lower your head, then lift until you look ahead.",
                "Slow and controlled, no momentum: 2 sets of 15 to 30 each.",
                "Twice a week. Stay bodyweight for your first 4 to 6 weeks."
            ],
            minutes: 5, cadence: .weekly, slot: .anytime,
            pillars: [.dimorphism, .angularity],
            metricKeys: ["neck_width"],
            goals: [.fitness, .sharperJaw],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#progression",
            reviewIDs: [],
            caution: "Neck muscles are small and easy to strain. Never jerk or bounce, don't crank your head back, and stop with sharp pain, numbness or a headache."
        ),
        KnowledgeTask(
            id: "lowerface.neck-isometrics",
            group: .lowerFace,
            title: "Add neck isometric holds",
            cendiLine: "After your first weeks, holds add neck strength without heavy loading.",
            steps: [
                "Only after 4 to 6 weeks of bodyweight neck work.",
                "Press your head gently into your palm: front, back, then each side.",
                "Hold each for 20 to 30 seconds at about half effort, with no movement.",
                "Two rounds, twice a week."
            ],
            minutes: 5, cadence: .weekly, slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: ["neck_width"],
            goals: [.fitness],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#progression",
            reviewIDs: [],
            caution: "Keep the side holds light; those muscles strain easily. Stop with pain or tingling."
        ),
        KnowledgeTask(
            id: "lowerface.neck-weighted",
            group: .lowerFace,
            title: "Load your neck with a plate",
            cendiLine: "Once bodyweight feels easy, a light plate keeps your neck growing. High reps only.",
            steps: [
                "Only after 4 to 6 weeks of bodyweight work.",
                "Face up, towel-padded plate on your forehead: nod chin to chest, 2 to 3 sets of 15 to 25.",
                "Face down, plate held on the back of your head: lift to look ahead, same sets.",
                "Use a weight you can move slowly every rep. Twice a week."
            ],
            minutes: 8, cadence: .weekly, slot: .anytime,
            pillars: [.dimorphism, .angularity],
            metricKeys: ["neck_width"],
            goals: [.fitness, .sharperJaw],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#the-top-exercises",
            reviewIDs: [],
            caution: "There's no heavy neck training: keep it light and high-rep. Skip neck bridges. Stop with sharp pain, numbness or a headache."
        ),
        KnowledgeTask(
            id: "lowerface.shrugs-carries",
            group: .lowerFace,
            title: "Build your traps with shrugs",
            cendiLine: "Traps and a strong neck frame your face. Shrugs and carries build both.",
            steps: [
                "Hold a dumbbell in each hand, arms straight.",
                "Shrug straight up, pause, lower slowly: 2 or 3 sets of 25 to 30.",
                "Finish with farmer's carries: walk tall for 30 to 40 metres, 2 or 3 times.",
                "Twice a week, on your normal training days."
            ],
            minutes: 10, cadence: .weekly, slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: ["neck_width"],
            goals: [.fitness, .posture],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#neckmaxxing",
            reviewIDs: [],
            caution: nil
        )
    ]

    // MARK: - Massage, mobility and lips

    private static let massageAndLips: [KnowledgeTask] = [
        KnowledgeTask(
            id: "lowerface.neck-jaw-mobility",
            group: .lowerFace,
            title: "Loosen your neck and jaw",
            cendiLine: "A slow stretch eases the tension that makes your neck and jaw look tight.",
            steps: [
                "Slowly tilt each ear toward its shoulder, 20 seconds a side.",
                "Look down and gently turn toward each armpit, 20 seconds a side.",
                "Open and close your mouth slowly 5 times, staying pain-free.",
                "Roll your shoulders back 10 times."
            ],
            minutes: 3, cadence: .daily, slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.posture],
            changeability: .trainable, evidence: .mixed, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#loosening-body-fascia",
            reviewIDs: [],
            caution: "Gentle range only; stop if anything hurts."
        ),
        KnowledgeTask(
            id: "lowerface.gua-sha-jaw",
            group: .lowerFace,
            title: "Gua sha along your jaw",
            cendiLine: "A few gentle strokes can ease morning puffiness along your jaw line.",
            steps: [
                "Apply a facial oil or moisturiser so the tool glides.",
                "Hold the tool almost flat and stroke from chin to ear, 5 to 10 times a side.",
                "Finish with strokes down the sides of your neck.",
                "Light pressure only; it should never hurt or leave marks."
            ],
            minutes: 5, cadence: .daily, slot: .morning,
            pillars: [.angularity],
            metricKeys: ["jaw_visibility", "face_outline_sharpness"],
            goals: [.debloat, .sharperJaw],
            changeability: .presentation, evidence: .limited, isSafety: false,
            source: "topics/15-posture-neck-fascia.md#facial-fascia",
            reviewIDs: [],
            caution: "Any change is temporary puffiness, not fat or bone. Skip broken skin and active breakouts, or if you bruise easily or take blood thinners."
        ),
        KnowledgeTask(
            id: "lowerface.lip-moisture",
            group: .lowerFace,
            title: "Keep your lips moisturised",
            cendiLine: "Smooth, hydrated lips look fuller and more defined. An easy daily upgrade.",
            steps: [
                "Morning: lip balm with SPF.",
                "Night: a thin layer of Vaseline or Aquaphor.",
                "Sip water through the day and stop licking your lips."
            ],
            minutes: 1, cadence: .daily, slot: .anytime,
            pillars: [.harmony, .miscellaneous],
            metricKeys: ["lower_lip_to_upper_lip_ratio", "cupids_bow_depth"],
            goals: [.grooming, .clearSkin],
            changeability: .presentation, evidence: .established, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#lips",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "lowerface.lip-buff",
            group: .lowerFace,
            title: "Gently buff your lips",
            cendiLine: "A soft buff clears dry flakes so your lips look smoother and a bit fuller.",
            steps: [
                "Wet a soft toothbrush or a flannel.",
                "Brush your lips in small circles for 20 to 30 seconds, very gently.",
                "Follow with balm straight away.",
                "Two or three times a week is plenty."
            ],
            minutes: 1, cadence: .weekly, slot: .evening,
            pillars: [.harmony, .miscellaneous],
            metricKeys: ["lower_lip_to_upper_lip_ratio", "cupids_bow_depth"],
            goals: [.grooming],
            changeability: .presentation, evidence: .mixed, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#lips",
            reviewIDs: [],
            caution: "Skip it on cracked, sore or sunburnt lips. The plumper look is temporary."
        )
    ]

    // MARK: - Checks and tracking

    private static let checksAndTracking: [KnowledgeTask] = [
        KnowledgeTask(
            id: "lowerface.night-breathing-check",
            group: .lowerFace,
            title: "Check your night breathing",
            cendiLine: "Good sleep shows on your face. Let's make sure your nights are working for you.",
            steps: [
                "Ask someone if you snore, breathe through your mouth or seem to stop breathing.",
                "Notice a dry mouth, headaches or heavy tiredness when you wake.",
                "If any of these happen often, talk to a doctor; sleep apnoea is treatable."
            ],
            minutes: 2, cadence: .oneOff, slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/14-mewing-chewing-symmetry.md#nasal-breathing",
            reviewIDs: [],
            caution: "Don't use mouth tape if your nose is blocked or you might have sleep apnoea."
        ),
        KnowledgeTask(
            id: "lowerface.bite-check",
            group: .lowerFace,
            title: "Get your bite checked",
            cendiLine: "If your bite or jaw feels off, a dentist can tell you what's actually fixable.",
            steps: [
                "In a mirror: is your chin off to one side, or do your teeth meet unevenly?",
                "Notice any jaw clicking, locking or pain when you chew.",
                "If yes to any, book a dentist or orthodontist check.",
                "Real structural change, like fixing a crossbite, comes from them, not home tricks."
            ],
            minutes: 2, cadence: .oneOff, slot: .anytime,
            pillars: [.symmetry, .harmony],
            metricKeys: ["jaw_symmetry", "midline_deviation", "over_under_bite"],
            goals: [.teeth],
            changeability: .trainable, evidence: .established, isSafety: true,
            source: "topics/14-mewing-chewing-symmetry.md#asymmetry-by-feature-non-surgical-options-only",
            reviewIDs: ["R-10"],
            caution: "The scan can't diagnose your bite. Jaw pain that doesn't settle is worth a professional look."
        ),
        KnowledgeTask(
            id: "lowerface.progress-photos",
            group: .lowerFace,
            title: "Take your progress face photos",
            cendiLine: "Same light, same angles, once a week. You'll see real change instead of guessing.",
            steps: [
                "Use one spot with even light every time.",
                "Front, both 45° sides and a profile: relaxed face, tongue up, chin level.",
                "Add one full-length mirror photo to check your shoulders and hips are level.",
                "Compare month to month, not day to day."
            ],
            minutes: 5, cadence: .weekly, slot: .morning,
            pillars: [.symmetry, .harmony],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable, evidence: .established, isSafety: false,
            source: "topics/13-jaw-chin-lips.md#softmaxxing-guide-to-mandibular-development",
            reviewIDs: [],
            caution: nil
        )
    ]
}
