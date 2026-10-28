//
//  NextMoveHomeController.swift
//  AIscend
//

import Combine
import Foundation

@MainActor
final class NextMoveHomeController: ObservableObject {
    enum Phase {
        case loading
        case ready(NextMove)
        case caughtUp(nextCheckIn: Date?)
        case failed(message: String)
    }

    struct Input {
        let userID: String?
        let timeZoneIdentifier: String
        let sections: [RoutineSection]
        let analysisGoals: [AnalysisGoal]
        let routineCompletionRecords: [RoutineCompletionRecord]
        let routineInsights: [RoutinePersonalisationInsight]
        let latestScanDate: Date?
        let fallbackRecoveryState: RecoveryState
        let planMode: GrowthPlanMode
        let now: Date
    }

    struct CompletionFeedback: Equatable {
        let title: String
        let detail: String
        let xpGained: Int
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var feedback: CompletionFeedback?
    @Published private(set) var syncWarning: String?
    @Published private(set) var isCompleting = false

    private let engine = NextMoveEngine()
    private var impressionDate: Date?
    private var startedAtByActionID: [String: Date] = [:]
    private var observedCompletedActionIDs: Set<String>?
    private var lastImpressionID: String?
    private var activeUserNamespace: String?
    private var activeLoadID = UUID()
    private var effectiveTimeZoneIdentifier = TimeZone.current.identifier
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(input: Input, service: GrowthSystemService, preserveFeedback: Bool = false) async {
        let loadID = UUID()
        activeLoadID = loadID
        if !preserveFeedback { feedback = nil }
        syncWarning = nil
        if case .ready = phase {
            // Keep the actionable card stable while remote context refreshes.
        } else {
            phase = .loading
        }

        let userID = input.userID ?? "local"
        if activeUserNamespace != userID {
            activeUserNamespace = userID
            observedCompletedActionIDs = nil
            startedAtByActionID.removeAll()
            lastImpressionID = nil
            impressionDate = nil
        }

        var profile: UserGrowthProfile?
        if let authenticatedUserID = input.userID {
            let replayed = await GrowthCompletionCoordinator.shared.reconcileOutbox(
                userID: authenticatedUserID,
                service: service
            )
            if replayed > 0 {
                syncWarning = nil
            }
            guard activeLoadID == loadID else { return }
            do {
                profile = try await service.loadProfile(userID: authenticatedUserID)
            } catch {
                if syncWarning == nil {
                    syncWarning = "Your next move is available offline. Growth sync will retry when your connection returns."
                }
            }
        }
        guard activeLoadID == loadID else { return }

        effectiveTimeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(
            profile?.timeZoneIdentifier ?? input.timeZoneIdentifier
        )
        let calendar = GrowthCalendar(timeZoneIdentifier: effectiveTimeZoneIdentifier)
        let dateKey = calendar.dateKey(for: input.now)
        let skippedIDs = skippedActionIDs(userID: userID, dateKey: dateKey)
        var adapted = NextMoveRoutineAdapter.adapt(
            sections: input.sections,
            userID: userID,
            timeZoneIdentifier: effectiveTimeZoneIdentifier,
            now: input.now,
            mode: input.planMode,
            skippedActionIDs: skippedIDs
        )
        if let authenticatedUserID = input.userID,
           let analysisActions = try? await AnalysisActionLocalStore.shared.activeActions(userID: authenticatedUserID) {
            guard activeLoadID == loadID else { return }
            adapted = mergingSupplementalActions(
                analysisActions,
                into: adapted,
                skippedActionIDs: skippedIDs
            )
        }
        if let authenticatedUserID = input.userID,
           let plans = try? await GrowthLifecycleLocalStore.shared.habitPlans(userID: authenticatedUserID),
           let storedOpportunities = try? await GrowthLifecycleLocalStore.shared.opportunities(userID: authenticatedUserID) {
            guard activeLoadID == loadID else { return }
            let plansByID = Dictionary(uniqueKeysWithValues: plans.map { ($0.id, $0) })
            let habitActions = storedOpportunities
                .filter { $0.dateKey == dateKey && $0.status == .planned }
                .compactMap { opportunity in
                    plansByID[opportunity.habitPlanID]?.growthAction(
                        timeZoneIdentifier: effectiveTimeZoneIdentifier,
                        plannedOpportunityID: opportunity.id
                    )
                }
            adapted = mergingSupplementalActions(
                habitActions,
                into: adapted,
                skippedActionIDs: skippedIDs
            )
        }
        let localGoals = NextMoveRoutineAdapter.goals(from: input.analysisGoals)
        var previousPlan: DailyGrowthPlan?
        var cloudCompletions: [GrowthActionCompletion] = []
        var missedIDs = Set<String>()

        if let authenticatedUserID = input.userID {
            do {
                async let planLoad = service.loadDailyPlan(userID: authenticatedUserID, dateKey: dateKey)
                async let completionsLoad = service.loadRecentCompletions(userID: authenticatedUserID)
                previousPlan = try await planLoad
                cloudCompletions = try await completionsLoad

                if let yesterdayKey = calendar.addingDays(-1, to: dateKey),
                   let yesterday = try await service.loadDailyPlan(userID: authenticatedUserID, dateKey: yesterdayKey) {
                    missedIDs.formUnion(Set(yesterday.coreActionIDs).subtracting(yesterday.completedActionIDs))
                }
            } catch {
                if syncWarning == nil {
                    syncWarning = "Your next move is available offline. Growth sync will retry when your connection returns."
                }
            }
        }
        guard activeLoadID == loadID else { return }

        if let previousPlan {
            let completed = Set(adapted.plan.completedActionIDs).union(previousPlan.completedActionIDs)
            adapted = replacingCompletedActionIDs(adapted, completedActionIDs: completed)
        }
        recordNewUnpromptedCompletionsIfNeeded(
            actions: adapted.actions,
            completedActionIDs: Set(adapted.plan.completedActionIDs),
            mode: adapted.plan.mode
        )
        let effectiveGoals = (profile?.primaryGoals.isEmpty == false)
            ? (profile?.primaryGoals ?? []) + (profile?.secondaryGoals ?? [])
            : localGoals
        let localCompletions = NextMoveRoutineAdapter.localCompletions(
            from: input.routineCompletionRecords,
            userID: userID,
            timeZoneIdentifier: effectiveTimeZoneIdentifier
        )
        let recentScans = input.latestScanDate.map {
            [NextMoveScanSignal(id: "latest_face_scan", domain: .facialAesthetics, occurredAt: $0)]
        } ?? []
        let preferenceHistory = makePreferenceHistory(
            records: input.routineCompletionRecords,
            profile: profile
        )
        let engineInput = NextMoveEngineInput(
            now: input.now,
            timeZoneIdentifier: effectiveTimeZoneIdentifier,
            dailyPlan: adapted.plan,
            incompleteActions: adapted.candidates,
            userGoals: effectiveGoals,
            domainPriorities: NextMoveRoutineAdapter.domainPriorities(from: effectiveGoals),
            recentScans: recentScans,
            recentRecommendations: NextMoveRoutineAdapter.recommendationSignals(
                from: input.routineInsights,
                now: input.now
            ),
            previousCompletions: cloudCompletions + localCompletions,
            missedActionIDs: missedIDs,
            recoveryState: profile?.recoveryState ?? input.fallbackRecoveryState,
            contextAnchors: profile?.preferredContextualAnchors ?? [],
            currentPlanMode: adapted.plan.mode,
            preferenceHistory: preferenceHistory
        )

        if let move = engine.nextMove(from: engineInput) {
            phase = .ready(move)
            recordImpressionIfNeeded(move, now: input.now)
        } else if adapted.actions.isEmpty, syncWarning != nil {
            phase = .failed(message: "We couldn't load your next move. Check your connection and try again.")
        } else {
            phase = .caughtUp(nextCheckIn: nextCheckIn(profile: profile, now: input.now, calendar: calendar))
        }

        guard activeLoadID == loadID, input.userID != nil else { return }
        let shouldPersist = previousPlan == nil
            || previousPlan?.generationVersion != adapted.plan.generationVersion
            || previousPlan?.generatedActionIDs != adapted.plan.generatedActionIDs
            || Set(previousPlan?.completedActionIDs ?? []) != Set(adapted.plan.completedActionIDs)
        if shouldPersist {
            do {
                try await service.persistGeneratedPlan(adapted.plan, actions: adapted.actions)
            } catch {
                syncWarning = "Your next move is saved on this device. Growth sync will retry later."
            }
        }
    }

