//
//  GlowPlanModels.swift
//  AIscend
//
//  The day-by-day glow-up plan: a persisted, dated programme built from a
//  curated catalogue. Scan observations, user preferences and general
//  foundations are kept distinct so every task can explain why it exists.
//  Skincare is deliberately out of scope; the Skin Labs routine owns it.
//

import Foundation

// MARK: - Classification

enum GlowPlanEvidenceClass: String, Codable, Hashable, Sendable {
    case establishedHealthGuidance
    case styleExperiment
    case limitedEvidence

    var title: String {
        switch self {
        case .establishedHealthGuidance: "Health guidance"
        case .styleExperiment: "Style experiment"
        case .limitedEvidence: "Limited evidence"
        }
    }
}

enum GlowPlanActionKind: String, Codable, Hashable, Sendable {
    case dailyHabit
    case weeklyMaintenance
    case monthlyReview
    case oneOff
    case appointment
}

enum GlowPlanCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case foundations
    case hair
    case brows
    case facialHair
    case smile
    case posture
    case movement
    case style
    case glasses
    case review

    var title: String {
        switch self {
        case .foundations: "Foundations"
        case .hair: "Hair"
        case .brows: "Brows"
        case .facialHair: "Facial hair"
        case .smile: "Smile care"
        case .posture: "Posture"
        case .movement: "Movement"
        case .style: "Clothes & colour"
        case .glasses: "Glasses"
        case .review: "Review"
        }
    }

    var symbol: String {
        switch self {
        case .foundations: "sparkles"
        case .hair: "scissors"
        case .brows: "eye"
        case .facialHair: "mustache"
        case .smile: "mouth"
        case .posture: "figure.stand"
        case .movement: "figure.strengthtraining.traditional"
        case .style: "tshirt"
        case .glasses: "eyeglasses"
        case .review: "checklist"
        }
    }
}

enum GlowPlanSlot: String, Codable, CaseIterable, Hashable, Sendable {
    case morning
    case daytime
    case evening
    case appointment

    var title: String {
        switch self {
        case .morning: "Morning"
        case .daytime: "Daytime"
        case .evening: "Evening"
        case .appointment: "Appointments & projects"
        }
    }

    var sortRank: Int {
        switch self {
        case .morning: 0
        case .daytime: 1
        case .evening: 2
        case .appointment: 3
        }
    }
}

/// Why an action is in the plan. Only `scanAndPreference` may claim "Based on your scan".
enum GlowPlanBasis: String, Codable, Hashable, Sendable {
    case scanAndPreference
    case preference
    case general

    var label: String {
        switch self {
        case .scanAndPreference: "Based on your scan"
        case .preference: "Based on your goals"
        case .general: "General habit"
        }
    }
}

enum GlowPlanCost: String, Codable, Hashable, Sendable {
    case free
    case usesWhatYouHave
    case lowCost
    case appointmentFee

    var title: String {
        switch self {
        case .free: "Free"
        case .usesWhatYouHave: "Uses what you have"
        case .lowCost: "Low cost"
        case .appointmentFee: "Appointment fee"
        }
    }

    var requiresSpending: Bool {
        self == .lowCost || self == .appointmentFee
    }
}

// MARK: - Recurrence

enum GlowPlanRecurrenceAnchor: String, Codable, Hashable, Sendable {
    /// Fixed calendar dates (daily, weekly weekday, calendar month day).
    case calendar
    /// Next due date counts from the last completion.
    case completion
    /// Next due date counts from a confirmed appointment date.
    case appointment
}

enum GlowPlanRecurrenceRule: Codable, Hashable, Sendable {
    case once
    case daily
    /// Gregorian weekday numbers (1 = Sunday … 7 = Saturday).
    case weekly(weekdays: [Int])
    /// A calendar-month rule; clamps to the last day of short months.
    case monthlyOnDay(Int)
    /// An elapsed-day interval, anchored to completion or an appointment.
    case everyDays(Int)
}

struct GlowPlanRecurrence: Codable, Hashable, Sendable {
    var rule: GlowPlanRecurrenceRule
    var anchor: GlowPlanRecurrenceAnchor?
    /// For `.appointment` anchors: the action whose confirmed date starts the interval.
    var anchorActionID: String?

