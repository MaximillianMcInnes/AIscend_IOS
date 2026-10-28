//
//  ProtocolStackModels.swift
//  AIscend
//

import Foundation

enum ProtocolStackGoal: String, CaseIterable, Codable, Identifiable, Sendable {
    case weightLoss
    case cognition
    case muscleGrowth
    case tanning
    case skinGlow
    case recovery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weightLoss:
            "Weight Loss"
        case .cognition:
            "Cognitive Performance"
        case .muscleGrowth:
            "Muscle Growth"
        case .tanning:
            "Tanning"
        case .skinGlow:
            "Skin / Glow"
        case .recovery:
            "Recovery"
        }
    }
}

enum ProtocolStackAccent: String, Codable, Sendable {
    case blue
    case green
    case purple
    case amber
    case red
}

struct ProtocolStackTrackingSignal: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var metricType: MetricType?
    var unit: String
    var prompt: String
}

struct ProtocolStackTemplate: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var goal: ProtocolStackGoal
    var symbol: String
    var accent: ProtocolStackAccent
    var overview: String
    var tags: [String]
    var trackingSignals: [ProtocolStackTrackingSignal]
    var checklistItems: [String]
    var protocolIdeaNames: [String]
    var safetyNotes: [String]

    static let all: [ProtocolStackTemplate] = [
        ProtocolStackTemplate(
            id: "weight-loss",
            title: "Weight Loss Tracker",
            goal: .weightLoss,
            symbol: "scalemass.fill",
            accent: .green,
            overview: "A tracking workspace for appetite, body metrics, training consistency, hydration, and GLP-1 or supplement logs the user already chooses to track.",
            tags: ["Appetite", "Body metrics", "Hydration", "GLP-1"],
            trackingSignals: [
                ProtocolStackTrackingSignal(id: "weight", title: "Bodyweight", metricType: .weight, unit: "lb", prompt: "Log morning bodyweight"),
                ProtocolStackTrackingSignal(id: "waist", title: "Waist", metricType: .waist, unit: "in", prompt: "Update waist measurement"),
                ProtocolStackTrackingSignal(id: "hunger", title: "Hunger", metricType: .hunger, unit: "/10", prompt: "Rate hunger"),
                ProtocolStackTrackingSignal(id: "appetite", title: "Appetite", metricType: .appetite, unit: "/10", prompt: "Rate appetite")
            ],
            checklistItems: ["Log bodyweight", "Rate hunger and appetite", "Check hydration", "Review any active protocol due today"],
            protocolIdeaNames: ["Semaglutide", "Tirzepatide", "Retatrutide", "Berberine", "Electrolytes"],
            safetyNotes: [
                "Educational tracking only; AIscend does not recommend weight-loss compounds or dosing.",
                "Rapid weight change, persistent nausea, dizziness, or dehydration should be reviewed with a qualified clinician."
            ]
        ),
        ProtocolStackTemplate(
            id: "cognition",
            title: "Cognitive Performance Tracker",
            goal: .cognition,
            symbol: "brain.head.profile",
            accent: .blue,
            overview: "A signal board for focus, sleep, mood, energy, training load, and nootropic or supplement logs the user wants to observe.",
            tags: ["Focus", "Sleep", "Energy", "Nootropics"],
            trackingSignals: [
                ProtocolStackTrackingSignal(id: "focus", title: "Focus", metricType: .focus, unit: "/10", prompt: "Rate focus"),
                ProtocolStackTrackingSignal(id: "sleep", title: "Sleep", metricType: .sleep, unit: "h", prompt: "Log sleep"),
                ProtocolStackTrackingSignal(id: "energy", title: "Energy", metricType: .energy, unit: "/10", prompt: "Rate energy"),
                ProtocolStackTrackingSignal(id: "mood", title: "Mood", metricType: .mood, unit: "/10", prompt: "Rate mood")
            ],
            checklistItems: ["Rate focus", "Log sleep", "Check energy", "Capture notes on what helped or hurt attention"],
            protocolIdeaNames: ["Creatine", "Caffeine", "L-Theanine", "Magnesium Glycinate", "Omega-3"],
            safetyNotes: [
                "Educational tracking only; AIscend does not recommend cognitive enhancers or stimulant use.",
                "Sleep disruption, anxiety, chest symptoms, or mood changes should be discussed with a qualified clinician."
            ]
        ),
        ProtocolStackTemplate(
            id: "muscle-growth",
            title: "Muscle Growth Tracker",
            goal: .muscleGrowth,
            symbol: "figure.strengthtraining.traditional",
            accent: .purple,
            overview: "A training-oriented tracker for bodyweight, gym performance, soreness, sleep, recovery, and supplement or hormone logs the user already tracks.",
            tags: ["Training", "Strength", "Recovery", "Body metrics"],
            trackingSignals: [
                ProtocolStackTrackingSignal(id: "gym-performance", title: "Gym Performance", metricType: .gymPerformance, unit: "/10", prompt: "Rate gym performance"),
                ProtocolStackTrackingSignal(id: "soreness", title: "Soreness", metricType: .soreness, unit: "/10", prompt: "Rate soreness"),
                ProtocolStackTrackingSignal(id: "sleep", title: "Sleep", metricType: .sleep, unit: "h", prompt: "Log sleep"),
                ProtocolStackTrackingSignal(id: "weight", title: "Bodyweight", metricType: .weight, unit: "lb", prompt: "Log bodyweight")
            ],
            checklistItems: ["Rate gym performance", "Rate soreness", "Log sleep", "Review active protocol timing"],
            protocolIdeaNames: ["Creatine", "Protein Intake", "Electrolytes", "Testosterone Cypionate", "Vitamin D3"],
            safetyNotes: [
                "Educational tracking only; AIscend does not recommend hormones, compounds, or performance-enhancing drug use.",
                "Hormone-related tracking should be reviewed with appropriate bloodwork and qualified medical supervision."
            ]
        ),
        ProtocolStackTemplate(
            id: "tanning",
            title: "Tanning Tracker",
            goal: .tanning,
            symbol: "sun.max.fill",
            accent: .amber,
            overview: "A conservative tracking surface for sun exposure notes, skin response, hydration, progress photos, and any user-entered tanning-related protocol logs.",
            tags: ["Skin response", "Sun exposure", "Photos", "Hydration"],
            trackingSignals: [
                ProtocolStackTrackingSignal(id: "skin-score", title: "Skin Response", metricType: .skinScore, unit: "/100", prompt: "Log skin response"),
                ProtocolStackTrackingSignal(id: "water", title: "Hydration", metricType: .water, unit: "ml", prompt: "Check hydration"),
                ProtocolStackTrackingSignal(id: "custom", title: "Exposure Notes", metricType: .custom, unit: "note", prompt: "Add exposure notes")
            ],
            checklistItems: ["Log skin response", "Add exposure notes", "Check hydration", "Review any irritation or sensitivity"],
            protocolIdeaNames: ["Melanotan II", "SPF Routine", "Aloe Vera", "Electrolytes"],
            safetyNotes: [
                "Educational tracking only; AIscend does not recommend tanning compounds or unsafe UV exposure.",
                "New, changing, painful, or irritated skin findings should be reviewed with a qualified clinician."
            ]
        ),
        ProtocolStackTemplate(
            id: "skin-glow",
            title: "Skin / Glow Tracker",
            goal: .skinGlow,
            symbol: "sparkles",
            accent: .red,
            overview: "A glow-up tracker for skin score, hydration, sleep, mood, side effects, skincare adherence, and user-entered supplement or skincare protocol logs.",
            tags: ["Skin", "Hydration", "Sleep", "Skincare"],
            trackingSignals: [
                ProtocolStackTrackingSignal(id: "skin-score", title: "Skin Score", metricType: .skinScore, unit: "/100", prompt: "Log skin score"),
                ProtocolStackTrackingSignal(id: "water", title: "Water", metricType: .water, unit: "ml", prompt: "Check water"),
                ProtocolStackTrackingSignal(id: "sleep", title: "Sleep", metricType: .sleep, unit: "h", prompt: "Log sleep"),
                ProtocolStackTrackingSignal(id: "mood", title: "Mood", metricType: .mood, unit: "/10", prompt: "Rate mood")
            ],
            checklistItems: ["Log skin score", "Check hydration", "Log sleep", "Note irritation or side effects"],
            protocolIdeaNames: ["Skincare Routine", "GHK-Cu", "Vitamin D3", "Omega-3", "Electrolytes"],
            safetyNotes: [
                "Educational tracking only; AIscend does not recommend prescription skincare, compounds, or supplement use.",
                "Severe irritation, acne medication side effects, or skin changes should be reviewed with a qualified clinician."
            ]
        ),
        ProtocolStackTemplate(
            id: "recovery",
            title: "Recovery Tracker",
            goal: .recovery,
            symbol: "cross.case.fill",
            accent: .blue,
            overview: "A recovery log for soreness, sleep, pain notes, energy, mobility context, and user-entered peptide or supplement tracking.",
            tags: ["Soreness", "Sleep", "Energy", "Rehab"],
            trackingSignals: [
                ProtocolStackTrackingSignal(id: "soreness", title: "Soreness", metricType: .soreness, unit: "/10", prompt: "Rate soreness"),
                ProtocolStackTrackingSignal(id: "sleep", title: "Sleep", metricType: .sleep, unit: "h", prompt: "Log sleep"),
                ProtocolStackTrackingSignal(id: "energy", title: "Energy", metricType: .energy, unit: "/10", prompt: "Rate energy"),
                ProtocolStackTrackingSignal(id: "custom", title: "Recovery Notes", metricType: .custom, unit: "note", prompt: "Add recovery notes")
            ],
            checklistItems: ["Rate soreness", "Log sleep", "Add recovery notes", "Review any active protocol due today"],
            protocolIdeaNames: ["BPC-157", "TB-500", "Collagen", "Creatine", "Electrolytes"],
            safetyNotes: [
                "Educational tracking only; AIscend does not recommend recovery peptides or treatment plans.",
                "Pain, injury, swelling, or function loss should be assessed by a qualified clinician."
            ]
        )
    ]
}