    func start(_ move: NextMove, now: Date = .now) {
        let timeToStart = now.timeIntervalSince(impressionDate ?? now)
        startedAtByActionID[move.action.id] = now
        NextMoveAnalytics.started(move, timeToStart: timeToStart)
    }

    func selectAlternative(_ alternative: NextMoveAlternative) -> NextMove {
        NextMoveAnalytics.alternativeSelected(alternative)
        return NextMove(
            action: alternative.action,
            reason: alternative.reason,
            estimatedDuration: alternative.estimatedDuration,
            mode: alternative.mode,
            priorityScore: alternative.priorityScore,
            contextualExplanation: alternative.reason,
            scoreBreakdown: NextMoveScoreBreakdown(
                urgency: alternative.priorityScore,
                expectedValue: 0,
                goalRelevance: 0,
                timeAppropriateness: 0,
                durationFit: 0,
                routineContext: 0,
                overdue: 0,
                recoveryFit: 0,
                repetition: 0,
                scanRecommendation: 0,
                preferenceFit: 0
            ),
            alternativeActions: []
        )
    }

    func skip(
        _ move: NextMove,
        userID: String?,
        timeZoneIdentifier: String,
        notificationManager: NotificationManager? = nil,
        now: Date = .now
    ) {
        let resolvedTimeZone = GrowthCalendar.validatedTimeZoneIdentifier(
            effectiveTimeZoneIdentifier.isEmpty ? timeZoneIdentifier : effectiveTimeZoneIdentifier
        )
        let calendar = GrowthCalendar(timeZoneIdentifier: resolvedTimeZone)
        let dateKey = calendar.dateKey(for: now)
        let namespace = userID ?? "local"
        var values = skippedActionIDs(userID: namespace, dateKey: dateKey)
        values.insert(move.action.id)
        defaults.set(Array(values).sorted(), forKey: skipKey(userID: namespace, dateKey: dateKey))
        if let opportunityID = move.action.extensionData["plannedOpportunityID"] {
            notificationManager?.cancelIntelligentNotification(opportunityID: opportunityID)
        }
        NextMoveAnalytics.skipped(move)
    }