    static let once = GlowPlanRecurrence(rule: .once, anchor: nil)
    static let daily = GlowPlanRecurrence(rule: .daily, anchor: .calendar)

    static func weekly(_ weekdays: [Int]) -> GlowPlanRecurrence {
        GlowPlanRecurrence(rule: .weekly(weekdays: weekdays), anchor: .calendar)
    }

    static func monthly(day: Int) -> GlowPlanRecurrence {
        GlowPlanRecurrence(rule: .monthlyOnDay(day), anchor: .calendar)
    }

    static func everyDays(_ days: Int, from anchor: GlowPlanRecurrenceAnchor, action: String? = nil) -> GlowPlanRecurrence {
        GlowPlanRecurrence(rule: .everyDays(days), anchor: anchor, anchorActionID: action)
    }

    var isOneOff: Bool {
        if case .once = rule { return true }
        return false
    }

    var cadenceText: String {
        switch rule {
        case .once:
            return "Once"
        case .daily:
            return "Every day"
        case .weekly(let weekdays):
            let names = weekdays.sorted().map { GlowPlanDates.weekdayName($0) }
            return names.count == 1 ? "Every \(names[0])" : "Every " + names.joined(separator: " and ")
        case .monthlyOnDay(let day):
            return "Monthly, on day \(day) (or the month's last day)"
        case .everyDays(let days):
            switch anchor {
            case .appointment: return "About \(days) days after your appointment, then as agreed"
            default: return "About every \(days) days, counted from when you last did it"
            }
        }
    }
}

// MARK: - Scan observations

enum GlowPlanQualityFlag: String, Codable, CaseIterable, Hashable, Sendable {
    case tilted
    case blurred
    case occluded
    case lighting
    case closeUp
    case lowConfidence

    var explanation: String {
        switch self {
        case .tilted: "your head was turned or tilted"
        case .blurred: "the photo was blurred"
        case .occluded: "part of your face was hidden"
        case .lighting: "the lighting was uneven or too dark"
        case .closeUp: "the camera was very close"
        case .lowConfidence: "the scan model reported low confidence"
        }
    }
}

/// One scan field the plan may use, with provenance and any reason it can't be trusted.
struct GlowPlanObservation: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let scanID: String
    /// The backend JSON path, e.g. `front_profile.eyes.eyebrows_colour`.
    let field: String
    /// The backend's literal value.
    let value: String
    let label: String
    /// Only set when the scan model actually reported one.
    let confidence: Double?
    let qualityFlags: [GlowPlanQualityFlag]

    var isUsable: Bool { qualityFlags.isEmpty }

    var unusableReason: String? {
        guard let first = qualityFlags.first else { return nil }
        return "\(label) couldn't be used because \(first.explanation)."
    }

    var plainReading: String {
        "Your scan read \(label.lowercased()) as “\(value)”."
    }
}

enum GlowPlanScanStatus: String, Codable, Hashable, Sendable {
    case none
    case usable
    /// Usable overall, but some observations were excluded for quality.
    case limited
    /// Too poor to personalise anything from.
    case unusable
}

struct GlowPlanScanAssessment: Codable, Hashable, Sendable {
    let scanID: String
    /// The stored scan version (fingerprint) every scan-based action points back to.
    let scanVersion: String
    let scannedAt: Date?
    let status: GlowPlanScanStatus
    let flags: [GlowPlanQualityFlag]
    let observations: [GlowPlanObservation]

    var usableObservations: [GlowPlanObservation] {
        observations.filter(\.isUsable)
    }

    var excludedObservations: [GlowPlanObservation] {
        observations.filter { !$0.isUsable }
    }

    func usable(_ field: String) -> GlowPlanObservation? {
        usableObservations.first { $0.field == field }
    }

    func observation(id: String) -> GlowPlanObservation? {
        observations.first { $0.id == id }
    }
}

// MARK: - Preferences (progressive intake)

