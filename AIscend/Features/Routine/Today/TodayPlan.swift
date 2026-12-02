//
//  TodayPlan.swift
//  AIscend
//
//  One view of the day across the three systems that feed it: the lifestyle
//  routine, the glow-up plan and the skin care sessions. Each source keeps its
//  own completion store; this layer only reads them, so the checklist and the
//  guided flow always agree about what is done, skipped or still open.
//

import Combine
import Foundation

// MARK: - Period

enum TodayPlanPeriod: String, CaseIterable, Identifiable, Codable, Sendable {
    case morning
    case daytime
    case evening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Morning"
        case .daytime: "Daytime"
        case .evening: "Evening"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sun.max.fill"
        case .daytime: "sun.haze.fill"
        case .evening: "moon.stars.fill"
        }
    }

    var sortRank: Int {
        switch self {
        case .morning: 0
        case .daytime: 1
        case .evening: 2
        }
    }

    /// Before 5am still counts as the previous evening's routine.
    static func current(at date: Date, calendar: Calendar = .current) -> TodayPlanPeriod {
        switch calendar.component(.hour, from: date) {
        case 5..<12: .morning
        case 12..<17: .daytime
        default: .evening
        }
    }

    init(_ window: RoutineTaskTimeWindow) {
        switch window {
        case .morning: self = .morning
        case .evening: self = .evening
        case .today, .flexible: self = .daytime
        }
    }
}

// MARK: - Item

enum TodayStepKind: String, Sendable {
    case routine
    case glowPlan = "glow_plan"
    case skinCare = "skin_care"
    /// Opt-in care and movement sessions (oral care, neck mobility, wake-up).
    case care
    /// Knowledge catalogue tasks picked for the user's weakest pillars and readings.
    case knowledge

    /// Wake-up and care first, then skin care, glow-up habits and the day's schedule anchors.
    var sortRank: Int {
        switch self {
        case .care: -1
        case .skinCare: 0
        case .glowPlan, .knowledge: 1
        case .routine: 2
        }
    }

    /// Runs in its own full-screen session instead of the guided step page.
    var opensOwnSession: Bool { self == .skinCare || self == .care }
}

/// What kind of activity a step is, for the Today page's sections.
enum TodayPlanSection: String, CaseIterable, Identifiable, Sendable {
    case movement
    case skinCare
    case oralCare
    case habits

    var id: String { rawValue }

    var title: String {
        switch self {
        case .movement: "Movement"
        case .skinCare: "Skin care"
        case .oralCare: "Oral care"
        case .habits: "Daily habits"
        }
    }

    var symbol: String {
        switch self {
        case .movement: "figure.walk"
        case .skinCare: "drop.fill"
        case .oralCare: "mouth.fill"
        case .habits: "checklist"
        }
    }

    /// The area a section works on, for Cendi's "for your skin and smile" line.
    var gainName: String {
        switch self {
        case .movement: "movement"
        case .skinCare: "skin"
        case .oralCare: "smile"
        case .habits: "habits"
        }
    }

    /// Lifestyle routine ids that are movement rather than schedule or food.
    static let movementRoutineIDs: Set<String> = ["movement-breaks", "active-recovery", "posture-reset", "workout-window"]

    static func forGlowPlan(category: String) -> TodayPlanSection {
        switch category {
        case GlowPlanCategory.movement.rawValue, GlowPlanCategory.posture.rawValue: .movement
        case GlowPlanCategory.smile.rawValue: .oralCare
        default: .habits
        }
    }
}

enum TodayStepStatus: String, Sendable {
    case open
    case done
    case skipped
}

/// What a plan item is based on. Only the scan cases may say "scan".
enum TodayPlanBasis: String, Sendable {
    case scan
    case scanAndPreference
    case preference
    case schedule
    case general

    var label: String {
        switch self {
        case .scan: "From your scan"
        case .scanAndPreference: "Based on your scan"
        case .preference: "Based on your goals"
        case .schedule: "Fits your schedule"
        case .general: "General habit"
        }
    }

    var symbol: String {
        switch self {
        case .scan, .scanAndPreference: "viewfinder"
        case .preference: "target"
        case .schedule: "clock"
        case .general: "circle.grid.2x2"
        }
    }
}

struct TodayPlanWhy: Equatable, Sendable {
    let basis: TodayPlanBasis
    let text: String
    /// Plain readings that informed the item, each with its caveat.
    var evidence: [String] = []
    /// How the user can judge whether it is working. Never a promised result.
    var review: String?
}

