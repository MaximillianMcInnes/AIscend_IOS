//
//  GrowthModels.swift
//  AIscend
//

import Foundation

struct GrowthGoal: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var title: String
    var domain: GrowthDomain
    var source: String
    var metadata: [String: String]

    init(
        id: String,
        title: String,
        domain: GrowthDomain,
        source: String,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.domain = domain
        self.source = source
        self.metadata = metadata
    }
}

struct GrowthClockTime: Codable, Hashable, Sendable {
    var hour: Int
    var minute: Int

    init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    var minutesSinceMidnight: Int { hour * 60 + minute }
}

struct GrowthRoutineTimePreference: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var label: String
    var time: GrowthClockTime
    var weekdayNumbers: [Int]
    var isEnabled: Bool

    init(
        id: String,
        label: String,
        time: GrowthClockTime,
        weekdayNumbers: [Int] = Array(1...7),
        isEnabled: Bool = true
    ) {
        self.id = id
        self.label = label
        self.time = time
        self.weekdayNumbers = Array(Set(weekdayNumbers.filter { (1...7).contains($0) })).sorted()
        self.isEnabled = isEnabled
    }
}

struct GrowthContextAnchor: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var title: String
    var detail: String?
    var source: String

    init(id: String, title: String, detail: String? = nil, source: String = "user") {
        self.id = id
        self.title = title
        self.detail = detail
        self.source = source
    }
}

struct GrowthConsistencySummary: Codable, Hashable, Sendable {
    var sevenDayRate: Double
    var thirtyDayRate: Double
    var ninetyDayRate: Double
    var lifetimeQualifiedDays: Int
    var lifetimeMeaningfulActions: Int
    var lastCalculatedAt: Date?

    static let empty = GrowthConsistencySummary(
        sevenDayRate: 0,
        thirtyDayRate: 0,
        ninetyDayRate: 0,
        lifetimeQualifiedDays: 0,
        lifetimeMeaningfulActions: 0,
        lastCalculatedAt: nil
    )
}

struct GrowthContinuityInfo: Codable, Hashable, Sendable {
    var currentDays: Int
    var longestDays: Int
    var lastQualifiedDateKey: String?
    var graceDaysRemaining: Int
    var lastRecoveryAt: Date?

    static let empty = GrowthContinuityInfo(
        currentDays: 0,
        longestDays: 0,
        lastQualifiedDateKey: nil,
        graceDaysRemaining: 0,
        lastRecoveryAt: nil
    )
}

struct GrowthPlanReference: Codable, Hashable, Sendable {
    var id: String
    var version: String
    var dateKey: String?
    var sourceCollection: String
}

struct UserGrowthProfile: Codable, Hashable, Sendable {
    static let schemaVersion = 2
    static let migrationVersion = 2

    var userID: String
    var primaryGoals: [GrowthGoal]
    var secondaryGoals: [GrowthGoal]
    var selectedDomains: [GrowthDomain]
    var preferredRoutineTimes: [GrowthRoutineTimePreference]
    var preferredContextualAnchors: [GrowthContextAnchor]
    var currentGrowthStage: GrowthStage
    var onboardingComplete: Bool
    var timeZoneIdentifier: String
    var notificationPreferences: AIScendNotificationPreferences
    var difficultyPreference: GrowthDifficulty
    var currentConsistency: GrowthConsistencySummary
    var continuity: GrowthContinuityInfo
    var recoveryState: RecoveryState
    var xp: Int
    var ascendLevel: Int
    var currentPlan: GrowthPlanReference?
    var schemaVersion: Int
    var migrationVersion: Int
    var createdAt: Date?
    var updatedAt: Date?
    var extensionData: [String: String]