enum GlowPlanPresentation: String, Codable, CaseIterable, Hashable, Sendable {
    case sharper, softer, traditionallyMasculine, androgynous, polished

    var title: String {
        switch self {
        case .sharper: "Sharper, more angular"
        case .softer: "Softer"
        case .traditionallyMasculine: "Traditionally masculine"
        case .androgynous: "Androgynous"
        case .polished: "Polished"
        }
    }
}

enum GlowPlanPriority: String, Codable, CaseIterable, Hashable, Sendable {
    case hair, brows, facialHair, smile, clothes, glasses, fitness, presentation

    var title: String {
        switch self {
        case .hair: "Hair"
        case .brows: "Brows"
        case .facialHair: "Facial hair"
        case .smile: "Smile care"
        case .clothes: "Clothes"
        case .glasses: "Glasses"
        case .fitness: "General fitness"
        case .presentation: "Posture & presentation"
        }
    }

    var symbol: String {
        switch self {
        case .hair: "scissors"
        case .brows: "eye"
        case .facialHair: "mustache"
        case .smile: "mouth"
        case .clothes: "tshirt"
        case .glasses: "eyeglasses"
        case .fitness: "figure.run"
        case .presentation: "figure.stand"
        }
    }
}

enum GlowPlanHairTexture: String, Codable, CaseIterable, Hashable, Sendable {
    case straight, wavy, curly, coily

    var title: String { rawValue.capitalized }
}

enum GlowPlanHairLength: String, Codable, CaseIterable, Hashable, Sendable {
    case shaved, short, medium, long

    var title: String { rawValue.capitalized }

    /// A starting interval to *review* whether a trim is needed, not a haircut schedule.
    var trimReviewDays: Int {
        switch self {
        case .shaved: 14
        case .short: 28
        case .medium: 42
        case .long: 70
        }
    }
}

enum GlowPlanStylingTolerance: String, Codable, CaseIterable, Hashable, Sendable {
    case minimal, some, enjoys

    var title: String {
        switch self {
        case .minimal: "As little as possible"
        case .some: "A few minutes is fine"
        case .enjoys: "I enjoy styling"
        }
    }
}

enum GlowPlanFacialHair: String, Codable, CaseIterable, Hashable, Sendable {
    case none, light, full

    var title: String {
        switch self {
        case .none: "None / doesn't grow"
        case .light: "Some growth"
        case .full: "Full growth"
        }
    }
}

enum GlowPlanFacialHairStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case cleanShaven, stubble, shortBeard, longerBeard

    var title: String {
        switch self {
        case .cleanShaven: "Clean-shaven"
        case .stubble: "Stubble"
        case .shortBeard: "Short beard"
        case .longerBeard: "Longer beard"
        }
    }

    /// Starting maintenance interval; the user adjusts it from real growth.
    var maintenanceDays: Int {
        switch self {
        case .cleanShaven: 2
        case .stubble: 3
        case .shortBeard: 7
        case .longerBeard: 14
        }
    }
}

enum GlowPlanAgeBand: String, Codable, CaseIterable, Hashable, Sendable {
    case under18, age18to24, age25to34, age35to49, age50plus

    var title: String {
        switch self {
        case .under18: "Under 18"
        case .age18to24: "18–24"
        case .age25to34: "25–34"
        case .age35to49: "35–49"
        case .age50plus: "50+"
        }
    }

    var isAdult: Bool { self != .under18 }
}

enum GlowPlanBudget: String, Codable, CaseIterable, Hashable, Sendable {
    case none, low, moderate

    var title: String {
        switch self {
        case .none: "Nothing — free actions only"
        case .low: "A little, for small items"
        case .moderate: "Some, including an appointment"
        }
    }
}

enum GlowPlanCapacity: String, Codable, CaseIterable, Hashable, Sendable {
    case low, standard

    var title: String {
        switch self {
        case .low: "Low-time mode"
        case .standard: "Standard"
        }
    }
}

enum GlowPlanBrowLook: String, Codable, CaseIterable, Hashable, Sendable {
    case moreDefined, natural, unsure

    var title: String {
        switch self {
        case .moreDefined: "More defined"
        case .natural: "Keep them natural"
        case .unsure: "Not sure yet"
        }
    }
}