struct TodayStep: Identifiable, Equatable, Sendable {
    let id: String
    let kind: TodayStepKind
    /// The id in the owning store.
    let sourceID: String
    let title: String
    /// One line on what to do.
    let summary: String
    /// Concise steps; empty when the summary already says it all.
    let instructions: [String]
    let why: TodayPlanWhy
    let period: TodayPlanPeriod
    /// Authored order within the source.
    let order: Int
    let estimatedSeconds: Int
    /// Only set when the source routine defines timed phases for the step.
    let timerSeconds: Int?
    let status: TodayStepStatus
    let analyticsCategory: String
    var groupTitle: String?
    var timeLabel: String?
    var amount: String?
    /// Kept by the short version.
    var isEssential = true
    /// Treatments keep their schedule: the short version never drops them.
    var isTreatment = false
    var isOptional = false
    var materials: [String] = []
    var noPurchaseAlternative: String?
    var safetyNote: String?
    var hasEasierOption = false
    var productKind: TodayProductKind?
    /// A fixed time in the day (a meal, the work block) rather than a step to work through.
    var isScheduleAnchor = false
    /// The user's outcome areas this action directly supports. Empty uses the conservative
    /// section fallback; an action is never assigned from a face score alone.
    var focusAreas: [AnalysisGoal] = []
    var section: TodayPlanSection = .habits

    var isOpen: Bool { status == .open }

    var durationLabel: String {
        if let timeLabel, isScheduleAnchor { return timeLabel }
        let seconds = max(estimatedSeconds, 1)
        if seconds < 60 { return "\(seconds) sec" }
        return "\(Int((Double(seconds) / 60).rounded(.up))) min"
    }

    /// Kept in the short version: essentials, plus any treatment on its schedule.
    var survivesShortVersion: Bool { isTreatment || (isEssential && !isOptional) }

    var rowModel: TodayTaskRowModel {
        TodayTaskRowModel(id: id, title: title, durationLabel: durationLabel, symbol: section.symbol, status: status, isOptional: isOptional)
    }
}

// MARK: - Daily path curation

/// Keeps all source actions in the plan while choosing the small set that today's one-button
/// path is measured against. Overflow becomes optional; it is never deleted or backlogged.
enum TodayPlanCuration {
    static let maximumActionUnits = 5

    private struct Unit {
        let key: String
        let indices: [Int]
        let firstIndex: Int
        let seconds: Int
        let basisRank: Int
        let isEssential: Bool
        let isTreatment: Bool
        let focusAreas: Set<AnalysisGoal>
    }

    static func curate(
        _ items: [TodayStep],
        goals: [AnalysisGoal],
        minuteBudget: Int,
        maximumActionUnits: Int = maximumActionUnits
    ) -> [TodayStep] {
        guard !items.isEmpty else { return [] }
        var result = items

        // Schedule anchors explain the day but are not work the user owes.
        for index in result.indices where result[index].isScheduleAnchor {
            result[index].isOptional = true
        }

        let candidateIndices = result.indices.filter {
            !result[$0].isOptional && !result[$0].isScheduleAnchor
        }
        guard !candidateIndices.isEmpty else { return result }

        var keys: [String] = []
        var grouped: [String: [Int]] = [:]
        for index in candidateIndices {
            let key = actionUnitKey(for: result[index])
            if grouped[key] == nil { keys.append(key) }
            grouped[key, default: []].append(index)
        }

        let units = keys.compactMap { key -> Unit? in
            guard let indices = grouped[key], let firstIndex = indices.first else { return nil }
            let members = indices.map { result[$0] }
            return Unit(
                key: key,
                indices: indices,
                firstIndex: firstIndex,
                seconds: members.reduce(0) { $0 + max($1.estimatedSeconds, 0) },
                basisRank: members.map { basisRank($0.why.basis) }.min() ?? 3,
                isEssential: members.contains(where: \.isEssential),
                isTreatment: members.contains(where: \.isTreatment),
                focusAreas: Set(members.flatMap { focusAreas(for: $0) })
            )
        }
        let ranked = units.sorted(by: isHigherPriority)
        let maxUnits = max(maximumActionUnits, 1)
        let budgetSeconds = max(minuteBudget, 1) * 60
        var selected = Set<String>()
        var selectedSeconds = 0

        func canAdd(_ unit: Unit, allowsOverflow: Bool = false) -> Bool {
            guard !selected.contains(unit.key) else { return false }
            if allowsOverflow { return true }
            guard selected.count < maxUnits else { return false }
            return selected.isEmpty || selectedSeconds + unit.seconds <= budgetSeconds
        }

        func add(_ unit: Unit) {
            guard selected.insert(unit.key).inserted else { return }
            selectedSeconds += unit.seconds
        }

        // A scheduled treatment is not dropped to make the number prettier.
        for unit in ranked where unit.isTreatment {
            if canAdd(unit, allowsOverflow: true) { add(unit) }
        }

        // Give each chosen focus a chance before filling remaining capacity. This keeps a
        // multi-focus plan from turning into five near-identical actions for one area.
        for goal in stableGoals(goals) {
            guard let unit = ranked.first(where: { $0.focusAreas.contains(goal) && canAdd($0) }) else { continue }
            add(unit)
        }

        for unit in ranked where canAdd(unit) {
            add(unit)
        }

        // There is always one clear next action, even when every eligible unit is longer than
        // the stated budget. Its real time remains visible rather than being understated.
        if selected.isEmpty, let first = ranked.first { add(first) }

        for unit in units where !selected.contains(unit.key) {
            for index in unit.indices { result[index].isOptional = true }
        }
        return result
    }

