//
//  RoutineIntelligenceStore.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

@MainActor
final class RoutineIntelligenceStore: ObservableObject {
    private enum Keys {
        static let completionRecords = "aiscend.routineIntelligence.completionRecords"
        static let dismissedSuggestions = "aiscend.routineIntelligence.dismissedSuggestions"
        static let reminderPreferences = "aiscend.routineIntelligence.reminderPreferences"
        static let soundFeedbackEnabled = "aiscend.routineIntelligence.soundFeedbackEnabled"
    }

    @Published private(set) var completionRecords: [RoutineCompletionRecord]
    @Published private(set) var dismissedSuggestionIDs: Set<String>
    @Published private(set) var reminderPreferences: [RoutineReminderPreference]
    @Published var isSoundFeedbackEnabled: Bool {
        didSet {
            defaults.set(isSoundFeedbackEnabled, forKey: namespacedKey(Keys.soundFeedbackEnabled))
        }
    }

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var storageNamespace: String

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        self.storageNamespace = Self.namespace(for: userID)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        self.completionRecords = Self.load(
            [RoutineCompletionRecord].self,
            key: Keys.completionRecords,
            namespace: storageNamespace,
            defaults: defaults,
            decoder: decoder
        ) ?? []
        self.dismissedSuggestionIDs = Set(
            Self.load(
                [String].self,
                key: Keys.dismissedSuggestions,
                namespace: storageNamespace,
                defaults: defaults,
                decoder: decoder
            ) ?? []
        )
        self.reminderPreferences = Self.load(
            [RoutineReminderPreference].self,
            key: Keys.reminderPreferences,
            namespace: storageNamespace,
            defaults: defaults,
            decoder: decoder
        ) ?? []
        self.isSoundFeedbackEnabled = Self.loadSoundFeedbackPreference(
            namespace: storageNamespace,
            defaults: defaults
        )
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let nextNamespace = Self.namespace(for: userID)
        guard nextNamespace != storageNamespace else {
            return
        }

