//
//  KnowledgeCatalogue+BodyComposition.swift
//  AIscend
//
//  Topics 06 (debloating) and 07 (fat loss, training, nutrition). Feeds angularity /
//  leaner face and Fitness Cendi, which reads Apple Health (steps, active energy,
//  workouts, body mass, water). Held back on purpose: PSMF, water fasts, big deficits,
//  body-fat % targets, 4 L+ water, ~500 mg sodium, potassium/diuretic supplements and
//  every drug in those topics (R-04, R-05, R-22, R-31, R-32). The app has no nutrition
//  tracker, so food tasks are habits, never calorie counting.
//

import Foundation

extension KnowledgeCatalogue {
    static let bodyComposition: [KnowledgeTask] = [
        // MARK: Movement

        KnowledgeTask(
            id: "body.daily-steps",
            group: .bodyComposition,
            title: "Walk 7,500 steps",
            cendiLine: "Steps add up quietly, and a leaner, sharper face follows them.",
            steps: [
                "Aim for about 7,500 steps across the day.",
                "Split it up: a walk after a meal, the stairs, a call on foot.",
                "Short today? Any extra steps still count."
            ],
            minutes: 60,
            cadence: .daily,
            slot: .daytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_visibility"],
            goals: [.fitness, .leanerFace, .debloat],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#exercise-for-fat-loss",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "body.walk-after-meal",
            group: .bodyComposition,
            title: "Walk 10 minutes after a meal",
            cendiLine: "A short walk after eating helps you feel lighter, not stuffed.",
            steps: [
                "After your biggest meal, head out for an easy 10-minute walk.",
                "Keep the pace relaxed; you should be able to chat."
            ],
            minutes: 10,
            cadence: .daily,
            slot: .daytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.debloat, .fitness],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/06-debloating.md#exercise",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "body.incline-walk",
            group: .bodyComposition,
            title: "Do an incline walk",
            cendiLine: "Easy on your joints, steady on fat loss. This one's a quiet win.",
            steps: [
                "Walk briskly uphill, or on a treadmill at an incline, for 30–45 minutes.",
                "Keep it at a pace where you could still talk.",
                "Two or three times a week is plenty."
            ],
            minutes: 40,
            cadence: .weekly,
            slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_visibility"],
            goals: [.fitness, .leanerFace],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#exercise-for-fat-loss",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "body.interval-session",
            group: .bodyComposition,
            title: "Do a short interval session",
            cendiLine: "Twenty minutes, done. Short and hard builds your fitness fast.",
            steps: [
                "Warm up with 5 minutes of easy movement.",
                "Go hard for 1 minute, then easy for 3. Repeat 4–6 times.",
                "Cool down with a slow walk."
            ],
            minutes: 25,
            cadence: .weekly,
            slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: [],
            goals: [.fitness, .leanerFace],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#exercise-for-fat-loss",
            reviewIDs: [],
            caution: "Build up with walks first if you're new to exercise. Check with a doctor first if you have a heart or breathing condition."
        ),
        KnowledgeTask(
            id: "body.strength-session",
            group: .bodyComposition,
            title: "Do a strength session",
            cendiLine: "Every session builds the frame that makes your face read sharper.",
            steps: [
                "Train each main muscle group 2–3 times a week.",
                "Do 1–3 sets per exercise, stopping 1–2 reps before you can't do another.",
                "Add a little weight or a rep when it starts to feel easy."
            ],
            minutes: 45,
            cadence: .weekly,
            slot: .anytime,
            pillars: [.dimorphism, .angularity],
            metricKeys: [],
            goals: [.fitness, .leanerFace],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#the-three-key-variables",
            reviewIDs: [],
            caution: "Learn the form with light weights first. Under 18? Train with a coach or adult who knows lifting."
        ),
        KnowledgeTask(
            id: "body.shoulder-raises",
            group: .bodyComposition,
            title: "Add lateral raises",
            cendiLine: "Wider shoulders frame your face. Small weights, big payoff.",
            steps: [
                "Add 2–3 sets of lateral raises to a strength session.",
                "Use a light dumbbell or cable and lift out to the side, to shoulder height.",
                "Lower slowly; no swinging."
            ],
            minutes: 8,
            cadence: .weekly,
            slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.fitness],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#exercise-selection-by-muscle",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "body.plan-training-week",
            group: .bodyComposition,
            title: "Plan this week's workouts",
            cendiLine: "Put it in the calendar and you won't need motivation to show up.",
            steps: [
                "Pick 2–3 days for strength and the times you'll go.",
                "Add them to your calendar like any other plan.",
                "Missed one? Move it, don't drop it."
            ],
            minutes: 5,
            cadence: .weekly,
            slot: .anytime,
            pillars: [.dimorphism],
            metricKeys: [],
            goals: [.fitness, .confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#phase-4--long-term-maintenance",
            reviewIDs: [],
            caution: nil
        ),