    /// Skin care opens as one guided session, so all its safe substeps consume one path slot.
    static func actionUnitKey(for item: TodayStep) -> String {
        switch item.kind {
        case .skinCare: "skin-care:\(item.period.rawValue)"
        default: item.id
        }
    }

    static func focusAreas(for item: TodayStep) -> [AnalysisGoal] {
        if !item.focusAreas.isEmpty { return item.focusAreas }
        let areas: [AnalysisGoal] = switch item.section {
        case .skinCare: [.skin]
        case .movement: [.jawline, .symmetry, .overallAttractiveness]
        case .oralCare: [.overallAttractiveness]
        case .habits: [.eyes, .skin, .hair, .overallAttractiveness]
        }
        return areas
    }

    private static func stableGoals(_ goals: [AnalysisGoal]) -> [AnalysisGoal] {
        let fallback: [AnalysisGoal] = [.skin, .jawline, .eyes, .hair, .symmetry, .overallAttractiveness]
        var result: [AnalysisGoal] = []
        for goal in goals + fallback where !result.contains(goal) {
            result.append(goal)
            if result.count == 3 { break }
        }
        return result
    }

    private static func basisRank(_ basis: TodayPlanBasis) -> Int {
        switch basis {
        case .scan, .scanAndPreference: 0
        case .preference: 1
        case .general: 2
        case .schedule: 3
        }
    }

    private static func isHigherPriority(_ lhs: Unit, _ rhs: Unit) -> Bool {
        if lhs.isTreatment != rhs.isTreatment { return lhs.isTreatment }
        if lhs.basisRank != rhs.basisRank { return lhs.basisRank < rhs.basisRank }
        if lhs.isEssential != rhs.isEssential { return lhs.isEssential }
        if lhs.seconds != rhs.seconds { return lhs.seconds < rhs.seconds }
        return lhs.firstIndex < rhs.firstIndex
    }
}

/// Explicit feature-to-focus admission. Empty means the action is general context and falls
/// back conservatively; it does not invent a connection from a low face score.
enum TodayPlanFocusAreas {
    static func lifestyle(sourceID: String, section: TodayPlanSection) -> [AnalysisGoal] {
        if section == .movement { return [.jawline, .symmetry, .overallAttractiveness] }
        switch sourceID {
        case "morning-hydration", "hydration-check", "wind-down":
            return [.skin, .eyes]
        case "morning-prime":
            return [.hair, .eyes, .overallAttractiveness]
        default:
            return []
        }
    }

    static func glowPlan(category: GlowPlanCategory) -> [AnalysisGoal] {
        switch category {
        case .hair: [.hair]
        case .brows, .glasses: [.eyes]
        case .facialHair: [.jawline]
        case .posture, .movement: [.jawline, .symmetry, .overallAttractiveness]
        case .smile, .style: [.overallAttractiveness]
        case .foundations, .review: []
        }
    }

    static func care(section: TodayPlanSection) -> [AnalysisGoal] {
        switch section {
        case .movement: [.jawline, .symmetry, .overallAttractiveness]
        case .oralCare: [.overallAttractiveness]
        case .skinCare: [.skin]
        case .habits: []
        }
    }
}

/// Everything a Today row draws. Any task source (lifestyle, glow-up, care, or the
/// knowledge catalogue later) only has to produce one of these.
struct TodayTaskRowModel: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// "4 min", or the time for a schedule anchor ("7:00 AM").
    let durationLabel: String
    /// SF Symbol for the pillar or kind of activity.
    let symbol: String
    let status: TodayStepStatus
    var isOptional = false
}

// MARK: - Summary

struct TodayPlanSummary: Equatable, Sendable {
    /// Items shown today, in the order they should be done.
    let items: [TodayStep]
    /// Items the short version set aside for a fuller day.
    let setAside: [TodayStep]
    let isShortVersion: Bool
    let currentPeriod: TodayPlanPeriod

