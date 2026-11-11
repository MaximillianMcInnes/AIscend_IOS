//
//  KnowledgeCatalogue+SleepMindset.swift
//  AIscend
//
//  Topics 03 (mindset, confidence) and 04 (sleep). Complements the sleep coach in
//  Features/Sleep (logs, wind-down list, NHS/CDC tips) rather than repeating it.
//  Held back on purpose: the supplement stacks, phenibut (R-02), salt tablets before
//  bed (R-20), the left-side vs back sleeping call (R-13), blue-light glasses (R-36),
//  EMF claims and hormone claims for posture (R-27). Conflicting caffeine and training
//  times (R-20) follow the NHS line the sleep coach already uses.
//

import Foundation

extension KnowledgeCatalogue {
    static let sleepMindset: [KnowledgeTask] = [
        // MARK: Sleep rhythm

        KnowledgeTask(
            id: "sleep.fixed-wake-time",
            group: .sleepMindset,
            title: "Wake at the same time",
            cendiLine: "One steady wake time and you'll look rested, not wiped out.",
            steps: [
                "Pick a wake time you can keep every day, weekends too.",
                "After a late night, get up within an hour of it.",
                "Count back 7–9 hours for your bedtime."
            ],
            minutes: 1,
            cadence: .daily,
            slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/04-sleep.md#the-non-negotiables",
            reviewIDs: [],
            caution: "Teens need more: about 8–10 hours."
        ),
        KnowledgeTask(
            id: "sleep.morning-light",
            group: .sleepMindset,
            title: "Get morning daylight",
            cendiLine: "Ten minutes of daylight now helps you fall asleep easier tonight.",
            steps: [
                "Get outside within an hour of waking.",
                "Spend 10–20 minutes in daylight; a walk counts.",
                "Cloudy day? Still go out. Never look straight at the sun."
            ],
            minutes: 15,
            cadence: .daily,
            slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep, .confidence],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/04-sleep.md#the-non-negotiables",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.caffeine-cutoff",
            group: .sleepMindset,
            title: "Stop caffeine 6 hours pre-bed",
            cendiLine: "Your last coffee earlier means deeper sleep and brighter eyes.",
            steps: [
                "Have your last coffee, tea, energy drink or pre-workout at least 6 hours before bed.",
                "Switch to water or decaf after that."
            ],
            minutes: 1,
            cadence: .daily,
            slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/04-sleep.md#the-non-negotiables",
            reviewIDs: ["R-20"],
            caution: "Under 18? Keep caffeine low or skip energy drinks altogether."
        ),
        KnowledgeTask(
            id: "sleep.last-meal-early",
            group: .sleepMindset,
            title: "Finish eating 2–3 h before bed",
            cendiLine: "An earlier dinner means better sleep and a less puffy morning face.",
            steps: [
                "Finish your last big meal 2–3 hours before bed.",
                "Hungry later? A small snack is fine.",
                "Drink most of your water earlier in the day."
            ],
            minutes: 1,
            cadence: .daily,
            slot: .evening,
            pillars: [.miscellaneous, .angularity],
            metricKeys: [],
            goals: [.sleep, .debloat],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/04-sleep.md#the-non-negotiables",
            reviewIDs: ["R-20"],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.bedtime-alarm",
            group: .sleepMindset,
            title: "Set a bedtime alarm",
            cendiLine: "An alarm to go to bed protects the sleep your face shows off.",
            steps: [
                "Set an alarm for 30–60 minutes before your bedtime.",
                "When it goes off, start winding down.",
                "Keep it the same every night."
            ],
            minutes: 2,
            cadence: .oneOff,
            slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/04-sleep.md#sleep-improving-habits",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.screens-off",
            group: .sleepMindset,
            title: "Put screens away before bed",
            cendiLine: "An hour off your phone and you'll drift off faster tonight.",
            steps: [
                "Put your phone on charge out of reach 30–60 minutes before bed.",
                "Read, stretch or listen to something calm instead.",
                "Can't manage an hour? Start with 15 minutes."
            ],
            minutes: 5,
            cadence: .daily,
            slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep, .confidence],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/04-sleep.md#blue-light",
            reviewIDs: ["R-36"],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.cool-dark-room",
            group: .sleepMindset,
            title: "Make your room cool and dark",
            cendiLine: "A cool, dark room is the easiest upgrade to your sleep.",
            steps: [
                "Aim for a cool room, around 16–19 °C (60s °F).",
                "Block light with curtains or an eye mask.",
                "Cover or remove glowing lights; use earplugs if it's noisy."
            ],
            minutes: 10,
            cadence: .oneOff,
            slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/04-sleep.md#environment",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.warm-shower",
            group: .sleepMindset,
            title: "Take a warm shower at night",
            cendiLine: "Warm up now, cool down after, and sleep comes easier.",
            steps: [
                "Take a warm shower or bath 1–2 hours before bed.",
                "Keep the bedroom cool afterwards."
            ],
            minutes: 10,
            cadence: .daily,
            slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/04-sleep.md#sleep-improving-habits",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.slow-breathing",
            group: .sleepMindset,
            title: "Breathe slowly before bed",
            cendiLine: "Five slow minutes and your mind lets go of the day.",
            steps: [
                "Lie down or sit comfortably with the lights low.",
                "Breathe in for 4 counts, out for 6, for 5 minutes."
            ],
            minutes: 5,
            cadence: .daily,
            slot: .evening,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep, .confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/04-sleep.md#sleep-improving-habits",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.short-nap",
            group: .sleepMindset,
            title: "Keep naps short and early",
            cendiLine: "A quick nap recharges you without wrecking tonight's sleep.",
            steps: [
                "Only nap if you feel the afternoon dip.",
                "Keep it to about 20 minutes, between 1 and 3 PM.",
                "Skip naps in the late afternoon."
            ],
            minutes: 20,
            cadence: .daily,
            slot: .daytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/04-sleep.md#napping",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.bad-night-reset",
            group: .sleepMindset,
            title: "Shrug off a bad night",
            cendiLine: "One rough night won't undo your progress. Keep the rhythm.",
            steps: [
                "Get up at your usual time anyway; skip the long lie-in.",
                "Get daylight and keep caffeine early.",
                "Worrying about sleep makes it worse; consistency wins over weeks."
            ],
            minutes: 1,
            cadence: .daily,
            slot: .morning,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep, .confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/04-sleep.md#mindset",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "sleep.apnea-signs",
            group: .sleepMindset,
            title: "Know the signs of sleep apnea",
            cendiLine: "If you wake up tired every day, it's worth a check. You deserve real rest.",
            steps: [
                "Signs: loud snoring, pauses or gasps in your sleep, waking tired after enough hours.",
                "Ask anyone you share a room with if they notice them.",
                "If they sound familiar, see a doctor; they can arrange a sleep test."
            ],
            minutes: 3,
            cadence: .oneOff,
            slot: .anytime,
            pillars: [.miscellaneous],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: true,
            source: "topics/04-sleep.md#sleep-apnea",
            reviewIDs: [],
            caution: "Get checked before trying other sleep fixes. Very sleepy while driving? Don't drive, and see a doctor soon."
        ),
        KnowledgeTask(
            id: "sleep.sleep-aid-caution",
            group: .sleepMindset,
            title: "Ask before taking sleep aids",
            cendiLine: "Good habits come first. Pills and supplements are a doctor's call.",
            steps: [
                "Don't use melatonin or sleep supplements as a nightly habit.",
                "Thinking about one? Check with a doctor or pharmacist first.",
                "Sleep still bad for weeks despite good habits? See a GP."
            ],
            minutes: 2,
            cadence: .oneOff,
            slot: .anytime,
            pillars: [],
            metricKeys: [],
            goals: [.sleep],
            changeability: .trainable,
            evidence: .established,
            isSafety: true,
            source: "topics/04-sleep.md#melatonin",
            reviewIDs: ["R-02"],
            caution: "Under 18, or on other medicines? Always talk to a doctor before any sleep aid."
        ),

        // MARK: Mindset and confidence

        KnowledgeTask(
            id: "mind.phone-free-morning",
            group: .sleepMindset,
            title: "Skip your phone for 10 minutes",
            cendiLine: "Start the day on your terms, not your feed's.",
            steps: [
                "Leave your phone alone for the first 10 minutes after waking.",
                "Stand up, stretch tall and get some light instead."
            ],
            minutes: 10,
            cadence: .daily,
            slot: .morning,
            pillars: [],
            metricKeys: [],
            goals: [.confidence, .sleep],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#daily-protocol",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.anchor-habit",
            group: .sleepMindset,
            title: "Do your anchor habit",
            cendiLine: "One small win every day, whatever your mood. That's how momentum starts.",
            steps: [
                "Pick one: make your bed, get daylight, or eat one real meal at a table.",
                "Do it every day, even on low days."
            ],
            minutes: 5,
            cadence: .daily,
            slot: .morning,
            pillars: [],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#phase-1--emergency-protocol",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.outdoor-walk",
            group: .sleepMindset,
            title: "Take a 20-minute walk outside",
            cendiLine: "Fresh air, a clear head, and your steps go up too.",
            steps: [
                "Walk outside for 20 minutes.",
                "Leave headphones off for the first 10; just notice what's around you."
            ],
            minutes: 20,
            cadence: .daily,
            slot: .daytime,
            pillars: [.angularity],
            metricKeys: [],
            goals: [.confidence, .fitness],
            changeability: .trainable,
            evidence: .established,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#phase-1--emergency-protocol",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.micro-interaction",
            group: .sleepMindset,
            title: "Have one small chat",
            cendiLine: "Each little hello makes the next one easier. You're building ease.",
            steps: [
                "Say one real sentence to someone today: a cashier, classmate, neighbour.",
                "Eye contact and a smile are enough to start.",
                "Awkward is fine. It still counts."
            ],
            minutes: 2,
            cadence: .daily,
            slot: .daytime,
            pillars: [],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#phase-3--building-social-momentum",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.finish-one-task",
            group: .sleepMindset,
            title: "Finish one task fully",
            cendiLine: "Done beats perfect. One finished thing and you're ahead today.",
            steps: [
                "Pick one task you've been putting off.",
                "Do it start to finish before anything else optional."
            ],
            minutes: 20,
            cadence: .daily,
            slot: .daytime,
            pillars: [],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#daily-protocol",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.screen-limit",
            group: .sleepMindset,
            title: "Set a limit on one app",
            cendiLine: "Win back an hour a day and spend it on your glow-up.",
            steps: [
                "Open Screen Time and pick the app that eats most of your day.",
                "Set a daily limit you can actually keep.",
                "Move it off your home screen."
            ],
            minutes: 3,
            cadence: .oneOff,
            slot: .anytime,
            pillars: [],
            metricKeys: [],
            goals: [.confidence, .sleep],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#phase-1--emergency-protocol",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.evening-review",
            group: .sleepMindset,
            title: "Review your day in 2 minutes",
            cendiLine: "Notice your wins. They're bigger than you think.",
            steps: [
                "What went well with people today?",
                "What did you avoid? Pick one small way to face it tomorrow."
            ],
            minutes: 2,
            cadence: .daily,
            slot: .evening,
            pillars: [],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable,
            evidence: .mixed,
            isSafety: false,
            source: "topics/03-mindset-confidence.md#daily-protocol",
            reviewIDs: [],
            caution: nil
        ),
        KnowledgeTask(
            id: "mind.low-mood-help",
            group: .sleepMindset,
            title: "Get support for low mood",
            cendiLine: "Feeling low isn't a flaw. Talking to someone is a strong move.",
            steps: [
                "Low most days for 2 weeks or more, or lost interest in things you enjoyed? See a GP.",
                "Tell someone you trust how you've been feeling.",
                "Thoughts of hurting yourself? Call your local emergency number or a crisis line now."
            ],
            minutes: 5,
            cadence: .oneOff,
            slot: .anytime,
            pillars: [],
            metricKeys: [],
            goals: [.confidence],
            changeability: .trainable,
            evidence: .established,
            isSafety: true,
            source: "topics/03-mindset-confidence.md#the-depressionisolation-loop",
            reviewIDs: [],
            caution: "Habits in this app help, but they're no substitute for a doctor or therapist."
        )
    ]
}
