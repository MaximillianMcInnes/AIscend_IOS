//
//  WeeklyAscendReportService.swift
//  AIscend
//

import Foundation

struct WeeklyAscendReportInput: Sendable {
    let userID: String
    let weekEndingAt: Date
    let timeZoneIdentifier: String
    let dayEvidence: [GrowthDayEvidence]
    let completions: [GrowthActionCompletion]
    let progressEvents: [GrowthProgressEvent]
    let recoveryState: RecoveryState
}

struct WeeklyBehaviourChange: Codable, Hashable, Sendable {
    let title: String
    let percentagePointChange: Double
}

struct WeeklyAscendReport: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let userID: String
    let weekStartKey: String
    let weekEndKey: String
    let meaningfulDays: Int
    let eligibleDays: Int
    let actionsCompleted: Int
    let strongestDomain: GrowthDomain?
    let mostImprovedBehaviour: WeeklyBehaviourChange?
    let measuredProgress: [GrowthProgressEvent]
    let recoverySummary: String?
    let nextPriority: String
    let maintain: String?
    let simplify: String?
    let isLightReport: Bool
    let generatedAt: Date

    func progressEvent() -> GrowthProgressEvent {
        GrowthProgressEvent(
            id: "weekly-report|\(id)",
            userID: userID,
            type: GrowthProgressEventType(rawValue: "weekly_report"),
            domain: strongestDomain ?? GrowthDomain(rawValue: "general"),
            title: "Weekly Ascend Report",
            summary: "\(meaningfulDays) of \(eligibleDays) meaningful days and \(actionsCompleted) actions completed.",
            occurredAt: generatedAt,
            sourceID: id,
            sourceCollection: "weeklyAscendReports",
            metadata: [
                "weekStartKey": weekStartKey,
                "weekEndKey": weekEndKey,
                "lightReport": String(isLightReport)
            ]
        )
    }
}

struct WeeklyAscendReportService: Sendable {
    func generate(_ input: WeeklyAscendReportInput, now: Date = .now) -> WeeklyAscendReport {
        let calendar = GrowthCalendar(timeZoneIdentifier: input.timeZoneIdentifier)
        let endKey = calendar.dateKey(for: input.weekEndingAt)
        let weekKeys = calendar.trailingDateKeys(endingAt: endKey, count: 7)
        let priorEnd = calendar.addingDays(-7, to: endKey) ?? endKey
        let priorKeys = calendar.trailingDateKeys(endingAt: priorEnd, count: 7)
        let weekSet = Set(weekKeys)
        let currentEvidence = input.dayEvidence.filter { weekSet.contains($0.dateKey) }
        let meaningfulDays = Set(currentEvidence.filter(\.qualifiesForContinuity).map(\.dateKey)).count
        let eligibleDays = Set(currentEvidence.filter { $0.scheduledCoreActionCount > 0 }.map(\.dateKey)).count
        let completions = input.completions.filter { weekSet.contains($0.dateKey) }
        let strongestDomain = strongestDomain(completions)
        let behaviour = mostImprovedBehaviour(
            currentKeys: weekKeys,
            priorKeys: priorKeys,
            completions: input.completions
        )
        let startDate = weekKeys.first.flatMap(calendar.date(from:)) ?? input.weekEndingAt.addingTimeInterval(-6 * 86_400)
        let measured = input.progressEvents.filter {
            $0.occurredAt >= startDate
                && $0.occurredAt <= input.weekEndingAt
                && $0.previousValue != nil
                && $0.currentValue != nil
        }
        let light = meaningfulDays < 2 && completions.count < 3 && measured.isEmpty
        let priority = strongestDomain.map { "Complete one high-value \(domainTitle($0).lowercased()) action on your next planned day." }
            ?? "Choose one small action that makes next week easier to start."
        let maintain = meaningfulDays >= 4
            ? "Keep the routine structure that supported \(meaningfulDays) meaningful days."
            : nil
        let minimumCount = completions.filter { $0.completionMode == .minimum }.count
        let simplify = minimumCount >= max(completions.count / 2, 2)
            ? "Your minimum version carried much of this week. Consider simplifying the standard plan."
            : nil

        return WeeklyAscendReport(
            id: "\(input.userID)|\(endKey)",
            userID: input.userID,
            weekStartKey: weekKeys.first ?? endKey,
            weekEndKey: endKey,
            meaningfulDays: meaningfulDays,
            eligibleDays: eligibleDays,
            actionsCompleted: completions.count,
            strongestDomain: strongestDomain,
            mostImprovedBehaviour: behaviour,
            measuredProgress: measured,
            recoverySummary: recoverySummary(input.recoveryState),
            nextPriority: priority,
            maintain: maintain,
            simplify: simplify,
            isLightReport: light,
            generatedAt: now
        )
    }

    private func strongestDomain(_ values: [GrowthActionCompletion]) -> GrowthDomain? {
        let domains = values.compactMap { $0.outcomeMetadata["domain"] }.map(GrowthDomain.init(rawValue:))
        return Dictionary(grouping: domains, by: { $0 })
            .map { (domain: $0.key, count: $0.value.count) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.domain.rawValue < $1.domain.rawValue
            }
            .first?.domain
    }

    private func mostImprovedBehaviour(
        currentKeys: [String],
        priorKeys: [String],
        completions: [GrowthActionCompletion]
    ) -> WeeklyBehaviourChange? {
        let current = completionRates(keys: Set(currentKeys), completions: completions)
        let previous = completionRates(keys: Set(priorKeys), completions: completions)
        return current.compactMap { key, rate -> WeeklyBehaviourChange? in
            guard let previousRate = previous[key] else { return nil }
            return WeeklyBehaviourChange(
                title: key.replacingOccurrences(of: "_", with: " ").capitalized,
                percentagePointChange: (rate - previousRate) * 100
            )
        }
        .filter { $0.percentagePointChange > 0 }
        .max { $0.percentagePointChange < $1.percentagePointChange }
    }

    private func completionRates(
        keys: Set<String>,
        completions: [GrowthActionCompletion]
    ) -> [String: Double] {
        let values = completions.filter { keys.contains($0.dateKey) }
        let grouped = Dictionary(grouping: values) { $0.outcomeMetadata["time_window"] ?? "all actions" }
        return grouped.mapValues { entries in
            Double(Set(entries.map(\.dateKey)).count) / Double(max(keys.count, 1))
        }
    }

    private func recoverySummary(_ state: RecoveryState) -> String? {
        switch state {
        case .active: nil
        case .missedOnce: "One off-day did not erase the work around it."
        case .missedMultiple, .brokenContinuity: "You returned after disruption; the next plan should stay focused and light."
        case .longAbsence: "This week is a new baseline, not a backlog."
        case .repeatedFailure: "Repeated friction suggests the plan needs simplification."
        case .freshStart: "A fresh chapter started this week while earlier progress remained intact."
        default: nil
        }
    }

    private func domainTitle(_ domain: GrowthDomain) -> String {
        domain.rawValue.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
