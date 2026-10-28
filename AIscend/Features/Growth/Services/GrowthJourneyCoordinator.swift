//
//  GrowthJourneyCoordinator.swift
//  AIscend
//

import Foundation

enum GrowthJourneyTrigger: String, Sendable {
    case signIn = "sign_in"
    case foreground
    case completion
    case planChange = "plan_change"
    case scanOrRecheck = "scan_or_recheck"
    case timeZoneChange = "time_zone_change"
}

@MainActor
final class GrowthJourneyCoordinator: ObservableObject {
    @Published private(set) var habitPlans: [GrowthHabitPlan] = []
    @Published private(set) var opportunities: [GrowthHabitOpportunity] = []
    @Published private(set) var automaticityCheckIns: [HabitAutomaticityCheckIn] = []
    @Published private(set) var latestWeeklyReport: GrowthWeeklyReportRecord?
    @Published private(set) var dueAutomaticityPlanIDs: Set<String> = []
    @Published private(set) var newChapterOffer: NewChapterOffer?
    @Published private(set) var lastReconciledAt: Date?
    @Published private(set) var syncMessage: String?

    private let localStore: GrowthLifecycleLocalStore
    private let repository: any GrowthSystemRepository
    private let timelineRepository: any GrowthTimelinePaging
    private let completionCoordinator: GrowthCompletionCoordinator
    private let notificationEngine = NotificationDecisionEngine()

    init(
        localStore: GrowthLifecycleLocalStore = .shared,
        repository: any GrowthSystemRepository = FirestoreGrowthSystemRepository(),
        timelineRepository: any GrowthTimelinePaging = GrowthTimelineFirestoreRepository(),
        completionCoordinator: GrowthCompletionCoordinator = .shared
    ) {
        self.localStore = localStore
        self.repository = repository
        self.timelineRepository = timelineRepository
        self.completionCoordinator = completionCoordinator
    }

