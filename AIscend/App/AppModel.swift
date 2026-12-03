//
//  AppModel.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import Foundation
import Observation

enum AnalysisGoal: String, CaseIterable, Codable, Identifiable, Hashable {
    case jawline
    case skin
    case eyes
    case hair
    case symmetry
    case overallAttractiveness

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jawline:
            "Jawline"
        case .skin:
            "Skin"
        case .eyes:
            "Eyes"
        case .hair:
            "Hair"
        case .symmetry:
            "Symmetry"
        case .overallAttractiveness:
            "Overall attractiveness"
        }
    }

    var shortTitle: String {
        switch self {
        case .jawline:
            "Jawline"
        case .skin:
            "Skin"
        case .eyes:
            "Eyes"
        case .hair:
            "Hair"
        case .symmetry:
            "Symmetry"
        case .overallAttractiveness:
            "Attractiveness"
        }
    }

    var subtitle: String {
        switch self {
        case .jawline:
            "Define lower-face structure and profile strength."
        case .skin:
            "Improve texture, clarity, and overall finish."
        case .eyes:
            "Sharpen presence and reduce a tired read."
        case .hair:
            "Upgrade framing, density perception, and shape."
        case .symmetry:
            "Balance the overall facial read."
        case .overallAttractiveness:
            "Lift first impression across the full face."
        }
    }

    var symbol: String {
        switch self {
        case .jawline:
            "triangle.bottomhalf.filled"
        case .skin:
            "sparkles"
        case .eyes:
            "eye.fill"
        case .hair:
            "scissors"
        case .symmetry:
            "square.split.diagonal.2x2"
        case .overallAttractiveness:
            "crown.fill"
        }
    }

    static let defaultSelection: [AnalysisGoal] = []
}

enum FocusTrack: String, CaseIterable, Codable, Identifiable {
    case momentum
    case mastery
    case balance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .momentum:
            "Momentum"
        case .mastery:
            "Mastery"
        case .balance:
            "Balance"
        }
    }

    var subtitle: String {
        switch self {
        case .momentum:
            "Bias toward visible wins and steady forward motion."
        case .mastery:
            "Protect long focus blocks so quality compounds."
        case .balance:
            "Lower noise, keep calm, and make the day feel lighter."
        }
    }

    var symbol: String {
        switch self {
        case .momentum:
            "bolt.fill"
        case .mastery:
            "scope"
        case .balance:
            "wind"
        }
    }

    var routinePrompt: String {
        switch self {
        case .momentum:
            "Turn early energy into a visible shipping streak."
        case .mastery:
            "Give your hardest problem the quiet room it deserves."
        case .balance:
            "Choose the one move that makes the rest of the day easier."
        }
    }

    var blockTitle: String {
        switch self {
        case .momentum:
            "Ship the next visible win"
        case .mastery:
            "Protect a ninety-minute craft block"
        case .balance:
            "Reduce friction before you add more effort"
        }
    }

    var blockDetail: String {
        switch self {
        case .momentum:
            "Prioritize progress you can point to by lunch."
        case .mastery:
            "Silence distractions and stay with one meaningful challenge."
        case .balance:
            "Handle the task that will quiet the most background stress."
        }
    }
}

enum HabitAnchor: String, CaseIterable, Codable, Identifiable {
    case movement
    case planning
    case learning
    case reflection

    var id: String { rawValue }

    var title: String {
        switch self {
        case .movement:
            "Movement"
        case .planning:
            "Planning"
        case .learning:
            "Learning"
        case .reflection:
            "Reflection"
        }
    }

    var symbol: String {
        switch self {
        case .movement:
            "figure.walk"
        case .planning:
            "list.bullet.clipboard"
        case .learning:
            "book.fill"
        case .reflection:
            "sparkles.rectangle.stack"
        }
    }

    var detail: String {
        switch self {
        case .movement:
            "Use a quick stretch or walk to wake up your attention."
        case .planning:
            "Name your top outcome before the day fills itself for you."
        case .learning:
            "Keep one pocket of curiosity in the routine, even on busy days."
        case .reflection:
            "Close the loop with a two-minute note on what worked."
        }
    }
}

enum RoutineAccent: String, Codable, Hashable, Sendable {
    case dawn
    case sky
    case mint
}

enum RoutineWeekday: Int, CaseIterable, Codable, Identifiable, Hashable {
    case monday = 1
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday
    case sunday

    var id: Int { rawValue }

    var shortTitle: String {
        switch self {
        case .monday:
            "M"
        case .tuesday:
            "T"
        case .wednesday:
            "W"
        case .thursday:
            "T"
        case .friday:
            "F"
        case .saturday:
            "S"
        case .sunday:
            "S"
        }
    }

    var title: String {
        switch self {
        case .monday:
            "Mon"
        case .tuesday:
            "Tue"
        case .wednesday:
            "Wed"
        case .thursday:
            "Thu"
        case .friday:
            "Fri"
        case .saturday:
            "Sat"
        case .sunday:
            "Sun"
        }
    }
}

enum RoutineDayActivity: String, CaseIterable, Codable, Identifiable, Hashable {
    case active
    case mixed
    case sitting

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active:
            "Mostly active"
        case .mixed:
            "Mixed"
        case .sitting:
            "Sitting down"
        }
    }

    var detail: String {
        switch self {
        case .active:
            "Your day already includes movement."
        case .mixed:
            "Some walking, some seated blocks."
        case .sitting:
            "Most work happens at a desk."
        }
    }

    var symbol: String {
        switch self {
        case .active:
            "figure.walk"
        case .mixed:
            "arrow.triangle.2.circlepath"
        case .sitting:
            "chair.fill"
        }
    }
}

enum RoutineWorkoutPreference: String, CaseIterable, Codable, Identifiable, Hashable {
    case flexible
    case morning
    case midday
    case evening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flexible:
            "Flexible"
        case .morning:
            "Morning"
        case .midday:
            "Midday"
        case .evening:
            "Evening"
        }
    }
}

