//
//  CendiCompanion.swift
//  AIscend
//
//  Cendi is the AIscend mascot given a name and a memory. The store remembers the
//  user's focus, whether they've met Cendi, and which real milestones Cendi has
//  already acknowledged. Every line Cendi says is derived from real app state —
//  it never invents progress, never guilts a missed day, and never ties warmth
//  to purchases.
//

import Foundation
import SwiftUI

/// Something real that happened that Cendi may comment on once.
enum CendiMilestone: String, Codable, CaseIterable {
    /// The first completed action (routine step, task, training) after meeting Cendi.
    case firstAction
    /// The first daily progress photo after meeting Cendi.
    case firstProgressPhoto
    /// A face scan finished. Repeatable, at most once a day.
    case scanLogged
}

struct CendiLine: Equatable {
    let text: String
    var mood: AIscendMascot.Mood = .happy
}

struct CendiMemory: Codable, Equatable {
    var introCompleted = false
    var focus: EntryOutcomeGoal?
    /// One-time milestones already celebrated.
    var acknowledged: Set<String> = []
    var lastVisitDate: Date?
    /// Day key on which Cendi should say "good to see you" after a break.
    var welcomeBackDay: String?
    var lastScanToastDay: String?
    var lastToastAt: Date?
    var lastWaveDay: String?
    /// Day key of the last big routine celebration, so it plays once a day at most.
    /// Optional, so memories saved before it existed still decode.
    var lastRoutineCelebrationDay: String?
}

@MainActor
final class CendiCompanionStore: ObservableObject {
    static let shared = CendiCompanionStore()

    nonisolated private static let onboardingFocusKey = "aiscend.cendi.onboardingFocus"
    nonisolated private static let metDuringOnboardingKey = "aiscend.cendi.metDuringOnboarding"
    nonisolated private static let onboardingGoalsKey = "aiscend.cendi.onboardingGoals"
    /// Gaps shorter than this are normal life, not an absence worth mentioning.
    private static let welcomeBackGapDays = 3
    /// Repeatable reactions stay rare so they keep their charm.
    private static let repeatableToastSpacing: TimeInterval = 3 * 60 * 60
    /// A toast that waited behind a long modal this long is no longer timely.
    private static let toastExpiry: TimeInterval = 30 * 60

    private struct QueuedLine {
        let line: CendiLine
        let createdAt: Date
    }

    @Published private(set) var memory = CendiMemory()
    /// Reactions already played since launch, so a greeting never repeats in one session.
    private var sessionReactions: Set<CendiReaction> = []
    /// Real events can land together (a photo is also an action), so reactions queue.
    @Published private var toastQueue: [QueuedLine] = []
    private(set) var userID: String?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Setup

    func configure(userID: String?) {
        guard let userID, !userID.isEmpty else {
            self.userID = nil
            memory = CendiMemory()
            toastQueue = []
            return
        }
        if userID != self.userID {
            self.userID = userID
            memory = load(for: userID)
            toastQueue = []
        }
        if memory.focus == nil, let onboardingFocus = Self.onboardingFocus(defaults: defaults) {
            memory.focus = onboardingFocus
            save()
        }
        noteVisit()
    }

    /// Called when entry onboarding finishes, before an account exists, so the intro can reuse the answer.
    nonisolated static func rememberOnboardingFocus(_ goal: EntryOutcomeGoal?, defaults: UserDefaults = .standard) {
        guard let goal else { return }
        defaults.set(goal.rawValue, forKey: onboardingFocusKey)
    }

    /// Every outcome goal picked in onboarding, so the intro can name them all.
    nonisolated static func rememberOnboardingGoals(_ goals: [EntryOutcomeGoal], defaults: UserDefaults = .standard) {
        defaults.set(goals.map(\.rawValue), forKey: onboardingGoalsKey)
    }

    nonisolated static func onboardingGoals(defaults: UserDefaults = .standard) -> [EntryOutcomeGoal] {
        (defaults.stringArray(forKey: onboardingGoalsKey) ?? []).compactMap(EntryOutcomeGoal.init(rawValue:))
    }