    func recordCompletion(
        _ move: NextMove,
        userID: String?,
        timeZoneIdentifier: String,
        service: GrowthSystemService,
        notificationManager: NotificationManager? = nil,
        reconcileCanonicalXP: @MainActor @Sendable (Int) -> Void = { _ in },
        appOpenedAt: Date,
        now: Date = .now,
        projectLocal: @MainActor @Sendable (GrowthActionCompletion) async throws -> Int
    ) async {
        guard !isCompleting else { return }
        isCompleting = true
        defer { isCompleting = false }

        let duration = now.timeIntervalSince(startedAtByActionID[move.action.id] ?? now)
        NextMoveAnalytics.completed(move, completionTime: duration)
        guard let userID else {
            syncWarning = "Sign in to save this completion to your Growth history."
            return
        }
        let resolvedTimeZone = GrowthCalendar.validatedTimeZoneIdentifier(
            effectiveTimeZoneIdentifier.isEmpty ? timeZoneIdentifier : effectiveTimeZoneIdentifier
        )
        let calendar = GrowthCalendar(timeZoneIdentifier: resolvedTimeZone)
        let dateKey = calendar.dateKey(for: now)
        let request = GrowthCompletionRequest(
            userID: userID,
            action: move.action,
            planID: dateKey,
            plannedOpportunityID: move.action.extensionData["plannedOpportunityID"],
            timeZoneIdentifier: resolvedTimeZone,
            timestamp: now,
            mode: completionMode(move.mode),
            initiatedFromPushNotification: false,
            initiatedUnprompted: false,
            appOpenedAt: appOpenedAt,
            sourceSurface: "your_next_move",
            outcomeMetadata: [
                "priorityScore": String(move.priorityScore),
                "completionTimeSeconds": String(max(duration, 0))
            ],
            xpGained: nil
        )
        do {
            let outcome = try await GrowthCompletionCoordinator.shared.complete(
                request,
                service: service,
                projectLocal: projectLocal
            )
            if move.action.source.hasPrefix("analysis_to_action"), outcome.didProjectLocally {
                try? await AnalysisActionLocalStore.shared.recordCompletion(
                    interventionID: "intervention|\(move.action.id)",
                    userID: userID,
                    completion: outcome.completion
                )
                AnalysisToActionAnalytics.log(
                    "intervention_adherence",
                    recommendation: nil,
                    extra: [
                        "analysis_action_id": move.action.id,
                        "completion_mode": outcome.completion.completionMode.rawValue
                    ]
                )
            }
            if outcome.didProjectLocally,
               let opportunityID = move.action.extensionData["plannedOpportunityID"] {
                notificationManager?.cancelIntelligentNotification(opportunityID: opportunityID)
            }
            if let canonicalTotalXP = outcome.canonicalTotalXP {
                reconcileCanonicalXP(canonicalTotalXP)
            }
            feedback = CompletionFeedback(
                title: "Move complete",
                detail: outcome.didSyncToCloud
                    ? "Momentum updated. Your next move is ready."
                    : "Saved on this device. Sync will retry automatically.",
                xpGained: outcome.projectedXP
            )
            if !outcome.didSyncToCloud {
                syncWarning = "Completion is saved locally. Growth sync will retry when your connection returns."
            }
        } catch {
            syncWarning = "We couldn't save that completion yet. Nothing was changed."
        }
    }