enum RoutineMealTimingPreference: String, CaseIterable, Codable, Identifiable, Hashable {
    case balanced
    case earlier
    case later

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanced:
            "Balanced"
        case .earlier:
            "Earlier"
        case .later:
            "Later"
        }
    }
}

struct RoutineStarterRecommendation: Identifiable, Hashable {
    let id: String
    let timeLabel: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    /// Minutes after midnight, for ordering; nil for items with no clock time.
    var minutes: Int? = nil
}

struct RoutineLifestyleProfile: Codable, Equatable {
    var workSchoolStartHour: Int?
    var workSchoolStartMinute: Int?
    var workSchoolEndHour: Int?
    var workSchoolEndMinute: Int?
    var activeDays: Set<RoutineWeekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
    var dayActivity: RoutineDayActivity = .mixed
    var wakeUpHour: Int?
    var wakeUpMinute: Int?
    var bedTimeHour: Int?
    var bedTimeMinute: Int?
    var workoutPreference: RoutineWorkoutPreference = .flexible
    var mealTimingPreference: RoutineMealTimingPreference = .balanced

    var hasRequiredSchedule: Bool {
        wakeMinutes != nil
            && bedMinutes != nil
            && workSchoolStartMinutes != nil
            && workSchoolEndMinutes != nil
            && !activeDays.isEmpty
    }

    var wakeLabel: String {
        label(hour: wakeUpHour, minute: wakeUpMinute, fallback: "Wake")
    }

    var bedLabel: String {
        label(hour: bedTimeHour, minute: bedTimeMinute, fallback: "Bed")
    }

    var workSchoolStartLabel: String {
        label(hour: workSchoolStartHour, minute: workSchoolStartMinute, fallback: "Start")
    }

    var workSchoolEndLabel: String {
        label(hour: workSchoolEndHour, minute: workSchoolEndMinute, fallback: "End")
    }

    var activeDaysLabel: String {
        let days = activeDays.sorted { $0.rawValue < $1.rawValue }
        guard !days.isEmpty else {
            return "No active days selected"
        }

        if days == [.monday, .tuesday, .wednesday, .thursday, .friday] {
            return "Weekdays"
        }

        if days.count == RoutineWeekday.allCases.count {
            return "Every day"
        }

        return days.map(\.title).joined(separator: ", ")
    }

    var starterRecommendations: [RoutineStarterRecommendation] {
        guard
            let wakeMinutes,
            let bedMinutes,
            let startMinutes = workSchoolStartMinutes,
            let endMinutes = workSchoolEndMinutes
        else {
            return []
        }

        let lunchMinutes = startMinutes + max(180, (endMinutes - startMinutes) / 2)
        let dinnerBase = mealTimingPreference == .later ? endMinutes + 120 : endMinutes + 60
        let dinnerMinutes = min(dinnerBase, bedMinutes - 150)
        let workoutMinutes = suggestedWorkoutMinutes(
            wakeMinutes: wakeMinutes,
            startMinutes: startMinutes,
            endMinutes: endMinutes,
            bedMinutes: bedMinutes
        )

        var items: [RoutineStarterRecommendation] = [
            RoutineStarterRecommendation(
                id: "morning-hydration",
                timeLabel: label(forMinutes: wakeMinutes),
                title: "Wake + hydrate",
                detail: "Start at \(label(forMinutes: wakeMinutes)) with water, light, and two calm minutes before the day accelerates.",
                symbol: "sun.horizon.fill",
                accent: .dawn,
                minutes: wakeMinutes
            ),
            RoutineStarterRecommendation(
                id: "morning-prime",
                timeLabel: label(forMinutes: wakeMinutes + 20),
                title: "Morning prime",
                detail: "Use a short grooming, mobility, or planning block before your \(workSchoolStartLabel) start.",
                symbol: "sparkles",
                accent: .dawn,
                minutes: wakeMinutes + 20
            ),
            RoutineStarterRecommendation(
                id: "work-school-block",
                timeLabel: "\(workSchoolStartLabel)-\(workSchoolEndLabel)",
                title: "Work / school block",
                detail: "\(activeDaysLabel) are your main active days. Keep the routine quiet and repeatable during this window.",
                symbol: "briefcase.fill",
                accent: .sky,
                minutes: startMinutes
            ),
            RoutineStarterRecommendation(
                id: "midday-meal",
                timeLabel: label(forMinutes: lunchMinutes),
                title: "Meal anchor",
                detail: "Aim for a real meal around \(label(forMinutes: lunchMinutes)) so energy does not cliff late in the day.",
                symbol: "fork.knife",
                accent: .mint,
                minutes: lunchMinutes
            ),
            RoutineStarterRecommendation(
                id: "hydration-check",
                timeLabel: label(forMinutes: startMinutes + 90),
                title: "Hydration check",
                detail: "Refill once during the first half of your work/school block.",
                symbol: "drop.fill",
                accent: .mint,
                minutes: startMinutes + 90
            )
        ]

        switch dayActivity {
        case .sitting:
            items.append(
                RoutineStarterRecommendation(
                    id: "movement-breaks",
                    timeLabel: "Every 60-90m",
                    title: "Movement breaks",
                    detail: "Since the day is mostly seated, stand up, walk, or reset posture for 3 minutes between focus blocks.",
                    symbol: "figure.walk",
                    accent: .sky
                )
            )
        case .active:
            items.append(
                RoutineStarterRecommendation(
                    id: "active-recovery",
                    timeLabel: label(forMinutes: endMinutes + 20),
                    title: "Recovery reset",
                    detail: "Your day already has movement. Prioritize downshifting, food, and tissue recovery after \(workSchoolEndLabel).",
                    symbol: "figure.cooldown",
                    accent: .mint,
                    minutes: endMinutes + 20
                )
            )
        case .mixed:
            items.append(
                RoutineStarterRecommendation(
                    id: "posture-reset",
                    timeLabel: label(forMinutes: startMinutes + 150),
                    title: "Posture reset",
                    detail: "Use one short walk or mobility reset to keep energy from getting stale.",
                    symbol: "figure.flexibility",
                    accent: .sky,
                    minutes: startMinutes + 150
                )
            )
        }

        items.append(
            RoutineStarterRecommendation(
                id: "workout-window",
                timeLabel: label(forMinutes: workoutMinutes),
                title: "Suggested workout window",
                detail: "Best starter slot: around \(label(forMinutes: workoutMinutes)), based on your schedule and preference.",
                symbol: "dumbbell.fill",
                accent: .dawn,
                minutes: workoutMinutes
            )
        )

        if dinnerMinutes > wakeMinutes {
            items.append(
                RoutineStarterRecommendation(
                    id: "evening-meal",
                    timeLabel: label(forMinutes: dinnerMinutes),
                    title: "Evening meal",
                    detail: "Keep dinner roughly here so wind-down is not competing with digestion.",
                    symbol: "moon.stars.fill",
                    accent: .mint,
                    minutes: dinnerMinutes
                )
            )
        }

        items.append(
            RoutineStarterRecommendation(
                id: "wind-down",
                timeLabel: label(forMinutes: bedMinutes - 45),
                title: "Wind-down routine",
                detail: "Begin recovery before \(bedLabel): dim screens, prepare tomorrow, and let the nervous system land.",
                symbol: "bed.double.fill",
                accent: .sky,
                minutes: bedMinutes - 45
            )
        )

        return items
    }