    static func make(
        items: [TodayStep],
        shortVersion: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> TodayPlanSummary {
        let ordered = items.sorted { lhs, rhs in
            if lhs.period.sortRank != rhs.period.sortRank { return lhs.period.sortRank < rhs.period.sortRank }
            if lhs.kind.sortRank != rhs.kind.sortRank { return lhs.kind.sortRank < rhs.kind.sortRank }
            if lhs.order != rhs.order { return lhs.order < rhs.order }
            return lhs.id < rhs.id
        }
        // A short version with no essentials would hide the whole day, so it only applies
        // when at least one step survives it.
        let isShort = shortVersion && ordered.contains(where: \.survivesShortVersion)
        // Finished steps stay visible in the short version so the day's record is honest.
        let kept = isShort ? ordered.filter { $0.survivesShortVersion || !$0.isOpen } : ordered
        let setAside = isShort ? ordered.filter { !$0.survivesShortVersion && $0.isOpen } : []
        return TodayPlanSummary(
            items: kept,
            setAside: setAside,
            isShortVersion: isShort,
            currentPeriod: .current(at: now, calendar: calendar)
        )
    }

    /// Rows on the page, optional ones included.
    var totalCount: Int { items.count }
    var doneCount: Int { items.filter { $0.status == .done }.count }
    var skippedCount: Int { items.filter { $0.status == .skipped }.count }
    var openCount: Int { items.filter(\.isOpen).count }

    /// Steps the day is measured against: optional ones only once done, so an untouched
    /// extra never holds the day back. A plan of only optional steps counts them all.
    private var countedItems: [TodayStep] {
        let actions = items.filter { !$0.isScheduleAnchor }
        if !actions.isEmpty, actions.allSatisfy(\.isOptional) { return actions }
        return actions.filter { !$0.isOptional || $0.status == .done }
    }

    /// The "of N" in "3 of N done".
    var countedCount: Int { countedItems.count }
    /// Optional steps still open; shown beside the count, never inside it.
    var optionalOpenCount: Int {
        let actions = items.filter { !$0.isScheduleAnchor }
        if countedCount == actions.count { return 0 }
        return actions.filter { $0.isOptional && $0.isOpen }.count
    }

    /// Time left on counted hands-on steps. Schedule anchors (meals, the work block)
    /// aren't routine time, and optional extras aren't owed, so neither inflates it.
    var remainingSeconds: Int {
        countedItems.filter { $0.isOpen && !$0.isScheduleAnchor }.reduce(0) { $0 + $1.estimatedSeconds }
    }

    var hasStarted: Bool { doneCount + skippedCount > 0 }
    /// Nothing owed today (optional extras may still be open).
    var isClosed: Bool { totalCount > 0 && !countedItems.contains(where: \.isOpen) }
    /// Closed with at least one real completion; an all-skipped day isn't "done".
    var isComplete: Bool { isClosed && doneCount > 0 }
    /// Done share of the counted steps. Skips never count as progress.
    var progress: Double { countedCount == 0 ? 0 : Double(doneCount) / Double(countedCount) }

    var periods: [TodayPlanPeriod] {
        TodayPlanPeriod.allCases.filter { period in items.contains { $0.period == period } }
    }

    /// Periods for the checklist: the current one first, then later ones, then earlier.
    var displayPeriods: [TodayPlanPeriod] {
        periodRotation.filter { period in items.contains { $0.period == period } }
    }

    func remainingSeconds(in period: TodayPlanPeriod) -> Int {
        items(in: period).filter { $0.isOpen && !$0.isScheduleAnchor }.reduce(0) { $0 + $1.estimatedSeconds }
    }

    func items(in period: TodayPlanPeriod) -> [TodayStep] {
        items.filter { $0.period == period }
    }

    /// Sections with at least one step, in a fixed order so the page never reshuffles.
    var sections: [TodayPlanSection] {
        TodayPlanSection.allCases.filter { section in items.contains { $0.section == section } }
    }

    /// A section's steps in day order (morning to evening).
    func items(in section: TodayPlanSection) -> [TodayStep] {
        items.filter { $0.section == section }
    }

    func item(id: String) -> TodayStep? {
        items.first { $0.id == id }
    }

    /// The current period first, then later ones, then anything earlier still open.
    private var periodRotation: [TodayPlanPeriod] {
        let all = TodayPlanPeriod.allCases
        let start = currentPeriod.sortRank
        return all.filter { $0.sortRank >= start } + all.filter { $0.sortRank < start }
    }

    /// Open steps in the order the guided flow should take them.
    var guidedQueue: [TodayStep] {
        periodRotation.flatMap { period in items(in: period).filter(\.isOpen) }
    }

    var nextItem: TodayStep? { guidedQueue.first }

    /// The open step after `itemID` in guided order, wrapping round, never `itemID` itself.
    func nextOpen(after itemID: String?) -> TodayStep? {
        let queue = guidedQueue
        guard let itemID else { return queue.first }
        let rotation = periodRotation.flatMap { items(in: $0) }
        guard let index = rotation.firstIndex(where: { $0.id == itemID }) else {
            return queue.first { $0.id != itemID }
        }
        let after = rotation[(index + 1)...] + rotation[..<index]
        return after.first { $0.isOpen && $0.id != itemID }
    }

    /// Open steps left in a period, for the guided flow's "what's next" line.
    func openCount(in period: TodayPlanPeriod) -> Int {
        items(in: period).filter(\.isOpen).count
    }

    /// Cendi's one line on what today is for. Counts time and areas, never promises a result.
    var gainLine: String {
        guard totalCount > 0 else { return "Nothing planned yet. Let's set up your day." }
        if isClosed {
            return isComplete
                ? "That's today done: \(doneCount) \(doneCount == 1 ? "step" : "steps") for your \(Self.areaList(items.filter { $0.status == .done }))."
                : "A day off. Tomorrow's plan starts fresh."
        }
        let open = items.filter { $0.isOpen && !$0.isScheduleAnchor }
        let areas = Self.areaList(open.isEmpty ? items.filter(\.isOpen) : open)
        let seconds = remainingSeconds
        guard seconds > 0 else { return "Just your \(areas) left today." }
        let time = Self.durationText(seconds: seconds)
        return "\(time.prefix(1).uppercased() + time.dropFirst()) for your \(areas) today."
    }

    /// "skin, smile and habits", in a fixed order.
    private static func areaList(_ steps: [TodayStep]) -> String {
        let names = TodayPlanSection.allCases
            .filter { section in steps.contains { $0.section == section } }
            .map(\.gainName)
        switch names.count {
        case 0: return "routine"
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    static func durationText(seconds: Int) -> String {
        guard seconds > 0 else { return "nothing left" }
        if seconds < 60 { return "under a minute" }
        let minutes = Int((Double(seconds) / 60).rounded(.up))
        return "about \(minutes) min"
    }
}

// MARK: - Products

/// Skin care products and grooming tools a step may need. Used only to point out a
/// step the user said they have nothing for; it never swaps in another product.
enum TodayProductKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case cleanser
    case moisturiser
    case sunscreen
    case serum
    case treatment
    case eyeCream
    case lipBalm
    case razor
    case trimmer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cleanser: "Cleanser"
        case .moisturiser: "Moisturiser"
        case .sunscreen: "Sunscreen (SPF)"
        case .serum: "Serum"
        case .treatment: "Retinoid or exfoliant"
        case .eyeCream: "Eye cream"
        case .lipBalm: "Lip balm"
        case .razor: "Razor"
        case .trimmer: "Trimmer"
        }
    }