enum GlowPlanExistingHabit: String, Codable, CaseIterable, Hashable, Sendable {
    case brushesTwiceDaily, cleansBetweenTeeth, windDownRoutine, regularExercise

    var title: String {
        switch self {
        case .brushesTwiceDaily: "I already brush twice a day"
        case .cleansBetweenTeeth: "I already clean between my teeth"
        case .windDownRoutine: "I already have a wind-down routine"
        case .regularExercise: "I already exercise regularly"
        }
    }
}

/// Only asked when a proposed action makes it relevant.
enum GlowPlanExclusion: String, Codable, CaseIterable, Hashable, Sendable {
    case dyeReaction, irritatedEyeArea, jawPain, exerciseRestriction, recentProcedure

    var title: String {
        switch self {
        case .dyeReaction: "I've reacted to hair or brow dye"
        case .irritatedEyeArea: "My eye area is often irritated"
        case .jawPain: "I have jaw pain or clicking"
        case .exerciseRestriction: "I've been told to limit exercise"
        case .recentProcedure: "I've had a recent procedure on my face"
        }
    }
}

struct GlowPlanPreferences: Codable, Hashable, Sendable {
    var presentation: Set<GlowPlanPresentation> = []
    var customPresentation = ""
    var priorities: Set<GlowPlanPriority> = []
    var hairTexture: GlowPlanHairTexture?
    var hairLength: GlowPlanHairLength?
    var stylingTolerance: GlowPlanStylingTolerance = .some
    var hasProtectiveStyle = false
    var facialHair: GlowPlanFacialHair?
    var wantsFacialHair: Bool?
    var facialHairStyle: GlowPlanFacialHairStyle?
    var facialHairAllowed = true
    var ageBand: GlowPlanAgeBand?
    var dailyMinutes = 10
    var weeklyProjectMinutes = 60
    /// Nil means unknown: paid steps are excluded until the user states a budget.
    var budget: GlowPlanBudget?
    var currencyCode: String = Locale.current.currency?.identifier ?? "GBP"
    var existingHabits: Set<GlowPlanExistingHabit> = []
    var exclusions: Set<GlowPlanExclusion> = []
    var browLook: GlowPlanBrowLook?
    var reversibleCosmeticsOK: Bool?
    var tintInterest: Bool?
    var hasBarberAccess: Bool?
    var hasBrowProfessionalAccess: Bool?
    var wearsGlasses: Bool?
    var movementOptIn = false
    /// Gregorian weekday (1 = Sunday) for weekly maintenance.
    var maintenanceWeekday = 1
    var capacity: GlowPlanCapacity = .standard
    var completedIntake = false

    /// Preference ids from onboarding goals, kept separate from intake answers.
    var onboardingGoalIDs: Set<String> = []

    var isAdult: Bool { ageBand?.isAdult == true }
    var isMinor: Bool { ageBand == .under18 }
    /// A small stated time budget should behave like the explicit low-capacity choice.
    /// Keeping this derived avoids letting the intake copy and scheduler disagree.
    var usesLowTimeScheduling: Bool {
        capacity == .low || dailyMinutes < 10 || weeklyProjectMinutes < 30
    }

    /// Stable fingerprint for the idempotent generation key. Sets are sorted, because their
    /// iteration order (and so plain JSON encoding) changes between launches.
    var fingerprint: String {
        func sorted<T: RawRepresentable>(_ set: Set<T>) -> String where T.RawValue == String {
            set.map(\.rawValue).sorted().joined(separator: ",")
        }
        func text<T>(_ value: T?) -> String { value.map { "\($0)" } ?? "-" }
        let parts: [String] = [
            sorted(presentation), customPresentation, sorted(priorities),
            text(hairTexture?.rawValue), text(hairLength?.rawValue), stylingTolerance.rawValue, String(hasProtectiveStyle),
            text(facialHair?.rawValue), text(wantsFacialHair), text(facialHairStyle?.rawValue), String(facialHairAllowed),
            text(ageBand?.rawValue), String(dailyMinutes), String(weeklyProjectMinutes), text(budget?.rawValue), currencyCode,
            sorted(existingHabits), sorted(exclusions), text(browLook?.rawValue), text(reversibleCosmeticsOK), text(tintInterest),
            text(hasBarberAccess), text(hasBrowProfessionalAccess), text(wearsGlasses), String(movementOptIn),
            String(maintenanceWeekday), capacity.rawValue, String(completedIntake),
            onboardingGoalIDs.sorted().joined(separator: ",")
        ]
        return GlowPlanHash.stable(parts.joined(separator: "|"))
    }
}