    func reconcile(
        trigger: GrowthJourneyTrigger,
        userID: String,
        service: GrowthSystemService,
        notificationManager: NotificationManager,
        gamificationStore: GamificationStore? = nil,
        currentActions: [GrowthAction] = [],
        now: Date = .now,
        timeZoneIdentifier: String = TimeZone.current.identifier
    ) async {
        // Coming back to the app moments after the last run has nothing new to reconcile.
        if trigger == .foreground, let last = lastReconciledAt,
           now.timeIntervalSince(last) < Self.foregroundReconcileSpacing,
           Calendar.current.isDate(last, inSameDayAs: now) {
            return
        }

        // A full server pull reads up to ~1,300 documents. Do it at most every few hours
        // per account; in between, every read is served from Firestore's on-device copy,
        // which already holds this device's own writes.
        let syncKey = "aiscend.growth.lastServerSync.\(userID)"
        let lastServerSync = UserDefaults.standard.double(forKey: syncKey)
        let usesCache = lastServerSync > 0
            && now.timeIntervalSince1970 - lastServerSync < Self.serverSyncInterval
            && trigger != .planChange
        let didSucceed = await FirestoreReadPolicy.$prefersCache.withValue(usesCache) {
            await performReconcile(
                trigger: trigger,
                userID: userID,
                service: service,
                notificationManager: notificationManager,
                gamificationStore: gamificationStore,
                currentActions: currentActions,
                now: now,
                timeZoneIdentifier: timeZoneIdentifier
            )
        }
        if didSucceed, !usesCache {
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: syncKey)
        }
    }

    /// How long a full server sync of the growth journey stays fresh.
    private static let serverSyncInterval: TimeInterval = 6 * 60 * 60
    /// Foreground returns closer together than this skip reconciling entirely.
    private static let foregroundReconcileSpacing: TimeInterval = 10 * 60

    /// Returns true when the run finished without a sync error.
    private func performReconcile(
        trigger: GrowthJourneyTrigger,
        userID: String,
        service: GrowthSystemService,
        notificationManager: NotificationManager,
        gamificationStore: GamificationStore?,
        currentActions: [GrowthAction],
        now: Date,
        timeZoneIdentifier: String
    ) async -> Bool {
        let zone = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        _ = await completionCoordinator.reconcileOutbox(userID: userID, service: service)

        do {
            try await hydrateLocalAndCloud(userID: userID)
            try await reconcileOpportunityStates(userID: userID, now: now, timeZoneIdentifier: zone)
            try await generateUpcomingOpportunities(userID: userID, now: now, timeZoneIdentifier: zone)
            let completions = (try? await service.loadRecentCompletions(userID: userID, limit: 500)) ?? []
            let progressPage = try? await timelineRepository.loadPage(userID: userID, cursor: nil, limit: 100)
            let progressEvents = progressPage?.events ?? []
            let profile = try? await service.loadProfile(userID: userID)
            let localXPEvents = (try? await localStore.xpEvents(userID: userID, limit: 500)) ?? []
            let unconfirmedXP = localXPEvents
                .filter { $0.confirmedAt == nil }
                .reduce(0) { $0 + max($1.amount, 0) }
            if let confirmedXP = (profile ?? nil)?.xp {
                gamificationStore?.reconcileCanonicalGrowthXP(
                    confirmedTotalXP: confirmedXP,
                    unconfirmedLocalXP: unconfirmedXP
                )
            }
            try await generateWeeklyReportIfDue(
                userID: userID,
                profile: profile ?? nil,
                completions: completions,
                progressEvents: progressEvents,
                now: now,
                timeZoneIdentifier: zone
            )
            evaluateAutomaticity(now: now, timeZoneIdentifier: zone)
            evaluateNewChapter(completions: completions, actions: currentActions + habitPlans.map { $0.growthAction(timeZoneIdentifier: zone) }, now: now, zone: zone)
            await evaluateReactivation(userID: userID, completions: completions, now: now, zone: zone)
            await scheduleNotifications(
                userID: userID,
                profile: profile ?? nil,
                completions: completions,
                manager: notificationManager,
                now: now,
                timeZoneIdentifier: zone
            )
            lastReconciledAt = now
            syncMessage = nil
            GrowthAnalytics.log(.journeyReconciled, ["trigger": trigger.rawValue])
            return true
        } catch {
            syncMessage = "Growth is available offline. Cloud updates will retry automatically."
            return false
        }
    }

    func saveHabitPlan(_ plan: GrowthHabitPlan) async throws {
        try await localStore.upsertHabitPlan(plan)
        do { try await repository.saveHabitPlan(plan) } catch { syncMessage = "Habit plan saved offline." }
        habitPlans = try await localStore.habitPlans(userID: plan.userID)
    }

    func recordAutomaticityCheckIn(_ checkIn: HabitAutomaticityCheckIn) async throws {
        guard checkIn.isComplete else { return }
        try await localStore.appendAutomaticityCheckIn(checkIn)
        do { try await repository.saveAutomaticityCheckIn(checkIn) } catch { syncMessage = "Check-in saved offline." }
        automaticityCheckIns = try await localStore.automaticityCheckIns(userID: checkIn.userID)
        dueAutomaticityPlanIDs.remove(checkIn.habitPlanID)
    }

    func startNewChapter(
        userID: String,
        goals: [GrowthGoal],
        reason: String,
        contextAnchor: GrowthContextAnchor? = nil,
        difficulty: GrowthDifficulty? = nil,
        now: Date = .now
    ) async throws -> GrowthAction? {
        if var profile = try? await repository.loadProfile(userID: userID) {
            if !goals.isEmpty { profile.primaryGoals = goals }
            if let contextAnchor { profile.preferredContextualAnchors = [contextAnchor] }
            if let difficulty { profile.difficultyPreference = difficulty }
            profile.recoveryState = .freshStart
            try? await repository.saveProfile(profile)
        }
        let chapters = try await GrowthChapterStore.shared.chapters(userID: userID)
        let result = NewChapterEngine().startChapter(
            userID: userID,
            goals: goals,
            planVersion: "growth-v2",
            reason: reason,
            previous: chapters.last(where: { $0.endedAt == nil }),
            now: now
        )
        try await GrowthChapterStore.shared.start(result.newChapter, ending: result.endedPrevious)
        for var opportunity in opportunities where opportunity.status == .planned && (opportunity.scheduledAt ?? now) < now {
            opportunity.status = .unavailable
            opportunity.failureReason = "stale_backlog_discarded_for_new_chapter"
            try await localStore.upsertOpportunity(opportunity)
            try? await repository.saveOpportunity(opportunity)
        }
        newChapterOffer = nil
        return habitPlans
            .filter { $0.status == .active }
            .map { $0.growthAction(timeZoneIdentifier: TimeZone.current.identifier) }
            .filter { (30...120).contains($0.minimumVersion.estimatedDurationSeconds) }
            .first
    }

    private func hydrateLocalAndCloud(userID: String) async throws {
        habitPlans = try await localStore.habitPlans(userID: userID)
        opportunities = try await localStore.opportunities(userID: userID)
        automaticityCheckIns = try await localStore.automaticityCheckIns(userID: userID)
        latestWeeklyReport = try await localStore.weeklyReports(userID: userID).first

        if let cloudPlans = try? await repository.loadHabitPlans(userID: userID, limit: 100, cursor: nil) {
            for value in cloudPlans.values { try await localStore.upsertHabitPlan(value) }
        }
        if let cloudOpportunities = try? await repository.loadOpportunities(userID: userID, limit: 500, cursor: nil) {
            for value in cloudOpportunities.values {
                let local = try await localStore.opportunity(userID: userID, id: value.id)
                // A terminal offline projection is newer evidence than a stale
                // cloud `planned` record. Its outbox will retry the cloud write.
                if let local, local.status != .planned, value.status == .planned { continue }
                try await localStore.upsertOpportunity(value)
            }
        }
        if let cloudCheckIns = try? await repository.loadAutomaticityCheckIns(userID: userID, limit: 100, cursor: nil) {
            for value in cloudCheckIns.values { try await localStore.appendAutomaticityCheckIn(value) }
        }
        if let cloudReports = try? await repository.loadWeeklyReports(userID: userID, limit: 52, cursor: nil) {
            for value in cloudReports.values { try await localStore.upsertWeeklyReport(value) }
        }
        habitPlans = try await localStore.habitPlans(userID: userID)
        opportunities = try await localStore.opportunities(userID: userID)
        automaticityCheckIns = try await localStore.automaticityCheckIns(userID: userID)
        latestWeeklyReport = try await localStore.weeklyReports(userID: userID).first
    }

    private func reconcileOpportunityStates(userID: String, now: Date, timeZoneIdentifier: String) async throws {
        let todayKey = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier).dateKey(for: now)
        for var value in opportunities where value.status == .planned && value.dateKey < todayKey {
            value.status = .missed
            try await localStore.upsertOpportunity(value)
            try? await repository.saveOpportunity(value)
        }
        opportunities = try await localStore.opportunities(userID: userID)
    }

    private func generateUpcomingOpportunities(userID: String, now: Date, timeZoneIdentifier: String) async throws {
        let growthCalendar = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier)
        let todayKey = growthCalendar.dateKey(for: now)
        let existingIDs = Set(opportunities.map(\.id))
        for plan in habitPlans where plan.status == .active {
            for offset in 0..<14 {
                guard let dateKey = growthCalendar.addingDays(offset, to: todayKey),
                      let date = growthCalendar.date(from: dateKey)
                else { continue }
                let weekday = growthCalendar.calendar.component(.weekday, from: date)
                guard plan.validWeekdays.isEmpty || plan.validWeekdays.contains(weekday) else { continue }
                let id = "\(plan.id)|\(dateKey)"
                guard !existingIDs.contains(id) else { continue }
                let scheduledAt = scheduledDate(for: plan, date: date, calendar: growthCalendar.calendar)
                let opportunity = GrowthHabitOpportunity(
                    id: id,
                    userID: userID,
                    habitPlanID: plan.id,
                    actionID: plan.actionID,
                    dateKey: dateKey,
                    timeZoneIdentifier: timeZoneIdentifier,
                    scheduledAt: scheduledAt
                )
                try await localStore.upsertOpportunity(opportunity)
                try? await repository.saveOpportunity(opportunity)
            }
        }
        opportunities = try await localStore.opportunities(userID: userID)
    }

    private func scheduledDate(for plan: GrowthHabitPlan, date: Date, calendar: Calendar) -> Date {
        guard let start = plan.scheduledWindow?.start else { return date.addingTimeInterval(18 * 3_600) }
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = start.hour
        components.minute = start.minute
        return calendar.date(from: components) ?? date
    }

    private func generateWeeklyReportIfDue(
        userID: String,
        profile: UserGrowthProfile?,
        completions: [GrowthActionCompletion],
        progressEvents: [GrowthProgressEvent],
        now: Date,
        timeZoneIdentifier: String
    ) async throws {
        let reports = try await localStore.weeklyReports(userID: userID)
        guard WeeklyAscendReportSchedule().isDue(
            lastGeneratedAt: reports.first?.generatedAt,
            now: now,
            timeZoneIdentifier: timeZoneIdentifier
        ) else {
            latestWeeklyReport = reports.first
            return
        }
        let grouped = Dictionary(grouping: opportunities.filter(\.isValidOpportunity), by: \.dateKey)
        let evidence = grouped.map { key, values in
            let completed = values.filter(\.wasCompleted)
            let mode: GrowthPlanMode = completed.contains(where: { $0.completionMode == .minimum }) ? .minimum : .full
            return GrowthDayEvidence(
                dateKey: key,
                meaningfulActionCount: completed.count,
                continuityActionCount: completed.count,
                scheduledCoreActionCount: values.count,
                completedCoreActionCount: completed.count,
                mode: mode
            )
        }
        let report = WeeklyAscendReportService().generate(
            WeeklyAscendReportInput(
                userID: userID,
                weekEndingAt: now,
                timeZoneIdentifier: timeZoneIdentifier,
                dayEvidence: evidence,
                completions: completions,
                progressEvents: progressEvents,
                recoveryState: profile?.recoveryState ?? .freshStart
            ),
            now: now
        )
        let record = GrowthWeeklyReportRecord(
            id: report.id,
            userID: userID,
            report: report,
            generatedAt: now,
            schemaVersion: GrowthWeeklyReportRecord.schemaVersion
        )
        try await localStore.upsertWeeklyReport(record)
        try? await repository.saveWeeklyReport(record)
        latestWeeklyReport = record
    }

    private func evaluateAutomaticity(now: Date, timeZoneIdentifier: String) {
        dueAutomaticityPlanIDs = Set(habitPlans.compactMap { plan in
            let planOpportunities = opportunities.filter { $0.habitPlanID == plan.id }
            let checkIns = automaticityCheckIns.filter { $0.habitPlanID == plan.id }
            return GrowthAutomaticitySchedule().isDue(
                opportunities: planOpportunities,
                priorCheckIns: checkIns,
                now: now,
                timeZoneIdentifier: timeZoneIdentifier
            ) ? plan.id : nil
        })
    }

    private func evaluateNewChapter(completions: [GrowthActionCompletion], actions: [GrowthAction], now: Date, zone: String) {
        let calendar = GrowthCalendar(timeZoneIdentifier: zone).calendar
        newChapterOffer = NewChapterEngine().offer(
            lastMeaningfulActionAt: completions.max(by: { $0.timestamp < $1.timestamp })?.timestamp,
            now: now,
            calendar: calendar,
            actions: actions
        )
    }

    private func evaluateReactivation(
        userID: String,
        completions: [GrowthActionCompletion],
        now: Date,
        zone: String
    ) async {
        guard let chapter = try? await GrowthChapterStore.shared.chapters(userID: userID).last,
              completions.contains(where: { $0.timestamp >= chapter.startedAt })
        else { return }
        let calendar = GrowthCalendar(timeZoneIdentifier: zone).calendar
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: chapter.startedAt),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        for (threshold, event) in [
            (7, GrowthAnalyticsEvent.reactivationD7),
            (30, GrowthAnalyticsEvent.reactivationD30)
        ] where days >= threshold {
            let key = "aiscend.growth.reactivation.\(userID).\(chapter.id).D\(threshold)"
            guard !UserDefaults.standard.bool(forKey: key) else { continue }
            UserDefaults.standard.set(true, forKey: key)
            GrowthAnalytics.log(
                event,
                envelope: GrowthAnalyticsEnvelope(
                    sourceSurface: "growth_journey_coordinator",
                    idempotencyKey: key,
                    attributes: ["chapter_id": chapter.id]
                )
            )
        }
    }

    private func scheduleNotifications(
        userID: String,
        profile: UserGrowthProfile?,
        completions: [GrowthActionCompletion],
        manager: NotificationManager,
        now: Date,
        timeZoneIdentifier: String
    ) async {
        let decisions = (try? await localStore.notificationDecisions(userID: userID, limit: 200)) ?? []
        var history = decisions.compactMap { record -> IntelligentNotificationHistoryEntry? in
            guard record.decision == "scheduled", let scheduledAt = record.scheduledAt, let cue = record.cue else { return nil }
            return IntelligentNotificationHistoryEntry(
                id: record.id,
                opportunityID: record.opportunityID,
                category: record.category,
                cue: cue,
                sentAt: scheduledAt,
                openedAt: nil,
                actionCompletedAt: nil
            )
        }
        let completedIDs = Set(completions.map(\.actionID))
        let metrics = GrowthHabitMetricsCalculator().calculate(opportunities)
        let candidates = opportunities
            .filter { $0.status == .planned && ($0.scheduledAt ?? .distantFuture) >= now }
            .sorted { ($0.scheduledAt ?? .distantFuture) < ($1.scheduledAt ?? .distantFuture) }
            .prefix(14)

        for value in candidates {
            guard let plan = habitPlans.first(where: { $0.id == value.habitPlanID }) else { continue }
            let action = plan.growthAction(timeZoneIdentifier: timeZoneIdentifier)
            let clock = value.scheduledAt.map {
                let components = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier).calendar.dateComponents([.hour, .minute], from: $0)
                return GrowthClockTime(hour: components.hour ?? 18, minute: components.minute ?? 0)
            }
            let notificationOpportunity = NotificationOpportunity(
                id: value.id,
                category: .routine,
                action: action,
                title: action.title,
                preferredTime: clock,
                scheduledAt: value.scheduledAt,
                deepLink: "aiscend://growth/opportunity/\(value.id)"
            )
            var notificationPreferences = NotificationIntelligencePreferences(
                maximumPerDay: min(profile?.notificationPreferences.maxNotificationsPerDay ?? 2, 2)
            )
            notificationPreferences.experimentWithholdPercentage = RemoteConfigManager.shared.growthNotificationHoldoutPercentage
            let input = NotificationDecisionInput(
                now: now,
                timeZoneIdentifier: timeZoneIdentifier,
                opportunity: notificationOpportunity,
                completedActionIDs: completedIDs,
                recentCompletions: completions,
                history: history,
                recoveryState: profile?.recoveryState ?? .freshStart,
                unpromptedActionRate: metrics.unpromptedRatio ?? 0,
                preferences: notificationPreferences
            )
            let decision = await manager.scheduleIntelligentNotification(input: input)
            let record = GrowthNotificationDecisionRecord(
                id: "decision|\(value.id)",
                userID: userID,
                opportunityID: value.id,
                category: .routine,
                cue: decision.cue,
                decision: decision.isEligible ? "scheduled" : "withheld",
                suppressionReason: decision.suppressionReason,
                experimentVariant: decision.experimentVariant,
                scheduledAt: decision.isEligible ? value.scheduledAt : nil,
                decidedAt: now,
                schemaVersion: GrowthNotificationDecisionRecord.schemaVersion
            )
            try? await localStore.appendNotificationDecision(record)
            try? await repository.saveNotificationDecision(record)
            if decision.isEligible, let scheduledAt = value.scheduledAt, let cue = decision.cue {
                history.append(
                    IntelligentNotificationHistoryEntry(
                        id: record.id,
                        opportunityID: value.id,
                        category: .routine,
                        cue: cue,
                        sentAt: scheduledAt,
                        openedAt: nil,
                        actionCompletedAt: nil
                    )
                )
            }
        }
    }
}
