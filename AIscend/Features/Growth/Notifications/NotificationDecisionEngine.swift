//
//  NotificationDecisionEngine.swift
//  AIscend
//

import Foundation

enum IntelligentNotificationCue: String, Codable, Hashable, Sendable {
    case acquisition
    case context
    case rescue
    case fading
}

enum IntelligentNotificationCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case routine
    case reassessment
    case weeklyReport = "weekly_report"
    case recovery
}

struct NotificationIntelligencePreferences: Codable, Hashable, Sendable {
    var enabledCategories: Set<IntelligentNotificationCategory> = Set(IntelligentNotificationCategory.allCases)
    var allowedStart = GrowthClockTime(hour: 7, minute: 0)
    var allowedEnd = GrowthClockTime(hour: 21, minute: 30)
    var quietStart = GrowthClockTime(hour: 22, minute: 0)
    var quietEnd = GrowthClockTime(hour: 7, minute: 0)
    var maximumPerDay = 2
    var experimentWithholdPercentage = 0.0
}

struct IntelligentNotificationHistoryEntry: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let opportunityID: String
    let category: IntelligentNotificationCategory
    let cue: IntelligentNotificationCue
    let sentAt: Date
    let openedAt: Date?
    let actionCompletedAt: Date?
}

struct NotificationOpportunity: Hashable, Sendable {
    let id: String
    let category: IntelligentNotificationCategory
    let action: GrowthAction?
    let title: String
    let preferredTime: GrowthClockTime?
    let scheduledAt: Date?
    let deepLink: String

    init(
        id: String,
        category: IntelligentNotificationCategory,
        action: GrowthAction?,
        title: String,
        preferredTime: GrowthClockTime?,
        scheduledAt: Date? = nil,
        deepLink: String
    ) {
        self.id = id
        self.category = category
        self.action = action
        self.title = title
        self.preferredTime = preferredTime
        self.scheduledAt = scheduledAt
        self.deepLink = deepLink
    }
}

struct NotificationDecisionInput: Sendable {
    let now: Date
    let timeZoneIdentifier: String
    let opportunity: NotificationOpportunity
    let completedActionIDs: Set<String>
    let recentCompletions: [GrowthActionCompletion]
    let history: [IntelligentNotificationHistoryEntry]
    let recoveryState: RecoveryState
    let unpromptedActionRate: Double
    let preferences: NotificationIntelligencePreferences
}

enum NotificationSuppressionReason: String, Codable, Hashable, Sendable {
    case categoryDisabled = "category_disabled"
    case quietHours = "quiet_hours"
    case outsideWindow = "outside_window"
    case frequencyCap = "frequency_cap"
    case duplicate
    case actionCompleted = "action_completed"
    case missingSpecificDestination = "missing_specific_destination"
    case experimentHoldout = "experiment_holdout"
    case fadingPressure = "fading_pressure"
}

struct IntelligentNotificationDecision: Hashable, Sendable {
    let isEligible: Bool
    let cue: IntelligentNotificationCue?
    let title: String?
    let body: String?
    let deepLink: String?
    let suppressionReason: NotificationSuppressionReason?
    let experimentVariant: String
}

struct NotificationDecisionEngine: Sendable {
    func decision(for input: NotificationDecisionInput) -> IntelligentNotificationDecision {
        let preferences = input.preferences
        guard preferences.enabledCategories.contains(input.opportunity.category) else {
            return suppressed(.categoryDisabled)
        }
        guard !input.opportunity.deepLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return suppressed(.missingSpecificDestination)
        }
        if let actionID = input.opportunity.action?.id, input.completedActionIDs.contains(actionID) {
            return suppressed(.actionCompleted)
        }
        guard !input.history.contains(where: { $0.opportunityID == input.opportunity.id }) else {
            return suppressed(.duplicate)
        }