// MARK: - Plan

enum GlowPlanMode: String, Codable, Hashable, Sendable {
    case basic
    case personalised
}

enum GlowPlanGenerationStatus: Codable, Hashable, Sendable {
    case idle
    case generating
    case ready
    case failed(String)

    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

enum GlowPlanEntitlement: String, Codable, Hashable, Sendable {
    case granted
    case gated
}

/// A selected template instance with its traceable basis.
struct GlowPlanAction: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let templateID: String
    let templateVersion: Int
    var observationIDs: [String]
    var preferenceIDs: [String]
    var reason: String
    var basis: GlowPlanBasis
    var selected: Bool
    var prerequisiteActionIDs: [String]
    var recurrence: GlowPlanRecurrence
    var estimatedMinutes: Int
    var costAmount: Double?
    var currency: String
    /// Local `yyyy-MM-dd` for one-off steps; nil while waiting on a booking.
    var scheduledDate: String?
    /// A real, user-confirmed appointment date. Never inferred.
    var confirmedAppointmentDate: String?
    var bookingPending: Bool
    var priorityRank: Int
    /// Instruction tailored to the linked observation or preference.
    var personalNote: String?
    /// Steps rewritten for this user (hair texture, chosen style); nil uses the template's.
    var tailoredSteps: [String]?
    var alreadyHandled: Bool
    var removedByUser: Bool
    var userEdited: Bool
    /// Deferred by low-time mode; kept visible in Projects as paused.
    var deferred: Bool

    var isActive: Bool { selected && !removedByUser && !deferred }
}

enum GlowPlanOccurrenceStatus: String, Codable, Hashable, Sendable {
    case pending
    case completed
    case skipped
    case snoozed
    case blocked
    case cancelled
    /// A past daily occurrence nobody did; never carried forward.
    case missed
}

/// The user's decision on a trial, booking or prerequisite.
enum GlowPlanDecision: String, Codable, CaseIterable, Hashable, Sendable {
    case keep, adjust, dislike
    case keepTemporary, seekConsultation, stop
    case booked, pending
    case passed, reaction
    case needed, notNeeded, later
    case done

    var title: String {
        switch self {
        case .keep: "Keep"
        case .adjust: "Adjust"
        case .dislike: "Dislike"
        case .keepTemporary: "Keep it temporary"
        case .seekConsultation: "Ask a professional"
        case .stop: "Stop"
        case .booked: "I booked it"
        case .pending: "Not booked yet"
        case .passed: "No reaction, cleared"
        case .reaction: "I had a reaction"
        case .needed: "Needed"
        case .notNeeded: "Not needed"
        case .later: "Later"
        case .done: "Done"
        }
    }

    /// Whether this decision lets dependent steps go ahead.
    var unlocksDependents: Bool {
        switch self {
        case .dislike, .stop, .reaction, .notNeeded, .keepTemporary, .pending: false
        default: true
        }
    }
}

struct GlowPlanOccurrenceRecord: Codable, Hashable, Sendable {
    let occurrenceID: String
    let actionID: String
    let localDate: String
    var status: GlowPlanOccurrenceStatus
    var completedAt: Date?
    var decision: GlowPlanDecision?
    var snoozedUntil: Date?
    var userEdited: Bool
    var updatedAt: Date
}

/// A rendered task on a specific date.
struct GlowPlanOccurrence: Identifiable, Hashable, Sendable {
    let id: String
    let actionID: String
    let planRevision: Int
    let localDate: String
    let timezone: String
    let slot: GlowPlanSlot
    let status: GlowPlanOccurrenceStatus
    let completedAt: Date?
    let decision: GlowPlanDecision?
    /// An interval task that fell due earlier and is shown once, today.
    let overdueSince: String?