        storageNamespace = nextNamespace
        completionRecords = Self.load(
            [RoutineCompletionRecord].self,
            key: Keys.completionRecords,
            namespace: storageNamespace,
            defaults: defaults,
            decoder: decoder
        ) ?? []
        dismissedSuggestionIDs = Set(
            Self.load(
                [String].self,
                key: Keys.dismissedSuggestions,
                namespace: storageNamespace,
                defaults: defaults,
                decoder: decoder
            ) ?? []
        )
        reminderPreferences = Self.load(
            [RoutineReminderPreference].self,
            key: Keys.reminderPreferences,
            namespace: storageNamespace,
            defaults: defaults,
            decoder: decoder
        ) ?? []
        isSoundFeedbackEnabled = Self.loadSoundFeedbackPreference(
            namespace: storageNamespace,
            defaults: defaults
        )
    }

    func recordCompletion(
        step: RoutineStep,
        section: RoutineSection,
        completedAt: Date = .now
    ) {
        let category = RoutineHabitCategory.inferred(
            stepID: step.id,
            title: step.title,
            sectionID: section.id
        )
        let difficulty = RoutineDifficultyLevel.inferred(stepID: step.id, category: category)
        let duration = estimatedDuration(for: step.id, category: category)
        let dateKey = DailyCheckInStore.ymd(for: completedAt)
        let record = RoutineCompletionRecord(
            routineItemId: step.id,
            title: step.title,
            category: category,
            completedAt: completedAt,
            scheduledTime: scheduledTime(for: step.id, completedAt: completedAt),
            difficulty: difficulty,
            estimatedDuration: duration,
            wasSkipped: false,
            date: dateKey
        )

        upsert(record)
    }

    func recordSkippedOrRemoved(
        step: RoutineStep,
        section: RoutineSection,
        now: Date = .now
    ) {
        let category = RoutineHabitCategory.inferred(
            stepID: step.id,
            title: step.title,
            sectionID: section.id
        )
        let dateKey = DailyCheckInStore.ymd(for: now)
        let record = RoutineCompletionRecord(
            routineItemId: step.id,
            title: step.title,
            category: category,
            completedAt: nil,
            scheduledTime: scheduledTime(for: step.id, completedAt: now),
            difficulty: RoutineDifficultyLevel.inferred(stepID: step.id, category: category),
            estimatedDuration: estimatedDuration(for: step.id, category: category),
            wasSkipped: true,
            date: dateKey
        )

        upsert(record)
    }

    func dismissSuggestion(_ suggestion: RoutineSuggestion) {
        dismissedSuggestionIDs.insert(suggestion.id)
        persistDismissedSuggestions()
    }

    func applySuggestion(_ suggestion: RoutineSuggestion) {
        if let category = suggestion.category {
            let preference = RoutineReminderPreference(
                id: category.rawValue,
                category: category,
                preferredWindow: suggestion.recommendedWindow ?? .morning,
                isEnabled: true,
                updatedAt: .now
            )

            upsert(preference)
        }

        dismissSuggestion(suggestion)
    }

    func isDismissed(_ suggestion: RoutineSuggestion) -> Bool {
        dismissedSuggestionIDs.contains(suggestion.id)
    }

    private func upsert(_ record: RoutineCompletionRecord) {
        if let index = completionRecords.firstIndex(where: { $0.id == record.id }) {
            completionRecords[index] = record
        } else {
            completionRecords.append(record)
        }

        completionRecords.sort { lhs, rhs in
            if lhs.date == rhs.date {
                return lhs.routineItemId < rhs.routineItemId
            }

            return lhs.date > rhs.date
        }
        completionRecords = Array(completionRecords.prefix(420))
        persistCompletionRecords()
    }

    private func upsert(_ preference: RoutineReminderPreference) {
        if let index = reminderPreferences.firstIndex(where: { $0.id == preference.id }) {
            reminderPreferences[index] = preference
        } else {
            reminderPreferences.append(preference)
        }

        persistReminderPreferences()
    }

    private func estimatedDuration(for stepID: String, category: RoutineHabitCategory) -> Int {
        switch category {
        case .focus:
            return 20
        case .movement:
            return 12
        case .skincare, .grooming:
            return 8
        case .hydration, .planning, .mindset:
            return 4
        case .nutrition:
            return 10
        case .recovery, .reflection:
            return 6
        }
    }

    private func scheduledTime(for stepID: String, completedAt: Date) -> Date? {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: completedAt)
        let hour: Int

        if stepID.contains("deep") || stepID.contains("noise") {
            hour = 10
        } else if stepID.contains("anchor") || stepID.contains("close") {
            hour = 19
        } else {
            hour = 8
        }

        return calendar.date(byAdding: .hour, value: hour, to: day)
    }

    private func persistCompletionRecords() {
        persist(completionRecords, key: Keys.completionRecords)
    }

    private func persistDismissedSuggestions() {
        persist(Array(dismissedSuggestionIDs).sorted(), key: Keys.dismissedSuggestions)
    }

    private func persistReminderPreferences() {
        persist(reminderPreferences, key: Keys.reminderPreferences)
    }

    private func persist<T: Encodable>(_ value: T, key: String) {
        guard let data = try? encoder.encode(value) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(key))
    }

    private static func loadSoundFeedbackPreference(namespace: String, defaults: UserDefaults) -> Bool {
        let key = namespacedKey(Keys.soundFeedbackEnabled, namespace: namespace)
        guard defaults.object(forKey: key) != nil else {
            return true
        }

        return defaults.bool(forKey: key)
    }

    private static func load<T: Decodable>(
        _ type: T.Type,
        key: String,
        namespace: String,
        defaults: UserDefaults,
        decoder: JSONDecoder
    ) -> T? {
        guard let data = defaults.data(forKey: namespacedKey(key, namespace: namespace)) else {
            return nil
        }

        return try? decoder.decode(T.self, from: data)
    }

    private func namespacedKey(_ key: String) -> String {
        Self.namespacedKey(key, namespace: storageNamespace)
    }

    private static func namespacedKey(_ key: String, namespace: String) -> String {
        "\(key).\(namespace)"
    }

    private static func namespace(for userID: String?) -> String {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }
}