        // MARK: Food habits (no counting)

        KnowledgeTask(
            id: "body.protein-each-meal",
            group: .bodyComposition,
            title: "Put protein in every meal",
            cendiLine: "Protein keeps your muscle while you lean out, and keeps you full.",
            steps: [
                "Build each meal around a palm-sized portion of protein.",
                "Eggs, fish, chicken, yoghurt, tofu, lentils or lean meat all count.",
                "Snacking? Reach for a protein option first."
            ],
            minutes: 5,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: [],
            goals: [.fitness, .leanerFace],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#preserving-lean-tissue",
            reviewIDs: ["R-28"],
            caution: "The notes disagree on exact protein amounts (R-28). Ordinary food portions are enough; protein powder is optional."
        ),
        KnowledgeTask(
            id: "body.half-plate-veg",
            group: .bodyComposition,
            title: "Fill half your plate with veg",
            cendiLine: "Big plates, fewer calories. You stay full and still lean out.",
            steps: [
                "Make half of lunch and dinner vegetables or salad.",
                "Add fruit or whole grains for fibre instead of refined snacks."
            ],
            minutes: 5,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.leanerFace, .fitness],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#the-golden-percentage",
            reviewIDs: [],
            caution: "If beans, onions or cabbage leave you bloated, lean on other veg."
        ),
        KnowledgeTask(
            id: "body.regular-meals",
            group: .bodyComposition,
            title: "Eat at regular times",
            cendiLine: "Steady meals mean steady energy and less bloat by evening.",
            steps: [
                "Eat your meals at roughly the same times each day.",
                "Stop when you're comfortably full, not stuffed.",
                "Sit down to eat, away from the screen."
            ],
            minutes: 5,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.debloat, .leanerFace],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/06-debloating.md#diet",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "body.steady-lean-out",
            group: .bodyComposition,
            title: "Lean out slowly",
            cendiLine: "Slow and steady keeps your face full of life, not drawn.",
            steps: [
                "Eat a little less than usual, never drastically less.",
                "Aim to lose no more than about 0.5–1% of your weight a week.",
                "Skip crash diets and long fasts; they backfire and flatten your face."
            ],
            minutes: 5,
            cadence: .weekly,
            slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_visibility", "fwhr"],
            goals: [.leanerFace, .fitness],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#preserving-lean-tissue",
            reviewIDs: ["R-32"],
            caution: "Under 18, or with a history of disordered eating? Skip weight goals and focus on movement, sleep and good meals; talk to a doctor before dieting."
        ),
        KnowledgeTask(
            id: "body.lean-out-facts",
            group: .bodyComposition,
            title: "Learn what leaning out shows",
            cendiLine: "Know what to expect and you'll stick with it long enough to see it.",
            steps: [
                "Facial definition usually shows late: the last few kilos matter most.",
                "Expect weeks to months, not days.",
                "Leaner reveals your bone structure; it doesn't change it.",
                "Going very lean can look gaunt and hollow your under-eyes."
            ],
            minutes: 3,
            cadence: .oneOff,
            slot: .anytime,
            pillars: [.angularity, .dimorphism],
            metricKeys: ["jaw_visibility", "fwhr"],
            goals: [.leanerFace],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#how-much-difference-fat-loss-makes",
            reviewIDs: [],
            caution: "Under 18, your face is still growing. Build habits, not a body-fat number."
        ),

        // MARK: Debloat

        KnowledgeTask(
            id: "body.water-through-day",
            group: .bodyComposition,
            title: "Sip water through the day",
            cendiLine: "Steady sips beat chugging. Your face stays less puffy.",
            steps: [
                "Start with a glass when you wake up.",
                "Keep a bottle with you and sip until your water goal is met.",
                "Front-load it so you're not drinking a lot right before bed."
            ],
            minutes: 2,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity, .miscellaneous],
            metricKeys: [],
            goals: [.debloat],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/06-debloating.md#hydration-and-electrolytes",
            reviewIDs: ["R-22"],
            caution: "No need for 4 L+ a day (R-22). Your water goal in the app is enough; drink more when it's hot or you've trained."
        ),
        KnowledgeTask(
            id: "body.swap-fizzy-drinks",
            group: .bodyComposition,
            title: "Swap fizzy drinks for water",
            cendiLine: "Fewer bubbles, less bloat. Your jawline will thank you.",
            steps: [
                "Swap one sugary or fizzy drink today for water or unsweetened tea.",
                "Add lemon or mint if plain water feels boring."
            ],
            minutes: 1,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.debloat, .leanerFace],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/06-debloating.md#diet",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "body.salt-check",
            group: .bodyComposition,
            title: "Go easy on salty foods",
            cendiLine: "Less salt today, a less puffy face tomorrow morning.",
            steps: [
                "Taste before you add salt.",
                "Swap one salty processed snack or takeaway for home-cooked food.",
                "Keep it under the usual adult limit of about 2,300 mg sodium (6 g salt)."
            ],
            minutes: 2,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.debloat],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/07-fat-loss-training-nutrition.md#diet-and-nutrition-basics",
            reviewIDs: ["R-22"],
            caution: "Don't slash salt to very low levels or take potassium pills to debloat; that can be risky (R-22). Ask a doctor if you're on blood pressure medicine."
        ),
        KnowledgeTask(
            id: "body.potassium-foods",
            group: .bodyComposition,
            title: "Add a potassium-rich food",
            cendiLine: "One banana or potato helps balance the salt that puffs you up.",
            steps: [
                "Add one: banana, potato or sweet potato, avocado, yoghurt, spinach or dried apricots.",
                "Food only; no supplements needed."
            ],
            minutes: 2,
            cadence: .daily,
            slot: .anytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.debloat],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/06-debloating.md#hydration-and-electrolytes",
            reviewIDs: ["R-22"],
            caution: "If you have kidney problems or take heart or blood pressure medicine, check with a doctor before eating more potassium."
        ),
        KnowledgeTask(
            id: "body.alcohol-free-days",
            group: .bodyComposition,
            title: "Keep alcohol-free days",
            cendiLine: "Skip a drink and wake up with a sharper, less puffy face.",
            steps: [
                "Choose alcohol-free days this week, especially before photos or events.",
                "If you do drink, alternate with water and stop well before bed."
            ],
            minutes: 1,
            cadence: .weekly,
            slot: .evening,
            pillars: [.angularity, .miscellaneous],
            metricKeys: [],
            goals: [.debloat, .sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/06-debloating.md#primary-causes-quick-list",
            reviewIDs: [],
            caution: "Under the legal drinking age? Then it's simply none."
        ),
        KnowledgeTask(
            id: "body.bloat-notes",
            group: .bodyComposition,
            title: "Note what leaves you bloated",
            cendiLine: "Find your own bloat triggers and you can skip them on big days.",
            steps: [
                "For two weeks, jot down any meal that leaves you puffy or gassy.",
                "Look for repeats: fizzy drinks, gum, beans, onions, dairy, big late meals.",
                "Cut back on your repeat offender and see if mornings look better."
            ],
            minutes: 2,
            cadence: .daily,
            slot: .evening,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.debloat],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/06-debloating.md#diet",
            reviewIDs: ["R-24"],
            caution: "Don't cut out whole food groups without a doctor or dietitian. Bloating that won't settle, pain or weight loss you can't explain: see a GP."
        ),
        KnowledgeTask(
            id: "body.puffiness-check",
            group: .bodyComposition,
            title: "Get lasting puffiness checked",
            cendiLine: "If the puffiness won't budge, a quick check with a doctor is the smart move.",
            steps: [
                "Facial puffiness that stays despite good habits is worth a GP visit.",
                "Mention it if it comes with tiredness, feeling cold, dry skin or weight gain.",
                "A doctor can check things like thyroid levels."
            ],
            minutes: 5,
            cadence: .oneOff,
            slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.debloat],
            changeability: .trainable,
            evidence: .established,
            isSafety: true,
            source: "topics/06-debloating.md#hormones-and-health-checks",
            reviewIDs: ["R-04", "R-05"],
            caution: "Never take diuretics or hormone medicine to debloat unless a doctor prescribes them for you."
        )
    ]
}
