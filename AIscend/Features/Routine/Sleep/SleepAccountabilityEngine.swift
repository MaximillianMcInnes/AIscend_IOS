//
//  SleepAccountabilityEngine.swift
//  AIscend
//

import SwiftUI

enum SleepSeverity: String, Codable, CaseIterable, Sendable {
    case rested
    case slacking
    case cooked
    case criminal

    var title: String {
        switch self {
        case .rested: "Fully rested"
        case .slacking: "Slacking"
        case .cooked: "Cooked"
        case .criminal: "Criminal"
        }
    }

    var symbol: String {
        switch self {
        case .rested: "moon.zzz.fill"
        case .slacking: "exclamationmark.circle.fill"
        case .cooked: "flame.fill"
        case .criminal: "exclamationmark.octagon.fill"
        }
    }

    var tint: Color {
        switch self {
        case .rested: Color(hex: "61F0B6")
        case .slacking: Color(hex: "FFC857")
        case .cooked: Color(hex: "FF8A3D")
        case .criminal: Color(hex: "FF4D6D")
        }
    }
}

struct SleepAccountability: Equatable, Sendable {
    static let targetMinutes = 510

    let plannedMinutes: Int
    let wakeMinutes: Int
    let severity: SleepSeverity
    let roast: String
    let pushTitle: String
    let pushBody: String

    var deficitMinutes: Int { max(Self.targetMinutes - plannedMinutes, 0) }
    var needsNudge: Bool { severity != .rested }

    /// Minutes-of-day for a bedtime that gives exactly 8.5 hours before wake.
    var suggestedBedMinutes: Int {
        SleepAccountabilityEngine.normalized(wakeMinutes - Self.targetMinutes)
    }

    var plannedLabel: String { SleepAccountabilityEngine.durationLabel(plannedMinutes) }
    var deficitLabel: String { SleepAccountabilityEngine.durationLabel(deficitMinutes) }
}

enum SleepAccountabilityEngine {
    static func evaluate(
        wakeMinutes: Int,
        bedMinutes: Int,
        on date: Date = .now,
        calendar: Calendar = .current
    ) -> SleepAccountability {
        let wake = normalized(wakeMinutes)
        let planned = plannedSleepMinutes(wakeMinutes: wake, bedMinutes: bedMinutes)
        let severity = severity(forPlannedMinutes: planned)
        let suggestedBed = normalized(wake - SleepAccountability.targetMinutes)
        let seed = calendar.ordinality(of: .day, in: .year, for: date) ?? 0

        let context = RoastContext(
            planned: durationLabel(planned),
            deficit: durationLabel(max(SleepAccountability.targetMinutes - planned, 0)),
            bedBy: clockLabel(suggestedBed)
        )

        let roasts = roastLines(for: severity, context: context)
        let pushes = pushLines(for: severity, context: context)
        let push = pushes[seed % pushes.count]

        return SleepAccountability(
            plannedMinutes: planned,
            wakeMinutes: wake,
            severity: severity,
            roast: roasts[seed % roasts.count],
            pushTitle: push.title,
            pushBody: push.body
        )
    }

    static func plannedSleepMinutes(wakeMinutes: Int, bedMinutes: Int) -> Int {
        normalized(wakeMinutes - bedMinutes)
    }

    static func severity(forPlannedMinutes minutes: Int) -> SleepSeverity {
        switch minutes {
        case SleepAccountability.targetMinutes...:
            .rested
        case 450..<SleepAccountability.targetMinutes:
            .slacking
        case 360..<450:
            .cooked
        default:
            .criminal
        }
    }

    static func normalized(_ minutes: Int) -> Int {
        ((minutes % 1440) + 1440) % 1440
    }

    static func durationLabel(_ minutes: Int) -> String {
        let hours = minutes / 60
        let remainder = minutes % 60
        if remainder == 0 { return "\(hours)h" }
        if hours == 0 { return "\(remainder)m" }
        return "\(hours)h \(remainder)m"
    }

