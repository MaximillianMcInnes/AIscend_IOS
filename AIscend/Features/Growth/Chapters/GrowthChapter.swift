//
//  GrowthChapter.swift
//  AIscend
//

import Foundation

struct GrowthChapter: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let userID: String
    var startedAt: Date
    var endedAt: Date?
    var goals: [GrowthGoal]
    var planVersion: String
    var reason: String
    var summary: String
}

enum GrowthChapterLandmark: String, Codable, Hashable, Sendable {
    case immediate
    case monday
    case firstDayOfMonth = "first_day_of_month"
    case birthday
    case newYear = "new_year"
    case suppliedLifeTransition = "supplied_life_transition"
}

struct NewChapterOffer: Hashable, Sendable {
    let shouldOffer: Bool
    let absenceDays: Int
    let suggestedLandmark: GrowthChapterLandmark
    let suggestedStartAt: Date
    let immediateAction: GrowthAction?
}

struct NewChapterEngine: Sendable {
    var significantAbsenceDays = 21

    func offer(
        lastMeaningfulActionAt: Date?,
        now: Date,
        calendar: Calendar = .current,
        actions: [GrowthAction]
    ) -> NewChapterOffer {
        guard let lastMeaningfulActionAt else {
            return NewChapterOffer(
                shouldOffer: false,
                absenceDays: 0,
                suggestedLandmark: .immediate,
                suggestedStartAt: now,
                immediateAction: immediateAction(actions)
            )
        }
        let days = max(calendar.dateComponents([.day], from: calendar.startOfDay(for: lastMeaningfulActionAt), to: calendar.startOfDay(for: now)).day ?? 0, 0)
        let landmark = suggestedLandmark(now: now, calendar: calendar)
        return NewChapterOffer(
            shouldOffer: days >= max(significantAbsenceDays, 1),
            absenceDays: days,
            suggestedLandmark: landmark.0,
            suggestedStartAt: landmark.1,
            immediateAction: immediateAction(actions)
        )
    }

    func startChapter(
        userID: String,
        goals: [GrowthGoal],
        planVersion: String,
        reason: String,
        previous: GrowthChapter?,
        now: Date
    ) -> (endedPrevious: GrowthChapter?, newChapter: GrowthChapter) {
        var ended = previous
        if ended?.endedAt == nil { ended?.endedAt = now }
        let chapter = GrowthChapter(
            id: "chapter|\(userID)|\(Int(now.timeIntervalSince1970))",
            userID: userID,
            startedAt: now,
            endedAt: nil,
            goals: goals,
            planVersion: planVersion,
            reason: reason,
            summary: goals.isEmpty
                ? "A fresh chapter built around the user's current schedule."
                : "A fresh chapter focused on \(goals.map(\.title).joined(separator: ", "))."
        )
        return (ended, chapter)
    }

    private func immediateAction(_ actions: [GrowthAction]) -> GrowthAction? {
        actions.filter { action in
            action.isActive
                && action.isMeaningfulGrowthAction
                && (30...120).contains(action.minimumVersion.estimatedDurationSeconds)
        }
        .sorted {
            if $0.priority != $1.priority { return $0.priority.sortRank < $1.priority.sortRank }
            if $0.minimumVersion.estimatedDurationSeconds != $1.minimumVersion.estimatedDurationSeconds {
                return $0.minimumVersion.estimatedDurationSeconds < $1.minimumVersion.estimatedDurationSeconds
            }
            return $0.id < $1.id
        }
        .first
    }

    private func suggestedLandmark(now: Date, calendar: Calendar) -> (GrowthChapterLandmark, Date) {
        if calendar.component(.day, from: now) == 1 { return (.firstDayOfMonth, now) }
        if calendar.component(.weekday, from: now) == 2 { return (.monday, now) }
        if calendar.component(.month, from: now) == 1, calendar.component(.day, from: now) <= 3 { return (.newYear, now) }
        return (.immediate, now)
    }
}

private extension GrowthActionPriority {
    var sortRank: Int {
        switch self {
        case .core: 0
        case .recommended: 1
        case .low: 2
        }
    }
}