    func dismissFeedback() {
        feedback = nil
    }

    private func recordImpressionIfNeeded(_ move: NextMove, now: Date) {
        guard lastImpressionID != move.id else { return }
        lastImpressionID = move.id
        impressionDate = now
        NextMoveAnalytics.impression(move)
    }

    private func recordNewUnpromptedCompletionsIfNeeded(
        actions: [GrowthAction],
        completedActionIDs: Set<String>,
        mode: GrowthPlanMode
    ) {
        guard let previouslyObserved = observedCompletedActionIDs else {
            observedCompletedActionIDs = completedActionIDs
            return
        }
        let newlyCompleted = completedActionIDs.subtracting(previouslyObserved)
        for action in actions where newlyCompleted.contains(action.id) {
            if startedAtByActionID[action.id] == nil {
                NextMoveAnalytics.unprompted(action: action, mode: mode)
            }
            startedAtByActionID.removeValue(forKey: action.id)
        }
        observedCompletedActionIDs = completedActionIDs
    }

    private func replacingCompletedActionIDs(
        _ adapted: NextMoveRoutineAdapter.AdaptedRoutine,
        completedActionIDs: Set<String>
    ) -> NextMoveRoutineAdapter.AdaptedRoutine {
        var plan = adapted.plan
        plan.completedActionIDs = plan.generatedActionIDs.filter(completedActionIDs.contains)
        if plan.completedActionIDs.isEmpty {
            plan.completionState = .notStarted
        } else if !plan.coreActionIDs.isEmpty,
                  Set(plan.coreActionIDs).isSubset(of: Set(plan.completedActionIDs)) {
            plan.completionState = .completed
        } else {
            plan.completionState = .inProgress
        }
        let candidates = adapted.candidates.filter { !completedActionIDs.contains($0.action.id) }
        return NextMoveRoutineAdapter.AdaptedRoutine(
            actions: adapted.actions,
            candidates: candidates,
            plan: plan
        )
    }

