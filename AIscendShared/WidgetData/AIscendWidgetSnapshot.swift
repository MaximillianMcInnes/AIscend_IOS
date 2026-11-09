//
//  AIscendWidgetSnapshot.swift
//  AIscendShared
//
//  Compiled into both the app and the AIscendWidgets extension. The app writes
//  this snapshot to the App Group; widgets only read it.
//

import Foundation

struct AIscendWidgetSnapshot: Codable, Equatable {
    var routineDateKey: String
    var routineCompletedCount: Int
    var routineTotalCount: Int
    var routineStreakDays: Int

    var hydrationDateKey: String
    var hydrationTotalMl: Int
    var hydrationTargetMl: Int

    var electrolyteDateKey: String
    var electrolyteSodiumMg: Int
    var electrolytePotassiumMg: Int
    var electrolyteMagnesiumMg: Int
    /// The user's default electrolyte preset, applied optimistically when the widget
    /// button is tapped before the app drains the pending action.
    var electrolyteDefaultSodiumMg: Int?
    var electrolyteDefaultPotassiumMg: Int?
    var electrolyteDefaultMagnesiumMg: Int?
    var electrolyteDefaultFluidMl: Int?

    var checkInStreakDays: Int
    var checkedInToday: Bool

    var photoStreakDays: Int
    var hasPhotoToday: Bool

    // Added after v1 shipped — every field below must stay optional so snapshots
    // written by older builds still decode instead of falling back to `.empty`.
    var isPremium: Bool?
    var scan: WidgetScanSnapshot?
    var health: WidgetHealthSnapshot?
    var week: WidgetWeekSnapshot?
    /// Oldest → newest, one entry per day (today last): whether the routine was completed.
    var consistency: [Bool]?
    /// The unified Today plan as the Routine tab shows it (lifestyle + skin care + glow plan).
    var today: WidgetTodayPlanSnapshot?
    var bedtime: WidgetBedtimeSnapshot?
    /// Widget privacy option: hide step names and bedtimes on the Home and Lock Screen.
    var hidesPersonalDetails: Bool?

    var updatedAt: Date

    static let empty = AIscendWidgetSnapshot(
        routineDateKey: "",
        routineCompletedCount: 0,
        routineTotalCount: 0,
        routineStreakDays: 0,
        hydrationDateKey: "",
        hydrationTotalMl: 0,
        hydrationTargetMl: 2800,
        electrolyteDateKey: "",
        electrolyteSodiumMg: 0,
        electrolytePotassiumMg: 0,
        electrolyteMagnesiumMg: 0,
        checkInStreakDays: 0,
        checkedInToday: false,
        photoStreakDays: 0,
        hasPhotoToday: false,
        updatedAt: .distantPast
    )

    var routineProgress: Double {
        guard routineTotalCount > 0 else { return 0 }
        return min(max(Double(routineCompletedCount) / Double(routineTotalCount), 0), 1)
    }

    var hydrationProgress: Double {
        guard hydrationTargetMl > 0 else { return 0 }
        return min(max(Double(hydrationTotalMl) / Double(hydrationTargetMl), 0), 1)
    }

    var isRoutineDataFromToday: Bool {
        routineDateKey == AIscendWidgetDateKey.today()
    }

    var isHydrationDataFromToday: Bool {
        hydrationDateKey == AIscendWidgetDateKey.today()
    }

    var hasPremium: Bool {
        isPremium == true
    }

    /// Today's plan, or nil when the stored one is from an earlier day.
    var todayPlan: WidgetTodayPlanSnapshot? {
        guard let today, today.dateKey == AIscendWidgetDateKey.today() else { return nil }
        return today
    }

    /// Health values are only meaningful for the day they were read.
    var healthToday: WidgetHealthSnapshot? {
        guard let health, health.dateKey == AIscendWidgetDateKey.today() else { return nil }
        return health
    }