    var wakeMinutes: Int? {
        minutes(hour: wakeUpHour, minute: wakeUpMinute)
    }

    var bedMinutes: Int? {
        minutes(hour: bedTimeHour, minute: bedTimeMinute)
    }

    private var workSchoolStartMinutes: Int? {
        minutes(hour: workSchoolStartHour, minute: workSchoolStartMinute)
    }

    private var workSchoolEndMinutes: Int? {
        minutes(hour: workSchoolEndHour, minute: workSchoolEndMinute)
    }

    private func suggestedWorkoutMinutes(
        wakeMinutes: Int,
        startMinutes: Int,
        endMinutes: Int,
        bedMinutes: Int
    ) -> Int {
        switch workoutPreference {
        case .morning:
            return min(wakeMinutes + 60, max(wakeMinutes + 25, startMinutes - 45))
        case .midday:
            return startMinutes + max(180, (endMinutes - startMinutes) / 2)
        case .evening:
            return min(endMinutes + 75, bedMinutes - 150)
        case .flexible:
            if startMinutes - wakeMinutes >= 105 {
                return wakeMinutes + 50
            }

            return min(endMinutes + 60, bedMinutes - 150)
        }
    }

    private func minutes(hour: Int?, minute: Int?) -> Int? {
        guard let hour, let minute else {
            return nil
        }

        return hour * 60 + minute
    }

    private func label(hour: Int?, minute: Int?, fallback: String) -> String {
        guard let minutes = minutes(hour: hour, minute: minute) else {
            return fallback
        }

        return label(forMinutes: minutes)
    }

    func label(forMinutes minutes: Int) -> String {
        let normalized = ((minutes % 1440) + 1440) % 1440
        let date = Calendar.current.date(
            from: DateComponents(
                calendar: .current,
                hour: normalized / 60,
                minute: normalized % 60
            )
        ) ?? .now

        return Self.timeFormatter.string(from: date)
    }

    /// Follows the device's 12/24-hour setting, like every other time in the app.
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()
}

struct RoutineProfile: Codable, Equatable {
    var name: String = ""
    var intention: String = "Move with clarity and make today's climb count."
    var wakeUpHour: Int = 7
    var wakeUpMinute: Int = 0
    var focusTrack: FocusTrack = .momentum
    var anchors: [HabitAnchor] = [.movement, .reflection]
    var avatarRelativePath: String?
    var lifestyle = RoutineLifestyleProfile()
    var behavioralContextPlan: BehavioralContextPlan?
    /// From onboarding; hydration and electrolyte targets are sized from these.
    var heightCm: Double?
    var weightKg: Double?

    private enum CodingKeys: String, CodingKey {
        case heightCm
        case weightKg
        case name
        case intention
        case wakeUpHour
        case wakeUpMinute
        case focusTrack
        case anchors
        case avatarRelativePath
        case lifestyle
        case behavioralContextPlan
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        intention = try container.decodeIfPresent(String.self, forKey: .intention) ?? "Move with clarity and make today's climb count."
        wakeUpHour = try container.decodeIfPresent(Int.self, forKey: .wakeUpHour) ?? 7
        wakeUpMinute = try container.decodeIfPresent(Int.self, forKey: .wakeUpMinute) ?? 0
        focusTrack = try container.decodeIfPresent(FocusTrack.self, forKey: .focusTrack) ?? .momentum
        anchors = try container.decodeIfPresent([HabitAnchor].self, forKey: .anchors) ?? [.movement, .reflection]
        avatarRelativePath = try container.decodeIfPresent(String.self, forKey: .avatarRelativePath)
        lifestyle = try container.decodeIfPresent(RoutineLifestyleProfile.self, forKey: .lifestyle) ?? RoutineLifestyleProfile()
        behavioralContextPlan = try container.decodeIfPresent(BehavioralContextPlan.self, forKey: .behavioralContextPlan)
        heightCm = try container.decodeIfPresent(Double.self, forKey: .heightCm)
        weightKg = try container.decodeIfPresent(Double.self, forKey: .weightKg)
    }

    /// Follows the device's 12/24-hour setting, like every other time in the app.
    private static let wakeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Climber" : trimmed
    }

    var wakeDate: Date {
        Calendar.current.date(
            from: DateComponents(
                calendar: .current,
                hour: wakeUpHour,
                minute: wakeUpMinute
            )
        ) ?? .now
    }

    var wakeLabel: String {
        RoutineProfile.wakeFormatter.string(from: wakeDate)
    }

    /// Stores the schedule and mirrors wake time into the legacy fields skincare still reads.
    mutating func applySchedule(_ schedule: RoutineLifestyleProfile) {
        lifestyle = schedule
        if let hour = schedule.wakeUpHour, let minute = schedule.wakeUpMinute {
            wakeUpHour = hour
            wakeUpMinute = minute
        }
    }

    var anchorSummary: String {
        guard !anchors.isEmpty else {
            return "Choose at least one steady habit anchor."
        }

        return anchors.map(\.title).joined(separator: " + ")
    }
}

