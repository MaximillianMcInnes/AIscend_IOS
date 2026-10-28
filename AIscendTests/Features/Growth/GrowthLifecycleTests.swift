import Foundation
import Testing
@testable import AIscend

struct GrowthLifecycleTests {
    @MainActor
    @Test func completionCoordinatorProjectsOnceAcrossDuplicateTaps() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = GrowthLifecycleLocalStore(directoryURL: directory)
        let repository = GrowthCompletionTestRepository()
        let service = GrowthSystemService(repository: repository)
        let coordinator = GrowthCompletionCoordinator(localStore: store)
        let counter = GrowthProjectionCounter()
        let action = try #require(StarterGrowthActionCatalog.actions(for: .skin).first)
        let request = completionRequest(action: action)

        let first = try await coordinator.complete(request, service: service) { _ in
            counter.count += 1
            return 10
        }
        let second = try await coordinator.complete(request, service: service) { _ in
            counter.count += 1
            return 10
        }

        #expect(first.didSyncToCloud)
        #expect(second.wasDuplicate)
        #expect(counter.count == 1)
        #expect(await repository.writeCount() == 1)
        #expect(try await store.xpEvents(userID: "user").count == 1)
    }

    @MainActor
    @Test func projectedOutboxReplaysCloudWithoutRepeatingLocalProjection() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = GrowthLifecycleLocalStore(directoryURL: directory)
        let repository = GrowthCompletionTestRepository(shouldFail: true)
        let service = GrowthSystemService(repository: repository)
        let coordinator = GrowthCompletionCoordinator(localStore: store)
        let counter = GrowthProjectionCounter()
        let action = try #require(StarterGrowthActionCatalog.actions(for: .hair).first)

        let outcome = try await coordinator.complete(completionRequest(action: action), service: service) { _ in
            counter.count += 1
            return 10
        }
        #expect(!outcome.didSyncToCloud)
        await repository.setShouldFail(false)

        #expect(await coordinator.reconcileOutbox(userID: "user", service: service) == 1)
        #expect(counter.count == 1)
        #expect(try await store.completionOutbox(userID: "user").isEmpty)
    }

    @Test func metricsUseValidOpportunitiesAndRecoveryLatency() throws {
        let values = [
            opportunity("one", "2026-08-01", .missed),
            opportunity("two", "2026-08-02", .completed, mode: .minimum, unprompted: true),
            opportunity("three", "2026-08-03", .unavailable),
            opportunity("four", "2026-08-04", .planned)
        ]

        let metrics = GrowthHabitMetricsCalculator().calculate(values)

        #expect(metrics.validOpportunityCount == 3)
        #expect(metrics.completionCount == 1)
        #expect(metrics.opportunityAdherence == 1.0 / 3.0)
        #expect(metrics.minimumVersionRate == 1)
        #expect(metrics.unpromptedRatio == 1)
        #expect(metrics.recoveryLatencyOpportunities == 1)
    }

    @Test func scalingRequiresEightyPercentInEachOfTwoWeeks() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-08-30T12:00:00Z"))
        let calendar = GrowthCalendar(timeZoneIdentifier: "UTC")
        let endKey = calendar.dateKey(for: now)
        let keys = calendar.trailingDateKeys(endingAt: endKey, count: 14)
        let values = keys.enumerated().map { index, key in
            opportunity("scale-\(index)", key, index == 0 || index == 7 ? .missed : .completed)
        }

        let result = GrowthScalingPolicy().recommendation(
            opportunities: values,
            now: now,
            timeZoneIdentifier: "UTC"
        )

        #expect(result.isEligible)
    }

    @Test func automaticityWaitsFourteenDaysAndFourOpportunities() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-08-30T12:00:00Z"))
        let values = (0..<4).map { index in
            opportunity(
                "automaticity-\(index)",
                "2026-08-\(String(format: "%02d", 10 + index))",
                .completed
            )
        }

        #expect(GrowthAutomaticitySchedule().isDue(
            opportunities: values,
            priorCheckIns: [],
            now: now,
            timeZoneIdentifier: "UTC"
        ))
    }

    @Test func recoveryTokenIsIdempotentAndDoesNotCreateCompletion() {
        var wallet = GrowthRecoveryTokenWallet(userID: "user", availableCount: 1)
        let firstSpend = wallet.spend(opportunityID: "opp", dateKey: "2026-08-30")
        let duplicateSpend = wallet.spend(opportunityID: "opp", dateKey: "2026-08-30")

        #expect(firstSpend)
        #expect(!duplicateSpend)
        #expect(wallet.availableCount == 0)
        #expect(wallet.protectedDateKeys == ["2026-08-30"])
    }

    @Test func futureDayFrequencyCapUsesScheduledDay() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-08-30T12:00:00Z"))
        let scheduled = try #require(ISO8601DateFormatter().date(from: "2026-08-31T18:00:00Z"))
        var preferences = NotificationIntelligencePreferences()
        preferences.experimentWithholdPercentage = 0
        preferences.maximumPerDay = 2
        let history = (0..<2).map { index in
            IntelligentNotificationHistoryEntry(
                id: "history-\(index)",
                opportunityID: "prior-\(index)",
                category: .routine,
                cue: .context,
                sentAt: scheduled.addingTimeInterval(Double(index)),
                openedAt: nil,
                actionCompletedAt: nil
            )
        }
        let input = NotificationDecisionInput(
            now: now,
            timeZoneIdentifier: "UTC",
            opportunity: NotificationOpportunity(
                id: "third",
                category: .routine,
                action: nil,
                title: "Third prompt",
                preferredTime: GrowthClockTime(hour: 18, minute: 0),
                scheduledAt: scheduled,
                deepLink: "aiscend://growth/opportunity/third"
            ),
            completedActionIDs: [],
            recentCompletions: [],
            history: history,
            recoveryState: .active,
            unpromptedActionRate: 0,
            preferences: preferences
        )

        #expect(NotificationDecisionEngine().decision(for: input).suppressionReason == .frequencyCap)
    }

    @Test func sensitiveReplacementMilestonesAreRedacted() throws {
        let event = GrowthProgressEvent(
            id: "private",
            userID: "owner",
            type: .routineMilestone,
            domain: .sleepRecovery,
            title: "Private replacement detail",
            summary: "Sensitive detail must not leave the owner account.",
            occurredAt: .now,
            sourceCollection: "growthHabitPlans",
            metadata: ["sensitive": "true"]
        )
        let partner = AscendPartner(
            id: "pair",
            ownerUserID: "owner",
            partnerUserID: "partner",
            partnerDisplayName: "Partner",
            status: .accepted,
            permissions: PartnerSharePermissions(selectedMilestoneIDs: [event.id]),
            createdAt: .now,
            acceptedAt: .now
        )
        let state = PartnerPrivateState(
            userID: "owner",
            showedUpToday: true,
            consistency: 1,
            completedRoutineToday: true,
            milestones: [event],
            privateAnalysisResultsPresent: true,
            privatePhotoPaths: ["private.jpg"],
            sensitiveScores: ["score": 1]
        )

        let payload = try AscendTogetherEngine().sharePayload(
            partnership: partner,
            requestingUserID: "owner",
            state: state,
            now: .now
        )

        #expect(payload.milestones.isEmpty)
        #expect(payload.showedUpToday == nil)
        #expect(payload.consistency == nil)
    }

    private func opportunity(
        _ id: String,
        _ dateKey: String,
        _ status: GrowthHabitOpportunityStatus,
        mode: GrowthActionCompletionMode? = nil,
        unprompted: Bool = false
    ) -> GrowthHabitOpportunity {
        let scheduledAt = ISO8601DateFormatter().date(from: "\(dateKey)T12:00:00Z")
        return GrowthHabitOpportunity(
            id: id,
            userID: "user",
            habitPlanID: "plan",
            actionID: "action",
            dateKey: dateKey,
            timeZoneIdentifier: "UTC",
            scheduledAt: scheduledAt,
            cueOccurredAt: status == .completed ? scheduledAt : nil,
            startedAt: status == .completed ? scheduledAt?.addingTimeInterval(30) : nil,
            completedAt: status == .completed ? scheduledAt?.addingTimeInterval(60) : nil,
            status: status,
            completionMode: mode,
            initiatedUnprompted: unprompted
        )
    }

    private func completionRequest(action: GrowthAction) -> GrowthCompletionRequest {
        GrowthCompletionRequest(
            userID: "user",
            action: action,
            planID: "2026-08-30",
            plannedOpportunityID: nil,
            timeZoneIdentifier: "UTC",
            timestamp: Date(timeIntervalSince1970: 1_788_045_600),
            mode: .minimum,
            initiatedFromPushNotification: false,
            initiatedUnprompted: false,
            appOpenedAt: nil,
            sourceSurface: "test",
            outcomeMetadata: [:],
            xpGained: nil
        )
    }
}