    /// Current-week statuses, or nil once the stored week has rolled over.
    var currentWeek: WidgetWeekSnapshot? {
        guard let week, week.days.count == 7,
              let end = Calendar.current.date(byAdding: .day, value: 7, to: week.weekStart),
              Date.now >= week.weekStart, Date.now < end else { return nil }
        return week
    }
}

struct WidgetMetricDelta: Codable, Equatable, Hashable {
    var name: String
    var delta: Double
}

struct WidgetScorePoint: Codable, Equatable, Hashable {
    var date: Date
    var score: Double
}

struct WidgetScanSnapshot: Codable, Equatable {
    var overall: Double
    var potential: Double
    var tier: String
    var lastScanDate: Date
    var nextScanDate: Date
    var overallDelta: Double?
    var deltas: [WidgetMetricDelta]
    /// Oldest → newest.
    var history: [WidgetScorePoint]
    var projectedScore: Double?
    var projectedDate: Date?
    /// "low" / "medium" / "high".
    var projectionConfidence: String?

    var percentOfPotential: Double {
        guard potential > 0 else { return 0 }
        return min(max(overall / potential, 0), 1)
    }

    func daysUntilNextScan(from now: Date = .now, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: nextScanDate)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }
}

struct WidgetHealthSnapshot: Codable, Equatable {
    var dateKey: String
    var steps: Int
    var stepGoal: Int
    /// Monday → Sunday of the current week.
    var stepsWeek: [Int]
    var sleepSeconds: Double?
    var sleepWeekAvgSeconds: Double?
    var activeKcal: Int
    var workoutsThisWeek: Int
    var weightKg: Double?
    var weightDelta30d: Double?
    /// Oldest → newest daily weights over the last 30 days.
    var weightTrend: [Double]

    var stepProgress: Double {
        guard stepGoal > 0 else { return 0 }
        return min(max(Double(steps) / Double(stepGoal), 0), 1)
    }
}

struct WidgetTodayPlanSnapshot: Codable, Equatable {
    var dateKey: String
    var doneCount: Int
    var totalCount: Int
    var nextTitle: String?
    /// "routine" / "skin_care" / "glow_plan".
    var nextKind: String?
    var nextIsEvening: Bool?
    /// `AIscendMascot.Outfit` raw value for the next step (spa band, sweatband…).
    var nextOutfit: String?

    var progress: Double {
        guard totalCount > 0 else { return 0 }
        return min(max(Double(doneCount) / Double(totalCount), 0), 1)
    }

    var isComplete: Bool { totalCount > 0 && doneCount >= totalCount }
    /// Nothing left open (done or skipped).
    var isClosed: Bool { totalCount > 0 && nextTitle == nil }
}

struct WidgetBedtimeSnapshot: Codable, Equatable {
    /// Planned bedtime on the evening of each weekday, Sunday first, in minutes after midnight.
    var bedMinutesByWeekday: [Int]
    /// How long before bed wind-down starts.
    var windDownMinutes: Int

    /// The next bedtime still ahead of `now`, with its wind-down start.
    func upcoming(after now: Date, calendar: Calendar = .current) -> (windDown: Date, bed: Date)? {
        guard bedMinutesByWeekday.count == 7 else { return nil }
        let today = calendar.startOfDay(for: now)
        for offset in -1...1 {
            guard let evening = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let minutes = bedMinutesByWeekday[calendar.component(.weekday, from: evening) - 1]
            // A bedtime after midnight belongs to the next calendar day.
            let dayOffset = minutes < 12 * 60 ? 1 : 0
            guard let bedDay = calendar.date(byAdding: .day, value: dayOffset, to: evening),
                  let bed = calendar.date(byAdding: .minute, value: minutes, to: bedDay),
                  bed > now
            else { continue }
            return (bed.addingTimeInterval(-Double(windDownMinutes) * 60), bed)
        }
        return nil
    }
}