    init(
        userID: String,
        primaryGoals: [GrowthGoal] = [],
        secondaryGoals: [GrowthGoal] = [],
        selectedDomains: [GrowthDomain] = [],
        preferredRoutineTimes: [GrowthRoutineTimePreference] = [],
        preferredContextualAnchors: [GrowthContextAnchor] = [],
        currentGrowthStage: GrowthStage = .start,
        onboardingComplete: Bool = false,
        timeZoneIdentifier: String = TimeZone.current.identifier,
        notificationPreferences: AIScendNotificationPreferences = AIScendNotificationPreferences(),
        difficultyPreference: GrowthDifficulty = .adaptive,
        currentConsistency: GrowthConsistencySummary = .empty,
        continuity: GrowthContinuityInfo = .empty,
        recoveryState: RecoveryState = .freshStart,
        xp: Int = 0,
        ascendLevel: Int = 1,
        currentPlan: GrowthPlanReference? = nil,
        schemaVersion: Int = UserGrowthProfile.schemaVersion,
        migrationVersion: Int = UserGrowthProfile.migrationVersion,
        createdAt: Date? = nil,
        updatedAt: Date? = nil,
        extensionData: [String: String] = [:]
    ) {
        self.userID = userID
        self.primaryGoals = primaryGoals
        self.secondaryGoals = secondaryGoals
        self.selectedDomains = selectedDomains
        self.preferredRoutineTimes = preferredRoutineTimes
        self.preferredContextualAnchors = preferredContextualAnchors
        self.currentGrowthStage = currentGrowthStage
        self.onboardingComplete = onboardingComplete
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.notificationPreferences = notificationPreferences
        self.difficultyPreference = difficultyPreference
        self.currentConsistency = currentConsistency
        self.continuity = continuity
        self.recoveryState = recoveryState
        self.xp = max(xp, 0)
        self.ascendLevel = max(ascendLevel, 1)
        self.currentPlan = currentPlan
        self.schemaVersion = max(schemaVersion, 1)
        self.migrationVersion = max(migrationVersion, 0)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.extensionData = extensionData
    }

    private enum CodingKeys: String, CodingKey {
        case userID, primaryGoals, secondaryGoals, selectedDomains
        case preferredRoutineTimes, preferredContextualAnchors, currentGrowthStage
        case onboardingComplete, timeZoneIdentifier, notificationPreferences
        case difficultyPreference, currentConsistency, continuity, recoveryState
        case xp, ascendLevel, currentPlan, schemaVersion, migrationVersion
        case createdAt, updatedAt, extensionData
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            userID: try container.decodeIfPresent(String.self, forKey: .userID) ?? "",
            primaryGoals: try container.decodeIfPresent([GrowthGoal].self, forKey: .primaryGoals) ?? [],
            secondaryGoals: try container.decodeIfPresent([GrowthGoal].self, forKey: .secondaryGoals) ?? [],
            selectedDomains: try container.decodeIfPresent([GrowthDomain].self, forKey: .selectedDomains) ?? [],
            preferredRoutineTimes: try container.decodeIfPresent([GrowthRoutineTimePreference].self, forKey: .preferredRoutineTimes) ?? [],
            preferredContextualAnchors: try container.decodeIfPresent([GrowthContextAnchor].self, forKey: .preferredContextualAnchors) ?? [],
            currentGrowthStage: try container.decodeIfPresent(GrowthStage.self, forKey: .currentGrowthStage) ?? .start,
            onboardingComplete: try container.decodeIfPresent(Bool.self, forKey: .onboardingComplete) ?? false,
            timeZoneIdentifier: try container.decodeIfPresent(String.self, forKey: .timeZoneIdentifier) ?? TimeZone.current.identifier,
            notificationPreferences: try container.decodeIfPresent(AIScendNotificationPreferences.self, forKey: .notificationPreferences) ?? AIScendNotificationPreferences(),
            difficultyPreference: try container.decodeIfPresent(GrowthDifficulty.self, forKey: .difficultyPreference) ?? .adaptive,
            currentConsistency: try container.decodeIfPresent(GrowthConsistencySummary.self, forKey: .currentConsistency) ?? .empty,
            continuity: try container.decodeIfPresent(GrowthContinuityInfo.self, forKey: .continuity) ?? .empty,
            recoveryState: try container.decodeIfPresent(RecoveryState.self, forKey: .recoveryState) ?? .freshStart,
            xp: try container.decodeIfPresent(Int.self, forKey: .xp) ?? 0,
            ascendLevel: try container.decodeIfPresent(Int.self, forKey: .ascendLevel) ?? 1,
            currentPlan: try container.decodeIfPresent(GrowthPlanReference.self, forKey: .currentPlan),
            schemaVersion: try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1,
            migrationVersion: try container.decodeIfPresent(Int.self, forKey: .migrationVersion) ?? 0,
            createdAt: try container.decodeIfPresent(Date.self, forKey: .createdAt),
            updatedAt: try container.decodeIfPresent(Date.self, forKey: .updatedAt),
            extensionData: try container.decodeIfPresent([String: String].self, forKey: .extensionData) ?? [:]
        )
    }
}