    /// Set by the hello page at the start of entry onboarding, so the post-sign-in
    /// intro greets the user as someone Cendi already knows.
    nonisolated static func rememberMetDuringOnboarding(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: metDuringOnboardingKey)
    }

    nonisolated static func metDuringOnboarding(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: metDuringOnboardingKey)
    }

    private static func onboardingFocus(defaults: UserDefaults) -> EntryOutcomeGoal? {
        defaults.string(forKey: onboardingFocusKey).flatMap(EntryOutcomeGoal.init(rawValue:))
    }

    /// Records today's visit; a return after a real break earns one warm hello, never a guilt trip.
    func noteVisit(now: Date = .now) {
        guard userID != nil else { return }
        let calendar = Calendar.current
        if let last = memory.lastVisitDate {
            let gap = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: last),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
            guard gap > 0 else { return }
            if gap >= Self.welcomeBackGapDays, memory.introCompleted {
                memory.welcomeBackDay = DailyCheckInStore.ymd(for: now)
            }
        }
        memory.lastVisitDate = now
        save()
    }

    // MARK: - Intro

    var needsIntro: Bool {
        guard let userID, !userID.isEmpty else { return false }
        return !memory.introCompleted
    }

    func completeIntro(focus: EntryOutcomeGoal?) {
        memory.introCompleted = true
        if let focus {
            memory.focus = focus
        }
        save()
    }

    // MARK: - Milestones

    /// Reacts to a real event. One-time milestones always land once; repeatable ones stay rare.
    func record(_ milestone: CendiMilestone, now: Date = .now) {
        guard userID != nil, memory.introCompleted else { return }

        switch milestone {
        case .firstAction, .firstProgressPhoto:
            guard !memory.acknowledged.contains(milestone.rawValue) else { return }
            memory.acknowledged.insert(milestone.rawValue)
        case .scanLogged:
            let today = DailyCheckInStore.ymd(for: now)
            guard memory.lastScanToastDay != today else { return }
            if let last = memory.lastToastAt, now.timeIntervalSince(last) < Self.repeatableToastSpacing {
                return
            }
            memory.lastScanToastDay = today
        }

        memory.lastToastAt = now
        save()
        toastQueue.append(QueuedLine(line: CendiDialogue.reaction(to: milestone, focus: memory.focus), createdAt: now))
    }

    /// The next reaction to show, skipping any that went stale behind a long modal.
    func pendingToast(now: Date = .now) -> CendiLine? {
        toastQueue.first { now.timeIntervalSince($0.createdAt) < Self.toastExpiry }?.line
    }

    func dismissToast(now: Date = .now) {
        toastQueue.removeAll { now.timeIntervalSince($0.createdAt) >= Self.toastExpiry }
        if !toastQueue.isEmpty {
            toastQueue.removeFirst()
        }
    }

    /// True once a day, so Cendi greets with a wave on the first home visit rather than every tab switch.
    func claimGreetingWave(now: Date = .now) -> Bool {
        guard userID != nil, memory.introCompleted else { return false }
        let today = DailyCheckInStore.ymd(for: now)
        guard memory.lastWaveDay != today else { return false }
        memory.lastWaveDay = today
        save()
        return true
    }

    /// True once per app session for a given reaction (e.g. the welcome back).
    func claimSessionReaction(_ reaction: CendiReaction) -> Bool {
        sessionReactions.insert(reaction).inserted
    }

    /// True the first time it's asked on a given day: the big routine celebration
    /// plays once, however the screen is re-rendered, reopened or switched to minimum mode.
    func claimRoutineCelebration(now: Date = .now) -> Bool {
        let today = DailyCheckInStore.ymd(for: now)
        guard memory.lastRoutineCelebrationDay != today else { return false }
        memory.lastRoutineCelebrationDay = today
        save()
        return true
    }

    // MARK: - Persistence

    private func key(for userID: String) -> String {
        "aiscend.cendi.memory.\(userID)"
    }

    private func load(for userID: String) -> CendiMemory {
        guard let data = defaults.data(forKey: key(for: userID)),
              let memory = try? JSONDecoder().decode(CendiMemory.self, from: data) else {
            return CendiMemory()
        }
        return memory
    }

    private func save() {
        guard let userID, let data = try? JSONEncoder().encode(memory) else { return }
        defaults.set(data, forKey: key(for: userID))
    }
}

// MARK: - Dialogue

/// Everything Cendi says lives here, so tone stays consistent and lines stay short.
/// Variety is seeded by the calendar day, so a line holds steady through the day
/// and changes tomorrow instead of flickering on every render.
enum CendiDialogue {
    struct HomeContext {
        var firstName: String
        var totalSteps: Int
        var remainingSteps: Int
        var currentStreak: Int
        var checkedInToday: Bool
        /// The next unticked step, if the plan has one.
        var nextStepTitle: String?
        /// Recorded fully-completed routine days this week, nil if unknown.
        var fullDaysThisWeek: Int?
        var now: Date = .now
    }

    /// Facts about today's routine as the Routine tab shows it.
    struct RoutineContext {
        var isRestDay: Bool
        var totalSteps: Int
        var remainingSteps: Int
        var isEvening: Bool
        var periodTotal: Int
        var periodRemaining: Int
        var nextStepTitle: String?
        /// The user is back after a real gap with nothing done yet today.
        var isReturning: Bool
        var fullDaysThisWeek: Int
        var now: Date = .now
    }

