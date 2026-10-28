//
//  GrowthLifecycleModels.swift
//  AIscend
//

import Foundation

enum GrowthHabitPlanKind: String, Codable, CaseIterable, Hashable, Sendable {
    case formation
    case replacement
}

enum GrowthHabitPlanStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case draft
    case active
    case paused
    case completed
    case archived
}

enum GrowthReplacementStrategy: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case cueDisruption = "cue_disruption"
    case increasedFriction = "increased_friction"
    case substitution
    case delay
    case contextRedesign = "context_redesign"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cueDisruption: "Remove or change the cue"
        case .increasedFriction: "Make the old response harder"
        case .substitution: "Use a competing response"
        case .delay: "Delay and redirect"
        case .contextRedesign: "Change the surrounding context"
        }
    }
}

struct GrowthHabitPlan: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 2

    let id: String
    var userID: String
    var kind: GrowthHabitPlanKind
    var status: GrowthHabitPlanStatus
    var title: String
    var domain: GrowthDomain
    var actionID: String
    var observableCue: String
    var contextAnchor: GrowthContextAnchor
    var scheduledWindow: GrowthScheduledWindow?
    var validWeekdays: [Int]
    var targetResponse: String
    var minimumResponse: String
    var lightResponse: String
    var fullResponse: String
    var environmentPreparation: String
    var enjoymentPairing: String?
    var predictableObstacle: String
    var copingFallback: String
    var portableVersion: String
    var accountabilityEnabled: Bool
    var unwantedResponse: String?
    var unwantedResponseFunction: String?
    var earliestInterceptionPoint: String?
    var replacementStrategy: GrowthReplacementStrategy?
    var stressFallback: String?
    var targetDoseVersion: Int
    var createdAt: Date
    var updatedAt: Date
    var schemaVersion: Int

    init(
        id: String,
        userID: String,
        kind: GrowthHabitPlanKind,
        status: GrowthHabitPlanStatus = .active,
        title: String,
        domain: GrowthDomain,
        actionID: String,
        observableCue: String,
        contextAnchor: GrowthContextAnchor,
        scheduledWindow: GrowthScheduledWindow? = nil,
        validWeekdays: [Int] = Array(1...7),
        targetResponse: String,
        minimumResponse: String,
        lightResponse: String,
        fullResponse: String,
        environmentPreparation: String,
        enjoymentPairing: String? = nil,
        predictableObstacle: String,
        copingFallback: String,
        portableVersion: String,
        accountabilityEnabled: Bool = false,
        unwantedResponse: String? = nil,
        unwantedResponseFunction: String? = nil,
        earliestInterceptionPoint: String? = nil,
        replacementStrategy: GrowthReplacementStrategy? = nil,
        stressFallback: String? = nil,
        targetDoseVersion: Int = 1,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        schemaVersion: Int = GrowthHabitPlan.schemaVersion
    ) {
        self.id = id
        self.userID = userID
        self.kind = kind
        self.status = status
        self.title = title
        self.domain = domain
        self.actionID = actionID
        self.observableCue = observableCue
        self.contextAnchor = contextAnchor
        self.scheduledWindow = scheduledWindow
        self.validWeekdays = Array(Set(validWeekdays.filter { (1...7).contains($0) })).sorted()
        self.targetResponse = targetResponse
        self.minimumResponse = minimumResponse
        self.lightResponse = lightResponse
        self.fullResponse = fullResponse
        self.environmentPreparation = environmentPreparation
        self.enjoymentPairing = enjoymentPairing
        self.predictableObstacle = predictableObstacle
        self.copingFallback = copingFallback
        self.portableVersion = portableVersion
        self.accountabilityEnabled = accountabilityEnabled
        self.unwantedResponse = unwantedResponse
        self.unwantedResponseFunction = unwantedResponseFunction
        self.earliestInterceptionPoint = earliestInterceptionPoint
        self.replacementStrategy = replacementStrategy
        self.stressFallback = stressFallback
        self.targetDoseVersion = max(targetDoseVersion, 1)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.schemaVersion = max(schemaVersion, 1)
    }

    var isSensitiveReplacementPlan: Bool { kind == .replacement }

    func growthAction(timeZoneIdentifier: String, plannedOpportunityID: String? = nil) -> GrowthAction {
        let criteria = GrowthCompletionCriteria(kind: .acknowledgement)
        let minimum = GrowthActionVariant(
            title: "Keep Momentum",
            description: minimumResponse,
            estimatedDurationSeconds: 60,
            completionCriteria: criteria
        )
        let light = GrowthActionVariant(
            title: "Light",
            description: lightResponse,
            estimatedDurationSeconds: 180,
            completionCriteria: criteria
        )
        let full = GrowthActionVariant(
            title: "Full",
            description: fullResponse,
            estimatedDurationSeconds: 600,
            completionCriteria: criteria
        )
        var window = scheduledWindow
        window?.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        return GrowthAction(
            id: actionID,
            userID: userID,
            domain: domain,
            title: title,
            description: targetResponse,
            estimatedDurationSeconds: full.estimatedDurationSeconds,
            priority: .core,
            difficulty: .adaptive,
            actionType: kind == .replacement ? .replacement : .routine,
            completionCriteria: criteria,
            source: kind == .replacement ? "habit_replacement" : "habit_builder",
            reason: kind == .replacement
                ? "Practice a competing response at the old cue."
                : "Repeat a small meaningful response at a stable cue.",
            recurrence: GrowthRecurrence(kind: .weekly, interval: 1, weekdayNumbers: validWeekdays, endDateKey: nil),
            contextAnchor: contextAnchor,
            scheduledWindow: window,
            minimumVersion: minimum,
            lightVersion: light,
            fullVersion: full,
            xpReward: 10,
            countsTowardDailyContinuity: true,
            isMeaningfulGrowthAction: true,
            extensionData: [
                "habitPlanID": id,
                "targetDoseVersion": String(targetDoseVersion),
                "sensitive": String(isSensitiveReplacementPlan)
            ].merging(plannedOpportunityID.map { ["plannedOpportunityID": $0] } ?? [:]) { current, _ in current }
        )
    }
}

enum GrowthHabitOpportunityStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case planned
    case completed
    case missed
    case intentionallySkipped = "intentionally_skipped"
    case unavailable
}

struct GrowthHabitOpportunity: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 2

    let id: String
    var userID: String
    var habitPlanID: String
    var actionID: String
    var dateKey: String
    var timeZoneIdentifier: String
    var scheduledAt: Date?
    var cueOccurredAt: Date?
    var startedAt: Date?
    var completedAt: Date?
    var status: GrowthHabitOpportunityStatus
    var completionMode: GrowthActionCompletionMode?
    var initiatedUnprompted: Bool
    var failureReason: String?
    var schemaVersion: Int

    init(
        id: String,
        userID: String,
        habitPlanID: String,
        actionID: String,
        dateKey: String,
        timeZoneIdentifier: String,
        scheduledAt: Date? = nil,
        cueOccurredAt: Date? = nil,
        startedAt: Date? = nil,
        completedAt: Date? = nil,
        status: GrowthHabitOpportunityStatus = .planned,
        completionMode: GrowthActionCompletionMode? = nil,
        initiatedUnprompted: Bool = false,
        failureReason: String? = nil,
        schemaVersion: Int = GrowthHabitOpportunity.schemaVersion
    ) {
        self.id = id
        self.userID = userID
        self.habitPlanID = habitPlanID
        self.actionID = actionID
        self.dateKey = dateKey
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.scheduledAt = scheduledAt
        self.cueOccurredAt = cueOccurredAt
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.status = status
        self.completionMode = completionMode
        self.initiatedUnprompted = initiatedUnprompted
        self.failureReason = failureReason
        self.schemaVersion = max(schemaVersion, 1)
    }

    var isValidOpportunity: Bool { status != .unavailable }
    var wasCompleted: Bool { status == .completed }
    var cueToStartLatencySeconds: Double? {
        guard let cueOccurredAt, let startedAt else { return nil }
        return max(startedAt.timeIntervalSince(cueOccurredAt), 0)
    }
}

struct HabitAutomaticityCheckIn: Codable, Hashable, Identifiable, Sendable {
    static let instrumentVersion = "SRBAI-4-v1"
    static let schemaVersion = 2

    let id: String
    var userID: String
    var habitPlanID: String
    var actionID: String
    var responses: [Int]
    var meanScore: Double
    var dateKey: String
    var timeZoneIdentifier: String
    var recordedAt: Date
    var instrumentVersion: String
    var schemaVersion: Int