struct GrowthCompletionCriteria: Codable, Hashable, Sendable {
    var kind: GrowthCompletionCriteriaKind
    var targetValue: Double?
    var unit: String?
    var checklistItemIDs: [String]
    var metadata: [String: String]

    init(
        kind: GrowthCompletionCriteriaKind = .acknowledgement,
        targetValue: Double? = nil,
        unit: String? = nil,
        checklistItemIDs: [String] = [],
        metadata: [String: String] = [:]
    ) {
        self.kind = kind
        self.targetValue = targetValue
        self.unit = unit
        self.checklistItemIDs = checklistItemIDs
        self.metadata = metadata
    }
}

struct GrowthLinkedAnalysis: Codable, Hashable, Sendable {
    var analysisID: String
    var analysisType: String
    var collectionPath: String?
    var metricIDs: [String]
}

struct GrowthRecurrence: Codable, Hashable, Sendable {
    var kind: GrowthRecurrenceKind
    var interval: Int
    var weekdayNumbers: [Int]
    var endDateKey: String?

    static let oneOff = GrowthRecurrence(kind: .oneOff, interval: 1, weekdayNumbers: [], endDateKey: nil)
    static let daily = GrowthRecurrence(kind: .daily, interval: 1, weekdayNumbers: [], endDateKey: nil)
}

struct GrowthScheduledWindow: Codable, Hashable, Sendable {
    var start: GrowthClockTime?
    var end: GrowthClockTime?
    var timeZoneIdentifier: String
    var weekdayNumbers: [Int]
    var anchorID: String?

    init(
        start: GrowthClockTime? = nil,
        end: GrowthClockTime? = nil,
        timeZoneIdentifier: String = TimeZone.current.identifier,
        weekdayNumbers: [Int] = [],
        anchorID: String? = nil
    ) {
        self.start = start
        self.end = end
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.weekdayNumbers = Array(Set(weekdayNumbers.filter { (1...7).contains($0) })).sorted()
        self.anchorID = anchorID
    }
}

struct GrowthActionVariant: Codable, Hashable, Sendable {
    var title: String?
    var description: String
    var estimatedDurationSeconds: Int
    var completionCriteria: GrowthCompletionCriteria

    init(
        title: String? = nil,
        description: String,
        estimatedDurationSeconds: Int,
        completionCriteria: GrowthCompletionCriteria = GrowthCompletionCriteria()
    ) {
        self.title = title
        self.description = description
        self.estimatedDurationSeconds = max(estimatedDurationSeconds, 0)
        self.completionCriteria = completionCriteria
    }
}