    /// The short line beside Cendi on the Routine tab: what's next, or what just got done.
    static func routineLine(_ context: RoutineContext) -> CendiLine {
        if context.isRestDay {
            return CendiLine(text: "Rest day. Nothing to tick off today.")
        }
        guard context.totalSteps > 0 else {
            return CendiLine(text: "Nothing on today’s list yet.")
        }
        if context.remainingSteps == 0 {
            return CendiLine(text: doneLine(fullDaysThisWeek: context.fullDaysThisWeek), mood: .proud)
        }
        if context.isReturning, context.remainingSteps == context.totalSteps {
            return CendiLine(text: "Welcome back. Ready for one small step?")
        }

        let when = context.periodTotal > 0 ? timeWord(isEvening: context.isEvening, now: context.now) : "today"
        if context.periodTotal > 0, context.periodRemaining == 0 {
            let period = context.isEvening ? "evening" : "morning"
            return CendiLine(
                text: "That’s the \(period) done. \(count(context.remainingSteps, "step")) still open today.",
                mood: .proud
            )
        }

        let remaining = context.periodTotal > 0 ? context.periodRemaining : context.remainingSteps
        let started = context.periodTotal > 0 && context.periodRemaining < context.periodTotal
        guard let next = context.nextStepTitle else {
            return CendiLine(text: "\(count(remaining, "step")) left \(when).")
        }
        if remaining == 1 {
            return CendiLine(text: "One step left \(when): \(next).")
        }
        if started {
            return CendiLine(text: "\(count(remaining, "step")) left \(when).")
        }
        return CendiLine(text: "\(count(remaining, "step")) \(when). Start with \(next).")
    }

    private static let streakMilestones: Set<Int> = [3, 7, 14, 30, 60, 100]

    static func homeLine(memory: CendiMemory, context: HomeContext) -> CendiLine {
        let today = DailyCheckInStore.ymd(for: context.now)
        let seed = daySeed(today)

        if context.checkedInToday, streakMilestones.contains(context.currentStreak) {
            return CendiLine(text: streakLine(context.currentStreak), mood: .celebrating)
        }

        if memory.welcomeBackDay == today, !context.checkedInToday {
            return CendiLine(text: "Welcome back. Ready for one small step?")
        }

        if context.totalSteps == 0 {
            return CendiLine(text: "Let’s build today’s plan together\(context.firstName.isEmpty ? "" : ", \(context.firstName)").", mood: .thinking)
        }

        if context.remainingSteps == 0 {
            if let full = context.fullDaysThisWeek, full >= 2 {
                return CendiLine(text: doneLine(fullDaysThisWeek: full), mood: .proud)
            }
            return CendiLine(text: pick([
                "That’s today’s routine done.",
                "Everything’s ticked off today. Nice and steady.",
                "All done. Rest is part of the plan too."
            ], seed: seed), mood: .proud)
        }

        let remaining = context.remainingSteps
        let stepWord = remaining == 1 ? "step" : "steps"
        let when = timeWord(isEvening: Calendar.current.component(.hour, from: context.now) >= 17, now: context.now)

        if remaining < context.totalSteps {
            if let next = context.nextStepTitle {
                return CendiLine(text: remaining == 1
                    ? "One step left \(when): \(next)."
                    : "\(count(remaining, "step")) left \(when). Next up: \(next).")
            }
            return CendiLine(text: "\(count(remaining, "step")) left \(when).")
        }

        // A callback to the goal they chose with Cendi, on roughly one day in three.
        if let focus = memory.focus, seed % 3 == 0 {
            return CendiLine(text: "You came here for \(focus.cendiPhrase). One step today keeps it moving.")
        }

        if let next = context.nextStepTitle {
            return CendiLine(text: "\(count(remaining, "step")) \(when). Start with \(next).")
        }
        return CendiLine(text: pick([
            "\(remaining) \(stepWord) today. Start with one, I’ll keep score.",
            "\(remaining) \(stepWord) today. Pick the easiest one first.",
            "Small steps today\(context.firstName.isEmpty ? "" : ", \(context.firstName)"). \(remaining) of them."
        ], seed: seed / 3))
    }

    /// "That’s today’s routine done." plus the week's recorded count when it's worth saying.
    static func doneLine(fullDaysThisWeek: Int) -> String {
        guard fullDaysThisWeek >= 2 else { return "That’s today’s routine done." }
        return "That’s today’s routine done. You’ve completed it \(times(fullDaysThisWeek)) this week."
    }

