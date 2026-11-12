//
//  EntryOnboardingProgressStore.swift
//  AIscend
//

import Foundation

struct EntryOnboardingProgressSnapshot: Codable, Equatable {
    static let currentSchemaVersion = 3

    let schemaVersion: Int
    let pageRawValue: Int
    let draft: EntryOnboardingDraft
    let starterAction: GrowthAction?
    let starterActionCompleted: Bool
    let routineBuildIsComplete: Bool

    init(
        page: EntryOnboardingPage,
        draft: EntryOnboardingDraft,
        starterAction: GrowthAction?,
        starterActionCompleted: Bool,
        routineBuildIsComplete: Bool
    ) {
        schemaVersion = Self.currentSchemaVersion
        pageRawValue = page.rawValue
        var stableDraft = draft
        stableDraft.goals = AnalysisGoal.allCases.filter(draft.goals.contains)
        stableDraft.outcomeGoals = Set(draft.outcomeGoals.ordered)
        self.draft = stableDraft
        self.starterAction = starterAction
        self.starterActionCompleted = starterActionCompleted
        self.routineBuildIsComplete = routineBuildIsComplete
    }

    var page: EntryOnboardingPage? {
        EntryOnboardingPage(rawValue: pageRawValue)
    }

    func restoringDraft() -> EntryOnboardingDraft {
        draft
    }
}

enum EntryOnboardingProgressStore {
    private static let key = "aiscend.entryOnboarding.progress.v1"

    static func load(defaults: UserDefaults = .standard) -> EntryOnboardingProgressSnapshot? {
        guard
            let data = defaults.data(forKey: key),
            let snapshot = try? JSONDecoder().decode(EntryOnboardingProgressSnapshot.self, from: data),
            (2...EntryOnboardingProgressSnapshot.currentSchemaVersion).contains(snapshot.schemaVersion),
            snapshot.page != nil
        else {
            return nil
        }

        return snapshot
    }

    static func save(
        _ snapshot: EntryOnboardingProgressSnapshot,
        defaults: UserDefaults = .standard
    ) {
        guard let data = try? JSONEncoder().encode(snapshot) else {
            return
        }

        defaults.set(data, forKey: key)
    }

    static func hasSavedProgress(defaults: UserDefaults = .standard) -> Bool {
        load(defaults: defaults) != nil
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}

/// Which signed-out journey this install runs. Locked the first time it is read,
/// so a Remote Config change never swaps the flow under someone mid-way.
enum EntryOnboardingVariant: String {
    /// The original 33-page journey with the six-slide intro and both tours.
    case classic
    /// Merged question pages, chapter progress, skippable moments, one tour.
    case streamlined

    private static let key = "aiscend.entryOnboarding.variant.v1"

    /// The variant this install will get, without locking it in or logging the assignment.
    @MainActor
    static var peek: EntryOnboardingVariant {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitest-onboarding-classic") { return .classic }
        if arguments.contains("--uitest-onboarding-streamlined") { return .streamlined }
        if let saved = UserDefaults.standard.string(forKey: key).flatMap(Self.init(rawValue:)) { return saved }
        return RemoteConfigManager.shared.onboardingV2Enabled ? .streamlined : .classic
    }

    @MainActor
    static var current: EntryOnboardingVariant {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitest-onboarding-classic") { return .classic }
        if arguments.contains("--uitest-onboarding-streamlined") { return .streamlined }

        let defaults = UserDefaults.standard
        if let saved = defaults.string(forKey: key).flatMap(Self.init(rawValue:)) {
            return saved
        }
        let resolved: Self = RemoteConfigManager.shared.onboardingV2Enabled ? .streamlined : .classic
        defaults.set(resolved.rawValue, forKey: key)
        // Lets the onboarding funnel be split by version.
        AnalyticsManager.setUserProperty(.onboardingVariant, value: resolved.rawValue)
        AnalyticsManager.logRaw("onboarding_variant_assigned", parameters: [
            "variant": resolved.rawValue,
            "app_area": "onboarding"
        ])
        return resolved
    }
}

enum EntryWelcomeProgressStore {
    static let pageKey = "aiscend.entryWelcome.page.v1"

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: pageKey)
    }
}