struct GrowthAction: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 1

    let id: String
    var userID: String
    var domain: GrowthDomain
    var title: String
    var description: String
    var estimatedDurationSeconds: Int
    var priority: GrowthActionPriority
    var difficulty: GrowthDifficulty
    var actionType: GrowthActionType
    var completionCriteria: GrowthCompletionCriteria
    var source: String
    var reason: String
    var linkedAnalysis: GrowthLinkedAnalysis?
    var recurrence: GrowthRecurrence
    var contextAnchor: GrowthContextAnchor?
    var scheduledWindow: GrowthScheduledWindow?
    var minimumVersion: GrowthActionVariant
    var lightVersion: GrowthActionVariant
    var fullVersion: GrowthActionVariant
    var xpReward: Int
    var countsTowardDailyContinuity: Bool
    var isMeaningfulGrowthAction: Bool
    var isActive: Bool
    var schemaVersion: Int
    var extensionData: [String: String]

    init(
        id: String,
        userID: String,
        domain: GrowthDomain,
        title: String,
        description: String,
        estimatedDurationSeconds: Int,
        priority: GrowthActionPriority,
        difficulty: GrowthDifficulty,
        actionType: GrowthActionType,
        completionCriteria: GrowthCompletionCriteria,
        source: String,
        reason: String,
        linkedAnalysis: GrowthLinkedAnalysis? = nil,
        recurrence: GrowthRecurrence = .oneOff,
        contextAnchor: GrowthContextAnchor? = nil,
        scheduledWindow: GrowthScheduledWindow? = nil,
        minimumVersion: GrowthActionVariant,
        lightVersion: GrowthActionVariant,
        fullVersion: GrowthActionVariant,
        xpReward: Int,
        countsTowardDailyContinuity: Bool,
        isMeaningfulGrowthAction: Bool,
        isActive: Bool = true,
        schemaVersion: Int = GrowthAction.schemaVersion,
        extensionData: [String: String] = [:]
    ) {
        self.id = id
        self.userID = userID
        self.domain = domain
        self.title = title
        self.description = description
        self.estimatedDurationSeconds = max(estimatedDurationSeconds, 0)
        self.priority = priority
        self.difficulty = difficulty
        self.actionType = actionType
        self.completionCriteria = completionCriteria
        self.source = source
        self.reason = reason
        self.linkedAnalysis = linkedAnalysis
        self.recurrence = recurrence
        self.contextAnchor = contextAnchor
        self.scheduledWindow = scheduledWindow
        self.minimumVersion = minimumVersion
        self.lightVersion = lightVersion
        self.fullVersion = fullVersion
        self.xpReward = max(xpReward, 0)
        self.countsTowardDailyContinuity = countsTowardDailyContinuity
        self.isMeaningfulGrowthAction = isMeaningfulGrowthAction
        self.isActive = isActive
        self.schemaVersion = max(schemaVersion, 1)
        self.extensionData = extensionData
    }
}

struct DailyGrowthPlan: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 1

    let id: String
    var dateKey: String
    var userID: String
    var timeZoneIdentifier: String
    var generatedActionIDs: [String]
    var coreActionIDs: [String]
    var recommendedActionIDs: [String]
    var optionalActionIDs: [String]
    var completedActionIDs: [String]
    var completionState: GrowthPlanCompletionState
    var mode: GrowthPlanMode
    var generatedAt: Date?
    var generatedBy: String
    var generationVersion: String
    var schemaVersion: Int
    var extensionData: [String: String]

    init(
        id: String,
        dateKey: String,
        userID: String,
        timeZoneIdentifier: String,
        generatedActionIDs: [String],
        coreActionIDs: [String],
        recommendedActionIDs: [String],
        optionalActionIDs: [String],
        completedActionIDs: [String] = [],
        completionState: GrowthPlanCompletionState = .notStarted,
        mode: GrowthPlanMode = .full,
        generatedAt: Date? = nil,
        generatedBy: String,
        generationVersion: String,
        schemaVersion: Int = DailyGrowthPlan.schemaVersion,
        extensionData: [String: String] = [:]
    ) {
        self.id = id
        self.dateKey = dateKey
        self.userID = userID
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.generatedActionIDs = Self.unique(generatedActionIDs)
        self.coreActionIDs = Self.unique(coreActionIDs)
        self.recommendedActionIDs = Self.unique(recommendedActionIDs)
        self.optionalActionIDs = Self.unique(optionalActionIDs)
        self.completedActionIDs = Self.unique(completedActionIDs)
        self.completionState = completionState
        self.mode = mode
        self.generatedAt = generatedAt
        self.generatedBy = generatedBy
        self.generationVersion = generationVersion
        self.schemaVersion = max(schemaVersion, 1)
        self.extensionData = extensionData
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}