    /// Best-effort match from a step's wording. Nil when nothing clearly fits.
    static func inferred(from text: String) -> TodayProductKind? {
        let value = text.lowercased()
        func has(_ words: String...) -> Bool { words.contains { value.contains($0) } }
        if has("spf", "sunscreen", "sun screen") { return .sunscreen }
        if has("retino", "exfoli", "aha", "bha", "benzoyl", "spot treatment", "azelaic") { return .treatment }
        if has("cleanse", "face wash") { return .cleanser }
        if has("moisturis", "moisturiz") { return .moisturiser }
        if has("eye cream", "eye gel", "under-eye", "under eye") { return .eyeCream }
        if has("lip balm", "lip care", "lips") { return .lipBalm }
        if has("serum", "vitamin c", "niacinamide", "hyaluronic") { return .serum }
        if has("trimmer", "trim ") { return .trimmer }
        if has("razor", "shave") { return .razor }
        return nil
    }
}

// MARK: - Feedback

enum TodayStepFeedbackReason: String, CaseIterable, Codable, Identifiable, Sendable {
    case tooLong
    case tooExpensive
    case unclear
    case unavailable
    case discomfort

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tooLong: "Takes too long"
        case .tooExpensive: "Too expensive"
        case .unclear: "Instructions are unclear"
        case .unavailable: "Product unavailable"
        case .discomfort: "Discomfort or irritation"
        }
    }

    var symbol: String {
        switch self {
        case .tooLong: "clock.badge.exclamationmark"
        case .tooExpensive: "sterlingsign.circle"
        case .unclear: "questionmark.bubble"
        case .unavailable: "bag.badge.questionmark"
        case .discomfort: "exclamationmark.shield"
        }
    }
}

struct TodayStepFeedbackRecord: Codable, Hashable, Sendable {
    let itemID: String
    /// App-authored step title, kept on this device for the weekly review.
    let title: String
    let reason: TodayStepFeedbackReason
    let dateKey: String
}

/// The weekly review's one question about what felt hard.
enum TodayWeeklyDifficulty: String, CaseIterable, Codable, Identifiable, Sendable {
    case time
    case remembering
    case cost
    case unclear
    case discomfort
    case nothing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .time: "Finding the time"
        case .remembering: "Remembering to do it"
        case .cost: "The cost"
        case .unclear: "Knowing how to do a step"
        case .discomfort: "Something felt uncomfortable"
        case .nothing: "Nothing, it went fine"
        }
    }
}

// MARK: - Store