    var isDone: Bool { status == .completed }
    var isClosed: Bool { [.completed, .skipped, .cancelled].contains(status) }
}

struct GlowPlanPriorityExplanation: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let explanation: String
    let basis: GlowPlanBasis
}

struct GlowPlan: Codable, Hashable, Sendable {
    let id: String
    var ownerID: String
    var mode: GlowPlanMode
    var revision: Int
    var generationKey: String
    var scanID: String?
    var scanVersion: String?
    var catalogueVersion: Int
    /// Day 1, local `yyyy-MM-dd`.
    var startDate: String
    var timezoneID: String
    var actions: [GlowPlanAction]
    var records: [String: GlowPlanOccurrenceRecord]
    var chosenPriorities: [GlowPlanPriorityExplanation]
    var assessment: GlowPlanScanAssessment?
    var changeSummary: [String]
    var createdAt: Date
    var updatedAt: Date

    func action(_ id: String) -> GlowPlanAction? {
        actions.first { $0.id == id }
    }

    var activeActions: [GlowPlanAction] {
        actions.filter(\.isActive)
    }
}

// MARK: - Helpers

enum GlowPlanHash {
    /// FNV-1a; stable across launches (Swift's `hashValue` is not).
    static func stable(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

/// Local-date arithmetic. Plans store `yyyy-MM-dd` strings in the user's
/// timezone and step days through the calendar, never by adding seconds,
/// so daylight-saving changes can't duplicate or drop a date.
enum GlowPlanDates {
    static func calendar(timezoneID: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezoneID) ?? .current
        calendar.locale = Locale(identifier: "en_GB")
        return calendar
    }

    static func key(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Noon on the given local date, which exists on every DST transition day.
    static func date(from key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    static func adding(_ days: Int, to key: String, calendar: Calendar) -> String {
        guard let base = date(from: key, calendar: calendar),
              let shifted = calendar.date(byAdding: .day, value: days, to: base) else {
            return key
        }
        return Self.key(for: shifted, calendar: calendar)
    }

    static func days(from start: String, to end: String, calendar: Calendar) -> Int {
        guard let a = date(from: start, calendar: calendar),
              let b = date(from: end, calendar: calendar) else { return 0 }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0
    }

    static func weekday(of key: String, calendar: Calendar) -> Int {
        guard let date = date(from: key, calendar: calendar) else { return 1 }
        return calendar.component(.weekday, from: date)
    }

    static func dayOfMonth(of key: String) -> Int {
        Int(key.split(separator: "-").last ?? "1") ?? 1
    }

    static func daysInMonth(of key: String, calendar: Calendar) -> Int {
        guard let date = date(from: key, calendar: calendar),
              let range = calendar.range(of: .day, in: .month, for: date) else { return 30 }
        return range.count
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        return names[max(0, min(6, weekday - 1))]
    }

    static func shortWeekdayName(_ weekday: Int) -> String {
        String(weekdayName(weekday).prefix(3))
    }

    static func display(_ key: String, calendar: Calendar, style: String = "EEEE d MMMM") -> String {
        guard let date = date(from: key, calendar: calendar) else { return key }
        let formatter = displayFormatter(calendar: calendar, style: style)
        return formatter.string(from: date)
    }

    /// Formatters are expensive to build and this runs for every day row on screen.
    private static let displayFormatterLock = NSLock()
    nonisolated(unsafe) private static var displayFormatters: [String: DateFormatter] = [:]

    private static func displayFormatter(calendar: Calendar, style: String) -> DateFormatter {
        let cacheKey = "\(calendar.identifier)|\(calendar.timeZone.identifier)|\(Locale.current.identifier)|\(style)"
        displayFormatterLock.lock()
        defer { displayFormatterLock.unlock() }
        if let cached = displayFormatters[cacheKey] { return cached }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate(style)
        displayFormatters[cacheKey] = formatter
        return formatter
    }
}