    /// "tonight" after 5pm (or in the small hours), otherwise this morning / this evening / today.
    static func timeWord(isEvening: Bool, now: Date) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        if isEvening {
            return hour >= 17 || hour < 4 ? "tonight" : "this evening"
        }
        return hour < 12 ? "this morning" : "today"
    }

    /// "One step", "Three steps", "12 steps".
    static func count(_ value: Int, _ noun: String) -> String {
        let words = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        let number = value >= 0 && value < words.count ? words[value] : "\(value)"
        return "\(number) \(noun)\(value == 1 ? "" : "s")"
    }

    private static func times(_ value: Int) -> String {
        let words = [2: "twice", 3: "three times", 4: "four times", 5: "five times", 6: "six times", 7: "seven times"]
        return words[value] ?? (value == 1 ? "once" : "\(value) times")
    }

    /// Short replies when someone taps Cendi. Cycles so repeat taps feel alive.
    static func tapLine(_ index: Int) -> String {
        let lines = [
            "Hi! Just checking in.",
            "Boop. Right back at you.",
            "Small companion. Still big plans.",
            "I’m here. One step at a time.",
            "Still cheering. Quietly."
        ]
        return lines[((index % lines.count) + lines.count) % lines.count]
    }

    /// Friendly pushes toward making an account on the pre-sign-in handoff.
    /// Honest reasons only: the results and plan really do live on the account.
    static func accountNudge(_ index: Int) -> String {
        let lines = [
            "Psst, it’s one tap with Apple or Google.",
            "Your results are literally waiting on the other side.",
            "I did the hard part. Your turn, one tap.",
            "I can’t wait to show you what I found.",
            "Make it official and I’ll remember everything."
        ]
        return lines[((index % lines.count) + lines.count) % lines.count]
    }

    static func reaction(to milestone: CendiMilestone, focus: EntryOutcomeGoal?) -> CendiLine {
        switch milestone {
        case .firstAction:
            CendiLine(text: "First win, done. That’s how this starts.", mood: .celebrating)
        case .firstProgressPhoto:
            CendiLine(text: "First progress photo saved. Future you will thank you.", mood: .celebrating)
        case .scanLogged:
            CendiLine(text: "You checked in on your progress. That’s the habit.", mood: .celebrating)
        }
    }

    /// Cendi's one-line answer when the user picks a focus in the intro.
    static func focusResponse(_ goal: EntryOutcomeGoal) -> String {
        switch goal {
        case .confidence: "Confidence it is. It grows from small promises you keep."
        case .appearance: "Looking your best, then. Consistent basics do most of the work."
        case .dating: "Dating, got it. We’ll work on what you can actually control."
        case .socialLife: "Social life it is. Energy and presence, one habit at a time."
        case .career: "Career, nice. Sharp daily habits show up everywhere."
        case .overallLife: "The big picture. Good. We’ll start small and build."
        }
    }

    private static func streakLine(_ days: Int) -> String {
        switch days {
        case 3: "Three days in a row. That’s a rhythm starting."
        case 7: "A full week of showing up. That’s real consistency."
        case 14: "Two weeks of steady work. It’s becoming a habit."
        case 30: "Thirty days. That’s not luck, that’s you."
        default: "\(days) days in a row. You keep making time for this."
        }
    }

    private static func pick(_ lines: [String], seed: Int) -> String {
        lines[seed % lines.count]
    }

    /// Stable across launches (String.hashValue is not).
    private static func daySeed(_ dayKey: String) -> Int {
        dayKey.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
    }
}

extension EntryOutcomeGoal {
    /// How Cendi refers to this goal mid-sentence.
    var cendiPhrase: String {
        switch self {
        case .confidence: "more confidence"
        case .appearance: "looking your best"
        case .dating: "better dating"
        case .socialLife: "a stronger social life"
        case .career: "your career"
        case .overallLife: "a better life"
        }
    }
}

// MARK: - Chatter

/// The user's control over how much Cendi talks. Quiet keeps Cendi on screen but
/// drops pop-up toasts, the daily question and contextual speech bubbles; every
/// core action still works without them. Bubbles can also be dismissed for the day.
enum CendiChatter {
    static let enabledKey = "aiscend.cendi.chatterEnabled"
    private static let dismissedKeyPrefix = "aiscend.cendi.bubbleDismissed."

    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Bubble `id` (e.g. "home", "sleep") was closed today.
    static func isDismissedToday(_ id: String, now: Date = .now, defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: dismissedKeyPrefix + id) == DailyCheckInStore.ymd(for: now)
    }

    static func dismissForToday(_ id: String, now: Date = .now, defaults: UserDefaults = .standard) {
        defaults.set(DailyCheckInStore.ymd(for: now), forKey: dismissedKeyPrefix + id)
    }
}

/// The small close button on a Cendi bubble. Hides that bubble until tomorrow.
struct CendiDismissButton: View {
    let onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hide Cendi's message for today")
        .accessibilityIdentifier("cendi-bubble-dismiss")
    }
}