@MainActor
private final class GrowthProjectionCounter {
    var count = 0
}

private enum GrowthCompletionTestError: Error { case offline }

private actor GrowthCompletionTestRepository: GrowthSystemRepository {
    private var completionIDs = Set<String>()
    private var shouldFail: Bool

    init(shouldFail: Bool = false) { self.shouldFail = shouldFail }

    func setShouldFail(_ value: Bool) { shouldFail = value }
    func writeCount() -> Int { completionIDs.count }

    func bootstrapProfileIfNeeded(_ profile: UserGrowthProfile) async throws -> GrowthProfileBootstrapResult { .unchanged }
    func loadProfile(userID: String) async throws -> UserGrowthProfile? { nil }
    func saveProfile(_ profile: UserGrowthProfile) async throws {}
    func saveDailyPlan(_ plan: DailyGrowthPlan, actions: [GrowthAction]) async throws {}
    func loadDailyPlan(userID: String, dateKey: String) async throws -> DailyGrowthPlan? { nil }
    func loadAction(userID: String, actionID: String) async throws -> GrowthAction? { nil }
    func loadRecentCompletions(userID: String, limit: Int) async throws -> [GrowthActionCompletion] { [] }
    func appendProgressEvent(_ event: GrowthProgressEvent) async throws {}

    func recordCompletion(_ completion: GrowthActionCompletion) async throws -> GrowthCompletionWriteResult {
        if shouldFail { throw GrowthCompletionTestError.offline }
        let inserted = completionIDs.insert(completion.id).inserted
        return GrowthCompletionWriteResult(didCreate: inserted, totalXP: 10, ascendLevel: 1)
    }
}