struct RoutineTrackerState: Codable, Equatable {
    var caloriesLogged: Int = 0
    var calorieGoal: Int = 2200
    var exerciseMinutes: Int = 0
    var exerciseGoalMinutes: Int = 45

    private enum CodingKeys: String, CodingKey {
        case caloriesLogged
        case calorieGoal
        case exerciseMinutes
        case exerciseGoalMinutes
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        caloriesLogged = try container.decodeIfPresent(Int.self, forKey: .caloriesLogged) ?? 0
        calorieGoal = try container.decodeIfPresent(Int.self, forKey: .calorieGoal) ?? 2200
        exerciseMinutes = try container.decodeIfPresent(Int.self, forKey: .exerciseMinutes) ?? 0
        exerciseGoalMinutes = try container.decodeIfPresent(Int.self, forKey: .exerciseGoalMinutes) ?? 45
    }
}

struct HabitStreakSummary: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let currentStreak: Int
    let isCompletedToday: Bool
    let progressLabel: String?
}

struct RoutineStep: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
}

struct RoutineSection: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let accent: RoutineAccent
    let steps: [RoutineStep]
}

@MainActor
@Observable
final class AppModel {
    private enum Keys {
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
        static let routineProfile = "routineProfile"
        static let completedStepIDs = "completedStepIDs"
        static let routineXP = "routineXP"
        static let trackerState = "trackerState"
        static let habitHistory = "habitHistory"
        static let lastRoutineDay = "lastRoutineDay"
    }

    private enum GlobalKeys {
        static let hasCompletedEntryIntro = "hasCompletedEntryIntro"
        static let hasCompletedEntryOnboarding = "hasCompletedEntryOnboarding"
        static let analysisGoals = "analysisGoals"
    }