    init(
        id: String,
        userID: String,
        habitPlanID: String,
        actionID: String,
        responses: [Int],
        dateKey: String,
        timeZoneIdentifier: String,
        recordedAt: Date = .now,
        instrumentVersion: String = HabitAutomaticityCheckIn.instrumentVersion,
        schemaVersion: Int = HabitAutomaticityCheckIn.schemaVersion
    ) {
        let normalized = Array(responses.prefix(4)).map { min(max($0, 1), 7) }
        self.id = id
        self.userID = userID
        self.habitPlanID = habitPlanID
        self.actionID = actionID
        self.responses = normalized
        self.meanScore = normalized.isEmpty ? 0 : Double(normalized.reduce(0, +)) / Double(normalized.count)
        self.dateKey = dateKey
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.recordedAt = recordedAt
        self.instrumentVersion = instrumentVersion
        self.schemaVersion = max(schemaVersion, 1)
    }

    var isComplete: Bool { responses.count == 4 }
}

struct GrowthHabitMetrics: Hashable, Sendable {
    let validOpportunityCount: Int
    let completionCount: Int
    let opportunityAdherence: Double
    let cueFidelity: Double?
    let unpromptedRatio: Double?
    let minimumVersionRate: Double?
    let medianInitiationLatencySeconds: Double?
    let recoveryLatencyOpportunities: Int?
}

struct GrowthHabitMetricsCalculator: Sendable {
    func calculate(_ opportunities: [GrowthHabitOpportunity]) -> GrowthHabitMetrics {
        let valid = opportunities.filter(\.isValidOpportunity)
        let completed = valid.filter(\.wasCompleted)
        let anchored = completed.filter { $0.cueOccurredAt != nil }
        let unprompted = completed.filter(\.initiatedUnprompted)
        let minimum = completed.filter { $0.completionMode == .minimum }
        let latencies = completed.compactMap(\.cueToStartLatencySeconds).sorted()
        return GrowthHabitMetrics(
            validOpportunityCount: valid.count,
            completionCount: completed.count,
            opportunityAdherence: valid.isEmpty ? 0 : Double(completed.count) / Double(valid.count),
            cueFidelity: completed.isEmpty ? nil : Double(anchored.count) / Double(completed.count),
            unpromptedRatio: completed.isEmpty ? nil : Double(unprompted.count) / Double(completed.count),
            minimumVersionRate: completed.isEmpty ? nil : Double(minimum.count) / Double(completed.count),
            medianInitiationLatencySeconds: median(latencies),
            recoveryLatencyOpportunities: recoveryLatency(valid)
        )
    }

    private func recoveryLatency(_ values: [GrowthHabitOpportunity]) -> Int? {
        let ordered = values.sorted {
            ($0.scheduledAt ?? .distantPast) < ($1.scheduledAt ?? .distantPast)
        }
        guard let miss = ordered.lastIndex(where: { $0.status == .missed }) else { return nil }
        guard miss + 1 < ordered.count else { return nil }
        guard let recovered = ordered[(miss + 1)...].firstIndex(where: \.wasCompleted) else { return nil }
        return ordered.distance(from: miss, to: recovered)
    }

    private func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let middle = values.count / 2
        return values.count.isMultiple(of: 2)
            ? (values[middle - 1] + values[middle]) / 2
            : values[middle]
    }
}

struct GrowthScalingRecommendation: Hashable, Sendable {
    let isEligible: Bool
    let reason: String
}

struct GrowthScalingPolicy: Sendable {
    let requiredAdherence = 0.80
    let requiredConsecutiveWindows = 2

