//
//  HealthDataManager.swift
//  AIscend
//
//  Reads steps, sleep, active energy, calories and macros eaten (e.g. synced from
//  MyFitnessPal), resting heart rate, workouts and body mass from Apple Health,
//  and keeps the daily step goal in line with the user's recent steps.
//  Without Apple Health, steps come from the iPhone's motion sensor (CMPedometer).
//  Values stay on device: they feed in-app cards, the hydration target and the
//  App Group widget snapshot, and are never sent to Firestore or analytics.
//  Daily step totals are also kept on this iPhone (StepDayLog) so history outlasts a
//  Health disconnect. With Motion & Fitness access, steps cards get a live count and
//  walking/running minutes.
//  Fitbit data (FitbitConnection, via Google Health) is merged in here, one source per
//  metric per day (FitnessMerge), so every screen reading this manager gets both.
//

import CoreMotion
import Foundation
import HealthKit

enum HealthConnectionState: String {
    case notDetermined
    /// The permission sheet has been shown. HealthKit hides whether read access was
    /// granted, so a denied type simply reads back as empty.
    case requested
    case unavailable
}

struct HealthWorkoutSummary: Identifiable, Equatable {
    let id: UUID
    let name: String
    let symbol: String
    let start: Date
    let durationMinutes: Int
    let activeKcal: Int?
}

struct HealthWeightPoint: Equatable {
    let date: Date
    let kg: Double
}

/// One night of Apple Health sleep: the 18:00 → 18:00 window ending on `wakeDay`.
struct HealthSleepNight: Equatable, Sendable {
    /// Start of the local day the night ends on.
    let wakeDay: Date
    /// Measured asleep time, overlapping sources merged.
    let asleepSeconds: TimeInterval
    /// In-bed and asleep samples (awake left out), clipped to the window.
    let inBedOrAsleep: [DateInterval]
}

extension Notification.Name {
    static let aiscendHealthDataRefreshed = Notification.Name("aiscendHealthDataRefreshed")
}

@MainActor
final class HealthDataManager: ObservableObject {
    static let shared = HealthDataManager()

    private enum Keys {
        static let connectionRequested = "aiscend.health.connectionRequested.v1"
        static let stepGoal = "aiscend.health.stepGoal.v1"
        static let stepGoalIsCustom = "aiscend.health.stepGoalIsCustom.v1"
        /// Bumped when read types are added, so connected users are asked once for the new ones.
        static let permissionsVersion = "aiscend.health.permissionsVersion"
    }

    /// v2 added dietary energy (calories eaten), resting energy and protein.
    /// v3 added carbs, fat and resting heart rate (Connected apps).
    private static let currentPermissionsVersion = 3

    static let defaultStepGoal = 10_000
    static let stepGoalRange = 2_000...30_000
    /// Completed days of step history used for the smart goal and step insights.
    static let stepHistoryDays = 28

