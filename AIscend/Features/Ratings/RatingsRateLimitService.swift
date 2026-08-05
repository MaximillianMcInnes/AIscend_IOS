import Foundation

enum RatingsRateLimitService {
    static let minimumDecisionMilliseconds = 700
    static let tenMinuteLimit = 60
    static let dailyLimit = 200
    static let recentTimestampLimit = 60
    private static let tenMinutes: TimeInterval = 10 * 60
    private static let day: TimeInterval = 24 * 60 * 60

    static func evaluate(
        state originalState: RatingsRateLimitState,
        side: RatingsBattleSide,
        responseDurationMilliseconds: Int,
        now: Date
    ) -> RatingsRateLimitDecision {
        var state = normalized(originalState, at: now)
        var signals: [RatingsAbuseSignal] = []
        let existingBlock = state.rateLimitedUntil.flatMap { $0 > now ? $0 : nil }
        let recentBeforeVote = state.recentActionTimestamps.filter {
            now.timeIntervalSince($0) >= 0 && now.timeIntervalSince($0) < tenMinutes
        }
        let exceedsTenMinuteLimit = recentBeforeVote.count >= tenMinuteLimit
        let exceedsDailyLimit = state.dailyRatingCount >= dailyLimit
        if exceedsTenMinuteLimit { signals.append(.tenMinuteLimitExceeded) }
        if exceedsDailyLimit { signals.append(.twentyFourHourLimitExceeded) }

        let safeDuration = max(0, responseDurationMilliseconds)
        if safeDuration < minimumDecisionMilliseconds { signals.append(.rapidVoting) }
        if safeDuration < 250 { signals.append(.ultraFastVoting) }

        state.ratingCount += 1
        state.dailyRatingCount += 1
        state.leftSelectionCount += side == .left ? 1 : 0
        state.rightSelectionCount += side == .right ? 1 : 0
        state.sameDirectionStreak = state.lastSelectionSide == side
            ? state.sameDirectionStreak + 1
            : 1
        state.alternatingPatternCount = state.lastSelectionSide != nil
            && state.lastSelectionSide != side
            ? state.alternatingPatternCount + 1
            : 0

        let observedCount = max(1, state.ratingCount)
        state.averageDecisionTime += (
            Double(safeDuration) - state.averageDecisionTime
        ) / Double(observedCount)

        let sideTotal = state.leftSelectionCount + state.rightSelectionCount
        let sideRatio = sideTotal == 0
            ? 0
            : Double(max(state.leftSelectionCount, state.rightSelectionCount)) / Double(sideTotal)
        if sideTotal >= 20, sideRatio > 0.90, state.averageDecisionTime < 1_400 {
            signals.append(.strongSideBias)
        }
        if state.sameDirectionStreak >= 18, state.averageDecisionTime < 1_400 {
            signals.append(.sameDirectionStreak)
        }
        if state.alternatingPatternCount >= 16, state.averageDecisionTime < 1_000 {
            signals.append(.mechanicalAlternatingPattern)
        }

        state.suspicionScore = max(0, state.suspicionScore * 0.92)
        if signals.contains(.ultraFastVoting) { state.suspicionScore += 12 }
        else if signals.contains(.rapidVoting) { state.suspicionScore += 3 }
        if signals.contains(.strongSideBias) { state.suspicionScore += 18 }
        if signals.contains(.sameDirectionStreak) { state.suspicionScore += 20 }
        if signals.contains(.mechanicalAlternatingPattern) { state.suspicionScore += 24 }
        if exceedsTenMinuteLimit || exceedsDailyLimit { state.suspicionScore = max(100, state.suspicionScore) }

        let highConfidence = state.suspicionScore >= 70
            || exceedsTenMinuteLimit
            || exceedsDailyLimit
            || existingBlock != nil
        if highConfidence { signals.append(.highConfidenceAutomation) }

        var blockedUntil = existingBlock
        if exceedsTenMinuteLimit || exceedsDailyLimit || state.suspicionScore >= 70 {
            blockedUntil = maxDate(blockedUntil, now.addingTimeInterval(tenMinutes))
            state.suspiciousSessionCount += 1
        } else if state.suspicionScore >= 40 {
            blockedUntil = maxDate(blockedUntil, now.addingTimeInterval(30))
        }

        state.recentActionTimestamps = Array(
            (recentBeforeVote + [now]).suffix(recentTimestampLimit)
        )
        state.lastSelectionSide = side
        state.lastActionAt = now
        state.rateLimitedUntil = blockedUntil
        return RatingsRateLimitDecision(
            shouldAffectElo: !highConfidence,
            state: state,
            signals: Array(Set(signals)),
            blockedUntil: blockedUntil,
            nextDelayMilliseconds: blockedUntil == nil
                ? max(0, minimumDecisionMilliseconds - safeDuration)
                : 0
        )
    }

    static func normalized(_ originalState: RatingsRateLimitState, at now: Date) -> RatingsRateLimitState {
        var state = originalState
        if now.timeIntervalSince(state.dailyWindowStartedAt) >= day || now < state.dailyWindowStartedAt {
            state.dailyWindowStartedAt = now
            state.dailyRatingCount = 0
        }
        state.recentActionTimestamps = state.recentActionTimestamps.filter {
            now.timeIntervalSince($0) >= 0 && now.timeIntervalSince($0) < tenMinutes
        }
        if let lastActionAt = state.lastActionAt,
           now.timeIntervalSince(lastActionAt) >= 30 * 60 {
            state.startedAt = now
            state.ratingCount = 0
            state.leftSelectionCount = 0
            state.rightSelectionCount = 0
            state.sameDirectionStreak = 0
            state.alternatingPatternCount = 0
            state.averageDecisionTime = 0
            state.suspicionScore *= 0.5
            state.lastSelectionSide = nil
        }
        if let rateLimitedUntil = state.rateLimitedUntil, rateLimitedUntil <= now {
            state.rateLimitedUntil = nil
        }
        return state
    }

    private static func maxDate(_ first: Date?, _ second: Date) -> Date {
        guard let first else { return second }
        return max(first, second)
    }
}