/// Small per-account state the Today layer needs that no source store keeps:
/// skin care skips, the short version, owned products, step feedback and the
/// weekly question. Completions always live in the source stores.
struct TodayPlanPersistedState: Codable, Equatable, Sendable {
    var skippedByDate: [String: [String]] = [:]
    var shortVersionDates: [String] = []
    var routineStartedDates: [String] = []
    var planCompletedDates: [String] = []
    /// Nil until the user answers, so steps never claim "you don't own this" by default.
    var ownedProducts: [TodayProductKind]?
    var feedback: [TodayStepFeedbackRecord] = []
    var weeklyDifficulty: [String: TodayWeeklyDifficulty] = [:]
    /// Week keys whose proposed adjustment was accepted or dismissed.
    var resolvedProposalWeeks: [String] = []

    init() {}

    // Every field decodes leniently so a future field never wipes saved state.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        skippedByDate = (try? container.decodeIfPresent([String: [String]].self, forKey: .skippedByDate)) ?? [:]
        shortVersionDates = (try? container.decodeIfPresent([String].self, forKey: .shortVersionDates)) ?? []
        routineStartedDates = (try? container.decodeIfPresent([String].self, forKey: .routineStartedDates)) ?? []
        planCompletedDates = (try? container.decodeIfPresent([String].self, forKey: .planCompletedDates)) ?? []
        ownedProducts = try? container.decodeIfPresent([TodayProductKind].self, forKey: .ownedProducts)
        feedback = (try? container.decodeIfPresent([TodayStepFeedbackRecord].self, forKey: .feedback)) ?? []
        weeklyDifficulty = (try? container.decodeIfPresent([String: TodayWeeklyDifficulty].self, forKey: .weeklyDifficulty)) ?? [:]
        resolvedProposalWeeks = (try? container.decodeIfPresent([String].self, forKey: .resolvedProposalWeeks)) ?? []
    }
}

@MainActor
final class TodayPlanStore: ObservableObject {
    @Published private(set) var state: TodayPlanPersistedState
    /// Set when the last write could not be encoded; the UI offers a retry.
    @Published private(set) var lastSaveFailed = false