    @Published private(set) var connectionState: HealthConnectionState
    @Published private(set) var steps = 0
    /// Monday → Sunday of the current week.
    @Published private(set) var stepsWeek = Array(repeating: 0, count: 7)
    /// Last `stepHistoryDays` completed days plus today, oldest → newest.
    @Published private(set) var stepHistory: [HealthStepDay] = []
    /// Today's steps per hour, 0 = midnight. Empty until steps are read.
    @Published private(set) var stepsByHour: [Int] = []
    /// The iPhone's live count while a steps card is open; nil otherwise.
    @Published private(set) var liveStepsToday: Int?
    /// Walking and running minutes today; nil without Motion & Fitness access.
    @Published private(set) var activeMinutesToday: Int?
    @Published private(set) var sleepLastNight: TimeInterval?
    @Published private(set) var sleepWeekAverage: TimeInterval?
    /// Last 14 nights of measured sleep, most recent first (the sleep coach's chart and prefill).
    @Published private(set) var sleepNights: [HealthSleepNight] = []
    @Published private(set) var activeEnergyToday = 0.0
    /// Resting (basal) energy burned so far today, kcal.
    @Published private(set) var restingEnergyToday = 0.0
    /// Calories eaten today as logged in Apple Health (MyFitnessPal, Lose It!, etc.).
    /// Nil when no app has written any food today. Falls back to Fitbit's food log.
    @Published private(set) var dietaryEnergyToday: Double?
    /// Today's calories with protein/carbs/fat, from the same source as `dietaryEnergyToday`.
    @Published private(set) var nutritionToday: NutritionDay?
    /// Most recent resting heart rate from the last week, bpm.
    @Published private(set) var restingHeartRate: Double?
    /// Where today's value for each metric came from, when it came from somewhere.
    @Published private(set) var todaySources: [FitnessMetric: FitnessDataSource] = [:]
    /// Apps that wrote steps, food, sleep, workouts or heart rate to Health in the last 30 days.
    @Published private(set) var healthSources: Set<HealthSourceInfo> = []
    @Published private(set) var workoutsThisWeek: [HealthWorkoutSummary] = []
    @Published private(set) var latestWeightKg: Double?
    /// Oldest → newest, one point per day with a weigh-in, last 30 days.
    @Published private(set) var weightTrend: [HealthWeightPoint] = []
    @Published private(set) var lastRefreshed: Date?
    /// Setting this directly (the goal stepper) makes the goal custom and stops smart updates.
    @Published var stepGoal: Int {
        didSet {
            // @Published routes self-assignment back through didSet, so only reassign when
            // out of range (the nested call then persists) — assigning unconditionally recurses forever.
            let clamped = min(max(stepGoal, Self.stepGoalRange.lowerBound), Self.stepGoalRange.upperBound)
            guard clamped == stepGoal else {
                stepGoal = clamped
                return
            }
            defaults.set(stepGoal, forKey: Keys.stepGoal)
            if !isApplyingSmartGoal, !stepGoalIsCustom {
                stepGoalIsCustom = true
            }
            publishToWidgets()
        }
    }
    /// False while the goal follows `stepGoalRecommendation` after each refresh.
    @Published private(set) var stepGoalIsCustom: Bool {
        didSet { defaults.set(stepGoalIsCustom, forKey: Keys.stepGoalIsCustom) }
    }

    private let healthStore: HKHealthStore?
    private let defaults: UserDefaults
    private var observersStarted = false
    private var refreshTask: Task<Void, Never>?
    private var isApplyingSmartGoal = false
    private var isStreamingSteps = false

