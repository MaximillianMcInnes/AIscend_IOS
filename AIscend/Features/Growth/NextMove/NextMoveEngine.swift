//
//  NextMoveEngine.swift
//  AIscend
//

import Foundation

struct NextMoveEngine: Sendable {
    private struct RankedCandidate {
        let candidate: NextMoveCandidate
        let mode: GrowthPlanMode
        let duration: Int
        let breakdown: NextMoveScoreBreakdown
        let reason: String
        let explanation: String
    }

    func nextMove(from input: NextMoveEngineInput) -> NextMove? {
        let completedIDs = Set(input.dailyPlan?.completedActionIDs ?? [])
        let candidates = input.incompleteActions
            .filter { $0.action.isActive && $0.action.isMeaningfulGrowthAction }
            .filter { !completedIDs.contains($0.action.id) }
            .filter { $0.prerequisiteActionIDs.isSubset(of: completedIDs) }
            .map { rank($0, input: input) }
            .sorted(by: isHigherRank)

        guard let primary = candidates.first else { return nil }
        let alternatives = candidates.dropFirst().prefix(2).map {
            NextMoveAlternative(
                action: $0.candidate.action,
                reason: $0.reason,
                estimatedDuration: $0.duration,
                mode: $0.mode,
                priorityScore: rounded($0.breakdown.total)
            )
        }

        return NextMove(
            action: primary.candidate.action,
            reason: primary.reason,
            estimatedDuration: primary.duration,
            mode: primary.mode,
            priorityScore: rounded(primary.breakdown.total),
            contextualExplanation: primary.explanation,
            scoreBreakdown: primary.breakdown,
            alternativeActions: Array(alternatives)
        )
    }

    private func rank(_ candidate: NextMoveCandidate, input: NextMoveEngineInput) -> RankedCandidate {
        let action = candidate.action
        let mode = resolvedMode(for: action, input: input)
        let duration = duration(for: action, mode: mode)
        let window = windowState(for: action.scheduledWindow, now: input.now, fallbackTimeZone: input.timeZoneIdentifier)
        let isMissed = input.missedActionIDs.contains(action.id) || candidate.missedCount > 0
        let recentActionCompletions = input.previousCompletions.filter {
            $0.actionID == action.id && input.now.timeIntervalSince($0.timestamp) <= 48 * 60 * 60
        }.count
        let goal = input.userGoals.first(where: { $0.domain == action.domain })
        let domainPriority = min(max(input.domainPriorities[action.domain] ?? 0, 0), 1)
        let activeAnchorIDs = Set(input.contextAnchors.map(\.id))
        let contextMatches = !candidate.contextualAnchorIDs.isDisjoint(with: activeAnchorIDs)
            || action.contextAnchor.map { activeAnchorIDs.contains($0.id) } == true
        let hasFreshScanSignal = input.recentScans.contains {
            input.now.timeIntervalSince($0.occurredAt) <= 30 * 24 * 60 * 60
                && ($0.domain == action.domain || $0.recommendedActionIDs.contains(action.id))
        }
        let recommendationStrength = input.recentRecommendations
            .filter { recommendation in
                recommendation.createdAt <= input.now
                    && (recommendation.expiresAt == nil || recommendation.expiresAt! >= input.now)
                    && (recommendation.actionID == action.id || recommendation.domain == action.domain)
            }
            .map(\.strength)
            .max() ?? 0

        let priorityUrgency: Double = switch action.priority {
        case .core: 22
        case .recommended: 14
        case .low: 7
        }
        let planUrgency = input.dailyPlan?.coreActionIDs.contains(action.id) == true ? 7.0 : 0
        let breakdown = NextMoveScoreBreakdown(
            urgency: priorityUrgency + planUrgency + (isMissed ? min(8 + Double(candidate.missedCount * 2), 14) : 0),
            expectedValue: candidate.expectedValue * 15 + (action.isMeaningfulGrowthAction ? 4 : 0),
            goalRelevance: (goal == nil ? 0 : 9) + domainPriority * 10,
            timeAppropriateness: window.score,
            durationFit: durationScore(duration, preferred: input.preferenceHistory.preferredDurationSeconds),
            routineContext: contextMatches ? 6 : 0,
            overdue: overdueScore(candidate: candidate, window: window, now: input.now),
            recoveryFit: recoveryScore(duration: duration, mode: mode, recoveryState: input.recoveryState),
            repetition: Double(recentActionCompletions) * -7,
            scanRecommendation: (hasFreshScanSignal ? 7 : 0) + recommendationStrength * 9,
            preferenceFit: preferenceScore(action: action, input: input)
        )

        return RankedCandidate(
            candidate: candidate,
            mode: mode,
            duration: duration,
            breakdown: breakdown,
            reason: reason(
                action: action,
                goal: goal,
                isMissed: isMissed,
                hasScanSignal: hasFreshScanSignal,
                recommendationStrength: recommendationStrength,
                recoveryState: input.recoveryState
            ),
            explanation: explanation(
                action: action,
                mode: mode,
                window: window,
                goal: goal,
                isMissed: isMissed,
                hasScanSignal: hasFreshScanSignal,
                contextMatches: contextMatches
            )
        )
    }