enum WidgetDayStatus: String, Codable, Equatable {
    case completed
    case protected
    case missed
    case pending
    case future
}

struct WidgetWeekSnapshot: Codable, Equatable {
    /// Monday of the week at local midnight.
    var weekStart: Date
    /// Monday → Sunday.
    var days: [WidgetDayStatus]
}

enum AIscendWidgetDateKey {
    static func today(calendar: Calendar = .current) -> String {
        value(for: .now, calendar: calendar)
    }

    static func value(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}

enum AIscendWidgetPendingActionKind: String, Codable {
    case water
    case electrolytes
}

struct AIscendWidgetPendingAction: Codable, Identifiable {
    let id: UUID
    let kind: AIscendWidgetPendingActionKind
    let amountMl: Int
    let loggedAt: Date

    init(
        id: UUID = UUID(),
        kind: AIscendWidgetPendingActionKind,
        amountMl: Int,
        loggedAt: Date = .now
    ) {
        self.id = id
        self.kind = kind
        self.amountMl = amountMl
        self.loggedAt = loggedAt
    }
}

enum AIscendWidgetStore {
    private enum Keys {
        static let snapshot = "aiscend.widget.snapshot.v1"
        static let pendingActions = "aiscend.widget.pendingActions.v1"
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func readSnapshot() -> AIscendWidgetSnapshot {
        guard let data = AIscendAppGroup.defaults.data(forKey: Keys.snapshot),
              let snapshot = try? decoder.decode(AIscendWidgetSnapshot.self, from: data) else {
            return .empty
        }
        return snapshot
    }

    static func writeSnapshot(_ snapshot: AIscendWidgetSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        AIscendAppGroup.defaults.set(data, forKey: Keys.snapshot)
    }

    static func readPendingActions() -> [AIscendWidgetPendingAction] {
        guard let data = AIscendAppGroup.defaults.data(forKey: Keys.pendingActions),
              let actions = try? decoder.decode([AIscendWidgetPendingAction].self, from: data) else {
            return []
        }
        return actions
    }

    static func appendPendingAction(_ action: AIscendWidgetPendingAction) {
        var actions = readPendingActions()
        actions.append(action)
        guard let data = try? encoder.encode(actions) else { return }
        AIscendAppGroup.defaults.set(data, forKey: Keys.pendingActions)
    }

    static func clearPendingActions() {
        AIscendAppGroup.defaults.removeObject(forKey: Keys.pendingActions)
    }

    /// Optimistically folds not-yet-drained pending taps into the last written snapshot
    /// so the widget UI reflects a tap immediately, before the host app processes it.
    static func snapshotIncludingPendingActions() -> AIscendWidgetSnapshot {
        var snapshot = readSnapshot()
        let today = AIscendWidgetDateKey.today()

        // A snapshot from an earlier day means today's totals start from zero.
        if snapshot.hydrationDateKey != today {
            snapshot.hydrationTotalMl = 0
        }
        if snapshot.electrolyteDateKey != today {
            snapshot.electrolyteSodiumMg = 0
            snapshot.electrolytePotassiumMg = 0
            snapshot.electrolyteMagnesiumMg = 0
        }

        for action in readPendingActions() where AIscendWidgetDateKey.value(for: action.loggedAt) == today {
            switch action.kind {
            case .water:
                snapshot.hydrationTotalMl += action.amountMl
            case .electrolytes:
                snapshot.electrolyteSodiumMg += snapshot.electrolyteDefaultSodiumMg ?? 500
                snapshot.electrolytePotassiumMg += snapshot.electrolyteDefaultPotassiumMg ?? 200
                snapshot.electrolyteMagnesiumMg += snapshot.electrolyteDefaultMagnesiumMg ?? 50
                snapshot.hydrationTotalMl += snapshot.electrolyteDefaultFluidMl ?? 0
            }
        }

        snapshot.hydrationDateKey = today
        snapshot.electrolyteDateKey = today
        return snapshot
    }
}