    /// Apple Health / motion values as read, before Fitbit is merged in.
    private struct RawReads {
        var stepDays: [Date: Int] = [:]
        var activeMinutes: Int?
        var nutrition: NutritionDay?
        var sleepNights: [HealthSleepNight] = []
        var restingHeartRate: Double?
    }
    private var raw = RawReads()

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let available = HKHealthStore.isHealthDataAvailable()
        healthStore = available ? HKHealthStore() : nil
        if !available {
            connectionState = .unavailable
        } else if defaults.bool(forKey: Keys.connectionRequested) {
            connectionState = .requested
        } else {
            connectionState = .notDetermined
        }
        let storedGoal = defaults.integer(forKey: Keys.stepGoal)
        stepGoal = storedGoal > 0 ? storedGoal : Self.defaultStepGoal
        // Before smart goals, a stored goal only existed if the user moved the stepper.
        stepGoalIsCustom = defaults.object(forKey: Keys.stepGoalIsCustom) as? Bool ?? (storedGoal > 0)
    }

    var isConnected: Bool {
        connectionState == .requested
    }

    /// Connected before calorie reading existed, so the new read types were never asked for.
    var needsPermissionUpgrade: Bool {
        isConnected && defaults.integer(forKey: Keys.permissionsVersion) < Self.currentPermissionsVersion
    }

    /// Who measured last night's sleep, for "measured by" copy.
    var sleepSourceTitle: String { (todaySources[.sleep] ?? .appleHealth).title }

    /// Total burned today (resting + active), kcal.
    var totalEnergyBurnedToday: Double {
        restingEnergyToday + activeEnergyToday
    }

    var isAvailable: Bool {
        healthStore != nil
    }

    var stepProgress: Double {
        guard stepGoal > 0 else { return 0 }
        return min(max(Double(steps) / Double(stepGoal), 0), 1)
    }

    /// Goal suggested from the last four weeks of steps. Nil until there are enough carried days.
    var stepGoalRecommendation: StepGoalRecommendation? {
        StepGoalAdvisor.recommendation(completedDays: Array(stepHistory.dropLast()), range: Self.stepGoalRange)
    }

    var stepInsight: StepInsightSummary? {
        guard hasSteps else { return nil }
        return StepGoalAdvisor.summary(history: stepHistory, goal: stepGoal)
    }

    /// Switches back to the smart goal and applies the current recommendation, if any.
    func useSmartStepGoal() {
        stepGoalIsCustom = false
        applySmartStepGoalIfNeeded()
        AnalyticsManager.shared.logEvent("health_smart_step_goal_enabled")
    }

    private func applySmartStepGoalIfNeeded() {
        guard !stepGoalIsCustom, let recommendation = stepGoalRecommendation,
              recommendation.goal != stepGoal else { return }
        isApplyingSmartGoal = true
        stepGoal = recommendation.goal
        isApplyingSmartGoal = false
    }

    /// 0…1 lifestyle score from sleep and steps this week, used to nudge the scan
    /// projection. Nil when Health isn't connected or nothing has been read yet.
    var lifestyleFactor: Double? {
        guard isConnected else { return nil }
        let elapsedDays = max(1, Self.weekdayIndex(for: .now) + 1)
        let weekSteps = stepsWeek.prefix(elapsedDays).reduce(0, +)
        let hasSteps = weekSteps > 0
        let hasSleep = sleepWeekAverage != nil
        guard hasSteps || hasSleep else { return nil }

        var parts: [Double] = []
        if hasSteps {
            let average = Double(weekSteps) / Double(elapsedDays)
            parts.append(min(average / Double(max(stepGoal, 1)), 1))
        }
        if let sleepWeekAverage {
            parts.append(min(sleepWeekAverage / (7 * 3600), 1))
        }
        return parts.reduce(0, +) / Double(parts.count)
    }

    // MARK: - Authorization

    private var readTypes: Set<HKObjectType> {
        [
            HKQuantityType(.stepCount),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.basalEnergyBurned),
            HKQuantityType(.dietaryEnergyConsumed),
            HKQuantityType(.dietaryProtein),
            HKQuantityType(.dietaryCarbohydrates),
            HKQuantityType(.dietaryFatTotal),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.bodyMass),
            HKCategoryType(.sleepAnalysis),
            HKObjectType.workoutType()
        ]
    }

    /// Also asks for the hydration write types so the "Sync to Apple Health" toggle on
    /// the hydration page doesn't need a second permission sheet.
    private var shareTypes: Set<HKSampleType> {
        let identifiers: [HKQuantityTypeIdentifier] = [
            .dietaryWater, .dietarySodium, .dietaryPotassium, .dietaryMagnesium, .dietaryCaffeine
        ]
        return Set(identifiers.map { HKQuantityType($0) })
    }

    @discardableResult
    func connect() async -> Bool {
        guard let healthStore else {
            connectionState = .unavailable
            return false
        }
        do {
            try await healthStore.requestAuthorization(toShare: shareTypes, read: readTypes)
        } catch {
            #if DEBUG
            print("AIscend Health authorization failed:", error.localizedDescription)
            #endif
            return false
        }
        let wasConnected = isConnected
        defaults.set(true, forKey: Keys.connectionRequested)
        defaults.set(Self.currentPermissionsVersion, forKey: Keys.permissionsVersion)
        connectionState = .requested
        if !wasConnected {
            AnalyticsManager.shared.logEvent("health_connected")
        }
        startBackgroundObservers()
        await refresh(force: true)
        return true
    }

    /// Stops reading in AIscend. Access itself can only be revoked in the Health app.
    func disconnect() {
        guard isConnected else { return }
        defaults.set(false, forKey: Keys.connectionRequested)
        connectionState = .notDetermined
        steps = 0
        stepsWeek = Array(repeating: 0, count: 7)
        stepHistory = []
        stepsByHour = []
        activeMinutesToday = nil
        sleepLastNight = nil
        sleepWeekAverage = nil
        sleepNights = []
        activeEnergyToday = 0
        restingEnergyToday = 0
        raw = RawReads()
        healthSources = []
        workoutsThisWeek = []
        latestWeightKg = nil
        weightTrend = []
        lastRefreshed = nil
        applyMerged()
        WidgetBridge.shared.updateHealth(nil)
        AnalyticsManager.shared.logEvent("health_disconnected")
    }

    // MARK: - Background delivery

    /// Registers observer queries so Health changes (new steps, a finished workout,
    /// last night's sleep) refresh the widgets even while the app is closed.
    /// Must run early in launch so HealthKit can wake the app into these handlers.
    func startBackgroundObservers() {
        guard isConnected, !observersStarted, let healthStore else { return }
        observersStarted = true

        let observed: [(HKSampleType, HKUpdateFrequency)] = [
            (HKQuantityType(.stepCount), .hourly),
            (HKQuantityType(.activeEnergyBurned), .hourly),
            // Food logged in MyFitnessPal etc. lands here; refreshes the calorie reminders.
            (HKQuantityType(.dietaryEnergyConsumed), .immediate),
            (HKCategoryType(.sleepAnalysis), .immediate),
            (HKObjectType.workoutType(), .immediate),
            (HKQuantityType(.bodyMass), .immediate)
        ]

        for (type, frequency) in observed {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
                guard error == nil else {
                    completion()
                    return
                }
                Task { @MainActor in
                    await HealthDataManager.shared.refresh()
                    completion()
                }
            }
            healthStore.execute(query)
            healthStore.enableBackgroundDelivery(for: type, frequency: frequency) { _, error in
                #if DEBUG
                if let error {
                    print("AIscend Health background delivery failed:", error.localizedDescription)
                }
                #endif
            }
        }
    }

    // MARK: - Reading

    /// Re-reads everything. Calls within 60s of the last refresh are skipped unless forced,
    /// because observer queries tend to fire in bursts.
    func refresh(force: Bool = false) async {
        // Fitbit re-merges through fitbitDidChange() when its read lands.
        Task { await FitbitConnection.shared.sync() }
        guard isConnected, healthStore != nil else {
            await refreshMotionSteps()
            applyMerged()
            return
        }
        if let refreshTask {
            await refreshTask.value
            return
        }
        if !force, let lastRefreshed, Date.now.timeIntervalSince(lastRefreshed) < 60 {
            return
        }

        let task = Task { await performRefresh() }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    private func performRefresh() async {
        guard let healthStore else { return }
        let now = Date.now
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let historyStart = calendar.date(byAdding: .day, value: -Self.stepHistoryDays, to: today) ?? today
        // The ISO week always starts within the last 7 days, so this range covers it too.
        async let stepsResult = dailySums(.stepCount, unit: .count(), from: min(historyStart, Self.startOfWeek(for: now)), to: now, store: healthStore)
        async let energyResult = dailySums(.activeEnergyBurned, unit: .kilocalorie(), from: today, to: now, store: healthStore)
        async let restingResult = dailySums(.basalEnergyBurned, unit: .kilocalorie(), from: today, to: now, store: healthStore)
        async let eatenResult = dailySums(.dietaryEnergyConsumed, unit: .kilocalorie(), from: today, to: now, store: healthStore)
        async let proteinResult = dailySums(.dietaryProtein, unit: .gram(), from: today, to: now, store: healthStore)
        async let carbsResult = dailySums(.dietaryCarbohydrates, unit: .gram(), from: today, to: now, store: healthStore)
        async let fatResult = dailySums(.dietaryFatTotal, unit: .gram(), from: today, to: now, store: healthStore)
        async let heartResult = latestQuantity(.restingHeartRate, unit: .count().unitDivided(by: .minute()), since: calendar.date(byAdding: .day, value: -7, to: today) ?? today, store: healthStore)
        async let sourcesResult = writingSources(since: calendar.date(byAdding: .day, value: -30, to: today) ?? today, store: healthStore)
        async let sleepResult = sleepDurations(nights: 14, endingOn: now, store: healthStore)
        async let workoutsResult = workouts(since: Self.startOfWeek(for: now), store: healthStore)
        async let weightResult = weights(days: 30, now: now, store: healthStore)
        async let latestWeightResult = latestWeight(store: healthStore)
        async let hourlyResult = dailySums(.stepCount, unit: .count(), from: today, to: now, interval: DateComponents(hour: 1), store: healthStore)

        let stepDays = await stepsResult
        let energyDays = await energyResult
        let restingDays = await restingResult
        let eatenDays = await eatenResult
        let proteinDays = await proteinResult
        let carbsDays = await carbsResult
        let fatDays = await fatResult
        raw.restingHeartRate = await heartResult
        healthSources = await sourcesResult
        let nights = await sleepResult
        let workouts = await workoutsResult
        let weights = await weightResult
        let latestWeight = await latestWeightResult

        raw.stepDays = stepDays.mapValues { Int($0) }
        let hourly = await hourlyResult
        stepsByHour = (0..<24).map { hour in
            calendar.date(byAdding: .hour, value: hour, to: today).flatMap { hourly[$0] }.map { Int($0) } ?? 0
        }
        await refreshActiveMinutes(now: now)
        activeEnergyToday = energyDays[today] ?? 0
        restingEnergyToday = restingDays[today] ?? 0
        raw.nutrition = eatenDays[today].map {
            NutritionDay(kcal: $0, proteinGrams: proteinDays[today], carbsGrams: carbsDays[today], fatGrams: fatDays[today])
        }
        raw.sleepNights = nights
        applyMerged(now: now)

        workoutsThisWeek = workouts
        weightTrend = weights
        latestWeightKg = latestWeight ?? weights.last?.kg
        lastRefreshed = now

        applySmartStepGoalIfNeeded()
        publishToWidgets()
        NotificationCenter.default.post(name: .aiscendHealthDataRefreshed, object: nil)
        await MotionReminders.shared.stepsDidUpdate(steps: steps, goal: stepGoal, fromHealth: true)
    }

    /// Day keys ("yyyy-MM-dd") with at least one workout this week, for the hydration target.
    var workoutDayKeys: Set<String> {
        Set(workoutsThisWeek.map { DailyCheckInStore.ymd(for: $0.start) })
    }

    var weightDelta30d: Double? {
        guard let first = weightTrend.first, let last = weightTrend.last, weightTrend.count > 1 else { return nil }
        return last.kg - first.kg
    }

    func publishToWidgets() {
        guard isConnected, lastRefreshed != nil else { return }
        WidgetBridge.shared.updateHealth(
            WidgetHealthSnapshot(
                dateKey: AIscendWidgetDateKey.today(),
                steps: steps,
                stepGoal: stepGoal,
                stepsWeek: stepsWeek,
                sleepSeconds: sleepLastNight,
                sleepWeekAvgSeconds: sleepWeekAverage,
                activeKcal: Int(activeEnergyToday.rounded()),
                workoutsThisWeek: workoutsThisWeek.count,
                weightKg: latestWeightKg,
                weightDelta30d: weightDelta30d,
                weightTrend: weightTrend.map(\.kg)
            )
        )
    }

    // MARK: - Motion steps (no Apple Health)

    private let pedometer = CMPedometer()
    /// The motion coprocessor keeps about a week of step history.
    private static let motionHistoryDays = 7

    /// Steps come from the iPhone's motion sensor while Apple Health isn't connected.
    var usesMotionSteps: Bool {
        !isConnected && CMPedometer.isStepCountingAvailable() && CMPedometer.authorizationStatus() == .authorized
    }

    /// There are real steps to show, from Health or the motion sensor.
    var hasSteps: Bool { isConnected || usesMotionSteps }

    /// iOS hasn't asked for Motion & Fitness yet, and Health isn't already giving us steps.
    var canAskForMotionSteps: Bool {
        !isConnected && CMPedometer.isStepCountingAvailable() && CMPedometer.authorizationStatus() == .notDetermined
    }

    /// The first pedometer query shows iOS's Motion & Fitness prompt; then steps are read.
    @discardableResult
    func requestMotionSteps() async -> Bool {
        _ = await motionSteps(from: Calendar.current.startOfDay(for: .now), to: .now)
        let granted = CMPedometer.authorizationStatus() == .authorized
        AnalyticsManager.shared.logEvent("motion_steps_permission", parameters: ["granted": granted])
        if granted { await refreshMotionSteps() }
        return granted
    }

    private func refreshMotionSteps() async {
        guard usesMotionSteps else { return }
        let calendar = Calendar.current
        let now = Date.now
        let today = calendar.startOfDay(for: now)
        var days: [Date: Int] = [:]
        for offset in stride(from: Self.motionHistoryDays, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let end = offset == 0 ? now : (calendar.date(byAdding: .day, value: 1, to: start) ?? now)
            days[start] = await motionSteps(from: start, to: end) ?? 0
        }
        raw.stepDays = days
        var hours: [Int] = []
        for hour in 0..<24 {
            guard let start = calendar.date(byAdding: .hour, value: hour, to: today), start < now,
                  let end = calendar.date(byAdding: .hour, value: 1, to: start) else { hours.append(0); continue }
            hours.append(await motionSteps(from: start, to: min(end, now)) ?? 0)
        }
        stepsByHour = hours
        await refreshActiveMinutes(now: now)
        applyMerged(now: now)
        applySmartStepGoalIfNeeded()
        await MotionReminders.shared.stepsDidUpdate(steps: steps, goal: stepGoal, fromHealth: false)
    }

    /// Saves what was read, then shows the larger of read and saved per day, so days read
    /// before a Health disconnect (or beyond the motion sensor's week) still show.
    private func applyStepDays(_ read: [Date: Int], now: Date) {
        let calendar = Calendar.current
        let saved = StepDayLog.record(
            Dictionary(read.map { (AIscendDayKey.string(for: $0.key), $0.value) }, uniquingKeysWith: max),
            defaults: defaults
        )
        let today = calendar.startOfDay(for: now)
        func total(dayOffset: Int, from start: Date) -> HealthStepDay? {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: start) else { return nil }
            let key = calendar.startOfDay(for: day)
            return HealthStepDay(date: key, steps: max(read[key] ?? 0, saved[AIscendDayKey.string(for: key)] ?? 0))
        }
        let monday = Self.startOfWeek(for: now)
        stepsWeek = (0..<7).map { total(dayOffset: $0, from: monday)?.steps ?? 0 }
        let historyStart = calendar.date(byAdding: .day, value: -Self.stepHistoryDays, to: today) ?? today
        stepHistory = (0...Self.stepHistoryDays).compactMap { total(dayOffset: $0, from: historyStart) }
        steps = total(dayOffset: 0, from: today)?.steps ?? 0
    }

    /// Saved days, oldest → newest, ending today; shown after Health is disconnected.
    func savedStepDays(_ count: Int = 7, now: Date = .now) -> [HealthStepDay] {
        let calendar = Calendar.current
        let saved = StepDayLog.load(defaults: defaults)
        let today = calendar.startOfDay(for: now)
        return (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: today).map {
                HealthStepDay(date: $0, steps: saved[AIscendDayKey.string(for: $0)] ?? 0)
            }
        }
    }

    // MARK: - Live steps and active minutes (Motion & Fitness access)

    /// Motion & Fitness access is granted, so the pedometer and activity data can be read.
    var hasMotionAccess: Bool {
        CMPedometer.isStepCountingAvailable() && CMPedometer.authorizationStatus() == .authorized
    }

    /// Today's steps for display: the read total, or the iPhone's live count while a
    /// steps card is open if that's higher.
    var stepsTodayShown: Int { max(steps, liveStepsToday ?? 0) }

    /// Streams the iPhone's step count while a steps card is on screen. The card calls
    /// `stopLiveSteps()` when it goes away, so the sensor isn't kept running.
    func startLiveSteps() {
        guard hasMotionAccess, !isStreamingSteps else { return }
        isStreamingSteps = true
        let today = Calendar.current.startOfDay(for: .now)
        pedometer.startUpdates(from: today) { [weak self] data, _ in
            guard let count = data?.numberOfSteps.intValue else { return }
            Task { @MainActor [weak self] in
                // shortcut: a stream left open past midnight keeps counting from yesterday; the next refresh corrects it.
                guard let self, self.isStreamingSteps else { return }
                self.liveStepsToday = count
            }
        }
    }

    func stopLiveSteps() {
        guard isStreamingSteps else { return }
        isStreamingSteps = false
        pedometer.stopUpdates()
        liveStepsToday = nil
    }

    private let activityManager = CMMotionActivityManager()

    /// Walking and running minutes today. Left nil without Motion access, so the card hides it.
    private func refreshActiveMinutes(now: Date) async {
        guard CMMotionActivityManager.isActivityAvailable(),
              CMMotionActivityManager.authorizationStatus() == .authorized else {
            raw.activeMinutes = nil
            return
        }
        let start = Calendar.current.startOfDay(for: now)
        let samples: [ActiveMinutes.Sample]? = await withCheckedContinuation { continuation in
            activityManager.queryActivityStarting(from: start, to: now, to: .main) { activities, _ in
                continuation.resume(returning: activities?.map {
                    ActiveMinutes.Sample(start: $0.startDate, isActive: ($0.walking || $0.running) && $0.confidence != .low)
                })
            }
        }
        raw.activeMinutes = samples.map { ActiveMinutes.minutes($0, end: now) }
    }

    // MARK: - Merging Fitbit

    /// FitbitConnection calls this after it reads or is disconnected.
    func fitbitDidChange() {
        applyMerged()
        publishToWidgets()
        NotificationCenter.default.post(name: .aiscendHealthDataRefreshed, object: nil)
    }

    /// Folds Fitbit into what Health and the motion sensor read: one source per metric per day.
    private func applyMerged(now: Date = .now) {
        let fitbit = FitbitConnection.shared.snapshot
        let today = Calendar.current.startOfDay(for: now)
        var sources: [FitnessMetric: FitnessDataSource] = [:]

        let fitbitSteps = fitbit?.steps ?? [:]
        if !raw.stepDays.isEmpty || !fitbitSteps.isEmpty {
            applyStepDays(FitnessMerge.stepDays(health: raw.stepDays, fitbit: fitbitSteps), now: now)
            sources[.steps] = FitnessMerge.larger(
                health: raw.stepDays[today].map(Double.init), fitbit: fitbitSteps[today].map(Double.init)
            )?.source
        }

        let active = FitnessMerge.larger(health: raw.activeMinutes.map(Double.init), fitbit: fitbit?.activeMinutesToday.map(Double.init))
        activeMinutesToday = active.map { Int($0.value) }
        sources[.activeMinutes] = active?.source

        let food = FitnessMerge.healthFirst(health: raw.nutrition, fitbit: fitbit?.nutritionToday)
        nutritionToday = food?.value
        dietaryEnergyToday = food?.value.kcal
        sources[.caloriesEaten] = food?.source

        let heart = FitnessMerge.healthFirst(health: raw.restingHeartRate, fitbit: fitbit?.restingHeartRate)
        restingHeartRate = heart?.value
        sources[.restingHeartRate] = heart?.source

        let nights = FitnessMerge.sleepNights(health: raw.sleepNights, fitbit: fitbit?.nights ?? [])
        sleepNights = nights
        if let last = nights.first, last.wakeDay == today, last.asleepSeconds > 0 {
            sleepLastNight = last.asleepSeconds
            sources[.sleep] = raw.sleepNights.first(where: { $0.wakeDay == last.wakeDay && $0.asleepSeconds > 0 }) != nil ? .appleHealth : .fitbit
        } else {
            sleepLastNight = nil
        }
        let recordedNights = nights.prefix(7).map(\.asleepSeconds).filter { $0 > 0 }
        sleepWeekAverage = recordedNights.isEmpty ? nil : recordedNights.reduce(0, +) / Double(recordedNights.count)

        todaySources = sources
    }

    private func motionSteps(from start: Date, to end: Date) async -> Int? {
        await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, _ in
                continuation.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }

    // MARK: - Queries

    private func dailySums(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        from start: Date,
        to end: Date,
        interval: DateComponents = DateComponents(day: 1),
        store: HKHealthStore
    ) async -> [Date: Double] {
        let calendar = Calendar.current
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: predicate),
            options: .cumulativeSum,
            anchorDate: calendar.startOfDay(for: start),
            intervalComponents: interval
        )
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var sums: [Date: Double] = [:]
        collection.enumerateStatistics(from: start, to: end) { statistics, _ in
            if let value = statistics.sumQuantity()?.doubleValue(for: unit) {
                // Intervals are anchored at midnight, so a daily bucket starts at the start of its day.
                sums[statistics.startDate] = value
            }
        }
        return sums
    }

    /// Seconds asleep for each of the last `nights` nights, most recent first. A night is
    /// the 18:00 → 18:00 window ending on that day; overlapping samples from several
    /// sources (iPhone + Watch) are merged so time isn't double counted.
    private func sleepDurations(nights: Int, endingOn now: Date, store: HKHealthStore) async -> [HealthSleepNight] {
        let calendar = Calendar.current
        guard let windowEnd = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now),
              let windowStart = calendar.date(byAdding: .day, value: -nights, to: windowEnd) else { return [] }

        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(
                type: HKCategoryType(.sleepAnalysis),
                predicate: HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd)
            )],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: store) else { return [] }
        let intervals = samples
            .filter { asleepValues.contains($0.value) }
            .map { DateInterval(start: $0.startDate, end: max($0.startDate, $0.endDate)) }
        // In bed or asleep (not awake): the coach prefills bed and wake times from these.
        let inBedOrAsleep = samples
            .filter { $0.value != HKCategoryValueSleepAnalysis.awake.rawValue }
            .map { DateInterval(start: $0.startDate, end: max($0.startDate, $0.endDate)) }

        func clip(_ list: [DateInterval], to night: DateInterval) -> [DateInterval] {
            list.compactMap { interval in
                let start = max(interval.start, night.start)
                let end = min(interval.end, night.end)
                return end > start ? DateInterval(start: start, end: end) : nil
            }
        }
        return (0..<nights).compactMap { index in
            guard let nightEnd = calendar.date(byAdding: .day, value: -index, to: windowEnd),
                  let nightStart = calendar.date(byAdding: .day, value: -1, to: nightEnd) else { return nil }
            let night = DateInterval(start: nightStart, end: nightEnd)
            return HealthSleepNight(
                wakeDay: calendar.startOfDay(for: nightEnd),
                asleepSeconds: Self.mergedDuration(of: clip(intervals, to: night)),
                inBedOrAsleep: clip(inBedOrAsleep, to: night)
            )
        }
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, since start: Date, store: HKHealthStore) async -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )
        return try? await descriptor.result(for: store).first?.quantity.doubleValue(for: unit)
    }

    /// Apps writing the data AIscend reads, for the Connected apps "Connected" badges.
    /// HealthKit only lists sources for types the user let AIscend read.
    private func writingSources(since start: Date, store: HKHealthStore) async -> Set<HealthSourceInfo> {
        let types: [HKSampleType] = [
            HKQuantityType(.dietaryEnergyConsumed), HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.restingHeartRate), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()
        ]
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        var found: Set<HealthSourceInfo> = []
        for type in types {
            let sources: Set<HKSource> = await withCheckedContinuation { continuation in
                store.execute(HKSourceQuery(sampleType: type, samplePredicate: predicate) { _, sources, _ in
                    continuation.resume(returning: sources ?? [])
                })
            }
            found.formUnion(sources.map { HealthSourceInfo(name: $0.name, bundleIdentifier: $0.bundleIdentifier) })
        }
        return found
    }

    private func workouts(since start: Date, store: HKHealthStore) async -> [HealthWorkoutSummary] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        guard let workouts = try? await descriptor.result(for: store) else { return [] }
        return workouts.map { workout in
            let label = Self.label(for: workout.workoutActivityType)
            let kcal = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
                .sumQuantity()?
                .doubleValue(for: .kilocalorie())
            return HealthWorkoutSummary(
                id: workout.uuid,
                name: label.name,
                symbol: label.symbol,
                start: workout.startDate,
                durationMinutes: Int((workout.duration / 60).rounded()),
                activeKcal: kcal.map { Int($0.rounded()) }
            )
        }
    }

    private func weights(days: Int, now: Date, store: HKHealthStore) async -> [HealthWeightPoint] {
        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now)) else { return [] }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(
                type: HKQuantityType(.bodyMass),
                predicate: HKQuery.predicateForSamples(withStart: start, end: now)
            )],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: store) else { return [] }
        // Keep the last weigh-in of each day.
        var byDay: [Date: HealthWeightPoint] = [:]
        for sample in samples {
            let day = calendar.startOfDay(for: sample.startDate)
            byDay[day] = HealthWeightPoint(date: day, kg: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)))
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    /// Weight can be months old, so it's read separately from the 30-day trend.
    private func latestWeight(store: HKHealthStore) async -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )
        return try? await descriptor.result(for: store).first?.quantity.doubleValue(for: .gramUnit(with: .kilo))
    }

    // MARK: - Helpers

    nonisolated static func mergedDuration(of intervals: [DateInterval]) -> TimeInterval {
        let sorted = intervals.sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in sorted {
            if let active = current, interval.start <= active.end {
                current = DateInterval(start: active.start, end: max(active.end, interval.end))
            } else {
                if let active = current { total += active.duration }
                current = interval
            }
        }
        if let current { total += current.duration }
        return total
    }

    nonisolated static func startOfWeek(for date: Date) -> Date {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: components) ?? Calendar.current.startOfDay(for: date)
    }

    /// 0 = Monday … 6 = Sunday.
    nonisolated static func weekdayIndex(for date: Date) -> Int {
        let weekday = Calendar.current.component(.weekday, from: date)
        return (weekday + 5) % 7
    }

    private static func label(for type: HKWorkoutActivityType) -> (name: String, symbol: String) {
        switch type {
        case .running: ("Run", "figure.run")
        case .walking: ("Walk", "figure.walk")
        case .cycling: ("Ride", "figure.outdoor.cycle")
        case .traditionalStrengthTraining, .functionalStrengthTraining: ("Strength", "figure.strengthtraining.traditional")
        case .highIntensityIntervalTraining: ("HIIT", "figure.highintensity.intervaltraining")
        case .swimming: ("Swim", "figure.pool.swim")
        case .yoga: ("Yoga", "figure.yoga")
        case .boxing, .kickboxing, .martialArts: ("Combat", "figure.boxing")
        case .soccer, .basketball, .tennis, .americanFootball, .rugby: ("Sport", "sportscourt.fill")
        default: ("Workout", "figure.mixed.cardio")
        }
    }
}