    private func isHigherRank(_ lhs: RankedCandidate, _ rhs: RankedCandidate) -> Bool {
        if lhs.breakdown.total != rhs.breakdown.total {
            return lhs.breakdown.total > rhs.breakdown.total
        }
        if lhs.candidate.action.priority != rhs.candidate.action.priority {
            return lhs.candidate.action.priority.rawValue > rhs.candidate.action.priority.rawValue
        }
        if lhs.duration != rhs.duration {
            return lhs.duration < rhs.duration
        }
        return lhs.candidate.action.id.localizedStandardCompare(rhs.candidate.action.id) == .orderedAscending
    }

    private func resolvedMode(for action: GrowthAction, input: NextMoveEngineInput) -> GrowthPlanMode {
        switch input.recoveryState {
        case .longAbsence, .repeatedFailure, .freshStart:
            return .minimum
        case .missedMultiple, .brokenContinuity:
            return input.currentPlanMode == .minimum ? .minimum : .light
        case .active, .missedOnce:
            return input.currentPlanMode
        default:
            return input.currentPlanMode
        }
    }

    private func duration(for action: GrowthAction, mode: GrowthPlanMode) -> Int {
        switch mode {
        case .minimum: action.minimumVersion.estimatedDurationSeconds
        case .light: action.lightVersion.estimatedDurationSeconds
        default: action.fullVersion.estimatedDurationSeconds
        }
    }

    private struct WindowState {
        let isInside: Bool
        let isOverdue: Bool
        let score: Double
    }

    private func windowState(
        for window: GrowthScheduledWindow?,
        now: Date,
        fallbackTimeZone: String
    ) -> WindowState {
        guard let window, window.start != nil || window.end != nil else {
            return WindowState(isInside: true, isOverdue: false, score: 5)
        }
        let calendar = GrowthCalendar(
            timeZoneIdentifier: window.timeZoneIdentifier.isEmpty ? fallbackTimeZone : window.timeZoneIdentifier
        ).calendar
        let weekday = calendar.component(.weekday, from: now)
        if !window.weekdayNumbers.isEmpty, !window.weekdayNumbers.contains(weekday) {
            return WindowState(isInside: false, isOverdue: false, score: -10)
        }

        let components = calendar.dateComponents([.hour, .minute], from: now)
        let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        let start = window.start?.minutesSinceMidnight
        let end = window.end?.minutesSinceMidnight
        let inside: Bool
        let overdue: Bool

        switch (start, end) {
        case let (.some(start), .some(end)) where start > end:
            inside = minutes >= start || minutes <= end
            overdue = false
        case let (.some(start), .some(end)):
            inside = minutes >= start && minutes <= end
            overdue = minutes > end
        case let (.some(start), .none):
            inside = minutes >= start
            overdue = false
        case let (.none, .some(end)):
            inside = minutes <= end
            overdue = minutes > end
        default:
            inside = true
            overdue = false
        }
        return WindowState(isInside: inside, isOverdue: overdue, score: inside ? 12 : (overdue ? 2 : -4))
    }