    private let defaults: UserDefaults
    private var storageNamespace: String
    private var isRestoringPersistedState = false
    private var habitHistoryByDay: [String: [String]] = [:] {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            persistHabitHistory()
        }
    }
    private var lastRoutineDay: String = DailyCheckInStore.ymd(for: .now) {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            defaults.set(lastRoutineDay, forKey: namespacedKey(Keys.lastRoutineDay))
        }
    }

    var hasCompletedEntryIntro: Bool {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            defaults.set(hasCompletedEntryIntro, forKey: GlobalKeys.hasCompletedEntryIntro)
        }
    }

    var hasCompletedEntryOnboarding: Bool {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            defaults.set(hasCompletedEntryOnboarding, forKey: GlobalKeys.hasCompletedEntryOnboarding)
        }
    }

    var analysisGoals: [AnalysisGoal] {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            persistAnalysisGoals()
        }
    }

    var hasCompletedOnboarding: Bool {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            defaults.set(hasCompletedOnboarding, forKey: namespacedKey(Keys.hasCompletedOnboarding))
        }
    }

    var profile: RoutineProfile {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            persistProfile()
        }
    }

    var completedStepIDs: Set<String> = [] {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            persistCompletedStepIDs()
        }
    }

    var routineXP: Int = 0 {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            defaults.set(routineXP, forKey: namespacedKey(Keys.routineXP))
        }
    }

    var trackerState: RoutineTrackerState {
        didSet {
            guard !isRestoringPersistedState else {
                return
            }

            persistTrackerState()
        }
    }

    var profileAvatarURL: URL? {
        guard let relativePath = profile.avatarRelativePath else {
            return nil
        }

        let url = avatarStorageDirectory.appendingPathComponent(relativePath, isDirectory: false)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    init(
        defaults: UserDefaults = .standard,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        userID: String? = nil
    ) {
        self.defaults = defaults
        let initialNamespace = Self.namespace(for: userID)
        storageNamespace = initialNamespace

        if arguments.contains("--uitest-reset-onboarding") {
            let uiTestNamespace = Self.namespace(for: "ui-test-user")
            defaults.removeObject(forKey: GlobalKeys.hasCompletedEntryIntro)
            defaults.removeObject(forKey: GlobalKeys.hasCompletedEntryOnboarding)
            defaults.removeObject(forKey: GlobalKeys.analysisGoals)
            EntryWelcomeProgressStore.clear(defaults: defaults)
            EntryOnboardingProgressStore.clear(defaults: defaults)
            defaults.removeObject(forKey: Keys.hasCompletedOnboarding)
            defaults.removeObject(forKey: Keys.routineProfile)
            defaults.removeObject(forKey: Keys.trackerState)
            defaults.removeObject(forKey: Self.namespacedKey(Keys.hasCompletedOnboarding, namespace: initialNamespace))
            defaults.removeObject(forKey: Self.namespacedKey(Keys.routineProfile, namespace: initialNamespace))
            defaults.removeObject(forKey: Self.namespacedKey(Keys.trackerState, namespace: initialNamespace))
            defaults.removeObject(forKey: Self.namespacedKey(Keys.hasCompletedOnboarding, namespace: uiTestNamespace))
            defaults.removeObject(forKey: Self.namespacedKey(Keys.routineProfile, namespace: uiTestNamespace))
            defaults.removeObject(forKey: Self.namespacedKey(Keys.trackerState, namespace: uiTestNamespace))
            PostSignInActivationProgressStore.reset(for: "ui-test-user", defaults: defaults)
        }

        hasCompletedEntryIntro = false
        hasCompletedEntryOnboarding = false
        analysisGoals = AnalysisGoal.defaultSelection
        hasCompletedOnboarding = false
        profile = RoutineProfile()
        trackerState = RoutineTrackerState()
        restoreGlobalState()
        restorePersistedState()

        if arguments.contains("--uitest-complete-entry-intro") {
            hasCompletedEntryIntro = true
        }

        if arguments.contains("--uitest-complete-entry-onboarding") {
            hasCompletedEntryIntro = true
            hasCompletedEntryOnboarding = true
        }

        if arguments.contains("--uitest-complete-onboarding") {
            hasCompletedEntryIntro = true
            hasCompletedEntryOnboarding = true
            hasCompletedOnboarding = true
            PostSignInActivationProgressStore.complete(for: "ui-test-user", defaults: defaults)
        }
    }

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12:
            return "Good morning"
        case 12..<18:
            return "Good afternoon"
        default:
            return "Good evening"
        }
    }

    var progress: Double {
        let totalSteps = routineSections.reduce(0) { $0 + $1.steps.count }
        guard totalSteps > 0 else {
            return 0
        }

        let completedSteps = routineSections.reduce(0) { partialResult, section in
            partialResult + section.steps.filter(\.isComplete).count
        }
        return Double(completedSteps) / Double(totalSteps)
    }

    var progressLabel: String {
        "\(Int(progress * 100))%"
    }

    var completedRoutineCount: Int {
        routineSections.reduce(0) { partialResult, section in
            partialResult + section.steps.filter(\.isComplete).count
        }
    }

    var totalRoutineCount: Int {
        routineSections.reduce(0) { $0 + $1.steps.count }
    }

    var routineLevel: Int {
        max(1, (routineXP / 120) + 1)
    }

    var xpIntoCurrentLevel: Int {
        routineXP % 120
    }

    var xpRequiredForNextLevel: Int {
        120
    }

    var xpProgress: Double {
        Double(xpIntoCurrentLevel) / Double(xpRequiredForNextLevel)
    }

    var currentLevelTitle: String {
        switch routineLevel {
        case 1...2:
            "Foundation"
        case 3...4:
            "Momentum"
        case 5...6:
            "Locked In"
        default:
            "Mastery"
        }
    }

    var habitStreakSummaries: [HabitStreakSummary] {
        let routineHabitSummaries = routineSections
            .flatMap(\.steps)
            .map { step in
                HabitStreakSummary(
                    id: step.id,
                    title: step.title,
                    detail: step.isComplete ? "Completed today" : step.detail,
                    symbol: step.symbol,
                    accent: step.accent,
                    currentStreak: habitStreak(for: step.id),
                    isCompletedToday: step.isComplete,
                    progressLabel: nil
                )
            }

        let hydrationSummaries = [
            HabitStreakSummary(
                id: Self.waterHabitID,
                title: "Water",
                detail: didCompleteHabitToday(Self.waterHabitID) ? "Goal hit today" : "Keep hydration moving",
                symbol: "drop.fill",
                accent: .mint,
                currentStreak: habitStreak(for: Self.waterHabitID),
                isCompletedToday: didCompleteHabitToday(Self.waterHabitID),
                progressLabel: nil
            ),
            HabitStreakSummary(
                id: Self.electrolyteHabitID,
                title: "Electrolytes",
                detail: didCompleteHabitToday(Self.electrolyteHabitID) ? "Balanced today" : "Add your electrolyte check-in",
                symbol: "bolt.heart.fill",
                accent: .dawn,
                currentStreak: habitStreak(for: Self.electrolyteHabitID),
                isCompletedToday: didCompleteHabitToday(Self.electrolyteHabitID),
                progressLabel: nil
            )
        ]

        return routineHabitSummaries + hydrationSummaries
    }

    var dailyRoutineSections: [RoutineSection] {
        routineSections
    }

    var nextOpenStep: RoutineStep? {
        routineSections
            .flatMap(\.steps)
            .first(where: { !$0.isComplete })
    }

    var analysisGoalSummary: String {
        let titles = analysisGoals.map(\.shortTitle)
        guard !titles.isEmpty else {
            return "Clarity"
        }

        if titles.count == 1 {
            return titles[0]
        }

        if titles.count == 2 {
            return "\(titles[0]) + \(titles[1])"
        }

        return "\(titles[0]) + \(titles[1]) + \(titles.count - 2) more"
    }

    var routineSections: [RoutineSection] {
        let starterRecommendations = profile.lifestyle.starterRecommendations
        if !starterRecommendations.isEmpty {
            return personalizedRoutineSections(from: starterRecommendations)
        }

        let primaryAnchor = profile.anchors.first ?? .movement
        let secondaryAnchor = profile.anchors.dropFirst().first ?? .reflection

        return [
            RoutineSection(
                id: "launch",
                title: "Launch window",
                subtitle: "Start with intention before the world starts pulling on you.",
                accent: .dawn,
                steps: [
                    step(
                        id: "mission",
                        title: "Read your climb statement",
                        detail: profile.intention,
                        symbol: "sun.horizon.fill",
                        accent: .dawn
                    ),
                    step(
                        id: "pace",
                        title: "Set your lift-off pace",
                        detail: "Aim to be fully up by \(profile.wakeLabel) and guard the first twenty minutes for yourself.",
                        symbol: "clock.fill",
                        accent: .dawn
                    )
                ]
            ),
            RoutineSection(
                id: "focus",
                title: "Focus block",
                subtitle: profile.focusTrack.routinePrompt,
                accent: .sky,
                steps: [
                    step(
                        id: "deep-work",
                        title: profile.focusTrack.blockTitle,
                        detail: profile.focusTrack.blockDetail,
                        symbol: profile.focusTrack.symbol,
                        accent: .sky
                    ),
                    step(
                        id: "noise-down",
                        title: "Drop the background noise",
                        detail: "Silence one distraction source before you open your main work.",
                        symbol: "bell.slash.fill",
                        accent: .sky
                    )
                ]
            ),
            RoutineSection(
                id: "anchors",
                title: "Reset and close",
                subtitle: "Keep the climb sustainable so tomorrow starts higher.",
                accent: .mint,
                steps: [
                    step(
                        id: "primary-anchor",
                        title: "\(primaryAnchor.title) anchor",
                        detail: primaryAnchor.detail,
                        symbol: primaryAnchor.symbol,
                        accent: .mint
                    ),
                    step(
                        id: "secondary-anchor",
                        title: "\(secondaryAnchor.title) close-out",
                        detail: secondaryAnchor.detail,
                        symbol: secondaryAnchor.symbol,
                        accent: .mint
                    )
                ]
            )
        ]
    }

    private func personalizedRoutineSections(from recommendations: [RoutineStarterRecommendation]) -> [RoutineSection] {
        let morningIDs = ["morning-hydration", "morning-prime"]
        let dayIDs = ["work-school-block", "midday-meal", "hydration-check", "movement-breaks", "posture-reset", "active-recovery"]
        let eveningIDs = ["workout-window", "evening-meal", "wind-down"]

        return [
            routineSection(
                id: "personalized-morning",
                title: "Morning launch",
                subtitle: "Built around your \(profile.lifestyle.wakeLabel) wake-up.",
                accent: .dawn,
                recommendations: recommendations.filter { morningIDs.contains($0.id) }
            ),
            routineSection(
                id: "personalized-day",
                title: "Work / school rhythm",
                subtitle: "\(profile.lifestyle.workSchoolStartLabel) to \(profile.lifestyle.workSchoolEndLabel), tuned for a \(profile.lifestyle.dayActivity.title.lowercased()) day.",
                accent: .sky,
                recommendations: recommendations.filter { dayIDs.contains($0.id) }
            ),
            routineSection(
                id: "personalized-evening",
                title: "Training and recovery",
                subtitle: "Close the loop before your \(profile.lifestyle.bedLabel) bedtime.",
                accent: .mint,
                recommendations: recommendations.filter { eveningIDs.contains($0.id) }
            )
        ]
        .filter { !$0.steps.isEmpty }
    }

    private func routineSection(
        id: String,
        title: String,
        subtitle: String,
        accent: RoutineAccent,
        recommendations: [RoutineStarterRecommendation]
    ) -> RoutineSection {
        RoutineSection(
            id: id,
            title: title,
            subtitle: subtitle,
            accent: accent,
            steps: recommendations.map { recommendation in
                step(
                    id: recommendation.id,
                    title: "\(recommendation.timeLabel) - \(recommendation.title)",
                    detail: recommendation.detail,
                    symbol: recommendation.symbol,
                    accent: recommendation.accent
                )
            }
        )
    }

    func toggleAnchor(_ anchor: HabitAnchor) {
        if let index = profile.anchors.firstIndex(of: anchor) {
            if profile.anchors.count > 1 {
                profile.anchors.remove(at: index)
            }
        } else {
            profile.anchors.append(anchor)
        }
    }

    func toggleAnalysisGoal(_ goal: AnalysisGoal) {
        if let index = analysisGoals.firstIndex(of: goal) {
            analysisGoals.remove(at: index)
        } else {
            analysisGoals.append(goal)
            analysisGoals.sort { lhs, rhs in
                let lhsIndex = AnalysisGoal.allCases.firstIndex(of: lhs) ?? 0
                let rhsIndex = AnalysisGoal.allCases.firstIndex(of: rhs) ?? 0
                return lhsIndex < rhsIndex
            }
        }
    }

    func toggleStep(_ stepID: String) {
        refreshForCurrentDate()

        if completedStepIDs.contains(stepID) {
            completedStepIDs.remove(stepID)
            updateHabitHistory(for: stepID, isCompleted: false)
        } else {
            completedStepIDs.insert(stepID)
            updateHabitHistory(for: stepID, isCompleted: true)
        }

        NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
        completedStepIDs.removeAll()
    }

    func completeOnboardingExperience() {
        completeEntryOnboarding()
        completeOnboarding()
    }

    func completeEntryIntro() {
        hasCompletedEntryIntro = true
        EntryWelcomeProgressStore.clear(defaults: defaults)
    }

    func completeEntryOnboarding() {
        hasCompletedEntryIntro = true
        hasCompletedEntryOnboarding = true
        EntryWelcomeProgressStore.clear(defaults: defaults)
        EntryOnboardingProgressStore.clear(defaults: defaults)
    }

    func resetEntryIntro() {
        hasCompletedEntryIntro = false
        hasCompletedEntryOnboarding = false
        EntryWelcomeProgressStore.clear(defaults: defaults)
        EntryOnboardingProgressStore.clear(defaults: defaults)
    }

    private(set) var appliedUserID: String?

    /// Re-reads UserDefaults. A launch before the first unlock (iOS prewarming) sees empty
    /// defaults, which would otherwise leave this model believing onboarding never happened.
    func reloadPersistedStateFromDisk() {
        restoreGlobalState()
        restorePersistedState()
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        appliedUserID = userID
        let newNamespace = Self.namespace(for: userID)
        guard newNamespace != storageNamespace else {
            return
        }

        // Onboarding runs signed out; migration skips accounts that already have state, so keep the typed name.
        let onboardingName = storageNamespace == Self.namespace(for: nil) ? profile.name : ""
        migrateLegacyStateIfNeeded(to: userID)
        storageNamespace = newNamespace
        completedStepIDs.removeAll()
        restorePersistedState()
        if userID != nil,
           profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !onboardingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            profile.name = onboardingName
        }
    }

    func resetEntryOnboarding() {
        hasCompletedEntryOnboarding = false
        EntryOnboardingProgressStore.clear(defaults: defaults)
    }

    func resetRoutineProgress() {
        completedStepIDs.removeAll()
    }

    func clearLocalAccountData() {
        removeProfileAvatar()

        [
            Keys.hasCompletedOnboarding,
            Keys.routineProfile,
            Keys.completedStepIDs,
            Keys.routineXP,
            Keys.trackerState,
            Keys.habitHistory,
            Keys.lastRoutineDay
        ].forEach { key in
            defaults.removeObject(forKey: namespacedKey(key))
        }

        isRestoringPersistedState = true
        hasCompletedOnboarding = false
        profile = RoutineProfile()
        completedStepIDs = []
        routineXP = 0
        trackerState = RoutineTrackerState()
        habitHistoryByDay = [:]
        lastRoutineDay = DailyCheckInStore.ymd(for: .now)
        isRestoringPersistedState = false
    }

    /// Records the water/electrolyte habit for today from the hydration tracker,
    /// which is the single source of truth for intake.
    func syncHydrationHabits(waterGoalMet: Bool, electrolytesBalanced: Bool, now: Date = .now) {
        refreshForCurrentDate(now: now)
        updateHabitHistory(for: Self.waterHabitID, isCompleted: waterGoalMet, now: now)
        updateHabitHistory(for: Self.electrolyteHabitID, isCompleted: electrolytesBalanced, now: now)
    }

    func adjustCalories(by amount: Int) {
        refreshForCurrentDate()
        trackerState.caloriesLogged = max(0, trackerState.caloriesLogged + amount)
    }

    func adjustExerciseMinutes(by amount: Int) {
        refreshForCurrentDate()
        trackerState.exerciseMinutes = max(0, trackerState.exerciseMinutes + amount)
    }

    func refreshForCurrentDate(now: Date = .now) {
        let todayKey = DailyCheckInStore.ymd(for: now)
        guard lastRoutineDay != todayKey else {
            return
        }

        completedStepIDs.removeAll()
        trackerState.caloriesLogged = 0
        trackerState.exerciseMinutes = 0
        lastRoutineDay = todayKey
    }

    func habitStreak(for habitID: String, now: Date = .now) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var streak = 0

        for offset in 0..<366 {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else {
                break
            }

            let key = DailyCheckInStore.ymd(for: date)
            let didComplete = habitHistoryByDay[key]?.contains(habitID) == true

            if didComplete {
                streak += 1
                continue
            }

            if offset == 0 {
                continue
            }

            break
        }

        return streak
    }

    func didCompleteHabitToday(_ habitID: String, now: Date = .now) -> Bool {
        let todayKey = DailyCheckInStore.ymd(for: now)
        return habitHistoryByDay[todayKey]?.contains(habitID) == true
    }

    private func step(
        id: String,
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent
    ) -> RoutineStep {
        RoutineStep(
            id: id,
            title: title,
            detail: detail,
            symbol: symbol,
            accent: accent,
            isComplete: completedStepIDs.contains(id)
        )
    }

    private func persistProfile() {
        guard let data = try? JSONEncoder().encode(profile) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(Keys.routineProfile))
    }

    private func persistTrackerState() {
        guard let data = try? JSONEncoder().encode(trackerState) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(Keys.trackerState))
    }

    private func persistHabitHistory() {
        guard let data = try? JSONEncoder().encode(habitHistoryByDay) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(Keys.habitHistory))
    }

    private func persistCompletedStepIDs() {
        guard let data = try? JSONEncoder().encode(Array(completedStepIDs).sorted()) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(Keys.completedStepIDs))
    }

    func saveProfileAvatar(data: Data, fileExtension: String = "jpg") throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: avatarStorageDirectory,
            withIntermediateDirectories: true
        )

        if let existingRelativePath = profile.avatarRelativePath {
            let existingURL = avatarStorageDirectory.appendingPathComponent(existingRelativePath, isDirectory: false)
            try? fileManager.removeItem(at: existingURL)
        }

        let filename = "avatar-\(storageNamespace).\(fileExtension)"
        let destinationURL = avatarStorageDirectory.appendingPathComponent(filename, isDirectory: false)
        try data.write(to: destinationURL, options: .atomic)
        profile.avatarRelativePath = filename
    }

    func removeProfileAvatar() {
        guard let existingRelativePath = profile.avatarRelativePath else {
            return
        }

        let existingURL = avatarStorageDirectory.appendingPathComponent(existingRelativePath, isDirectory: false)
        try? FileManager.default.removeItem(at: existingURL)
        profile.avatarRelativePath = nil
    }

    private func persistAnalysisGoals() {
        guard let data = try? JSONEncoder().encode(analysisGoals) else {
            return
        }

        defaults.set(data, forKey: GlobalKeys.analysisGoals)
    }

    private func restoreGlobalState() {
        isRestoringPersistedState = true
        defer { isRestoringPersistedState = false }

        if defaults.object(forKey: GlobalKeys.hasCompletedEntryIntro) != nil {
            hasCompletedEntryIntro = defaults.bool(forKey: GlobalKeys.hasCompletedEntryIntro)
        } else {
            hasCompletedEntryIntro = false
        }

        if defaults.object(forKey: GlobalKeys.hasCompletedEntryOnboarding) != nil {
            hasCompletedEntryOnboarding = defaults.bool(forKey: GlobalKeys.hasCompletedEntryOnboarding)
        } else {
            hasCompletedEntryOnboarding = false
        }

        if
            let data = defaults.data(forKey: GlobalKeys.analysisGoals),
            let decoded = try? JSONDecoder().decode([AnalysisGoal].self, from: data)
        {
            analysisGoals = decoded
        } else {
            analysisGoals = AnalysisGoal.defaultSelection
        }
    }

    private func restorePersistedState() {
        isRestoringPersistedState = true
        defer { isRestoringPersistedState = false }

        let onboardingKey = namespacedKey(Keys.hasCompletedOnboarding)
        if defaults.object(forKey: onboardingKey) != nil {
            hasCompletedOnboarding = defaults.bool(forKey: onboardingKey)
        } else {
            hasCompletedOnboarding = false
        }

        let routineKey = namespacedKey(Keys.routineProfile)
        if
            let data = defaults.data(forKey: routineKey),
            let decoded = try? JSONDecoder().decode(RoutineProfile.self, from: data)
        {
            profile = decoded
        } else {
            profile = RoutineProfile()
        }

        let completedKey = namespacedKey(Keys.completedStepIDs)
        if
            let data = defaults.data(forKey: completedKey),
            let decoded = try? JSONDecoder().decode([String].self, from: data)
        {
            completedStepIDs = Set(decoded)
        } else {
            completedStepIDs = []
        }

        let xpKey = namespacedKey(Keys.routineXP)
        if defaults.object(forKey: xpKey) != nil {
            routineXP = defaults.integer(forKey: xpKey)
        } else {
            routineXP = 0
        }

        let trackerKey = namespacedKey(Keys.trackerState)
        if
            let data = defaults.data(forKey: trackerKey),
            let decoded = try? JSONDecoder().decode(RoutineTrackerState.self, from: data)
        {
            trackerState = decoded
        } else {
            trackerState = RoutineTrackerState()
        }

        let habitHistoryKey = namespacedKey(Keys.habitHistory)
        if
            let data = defaults.data(forKey: habitHistoryKey),
            let decoded = try? JSONDecoder().decode([String: [String]].self, from: data)
        {
            habitHistoryByDay = decoded
        } else {
            habitHistoryByDay = [:]
        }

        let lastRoutineDayKey = namespacedKey(Keys.lastRoutineDay)
        if let savedDay = defaults.string(forKey: lastRoutineDayKey) {
            lastRoutineDay = savedDay
        } else {
            lastRoutineDay = DailyCheckInStore.ymd(for: .now)
        }

        refreshForCurrentDate()
    }

    private func migrateLegacyStateIfNeeded(to userID: String?) {
        guard let userID else {
            return
        }

        let destinationNamespace = Self.namespace(for: userID)
        let hasDestinationState =
            defaults.object(forKey: namespacedKey(Keys.hasCompletedOnboarding, namespace: destinationNamespace)) != nil ||
            defaults.data(forKey: namespacedKey(Keys.routineProfile, namespace: destinationNamespace)) != nil ||
            defaults.data(forKey: namespacedKey(Keys.completedStepIDs, namespace: destinationNamespace)) != nil ||
            defaults.object(forKey: namespacedKey(Keys.routineXP, namespace: destinationNamespace)) != nil ||
            defaults.data(forKey: namespacedKey(Keys.trackerState, namespace: destinationNamespace)) != nil ||
            defaults.data(forKey: namespacedKey(Keys.habitHistory, namespace: destinationNamespace)) != nil ||
            defaults.string(forKey: namespacedKey(Keys.lastRoutineDay, namespace: destinationNamespace)) != nil

        guard !hasDestinationState else {
            return
        }

        let guestOnboardingKey = Self.namespacedKey(Keys.hasCompletedOnboarding, namespace: "guest")
        let guestProfileKey = Self.namespacedKey(Keys.routineProfile, namespace: "guest")
        let guestCompletedKey = Self.namespacedKey(Keys.completedStepIDs, namespace: "guest")
        let guestXPKey = Self.namespacedKey(Keys.routineXP, namespace: "guest")
        let guestTrackerKey = Self.namespacedKey(Keys.trackerState, namespace: "guest")
        let guestHabitHistoryKey = Self.namespacedKey(Keys.habitHistory, namespace: "guest")
        let guestLastRoutineDayKey = Self.namespacedKey(Keys.lastRoutineDay, namespace: "guest")

        if let guestOnboarding = defaults.object(forKey: guestOnboardingKey) {
            defaults.set(guestOnboarding, forKey: namespacedKey(Keys.hasCompletedOnboarding, namespace: destinationNamespace))
        } else if let legacyOnboarding = defaults.object(forKey: Keys.hasCompletedOnboarding) {
            defaults.set(legacyOnboarding, forKey: namespacedKey(Keys.hasCompletedOnboarding, namespace: destinationNamespace))
        }

        if let guestProfile = defaults.data(forKey: guestProfileKey) {
            defaults.set(guestProfile, forKey: namespacedKey(Keys.routineProfile, namespace: destinationNamespace))
        } else if let legacyProfile = defaults.data(forKey: Keys.routineProfile) {
            defaults.set(legacyProfile, forKey: namespacedKey(Keys.routineProfile, namespace: destinationNamespace))
        }

        if let guestCompleted = defaults.data(forKey: guestCompletedKey) {
            defaults.set(guestCompleted, forKey: namespacedKey(Keys.completedStepIDs, namespace: destinationNamespace))
        }

        if let guestXP = defaults.object(forKey: guestXPKey) {
            defaults.set(guestXP, forKey: namespacedKey(Keys.routineXP, namespace: destinationNamespace))
        }

        if let guestTracker = defaults.data(forKey: guestTrackerKey) {
            defaults.set(guestTracker, forKey: namespacedKey(Keys.trackerState, namespace: destinationNamespace))
        } else if let legacyTracker = defaults.data(forKey: Keys.trackerState) {
            defaults.set(legacyTracker, forKey: namespacedKey(Keys.trackerState, namespace: destinationNamespace))
        }

        if let guestHabitHistory = defaults.data(forKey: guestHabitHistoryKey) {
            defaults.set(guestHabitHistory, forKey: namespacedKey(Keys.habitHistory, namespace: destinationNamespace))
        }

        if let guestLastRoutineDay = defaults.string(forKey: guestLastRoutineDayKey) {
            defaults.set(guestLastRoutineDay, forKey: namespacedKey(Keys.lastRoutineDay, namespace: destinationNamespace))
        }
    }

    private func xpReward(for stepID: String) -> Int {
        switch stepID {
        case "mission", "pace":
            12
        case "deep-work", "noise-down":
            18
        case "primary-anchor", "secondary-anchor":
            14
        default:
            10
        }
    }

    private func namespacedKey(_ key: String, namespace: String? = nil) -> String {
        Self.namespacedKey(key, namespace: namespace ?? storageNamespace)
    }

    private static func namespace(for userID: String?) -> String {
        guard let userID, !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "guest"
        }

        return "user.\(userID)"
    }

    private static func namespacedKey(_ key: String, namespace: String) -> String {
        "\(namespace).\(key)"
    }

    private var avatarStorageDirectory: URL {
        defaultsDirectory
            .appendingPathComponent("AIscendProfileAvatars", isDirectory: true)
    }

    private var defaultsDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    }

    private func updateHabitHistory(for habitID: String, isCompleted: Bool, now: Date = .now) {
        let dayKey = DailyCheckInStore.ymd(for: now)
        var completedHabits = Set(habitHistoryByDay[dayKey] ?? [])

        if isCompleted {
            completedHabits.insert(habitID)
        } else {
            completedHabits.remove(habitID)
        }

        if completedHabits.isEmpty {
            habitHistoryByDay.removeValue(forKey: dayKey)
        } else {
            habitHistoryByDay[dayKey] = completedHabits.sorted()
        }
    }

    private static let waterHabitID = "water"
    private static let electrolyteHabitID = "electrolytes"
}