    private let defaults: UserDefaults
    private var namespace: String
    static let retentionDays = 60
    private var restoreObserver: AnyCancellable?

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        namespace = Self.namespace(for: userID)
        state = Self.load(defaults: defaults, namespace: namespace)
        restoreObserver = AccountBackup.onRestore(.todayPlan) { [weak self] namespace in
            guard let self, namespace == self.namespace else { return }
            self.state = Self.load(defaults: self.defaults, namespace: namespace)
        }
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = Self.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        state = Self.load(defaults: defaults, namespace: next)
        lastSaveFailed = false
    }

    // MARK: Skips (sources without their own skip record)

    func isSkipped(_ itemID: String, on dateKey: String) -> Bool {
        state.skippedByDate[dateKey]?.contains(itemID) == true
    }

    func skip(_ itemID: String, on dateKey: String) {
        var skipped = state.skippedByDate[dateKey] ?? []
        guard !skipped.contains(itemID) else { return }
        skipped.append(itemID)
        state.skippedByDate[dateKey] = skipped
        save()
    }

    func unskip(_ itemID: String, on dateKey: String) {
        guard var skipped = state.skippedByDate[dateKey], skipped.contains(itemID) else { return }
        skipped.removeAll { $0 == itemID }
        state.skippedByDate[dateKey] = skipped.isEmpty ? nil : skipped
        save()
    }

    /// Skip counts per item id over the given dates.
    func skipCounts(on dateKeys: Set<String>) -> [String: Int] {
        var counts: [String: Int] = [:]
        for (date, ids) in state.skippedByDate where dateKeys.contains(date) {
            for id in ids { counts[id, default: 0] += 1 }
        }
        return counts
    }

    // MARK: Short version

    func isShortVersion(on dateKey: String) -> Bool {
        state.shortVersionDates.contains(dateKey)
    }

    func setShortVersion(_ enabled: Bool, on dateKey: String) {
        let current = state.shortVersionDates.contains(dateKey)
        guard current != enabled else { return }
        if enabled {
            state.shortVersionDates.append(dateKey)
        } else {
            state.shortVersionDates.removeAll { $0 == dateKey }
        }
        save()
    }

    // MARK: Once-a-day markers (analytics dedupe)

    /// True the first time it's called for a date, so events fire once per day.
    func claimRoutineStarted(on dateKey: String) -> Bool {
        guard !state.routineStartedDates.contains(dateKey) else { return false }
        state.routineStartedDates.append(dateKey)
        save()
        return true
    }

    func claimPlanCompleted(on dateKey: String) -> Bool {
        guard !state.planCompletedDates.contains(dateKey) else { return false }
        state.planCompletedDates.append(dateKey)
        save()
        return true
    }

    // MARK: Products

    var ownedProducts: Set<TodayProductKind>? {
        state.ownedProducts.map(Set.init)
    }

    func setOwnedProducts(_ products: Set<TodayProductKind>) {
        state.ownedProducts = TodayProductKind.allCases.filter(products.contains)
        save()
    }

    func markNotOwned(_ product: TodayProductKind) {
        var owned = ownedProducts ?? Set(TodayProductKind.allCases)
        owned.remove(product)
        setOwnedProducts(owned)
    }

    /// Only true once the user has said what they own and this isn't on the list.
    func isMissing(_ product: TodayProductKind?) -> Bool {
        guard let product, let owned = ownedProducts else { return false }
        return !owned.contains(product)
    }

    // MARK: Feedback

    func recordFeedback(_ record: TodayStepFeedbackRecord) {
        state.feedback.removeAll {
            $0.itemID == record.itemID && $0.dateKey == record.dateKey && $0.reason == record.reason
        }
        state.feedback.append(record)
        save()
    }

    func feedback(on dateKeys: Set<String>) -> [TodayStepFeedbackRecord] {
        state.feedback.filter { dateKeys.contains($0.dateKey) }
    }

    // MARK: Weekly review

    func weeklyDifficulty(for weekKey: String) -> TodayWeeklyDifficulty? {
        state.weeklyDifficulty[weekKey]
    }

    func setWeeklyDifficulty(_ difficulty: TodayWeeklyDifficulty, for weekKey: String) {
        state.weeklyDifficulty[weekKey] = difficulty
        save()
    }

    func isProposalResolved(for weekKey: String) -> Bool {
        state.resolvedProposalWeeks.contains(weekKey)
    }

    func resolveProposal(for weekKey: String) {
        guard !state.resolvedProposalWeeks.contains(weekKey) else { return }
        state.resolvedProposalWeeks.append(weekKey)
        save()
    }

    // MARK: Persistence

    func retrySave() {
        save()
    }

    private func save(now: Date = .now) {
        prune(now: now)
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(state) else {
            lastSaveFailed = true
            return
        }
        defaults.set(data, forKey: Self.storageKey(namespace))
        lastSaveFailed = false
        AccountBackup.shared.scheduleUpload(.todayPlan, namespace: namespace, data: data)
    }

    private func prune(now: Date) {
        let calendar = Calendar.current
        guard let cutoffDate = calendar.date(byAdding: .day, value: -Self.retentionDays, to: now) else { return }
        let cutoff = RoutineDateKey.value(for: cutoffDate, calendar: calendar)
        state.skippedByDate = state.skippedByDate.filter { $0.key >= cutoff }
        state.shortVersionDates.removeAll { $0 < cutoff }
        state.routineStartedDates.removeAll { $0 < cutoff }
        state.planCompletedDates.removeAll { $0 < cutoff }
        state.feedback.removeAll { $0.dateKey < cutoff }
    }

    nonisolated static func storageKey(_ namespace: String) -> String {
        "aiscend.todayPlan.v1.\(namespace)"
    }

    /// Union of two saved copies: every dated list and skip combined, device answers first.
    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        guard let theirs = try? JSONDecoder().decode(TodayPlanPersistedState.self, from: remote) else { return nil }
        let ours = local.flatMap { try? JSONDecoder().decode(TodayPlanPersistedState.self, from: $0) } ?? TodayPlanPersistedState()
        func union(_ a: [String], _ b: [String]) -> [String] { Array(Set(a + b)).sorted() }
        var merged = ours
        merged.skippedByDate.merge(theirs.skippedByDate) { mine, other in mine + other.filter { !mine.contains($0) } }
        merged.shortVersionDates = union(ours.shortVersionDates, theirs.shortVersionDates)
        merged.routineStartedDates = union(ours.routineStartedDates, theirs.routineStartedDates)
        merged.planCompletedDates = union(ours.planCompletedDates, theirs.planCompletedDates)
        merged.resolvedProposalWeeks = union(ours.resolvedProposalWeeks, theirs.resolvedProposalWeeks)
        merged.ownedProducts = ours.ownedProducts ?? theirs.ownedProducts
        merged.feedback = ours.feedback + theirs.feedback.filter { !ours.feedback.contains($0) }
        merged.weeklyDifficulty.merge(theirs.weeklyDifficulty) { mine, _ in mine }
        return try? JSONEncoder().encode(merged)
    }

    private static func load(defaults: UserDefaults, namespace: String) -> TodayPlanPersistedState {
        guard let data = defaults.data(forKey: storageKey(namespace)),
              let state = try? JSONDecoder().decode(TodayPlanPersistedState.self, from: data) else {
            return TodayPlanPersistedState()
        }
        return state
    }

    private static func namespace(for userID: String?) -> String {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }
}

// MARK: - Lifestyle rationale