struct GrowthActionCompletion: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 1

    let id: String
    var actionID: String
    var userID: String
    var planID: String?
    var dateKey: String
    var timeZoneIdentifier: String
    var timestamp: Date
    var recordedAt: Date?
    var completionMode: GrowthActionCompletionMode
    var initiatedFromPushNotification: Bool
    var initiatedUnprompted: Bool
    var timeFromAppOpenSeconds: Double?
    var xpGained: Int
    var outcomeMetadata: [String: String]
    var schemaVersion: Int

    init(
        id: String,
        actionID: String,
        userID: String,
        planID: String? = nil,
        dateKey: String,
        timeZoneIdentifier: String,
        timestamp: Date,
        recordedAt: Date? = nil,
        completionMode: GrowthActionCompletionMode,
        initiatedFromPushNotification: Bool,
        initiatedUnprompted: Bool,
        timeFromAppOpenSeconds: Double? = nil,
        xpGained: Int,
        outcomeMetadata: [String: String] = [:],
        schemaVersion: Int = GrowthActionCompletion.schemaVersion
    ) {
        self.id = id
        self.actionID = actionID
        self.userID = userID
        self.planID = planID
        self.dateKey = dateKey
        self.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        self.timestamp = timestamp
        self.recordedAt = recordedAt
        self.completionMode = completionMode
        self.initiatedFromPushNotification = initiatedFromPushNotification
        self.initiatedUnprompted = initiatedUnprompted
        self.timeFromAppOpenSeconds = timeFromAppOpenSeconds.map { max($0, 0) }
        self.xpGained = max(xpGained, 0)
        self.outcomeMetadata = outcomeMetadata
        self.schemaVersion = max(schemaVersion, 1)
    }
}

struct GrowthProgressEvent: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 1

    let id: String
    var userID: String
    var type: GrowthProgressEventType
    var domain: GrowthDomain
    var title: String
    var summary: String
    var occurredAt: Date
    var recordedAt: Date?
    var sourceID: String?
    var sourceCollection: String?
    var previousValue: Double?
    var currentValue: Double?
    var unit: String?
    var mediaStoragePaths: [String]
    var metadata: [String: String]
    var schemaVersion: Int

    init(
        id: String,
        userID: String,
        type: GrowthProgressEventType,
        domain: GrowthDomain,
        title: String,
        summary: String,
        occurredAt: Date,
        recordedAt: Date? = nil,
        sourceID: String? = nil,
        sourceCollection: String? = nil,
        previousValue: Double? = nil,
        currentValue: Double? = nil,
        unit: String? = nil,
        mediaStoragePaths: [String] = [],
        metadata: [String: String] = [:],
        schemaVersion: Int = GrowthProgressEvent.schemaVersion
    ) {
        self.id = id
        self.userID = userID
        self.type = type
        self.domain = domain
        self.title = title
        self.summary = summary
        self.occurredAt = occurredAt
        self.recordedAt = recordedAt
        self.sourceID = sourceID
        self.sourceCollection = sourceCollection
        self.previousValue = previousValue
        self.currentValue = currentValue
        self.unit = unit
        self.mediaStoragePaths = mediaStoragePaths
        self.metadata = metadata
        self.schemaVersion = max(schemaVersion, 1)
    }
}