    private func overdueScore(candidate: NextMoveCandidate, window: WindowState, now: Date) -> Double {
        let explicitlyOverdue = candidate.dueAt.map { $0 < now } ?? false
        if explicitlyOverdue || window.isOverdue {
            return min(7 + Double(candidate.missedCount * 2), 13)
        }
        return 0
    }

    private func durationScore(_ duration: Int, preferred: Int?) -> Double {
        guard let preferred, preferred > 0 else {
            switch duration {
            case 0...180: return 7
            case 181...600: return 4
            default: return 1
            }
        }
        let difference = abs(duration - preferred)
        return max(8 - (Double(difference) / Double(preferred) * 8), -2)
    }

    private func recoveryScore(duration: Int, mode: GrowthPlanMode, recoveryState: RecoveryState) -> Double {
        switch recoveryState {
        case .longAbsence, .repeatedFailure, .freshStart:
            return (mode == .minimum ? 9 : 0) + (duration <= 180 ? 7 : -5)
        case .missedMultiple, .brokenContinuity:
            return (mode == .light || mode == .minimum ? 7 : 0) + (duration <= 300 ? 4 : -3)
        case .missedOnce:
            return duration <= 600 ? 3 : 0
        default:
            return 0
        }
    }

    private func preferenceScore(action: GrowthAction, input: NextMoveEngineInput) -> Double {
        var score = 0.0
        if input.preferenceHistory.preferredDomains.contains(action.domain) { score += 4 }
        if input.preferenceHistory.preferredActionTypes.contains(action.actionType) { score += 3 }
        if let anchorID = action.contextAnchor?.id,
           input.preferenceHistory.preferredAnchorIDs.contains(anchorID) { score += 3 }
        return score
    }

    private func reason(
        action: GrowthAction,
        goal: GrowthGoal?,
        isMissed: Bool,
        hasScanSignal: Bool,
        recommendationStrength: Double,
        recoveryState: RecoveryState
    ) -> String {
        if hasScanSignal || recommendationStrength >= 0.7 {
            return "Recommended from your latest progress signals."
        }
        if recoveryState != .active, recoveryState != .missedOnce {
            return "The smallest useful move to rebuild momentum."
        }
        if isMissed {
            return "A useful action that is ready to recover now."
        }
        if let goal {
            return "Directly supports your \(goal.title.lowercased()) goal."
        }
        if action.priority == .core {
            return "Your highest-impact action right now."
        }
        return action.reason.isEmpty ? "The best useful action available right now." : action.reason
    }

    private func explanation(
        action: GrowthAction,
        mode: GrowthPlanMode,
        window: WindowState,
        goal: GrowthGoal?,
        isMissed: Bool,
        hasScanSignal: Bool,
        contextMatches: Bool
    ) -> String {
        var factors: [String] = []
        if window.isInside { factors.append("fits this time of day") }
        if let goal { factors.append("supports \(goal.title.lowercased())") }
        if hasScanSignal { factors.append("is informed by recent scan progress") }
        if isMissed { factors.append("helps recover a missed action") }
        if contextMatches { factors.append("matches your preferred routine context") }
        if mode == .minimum { factors.append("uses the minimum effective version") }
        else if mode == .light { factors.append("uses a lighter effective version") }
        if factors.isEmpty { factors.append("has the strongest priority and value fit") }

        let selected = factors.prefix(2)
        return "Chosen because it \(selected.joined(separator: " and "))."
    }

    private func rounded(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }
}