    private func mergingSupplementalActions(
        _ values: [GrowthAction],
        into adapted: NextMoveRoutineAdapter.AdaptedRoutine,
        skippedActionIDs: Set<String>
    ) -> NextMoveRoutineAdapter.AdaptedRoutine {
        let existingIDs = Set(adapted.actions.map(\.id))
        let additions = values.filter { !existingIDs.contains($0.id) }
        guard !additions.isEmpty else { return adapted }

        var plan = adapted.plan
        plan.generatedActionIDs.append(contentsOf: additions.map(\.id))
        for action in additions {
            switch action.priority {
            case .core: plan.coreActionIDs.append(action.id)
            case .recommended: plan.recommendedActionIDs.append(action.id)
            case .low: plan.optionalActionIDs.append(action.id)
            }
        }
        let candidates = additions
            .filter { !skippedActionIDs.contains($0.id) }
            .map { NextMoveCandidate(action: $0, expectedValue: 0.9) }
        return NextMoveRoutineAdapter.AdaptedRoutine(
            actions: adapted.actions + additions,
            candidates: adapted.candidates + candidates,
            plan: plan
        )
    }

    private func makePreferenceHistory(
        records: [RoutineCompletionRecord],
        profile: UserGrowthProfile?
    ) -> NextMovePreferenceHistory {
        let completed = records
            .filter { $0.completedAt != nil && !$0.wasSkipped }
            .suffix(30)
        let durations = completed.map { max($0.estimatedDuration, 0) * 60 }.sorted()
        let medianDuration = durations.isEmpty ? nil : durations[durations.count / 2]
        let preferredDomains = Set(completed.map { record in
            switch record.category {
            case .skincare: GrowthDomain.skin
            case .movement: GrowthDomain.fitnessBody
            case .hydration, .nutrition: GrowthDomain.nutrition
            case .grooming: GrowthDomain.hair
            case .recovery: GrowthDomain.sleepRecovery
            default: GrowthDomain.facialAesthetics
            }
        })
        return NextMovePreferenceHistory(
            preferredDurationSeconds: medianDuration,
            preferredDomains: preferredDomains,
            preferredAnchorIDs: Set(profile?.preferredContextualAnchors.map(\.id) ?? [])
        )
    }

    private func nextCheckIn(profile: UserGrowthProfile?, now: Date, calendar: GrowthCalendar) -> Date? {
        let localCalendar = calendar.calendar
        let weekday = localCalendar.component(.weekday, from: now)
        let enabled = profile?.preferredRoutineTimes.filter {
            $0.isEnabled && ($0.weekdayNumbers.isEmpty || $0.weekdayNumbers.contains(weekday))
        } ?? []
        let dates = enabled.compactMap { preference -> Date? in
            var components = localCalendar.dateComponents([.year, .month, .day], from: now)
            components.hour = preference.time.hour
            components.minute = preference.time.minute
            components.timeZone = calendar.timeZone
            return localCalendar.date(from: components)
        }.filter { $0 > now }
        if let next = dates.min() { return next }

        var fallback = localCalendar.dateComponents([.year, .month, .day], from: now)
        fallback.hour = 20
        fallback.minute = 30
        fallback.timeZone = calendar.timeZone
        guard let today = localCalendar.date(from: fallback) else { return nil }
        return today > now ? today : localCalendar.date(byAdding: .day, value: 1, to: today)
    }

    private func skippedActionIDs(userID: String, dateKey: String) -> Set<String> {
        Set(defaults.stringArray(forKey: skipKey(userID: userID, dateKey: dateKey)) ?? [])
    }

    private func skipKey(userID: String, dateKey: String) -> String {
        "aiscend.nextMove.skipped.\(userID).\(dateKey)"
    }

    private func completionMode(_ mode: GrowthPlanMode) -> GrowthActionCompletionMode {
        switch mode {
        case .minimum: .minimum
        case .light: .light
        default: .full
        }
    }
}
