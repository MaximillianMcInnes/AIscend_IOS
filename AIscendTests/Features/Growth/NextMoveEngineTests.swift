//
//  NextMoveEngineTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct NextMoveEngineTests {
    @Test func rankingIsDeterministicForExactTies() throws {
        let input = makeInput(actions: [action(id: "zeta"), action(id: "alpha")])

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "alpha")
        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "alpha")
    }

    @Test func coreActionRanksAheadOfLowPriorityAction() {
        let input = makeInput(actions: [
            action(id: "optional", priority: .low),
            action(id: "core", priority: .core)
        ])

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "core")
    }

    @Test func CurrentTimeWindowBeatsOtherwiseEqualFutureWindow() throws {
        let now = try instant("2026-08-28T08:00:00Z")
        let morning = action(
            id: "morning",
            window: GrowthScheduledWindow(
                start: GrowthClockTime(hour: 7, minute: 0),
                end: GrowthClockTime(hour: 10, minute: 0),
                timeZoneIdentifier: "UTC"
            )
        )
        let evening = action(
            id: "evening",
            window: GrowthScheduledWindow(
                start: GrowthClockTime(hour: 18, minute: 0),
                end: GrowthClockTime(hour: 22, minute: 0),
                timeZoneIdentifier: "UTC"
            )
        )

        #expect(NextMoveEngine().nextMove(from: makeInput(now: now, actions: [evening, morning]))?.action.id == "morning")
    }

    @Test func actionWithIncompletePrerequisiteIsNotEligible() {
        let blocked = NextMoveCandidate(
            action: action(id: "blocked", priority: .core),
            expectedValue: 1,
            prerequisiteActionIDs: ["first"]
        )
        let available = NextMoveCandidate(action: action(id: "available", priority: .low))

        #expect(NextMoveEngine().nextMove(from: makeInput(candidates: [blocked, available]))?.action.id == "available")
    }

    @Test func completedPrerequisiteUnlocksDependentAction() {
        let blocked = NextMoveCandidate(
            action: action(id: "dependent", priority: .core),
            expectedValue: 1,
            prerequisiteActionIDs: ["first"]
        )
        let plan = plan(completed: ["first"])
        let result = NextMoveEngine().nextMove(
            from: makeInput(plan: plan, candidates: [blocked, NextMoveCandidate(action: action(id: "other"))])
        )

        #expect(result?.action.id == "dependent")
    }

    @Test func goalAndDomainPriorityIncreaseRelevance() {
        let skin = action(id: "skin", domain: .skin)
        let fitness = action(id: "fitness", domain: .fitnessBody)
        let goal = GrowthGoal(id: "skin", title: "Clear skin", domain: .skin, source: "test")
        let input = makeInput(
            actions: [fitness, skin],
            goals: [goal],
            domainPriorities: [.skin: 1]
        )

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "skin")
    }

    @Test func overdueMissedActionGetsUrgencyBoost() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let overdue = NextMoveCandidate(
            action: action(id: "overdue", priority: .recommended),
            expectedValue: 0.5,
            dueAt: now.addingTimeInterval(-3600),
            missedCount: 2
        )
        let normal = NextMoveCandidate(action: action(id: "normal", priority: .recommended))
        let input = makeInput(now: now, candidates: [normal, overdue], missedIDs: ["overdue"])

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "overdue")
    }

    @Test func recoveryUsesMinimumModeAndFavorsShortAction() {
        let short = action(id: "short", fullSeconds: 240, minimumSeconds: 60)
        let long = action(id: "long", fullSeconds: 1200, minimumSeconds: 420)
        let result = NextMoveEngine().nextMove(
            from: makeInput(actions: [long, short], recovery: .longAbsence, mode: .full)
        )

        #expect(result?.action.id == "short")
        #expect(result?.mode == .minimum)
        #expect(result?.estimatedDuration == 60)
    }

    @Test func recentlyRepeatedActionIsPenalized() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let repeated = action(id: "repeated")
        let fresh = action(id: "fresh")
        let completion = completion(actionID: repeated.id, timestamp: now.addingTimeInterval(-3600))
        let input = makeInput(now: now, actions: [repeated, fresh], completions: [completion])

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "fresh")
    }

    @Test func scanDrivenRecommendationCanBreakEqualRanking() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let scanAction = action(id: "scan-action", domain: .skin)
        let other = action(id: "other", domain: .fitnessBody)
        let scan = NextMoveScanSignal(id: "scan", domain: .skin, occurredAt: now.addingTimeInterval(-3600))
        let input = makeInput(now: now, actions: [other, scanAction], scans: [scan])

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "scan-action")
        #expect(NextMoveEngine().nextMove(from: input)?.reason.contains("progress signals") == true)
    }

    @Test func explicitRecommendationSignalBoostsTheLinkedAction() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let signal = NextMoveRecommendationSignal(
            id: "recommendation",
            actionID: "recommended-action",
            strength: 1,
            createdAt: now.addingTimeInterval(-60)
        )
        let input = makeInput(
            now: now,
            actions: [action(id: "other"), action(id: "recommended-action")],
            recommendations: [signal]
        )

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "recommended-action")
    }

    @Test func expiredRecommendationSignalDoesNotAffectRanking() throws {
        let now = try instant("2026-08-28T12:00:00Z")
        let expired = NextMoveRecommendationSignal(
            id: "expired",
            actionID: "zeta",
            strength: 1,
            createdAt: now.addingTimeInterval(-3600),
            expiresAt: now.addingTimeInterval(-60)
        )
        let input = makeInput(
            now: now,
            actions: [action(id: "zeta"), action(id: "alpha")],
            recommendations: [expired]
        )

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "alpha")
    }

    @Test func activeContextAnchorRaisesRoutineFit() {
        let anchor = GrowthContextAnchor(id: "after-shower", title: "After shower")
        let matched = NextMoveCandidate(
            action: action(id: "matched"),
            contextualAnchorIDs: [anchor.id]
        )
        let unmatched = NextMoveCandidate(action: action(id: "unmatched"))
        let input = makeInput(candidates: [unmatched, matched], contextAnchors: [anchor])

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "matched")
    }

    @Test func preferredDurationCanOutrankDefaultShortAction() {
        let preferred = action(id: "preferred", fullSeconds: 600)
        let short = action(id: "short", fullSeconds: 180)
        let input = makeInput(
            actions: [short, preferred],
            preferenceHistory: NextMovePreferenceHistory(preferredDurationSeconds: 600)
        )

        #expect(NextMoveEngine().nextMove(from: input)?.action.id == "preferred")
    }

    @Test func planModeSelectsTheCorrectActionVariant() {
        let value = action(id: "variant", fullSeconds: 600, minimumSeconds: 60, lightSeconds: 240)

        #expect(NextMoveEngine().nextMove(from: makeInput(actions: [value], mode: .full))?.estimatedDuration == 600)
        #expect(NextMoveEngine().nextMove(from: makeInput(actions: [value], mode: .light))?.estimatedDuration == 240)
        #expect(NextMoveEngine().nextMove(from: makeInput(actions: [value], mode: .minimum))?.estimatedDuration == 60)
    }

    @Test func completedOrInactiveActionsDoNotProduceAMove() {
        var inactive = action(id: "inactive")
        inactive.isActive = false
        let completedPlan = plan(completed: ["done"])

        #expect(NextMoveEngine().nextMove(from: makeInput(plan: completedPlan, actions: [action(id: "done"), inactive])) == nil)
    }

    @Test func resultContainsAtMostTwoRankedAlternatives() {
        let input = makeInput(actions: [
            action(id: "one", priority: .core),
            action(id: "two", priority: .recommended),
            action(id: "three", priority: .low),
            action(id: "four", priority: .low)
        ])
        let result = NextMoveEngine().nextMove(from: input)

        #expect(result?.alternativeActions.count == 2)
        #expect(result?.alternativeActions.map(\.action.id) == ["two", "four"] || result?.alternativeActions.map(\.action.id) == ["two", "three"])
    }

    @Test func overnightWindowIsTimeZoneSafe() throws {
        let now = try instant("2026-08-28T22:30:00Z")
        let overnight = action(
            id: "overnight",
            window: GrowthScheduledWindow(
                start: GrowthClockTime(hour: 22, minute: 0),
                end: GrowthClockTime(hour: 2, minute: 0),
                timeZoneIdentifier: "UTC"
            )
        )
        let morning = action(
            id: "morning",
            window: GrowthScheduledWindow(
                start: GrowthClockTime(hour: 7, minute: 0),
                end: GrowthClockTime(hour: 10, minute: 0),
                timeZoneIdentifier: "UTC"
            )
        )

        #expect(NextMoveEngine().nextMove(from: makeInput(now: now, actions: [morning, overnight]))?.action.id == "overnight")
    }

    private func makeInput(
        now: Date = Date(timeIntervalSince1970: 1_777_000_000),
        plan: DailyGrowthPlan? = nil,
        actions: [GrowthAction] = [],
        candidates: [NextMoveCandidate]? = nil,
        goals: [GrowthGoal] = [],
        domainPriorities: [GrowthDomain: Double] = [:],
        scans: [NextMoveScanSignal] = [],
        recommendations: [NextMoveRecommendationSignal] = [],
        completions: [GrowthActionCompletion] = [],
        missedIDs: Set<String> = [],
        recovery: RecoveryState = .active,
        mode: GrowthPlanMode = .full,
        contextAnchors: [GrowthContextAnchor] = [],
        preferenceHistory: NextMovePreferenceHistory = NextMovePreferenceHistory()
    ) -> NextMoveEngineInput {
        NextMoveEngineInput(
            now: now,
            timeZoneIdentifier: "UTC",
            dailyPlan: plan,
            incompleteActions: candidates ?? actions.map { NextMoveCandidate(action: $0) },
            userGoals: goals,
            domainPriorities: domainPriorities,
            recentScans: scans,
            recentRecommendations: recommendations,
            previousCompletions: completions,
            missedActionIDs: missedIDs,
            recoveryState: recovery,
            contextAnchors: contextAnchors,
            currentPlanMode: mode,
            preferenceHistory: preferenceHistory
        )
    }

    private func action(
        id: String,
        domain: GrowthDomain = .facialAesthetics,
        priority: GrowthActionPriority = .recommended,
        fullSeconds: Int = 300,
        minimumSeconds: Int = 60,
        lightSeconds: Int = 180,
        window: GrowthScheduledWindow? = nil
    ) -> GrowthAction {
        let criteria = GrowthCompletionCriteria()
        return GrowthAction(
            id: id,
            userID: "user",
            domain: domain,
            title: id,
            description: "Do \(id)",
            estimatedDurationSeconds: fullSeconds,
            priority: priority,
            difficulty: .moderate,
            actionType: .routine,
            completionCriteria: criteria,
            source: "test",
            reason: "Test reason",
            scheduledWindow: window,
            minimumVersion: GrowthActionVariant(description: "Minimum", estimatedDurationSeconds: minimumSeconds),
            lightVersion: GrowthActionVariant(description: "Light", estimatedDurationSeconds: lightSeconds),
            fullVersion: GrowthActionVariant(description: "Full", estimatedDurationSeconds: fullSeconds),
            xpReward: 10,
            countsTowardDailyContinuity: true,
            isMeaningfulGrowthAction: true
        )
    }

    private func plan(completed: [String]) -> DailyGrowthPlan {
        DailyGrowthPlan(
            id: "2026-08-28",
            dateKey: "2026-08-28",
            userID: "user",
            timeZoneIdentifier: "UTC",
            generatedActionIDs: completed,
            coreActionIDs: [],
            recommendedActionIDs: [],
            optionalActionIDs: [],
            completedActionIDs: completed,
            generatedBy: "test",
            generationVersion: "test"
        )
    }

    private func completion(actionID: String, timestamp: Date) -> GrowthActionCompletion {
        GrowthActionCompletion(
            id: "completion",
            actionID: actionID,
            userID: "user",
            dateKey: "2026-08-28",
            timeZoneIdentifier: "UTC",
            timestamp: timestamp,
            completionMode: .full,
            initiatedFromPushNotification: false,
            initiatedUnprompted: false,
            xpGained: 10
        )
    }

    private func instant(_ value: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: value))
    }
}
