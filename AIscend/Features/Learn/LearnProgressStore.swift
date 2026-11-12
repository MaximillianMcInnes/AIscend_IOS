//
//  LearnProgressStore.swift
//  AIscend
//
//  Lesson progress, check answers and Premium-offer dismissals, kept in
//  UserDefaults on this iPhone per account and backed up by AccountBackup; the
//  analytics events Learn sends are listed in Docs/LearnAndPremiumDiscovery.md.
//

import Foundation

struct LearnProgress: Codable, Equatable {
    var completed: [String: Date] = [:]
    /// The option index picked on each lesson's check. Never sent to analytics.
    var checkAnswers: [String: Int] = [:]
    /// "Not now" taps per offer id.
    var offerDismissals: [String: [Date]] = [:]
    var offerDay: String?
    var offersShownOnDay: [String] = []
    var lastVisit: Date?
}

/// When an in-lesson Premium offer may appear. Explicitly opening a locked lesson bypasses this.
enum LearnOfferRules {
    static let maxPerDay = 1
    static let snoozeDays = 30
    /// After this many "Not now" taps the offer never comes back.
    static let maxDismissals = 2

    static func canShow(_ offer: LearnOffer, progress: LearnProgress, isPremium: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        guard !isPremium else { return false }
        let dismissals = progress.offerDismissals[offer.id] ?? []
        guard dismissals.count < maxDismissals else { return false }
        if let last = dismissals.max(),
           let snoozeEnds = calendar.date(byAdding: .day, value: snoozeDays, to: last),
           now < snoozeEnds {
            return false
        }
        guard progress.offerDay == dayKey(now, calendar: calendar) else { return true }
        return progress.offersShownOnDay.contains(offer.id) || progress.offersShownOnDay.count < maxPerDay
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}

@MainActor
final class LearnProgressStore: ObservableObject {
    @Published private(set) var progress: LearnProgress
    /// The visit before this one, for a no-pressure "welcome back".
    let previousVisit: Date?

    private let defaults: UserDefaults
    private let key: String
    private let namespace: String

    init(userID: String?, defaults: UserDefaults = .standard, now: Date = .now) {
        self.defaults = defaults
        key = Self.key(userID)
        namespace = userID ?? "local"
        var loaded = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(LearnProgress.self, from: $0) } ?? LearnProgress()
        previousVisit = loaded.lastVisit
        loaded.lastVisit = now
        progress = loaded
        save()
    }

    nonisolated static func key(_ userID: String?) -> String {
        "aiscend.learn.progress.\(userID ?? "local")"
    }

    /// Union of two saved copies: earliest completion per lesson, device answers and
    /// offer state first, every "not now" tap kept.
    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        guard let theirs = try? JSONDecoder().decode(LearnProgress.self, from: remote) else { return nil }
        let ours = local.flatMap { try? JSONDecoder().decode(LearnProgress.self, from: $0) } ?? LearnProgress()
        var merged = ours
        merged.completed.merge(theirs.completed) { min($0, $1) }
        merged.checkAnswers.merge(theirs.checkAnswers) { mine, _ in mine }
        merged.offerDismissals.merge(theirs.offerDismissals) { Array(Set($0 + $1)).sorted() }
        if ours.offerDay == nil {
            merged.offerDay = theirs.offerDay
            merged.offersShownOnDay = theirs.offersShownOnDay
        }
        merged.lastVisit = [ours.lastVisit, theirs.lastVisit].compactMap { $0 }.max()
        return try? JSONEncoder().encode(merged)
    }

    nonisolated static func clearStoredData(userID: String?, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(userID))
    }

    func isCompleted(_ lesson: LearnLesson) -> Bool {
        progress.completed[lesson.id] != nil
    }

    func completedCount(in lessons: [LearnLesson]) -> Int {
        lessons.filter(isCompleted).count
    }

    /// The first unfinished lesson the user can open, in focus order.
    func nextLesson(focus: [AnalysisGoal], isPremium: Bool) -> LearnLesson? {
        LearnCatalogue.pillars(focus: focus)
            .flatMap { pillar in LearnCatalogue.visibleLessons.filter { $0.pillar == pillar } }
            .first { $0.status == .ready && !isCompleted($0) && ($0.access == .free || isPremium) }
    }

    func complete(_ lesson: LearnLesson, now: Date = .now) {
        guard progress.completed[lesson.id] == nil else { return }
        progress.completed[lesson.id] = now
        save()
        AnalyticsManager.logEvent("learn_lesson_completed", parameters: [
            "lesson_id": lesson.id,
            "pillar": lesson.pillar.rawValue,
            "answered_check": progress.checkAnswers[lesson.id] != nil
        ])
    }

    func answer(_ lesson: LearnLesson, option: Int) {
        guard let check = lesson.check, progress.checkAnswers[lesson.id] == nil else { return }
        progress.checkAnswers[lesson.id] = option
        save()
        AnalyticsManager.logEvent("learn_check_answered", parameters: [
            "lesson_id": lesson.id,
            "correct": option == check.answerIndex
        ])
    }

    func canShow(_ offer: LearnOffer, isPremium: Bool, now: Date = .now) -> Bool {
        LearnOfferRules.canShow(offer, progress: progress, isPremium: isPremium, now: now)
    }

    func recordShown(_ offer: LearnOffer, lesson: LearnLesson, now: Date = .now) {
        let day = LearnOfferRules.dayKey(now)
        if progress.offerDay != day {
            progress.offerDay = day
            progress.offersShownOnDay = []
        }
        guard !progress.offersShownOnDay.contains(offer.id) else { return }
        progress.offersShownOnDay.append(offer.id)
        save()
        AnalyticsManager.logEvent("learn_offer_shown", parameters: ["offer_id": offer.id, "lesson_id": lesson.id])
    }

    func dismiss(_ offer: LearnOffer, lesson: LearnLesson, now: Date = .now) {
        progress.offerDismissals[offer.id, default: []].append(now)
        save()
        AnalyticsManager.logEvent("learn_offer_dismissed", parameters: ["offer_id": offer.id, "lesson_id": lesson.id])
    }

    private func save() {
        if let data = try? JSONEncoder().encode(progress) {
            defaults.set(data, forKey: key)
            AccountBackup.shared.scheduleUpload(.learnProgress, namespace: namespace, data: data)
        }
    }
}
