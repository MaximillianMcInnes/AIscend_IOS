//
//  NextMoveModels.swift
//  AIscend
//

import Foundation

struct NextMoveScanSignal: Hashable, Sendable {
    let id: String
    let domain: GrowthDomain
    let occurredAt: Date
    let recommendedActionIDs: Set<String>

    init(
        id: String,
        domain: GrowthDomain,
        occurredAt: Date,
        recommendedActionIDs: Set<String> = []
    ) {
        self.id = id
        self.domain = domain
        self.occurredAt = occurredAt
        self.recommendedActionIDs = recommendedActionIDs
    }
}

struct NextMoveRecommendationSignal: Hashable, Sendable {
    let id: String
    let actionID: String?
    let domain: GrowthDomain?
    let strength: Double
    let createdAt: Date
    let expiresAt: Date?

    init(
        id: String,
        actionID: String? = nil,
        domain: GrowthDomain? = nil,
        strength: Double,
        createdAt: Date,
        expiresAt: Date? = nil
    ) {
        self.id = id
        self.actionID = actionID
        self.domain = domain
        self.strength = min(max(strength, 0), 1)
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }
}

struct NextMovePreferenceHistory: Hashable, Sendable {
    var preferredDurationSeconds: Int?
    var preferredDomains: Set<GrowthDomain>
    var preferredActionTypes: Set<GrowthActionType>
    var preferredAnchorIDs: Set<String>

    init(
        preferredDurationSeconds: Int? = nil,
        preferredDomains: Set<GrowthDomain> = [],
        preferredActionTypes: Set<GrowthActionType> = [],
        preferredAnchorIDs: Set<String> = []
    ) {
        self.preferredDurationSeconds = preferredDurationSeconds.map { max($0, 0) }
        self.preferredDomains = preferredDomains
        self.preferredActionTypes = preferredActionTypes
        self.preferredAnchorIDs = preferredAnchorIDs
    }
}

struct NextMoveCandidate: Hashable, Sendable {
    let action: GrowthAction
    var expectedValue: Double
    var dueAt: Date?
    var prerequisiteActionIDs: Set<String>
    var contextualAnchorIDs: Set<String>
    var missedCount: Int

    init(
        action: GrowthAction,
        expectedValue: Double = 0.5,
        dueAt: Date? = nil,
        prerequisiteActionIDs: Set<String> = [],
        contextualAnchorIDs: Set<String> = [],
        missedCount: Int = 0
    ) {
        self.action = action
        self.expectedValue = min(max(expectedValue, 0), 1)
        self.dueAt = dueAt
        self.prerequisiteActionIDs = prerequisiteActionIDs
        self.contextualAnchorIDs = contextualAnchorIDs
        self.missedCount = max(missedCount, 0)
    }
}

struct NextMoveEngineInput: Sendable {
    let now: Date
    let timeZoneIdentifier: String
    let dailyPlan: DailyGrowthPlan?
    let incompleteActions: [NextMoveCandidate]
    let userGoals: [GrowthGoal]
    let domainPriorities: [GrowthDomain: Double]
    let recentScans: [NextMoveScanSignal]
    let recentRecommendations: [NextMoveRecommendationSignal]
    let previousCompletions: [GrowthActionCompletion]
    let missedActionIDs: Set<String>
    let recoveryState: RecoveryState
    let contextAnchors: [GrowthContextAnchor]
    let currentPlanMode: GrowthPlanMode
    let preferenceHistory: NextMovePreferenceHistory

    init(
        now: Date,
        timeZoneIdentifier: String,
        dailyPlan: DailyGrowthPlan?,
        incompleteActions: [NextMoveCandidate],
        userGoals: [GrowthGoal],
        domainPriorities: [GrowthDomain: Double] = [:],
        recentScans: [NextMoveScanSignal] = [],
        recentRecommendations: [NextMoveRecommendationSignal] = [],
        previousCompletions: [GrowthActionCompletion] = [],
        missedActionIDs: Set<String> = [],
        recoveryState: RecoveryState,
        contextAnchors: [GrowthContextAnchor] = [],
        currentPlanMode: GrowthPlanMode,
        preferenceHistory: NextMovePreferenceHistory = NextMovePreferenceHistory()
    ) {
        self.now = now
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.dailyPlan = dailyPlan
        self.incompleteActions = incompleteActions
        self.userGoals = userGoals
        self.domainPriorities = domainPriorities
        self.recentScans = recentScans
        self.recentRecommendations = recentRecommendations
        self.previousCompletions = previousCompletions
        self.missedActionIDs = missedActionIDs
        self.recoveryState = recoveryState
        self.contextAnchors = contextAnchors
        self.currentPlanMode = currentPlanMode
        self.preferenceHistory = preferenceHistory
    }
}

struct NextMoveScoreBreakdown: Hashable, Sendable {
    let urgency: Double
    let expectedValue: Double
    let goalRelevance: Double
    let timeAppropriateness: Double
    let durationFit: Double
    let routineContext: Double
    let overdue: Double
    let recoveryFit: Double
    let repetition: Double
    let scanRecommendation: Double
    let preferenceFit: Double

    var total: Double {
        urgency + expectedValue + goalRelevance + timeAppropriateness
            + durationFit + routineContext + overdue + recoveryFit
            + repetition + scanRecommendation + preferenceFit
    }
}

struct NextMoveAlternative: Identifiable, Hashable, Sendable {
    var id: String { action.id }
    let action: GrowthAction
    let reason: String
    let estimatedDuration: Int
    let mode: GrowthPlanMode
    let priorityScore: Double
}

struct NextMove: Identifiable, Hashable, Sendable {
    var id: String { action.id }
    let action: GrowthAction
    let reason: String
    let estimatedDuration: Int
    let mode: GrowthPlanMode
    let priorityScore: Double
    let contextualExplanation: String
    let scoreBreakdown: NextMoveScoreBreakdown
    let alternativeActions: [NextMoveAlternative]
}