    static func clockLabel(_ minutes: Int) -> String {
        let value = normalized(minutes)
        let date = Calendar.current.date(
            from: DateComponents(calendar: .current, hour: value / 60, minute: value % 60)
        ) ?? .now
        return clockFormatter.string(from: date)
    }

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private struct RoastContext {
        let planned: String
        let deficit: String
        let bedBy: String
    }

    private static func roastLines(for severity: SleepSeverity, context c: RoastContext) -> [String] {
        switch severity {
        case .rested:
            [
                "\(c.planned) of sleep. Your skin, your hormones and your jawline thank you. Stay locked in.",
                "\(c.planned) planned. This is what a main character's sleep schedule looks like.",
                "Elite recovery. \(c.planned) a night is how glow-ups actually compound."
            ]
        case .slacking:
            [
                "\(c.planned)? So close, yet your under-eyes still noticed. Bed by \(c.bedBy) and stop leaving \(c.deficit) on the table.",
                "You're \(c.deficit) short every night. That's a free glow-up you're just… declining. Lights out by \(c.bedBy).",
                "\(c.planned) is 'fine' energy. We're not here to be fine. Bed by \(c.bedBy)."
            ]
        case .cooked:
            [
                "\(c.planned) of sleep and you want a jawline? Your cortisol is mewing for you. Bed by \(c.bedBy).",
                "You're running on \(c.planned). Your skin barrier is filing a formal complaint. Fix it: bed by \(c.bedBy).",
                "\(c.deficit) short every night. No serum on earth fixes that. Phone down by \(c.bedBy).",
                "\(c.planned)?? The puffy eyes aren't genetics. It's the scrolling. Bed by \(c.bedBy)."
            ]
        case .criminal:
            [
                "\(c.planned) of sleep is not a routine, it's a cry for help. You're \(c.deficit) short. Bed by \(c.bedBy). Non-negotiable.",
                "\(c.planned)?! Testosterone is packing its bags. Skin is giving 'final boss of fatigue'. Bed by \(c.bedBy).",
                "Scanning your face won't help if you sleep \(c.planned). You're sabotaging your own glow-up. Lights out at \(c.bedBy).",
                "\(c.deficit) of sleep debt every single night. That's not grinding, that's aging on fast-forward. Bed by \(c.bedBy)."
            ]
        }
    }

    /// Notification copy in Cendi's voice: the real planned times, never guilt.
    /// The in-app banner keeps its punchier lines; a push arrives uninvited.
    private static func pushLines(
        for severity: SleepSeverity,
        context c: RoastContext
    ) -> [(title: String, body: String)] {
        switch severity {
        case .rested:
            [("Wind-down time 🌙", "Screens down soon. You’ve planned \(c.planned) tonight.")]
        case .slacking:
            [
                ("Wind-down time 🌙", "You’ve planned \(c.planned). Bed by \(c.bedBy) adds the other \(c.deficit)."),
                ("Free glow-up step", "It’s called sleep. Bed by \(c.bedBy) tonight.")
            ]
        case .cooked, .criminal:
            [
                ("Cendi’s putting the night cap on 🌙", "\(c.planned) planned tonight. Lights out by \(c.bedBy) gets you closer to rested."),
                ("Wind-down time", "Phone on charge, lights low. Bed by \(c.bedBy) is the plan."),
                ("Early night?", "You’re \(c.deficit) short of 8h 30m. Bed by \(c.bedBy) closes the gap.")
            ]
        }
    }
}

extension RoutineLifestyleProfile {
    var sleepAccountability: SleepAccountability? {
        guard let wakeMinutes, let bedMinutes else { return nil }
        return SleepAccountabilityEngine.evaluate(wakeMinutes: wakeMinutes, bedMinutes: bedMinutes)
    }

    /// Sets bedtime so planned sleep is exactly 8.5 hours.
    mutating func applySuggestedBedtime() {
        guard let accountability = sleepAccountability else { return }
        let bed = accountability.suggestedBedMinutes
        bedTimeHour = bed / 60
        bedTimeMinute = bed % 60
    }
}
