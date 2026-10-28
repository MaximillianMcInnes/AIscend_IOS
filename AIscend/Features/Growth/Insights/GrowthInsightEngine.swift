//
//  GrowthInsightEngine.swift
//  AIscend
//

import Foundation

enum GrowthInsightCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case consistency
    case improvement
    case behavioural
    case timing
    case recovery
    case milestone
    case crossMetric = "cross_metric"
}

struct GrowthInsight: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let userID: String
    let category: GrowthInsightCategory
    let title: String
    let detail: String
    let generatedAt: Date
    let fingerprint: String
    let evidenceCount: Int
    let metadata: [String: String]
}

struct GrowthInsightPresentation: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let userID: String
    let insightID: String
    let category: GrowthInsightCategory
    let fingerprint: String
    let generatedAt: Date
    var revealedAt: Date?
    var dismissedAt: Date?
}

struct GrowthInsightPeriodEvidence: Hashable, Sendable {
    let id: String
    let routineConsistency: Double
    let metricName: String
    let metricChange: Double
    let improvementDirectionIsValid: Bool
}

struct GrowthInsightInput: Sendable {
    let userID: String
    let now: Date
    let timeZoneIdentifier: String
    let completions: [GrowthActionCompletion]
    let scheduledOpportunityDateKeys: Set<String>
    let progressEvents: [GrowthProgressEvent]
    let recoveryLatenciesHours: [Double]
    let periodEvidence: [GrowthInsightPeriodEvidence]
    let presentations: [GrowthInsightPresentation]
    let hiddenCategories: Set<GrowthInsightCategory>
}

struct GrowthInsightEngine: Sendable {
    private let minimumDaysBetweenInsights = 3
    private let maximumInsightsPerTrailingWeek = 2

    func insight(from input: GrowthInsightInput) -> GrowthInsight? {
        guard isFrequencyEligible(input) else { return nil }
        let candidates = [
            consistencyInsight(input),
            personalBestInsight(input),
            durationInsight(input),
            timingInsight(input),
            recoveryInsight(input),
            milestoneInsight(input),
            crossMetricInsight(input)
        ].compactMap { $0 }
        let shown = Set(input.presentations.map(\.fingerprint))
        return candidates
            .filter { !input.hiddenCategories.contains($0.category) && !shown.contains($0.fingerprint) }
            .sorted {
                if $0.evidenceCount != $1.evidenceCount { return $0.evidenceCount > $1.evidenceCount }
                if $0.category.rawValue != $1.category.rawValue { return $0.category.rawValue < $1.category.rawValue }
                return $0.id < $1.id
            }
            .first
    }

    private func isFrequencyEligible(_ input: GrowthInsightInput) -> Bool {
        let recent = input.presentations.filter { $0.generatedAt >= input.now.addingTimeInterval(-7 * 86_400) }
        guard recent.count < maximumInsightsPerTrailingWeek else { return false }
        guard let latest = input.presentations.map(\.generatedAt).max() else { return true }
        return input.now.timeIntervalSince(latest) >= Double(minimumDaysBetweenInsights) * 86_400
    }