/// Why a schedule-based routine step is in the plan, from the answers that placed it.
/// Unknown or older step ids get honest general wording instead of an invented reason.
enum LifestyleRoutineRationale {
    static func why(stepID: String, lifestyle: RoutineLifestyleProfile) -> TodayPlanWhy {
        let scheduled = lifestyle.hasRequiredSchedule
        func schedule(_ text: String) -> TodayPlanWhy {
            TodayPlanWhy(
                basis: .schedule,
                text: text,
                review: "Check in after a week: is this slot still realistic? You can move it in Preferences."
            )
        }

        guard scheduled else {
            return TodayPlanWhy(
                basis: .general,
                text: "A general starter habit. It isn't based on your scan or schedule yet. Add your wake, work and bed times in Preferences to fit it to your day."
            )
        }

        switch stepID {
        case "morning-hydration":
            return schedule("Placed at your \(lifestyle.wakeLabel) wake-up from your schedule. Water and daylight early make the rest of the morning easier to start.")
        case "morning-prime":
            return schedule("A short block between waking at \(lifestyle.wakeLabel) and your \(lifestyle.workSchoolStartLabel) start, so grooming or planning happens before the day gets busy.")
        case "work-school-block":
            return schedule("Your \(lifestyle.workSchoolStartLabel)–\(lifestyle.workSchoolEndLabel) hours on \(lifestyle.activeDaysLabel.lowercased()), from your schedule. It's here so other steps fit around it.")
        case "midday-meal":
            return schedule("Timed about halfway through your work or school hours, so energy doesn't drop late in the day.")
        case "hydration-check":
            return schedule("About 90 minutes into your \(lifestyle.workSchoolStartLabel) start, a natural point to refill.")
        case "movement-breaks":
            return schedule("You said your day is mostly \(lifestyle.dayActivity.title.lowercased()), so short breaks break up long seated stretches.")
        case "active-recovery":
            return schedule("You said your day is \(lifestyle.dayActivity.title.lowercased()), so recovery after \(lifestyle.workSchoolEndLabel) matters more than extra movement.")
        case "posture-reset":
            return schedule("You said your day is \(lifestyle.dayActivity.title.lowercased()), so one reset mid-block keeps energy from going stale.")
        case "workout-window":
            return schedule("Picked from your \(lifestyle.workoutPreference.title.lowercased()) workout preference and your free time between work and bed.")
        case "evening-meal":
            return schedule("Set from your \(lifestyle.mealTimingPreference.title.lowercased()) meal timing and \(lifestyle.bedLabel) bedtime, so dinner isn't too close to sleep.")
        case "wind-down":
            return schedule("Starts 45 minutes before your \(lifestyle.bedLabel) bedtime from your schedule.")
        default:
            return TodayPlanWhy(
                basis: .general,
                text: "A general habit from your routine settings. It isn't based on your scan."
            )
        }
    }

    /// Steps that mark a time in the day rather than a task to work through.
    static func isScheduleAnchor(stepID: String) -> Bool {
        ["work-school-block", "midday-meal", "evening-meal", "workout-window"].contains(stepID)
    }
}

// MARK: - Analytics

/// Routine events for the Today plan. Properties are ids, counts and categories only:
/// never photos, scan readings, step titles or anything the user typed.
@MainActor
enum TodayPlanAnalytics {
    enum Mode: String {
        case checklist
        case guided
    }

    static func routineStarted(mode: Mode, summary: TodayPlanSummary) {
        AnalyticsManager.log(.routineStarted, parameters: base(summary).merging([
            "mode": mode.rawValue
        ]) { _, new in new })
    }

    /// Lifestyle steps log through `RoutineTodayAnalytics`; this covers the other sources.
    static func step(_ event: AnalyticsEventName, item: TodayStep, mode: Mode, summary: TodayPlanSummary) {
        AnalyticsManager.log(event, parameters: base(summary).merging([
            "mode": mode.rawValue,
            "task_source": item.kind.rawValue,
            "task_category": item.analyticsCategory,
            "time_window": item.period.rawValue,
            "estimated_duration": item.estimatedSeconds
        ]) { _, new in new })
    }

    static func planCompleted(summary: TodayPlanSummary) {
        AnalyticsManager.log(.todayPlanCompleted, parameters: base(summary).merging([
            "done_count": summary.doneCount,
            "skipped_count": summary.skippedCount
        ]) { _, new in new })
    }

    static func shortVersion(enabled: Bool, summary: TodayPlanSummary) {
        AnalyticsManager.log(enabled ? .minimumRoutineStarted : .minimumRoutineExited, parameters: base(summary).merging([
            "scope": "today_plan",
            "set_aside_count": summary.setAside.count
        ]) { _, new in new })
    }

    static func feedback(_ reason: TodayStepFeedbackReason, item: TodayStep) {
        AnalyticsManager.log(.routineStepFeedback, parameters: [
            "reason": reason.rawValue,
            "task_source": item.kind.rawValue,
            "app_area": "routine",
            "source_screen": "routine_today"
        ])
    }

    private static func base(_ summary: TodayPlanSummary) -> [String: Any] {
        [
            "app_area": "routine",
            "source_screen": "routine_today",
            "total_steps": summary.totalCount,
            "routine_completion_percentage": Int((summary.progress * 100).rounded()),
            "is_short_version": summary.isShortVersion
        ]
    }
}