    func recommendation(
        opportunities: [GrowthHabitOpportunity],
        now: Date,
        timeZoneIdentifier: String
    ) -> GrowthScalingRecommendation {
        let calendar = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier)
        let endKey = calendar.dateKey(for: now)
        let windows = (0..<requiredConsecutiveWindows).map { index -> [GrowthHabitOpportunity] in
            let windowEnd = calendar.addingDays(-(index * 7), to: endKey) ?? endKey
            let keys = Set(calendar.trailingDateKeys(endingAt: windowEnd, count: 7))
            return opportunities.filter { keys.contains($0.dateKey) && $0.isValidOpportunity }
        }
        guard windows.allSatisfy({ !$0.isEmpty }) else {
            return GrowthScalingRecommendation(isEligible: false, reason: "Complete two full weeks of valid opportunities first.")
        }
        let rates = windows.map { values in Double(values.filter(\.wasCompleted).count) / Double(values.count) }
        guard rates.allSatisfy({ $0 >= requiredAdherence }) else {
            return GrowthScalingRecommendation(isEligible: false, reason: "Keep the current dose until adherence reaches 80% for two weeks.")
        }
        return GrowthScalingRecommendation(isEligible: true, reason: "The optional target can grow while the minimum stays unchanged.")
    }
}

struct GrowthAutomaticitySchedule: Sendable {
    let minimumValidOpportunities = 4
    let cadenceDays = 14

    func isDue(
        opportunities: [GrowthHabitOpportunity],
        priorCheckIns: [HabitAutomaticityCheckIn],
        now: Date,
        timeZoneIdentifier: String
    ) -> Bool {
        let valid = opportunities.filter(\.isValidOpportunity)
        guard valid.count >= minimumValidOpportunities else { return false }
        let calendar = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier)
        if let latest = priorCheckIns.max(by: { $0.recordedAt < $1.recordedAt }) {
            let latestKey = calendar.dateKey(for: latest.recordedAt)
            let nowKey = calendar.dateKey(for: now)
            return (calendar.dayGap(from: latestKey, to: nowKey) ?? 0) >= cadenceDays
        }
        guard let first = valid.compactMap(\.scheduledAt).min() else { return valid.count >= cadenceDays }
        return (calendar.dayGap(from: calendar.dateKey(for: first), to: calendar.dateKey(for: now)) ?? 0) >= cadenceDays
    }
}

struct GrowthWeeklyReportRecord: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 2
    let id: String
    var userID: String
    var report: WeeklyAscendReport
    var generatedAt: Date
    var schemaVersion: Int
}

struct GrowthNotificationDecisionRecord: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 2
    let id: String
    var userID: String
    var opportunityID: String
    var category: IntelligentNotificationCategory
    var cue: IntelligentNotificationCue?
    var decision: String
    var suppressionReason: NotificationSuppressionReason?
    var experimentVariant: String
    var scheduledAt: Date?
    var decidedAt: Date
    var schemaVersion: Int
}

struct GrowthXPEvent: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 2
    let id: String
    var userID: String
    var completionID: String
    var amount: Int
    var source: String
    var dateKey: String
    var timeZoneIdentifier: String
    var occurredAt: Date
    var confirmedAt: Date?
    var schemaVersion: Int
}

struct GrowthRecoveryTokenWallet: Codable, Hashable, Sendable {
    static let schemaVersion = 2
    var userID: String
    var availableCount: Int
    var protectedDateKeys: Set<String>
    var spentOpportunityIDs: Set<String>
    var updatedAt: Date
    var schemaVersion: Int

    init(
        userID: String,
        availableCount: Int = 1,
        protectedDateKeys: Set<String> = [],
        spentOpportunityIDs: Set<String> = [],
        updatedAt: Date = .now,
        schemaVersion: Int = GrowthRecoveryTokenWallet.schemaVersion
    ) {
        self.userID = userID
        self.availableCount = max(availableCount, 0)
        self.protectedDateKeys = protectedDateKeys
        self.spentOpportunityIDs = spentOpportunityIDs
        self.updatedAt = updatedAt
        self.schemaVersion = max(schemaVersion, 1)
    }

    mutating func spend(opportunityID: String, dateKey: String, now: Date = .now) -> Bool {
        guard availableCount > 0, !spentOpportunityIDs.contains(opportunityID) else { return false }
        availableCount -= 1
        spentOpportunityIDs.insert(opportunityID)
        protectedDateKeys.insert(dateKey)
        updatedAt = now
        return true
    }
}

struct PendingGrowthOnboardingEnvelope: Codable, Sendable {
    static let schemaVersion = 2
    var anonymousID: String
    var selectedGoalID: String
    var contextPlan: BehavioralContextPlan
    var starterAction: GrowthAction
    var completedAt: Date?
    var claimedUserID: String?
    var createdAt: Date
    var schemaVersion: Int
}