    private func consistencyInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let calendar = GrowthCalendar(timeZoneIdentifier: input.timeZoneIdentifier)
        guard let monthStart = calendar.calendar.date(from: calendar.calendar.dateComponents([.year, .month], from: input.now)) else { return nil }
        let completions = input.completions.filter { $0.timestamp >= monthStart }
        let completedKeys = Set(completions.map(\.dateKey))
        let eligibleKeys = input.scheduledOpportunityDateKeys.filter {
            guard let date = calendar.date(from: $0) else { return false }
            return date >= monthStart && date <= input.now
        }
        guard eligibleKeys.count >= 7 else { return nil }
        let rate = Double(completedKeys.intersection(eligibleKeys).count) / Double(eligibleKeys.count)
        let percent = Int((rate * 100).rounded())
        return make(
            input, category: .consistency,
            title: "Your consistency is becoming visible",
            detail: "You completed a planned routine on \(percent)% of eligible days this month.",
            fingerprint: "consistency|\(calendar.dateKey(for: monthStart))|\(percent / 5)",
            evidenceCount: eligibleKeys.count,
            metadata: ["rate": String(rate), "eligible_days": String(eligibleKeys.count)]
        )
    }

    private func personalBestInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let valid = input.progressEvents.filter {
            $0.currentValue != nil && $0.metadata["personalBest"] == "true"
        }.sorted { $0.occurredAt > $1.occurredAt }
        guard let event = valid.first else { return nil }
        return make(
            input, category: .improvement,
            title: "A new personal best",
            detail: "\(event.title) is at its best measured value so far.",
            fingerprint: "best|\(event.metadata["metricID"] ?? event.title)|\(event.currentValue ?? 0)",
            evidenceCount: max(Int(event.metadata["comparisonCount"] ?? "2") ?? 2, 2),
            metadata: ["source_event_id": event.id]
        )
    }

    private func durationInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let values = input.completions.compactMap { completion -> (Bool, Bool)? in
            guard let raw = completion.outcomeMetadata["estimated_duration_seconds"], let seconds = Int(raw) else { return nil }
            return (seconds < 300, completion.initiatedUnprompted)
        }
        let short = values.filter(\.0)
        let long = values.filter { !$0.0 }
        guard short.count >= 5, long.count >= 5 else { return nil }
        let shortRate = Double(short.filter(\.1).count) / Double(short.count)
        let longRate = Double(long.filter(\.1).count) / Double(long.count)
        guard shortRate - longRate >= 0.20 else { return nil }
        return make(
            input, category: .behavioural,
            title: "Short routines fit you better",
            detail: "You start routines under five minutes unprompted more often than longer routines.",
            fingerprint: "duration|under5|\(Int(((shortRate - longRate) * 10).rounded()))",
            evidenceCount: values.count,
            metadata: ["short_unprompted_rate": String(shortRate), "long_unprompted_rate": String(longRate)]
        )
    }

    private func timingInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let recent = input.completions.filter { $0.timestamp >= input.now.addingTimeInterval(-60 * 86_400) }
        guard recent.count >= 5 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: input.timeZoneIdentifier) ?? .current
        let buckets = Dictionary(grouping: recent) { value -> Int in
            let parts = calendar.dateComponents([.hour, .minute], from: value.timestamp)
            return (parts.hour ?? 0) * 2 + ((parts.minute ?? 0) >= 30 ? 1 : 0)
        }
        guard let strongest = buckets.sorted(by: { $0.value.count > $1.value.count }).first,
              strongest.value.count >= 3 else { return nil }
        let hour = strongest.key / 2
        let minute = strongest.key.isMultiple(of: 2) ? 0 : 30
        let time = calendar.date(from: DateComponents(hour: hour, minute: minute))?.formatted(date: .omitted, time: .shortened) ?? "your usual time"
        return make(
            input, category: .timing,
            title: "Your routine has a natural time",
            detail: "Your meaningful actions most often happen around \(time).",
            fingerprint: "timing|\(hour)|\(minute)",
            evidenceCount: strongest.value.count,
            metadata: ["hour": String(hour), "minute": String(minute)]
        )
    }

    private func recoveryInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let valid = input.recoveryLatenciesHours.filter { $0.isFinite && $0 >= 0 }
        guard valid.count >= 3 else { return nil }
        let withinDay = valid.filter { $0 <= 24 }.count
        guard Double(withinDay) / Double(valid.count) >= 0.6 else { return nil }
        return make(
            input, category: .recovery,
            title: "You recover quickly",
            detail: "You returned within one day after \(withinDay) of your last \(valid.count) recorded lapses.",
            fingerprint: "recovery|\(withinDay)|\(valid.count)",
            evidenceCount: valid.count,
            metadata: ["within_24h": String(withinDay), "lapses": String(valid.count)]
        )
    }

    private func milestoneInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let total = input.completions.count
        let milestones = [500, 250, 100, 50, 25, 10]
        guard let milestone = milestones.first(where: { total >= $0 }) else { return nil }
        return make(
            input, category: .milestone,
            title: "\(milestone) meaningful actions",
            detail: "You have completed at least \(milestone) meaningful actions with AIscend.",
            fingerprint: "milestone|\(milestone)",
            evidenceCount: milestone,
            metadata: ["milestone": String(milestone)]
        )
    }

    private func crossMetricInsight(_ input: GrowthInsightInput) -> GrowthInsight? {
        let valid = input.periodEvidence.filter {
            $0.improvementDirectionIsValid && $0.metricChange != 0
        }
        guard valid.count >= 3,
              let strongest = valid.max(by: { $0.routineConsistency < $1.routineConsistency }),
              strongest.routineConsistency >= 0.75 else { return nil }
        return make(
            input, category: .crossMetric,
            title: "Two strong periods overlapped",
            detail: "Your strongest measured \(strongest.metricName.lowercased()) improvement period overlapped with high routine consistency. This is an association, not proof of cause.",
            fingerprint: "cross|\(strongest.id)|\(strongest.metricName)",
            evidenceCount: valid.count,
            metadata: ["period_id": strongest.id, "observational": "true"]
        )
    }

    private func make(
        _ input: GrowthInsightInput,
        category: GrowthInsightCategory,
        title: String,
        detail: String,
        fingerprint: String,
        evidenceCount: Int,
        metadata: [String: String]
    ) -> GrowthInsight {
        GrowthInsight(
            id: "insight|\(input.userID)|\(fingerprint)",
            userID: input.userID,
            category: category,
            title: title,
            detail: detail,
            generatedAt: input.now,
            fingerprint: fingerprint,
            evidenceCount: evidenceCount,
            metadata: metadata
        )
    }
}