        let calendar = GrowthCalendar(timeZoneIdentifier: input.timeZoneIdentifier)
        let minutes = input.opportunity.preferredTime?.minutesSinceMidnight
            ?? localMinutes(input.now, calendar: calendar.calendar)
        guard !contains(minutes, start: preferences.quietStart.minutesSinceMidnight, end: preferences.quietEnd.minutesSinceMidnight) else {
            return suppressed(.quietHours)
        }
        guard contains(minutes, start: preferences.allowedStart.minutesSinceMidnight, end: preferences.allowedEnd.minutesSinceMidnight) else {
            return suppressed(.outsideWindow)
        }
        let decisionDate = input.opportunity.scheduledAt ?? input.now
        let decisionDayKey = calendar.dateKey(for: decisionDate)
        let sentToday = input.history.filter { calendar.dateKey(for: $0.sentAt) == decisionDayKey }.count
        guard sentToday < max(preferences.maximumPerDay, 0) else {
            return suppressed(.frequencyCap)
        }

        let bucket = deterministicBucket(input.opportunity.id)
        let withhold = min(max(preferences.experimentWithholdPercentage, 0), 1)
        guard bucket >= withhold else {
            return suppressed(.experimentHoldout, variant: "withheld")
        }

        let cue = resolvedCue(input)
        if cue == .fading, shouldSkipFadingCue(opportunityID: input.opportunity.id) {
            return suppressed(.fadingPressure)
        }
        return IntelligentNotificationDecision(
            isEligible: true,
            cue: cue,
            title: title(for: input, cue: cue),
            body: body(for: input, cue: cue),
            deepLink: input.opportunity.deepLink,
            suppressionReason: nil,
            experimentVariant: "eligible"
        )
    }

    private func resolvedCue(_ input: NotificationDecisionInput) -> IntelligentNotificationCue {
        switch input.recoveryState {
        case .missedMultiple, .longAbsence, .brokenContinuity, .repeatedFailure:
            return .rescue
        default:
            if input.recentCompletions.count < 3 { return .acquisition }
            if input.unpromptedActionRate >= 0.65 { return .fading }
            return .context
        }
    }

    private func title(for input: NotificationDecisionInput, cue: IntelligentNotificationCue) -> String {
        switch input.opportunity.category {
        case .reassessment: "Your skin recheck is ready"
        case .weeklyReport: "Your weekly progress is ready"
        case .recovery: "Keep momentum in 60 seconds"
        case .routine:
            cue == .rescue ? "Busy day? Keep momentum" : input.opportunity.title
        }
    }

    private func body(for input: NotificationDecisionInput, cue: IntelligentNotificationCue) -> String {
        if cue == .rescue {
            return input.opportunity.action.map { "The smallest useful version of \($0.title.lowercased()) is ready." }
                ?? "One small action can keep today moving."
        }
        if let action = input.opportunity.action {
            let seconds: Int = switch cue {
            case .rescue: action.minimumVersion.estimatedDurationSeconds
            case .fading: action.lightVersion.estimatedDurationSeconds
            default: action.fullVersion.estimatedDurationSeconds
            }
            let minutes = max(Int(ceil(Double(seconds) / 60)), 1)
            return "\(action.title) is ready — \(minutes) min"
        }
        return input.opportunity.title
    }

    private func localMinutes(_ date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private func contains(_ value: Int, start: Int, end: Int) -> Bool {
        if start <= end { return value >= start && value <= end }
        return value >= start || value <= end
    }

    private func deterministicBucket(_ value: String) -> Double {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return Double(hash % 10_000) / 10_000
    }

    private func shouldSkipFadingCue(opportunityID: String) -> Bool {
        deterministicBucket("fading|\(opportunityID)") < 0.5
    }

    private func suppressed(
        _ reason: NotificationSuppressionReason,
        variant: String = "suppressed"
    ) -> IntelligentNotificationDecision {
        IntelligentNotificationDecision(
            isEligible: false,
            cue: nil,
            title: nil,
            body: nil,
            deepLink: nil,
            suppressionReason: reason,
            experimentVariant: variant
        )
    }
}
