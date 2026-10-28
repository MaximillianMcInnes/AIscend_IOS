//
//  HydrationGoalProfile.swift
//  AIscend
//

import Foundation

enum HydrationActivityLevel: String, CaseIterable, Codable, Identifiable, Sendable {
    case light
    case moderate
    case high

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "Light"
        case .moderate: "Moderate"
        case .high: "Very active"
        }
    }

    var baseAdjustmentMl: Int {
        switch self {
        case .light: 0
        case .moderate: 250
        case .high: 500
        }
    }
}

struct ElectrolyteTargets: Codable, Equatable, Hashable, Sendable {
    var sodiumMg: Int
    var potassiumMg: Int
    var magnesiumMg: Int

    static let standard = ElectrolyteTargets(sodiumMg: 1_500, potassiumMg: 3_400, magnesiumMg: 400)

    func progress(sodiumMg: Int, potassiumMg: Int, magnesiumMg: Int) -> (sodium: Double, potassium: Double, magnesium: Double) {
        (
            Self.ratio(sodiumMg, of: self.sodiumMg),
            Self.ratio(potassiumMg, of: self.potassiumMg),
            Self.ratio(magnesiumMg, of: self.magnesiumMg)
        )
    }

    /// Average of the three minerals, each capped at 100%, so one big sodium hit can't
    /// make the whole day look done.
    func overallProgress(sodiumMg: Int, potassiumMg: Int, magnesiumMg: Int) -> Double {
        let parts = progress(sodiumMg: sodiumMg, potassiumMg: potassiumMg, magnesiumMg: magnesiumMg)
        return (min(parts.sodium, 1) + min(parts.potassium, 1) + min(parts.magnesium, 1)) / 3
    }

    private static func ratio(_ value: Int, of target: Int) -> Double {
        guard target > 0 else { return 0 }
        return Double(max(0, value)) / Double(target)
    }
}

/// Exercise the user logs by hand, MyFitnessPal style. Each kind has a typical sweat
/// rate for a ~70 kg adult; the goal scales it by body weight and climate.
enum HydrationExerciseKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case walk
    case yoga
    case weights
    case cardio
    case run
    case sport
    case hiit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walk: "Walk"
        case .yoga: "Yoga / mobility"
        case .weights: "Weights"
        case .cardio: "Cycling / cardio"
        case .run: "Run"
        case .sport: "Sport"
        case .hiit: "HIIT / boxing"
        }
    }

    var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .yoga: "figure.yoga"
        case .weights: "dumbbell.fill"
        case .cardio: "figure.outdoor.cycle"
        case .run: "figure.run"
        case .sport: "sportscourt.fill"
        case .hiit: "figure.boxing"
        }
    }

    var sweatMlPerHour: Double {
        switch self {
        case .walk: 350
        case .yoga: 300
        case .weights: 600
        case .cardio: 800
        case .run: 1_000
        case .sport: 900
        case .hiit: 1_000
        }
    }
}

struct HydrationExerciseLog: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    var kind: HydrationExerciseKind
    var minutes: Int
    var loggedAt: Date = .now
}

/// How a day's targets were built, for the "why this target" breakdown.
struct HydrationTargetBreakdown: Equatable, Sendable {
    enum ActivitySource: Equatable, Sendable {
        case none
        case appleHealth(activeKcal: Int)
        case logged(minutes: Int)
        case trainingDay
    }

    var baseMl: Int
    var activityMl: Int
    var totalMl: Int
    var activitySource: ActivitySource
    var usesBodySize: Bool
    var isManual: Bool
}

/// Persistent, per-user hydration goal inputs. The daily water target is derived
/// from these instead of being stored per day, so edits survive midnight.
struct HydrationGoalProfile: Codable, Equatable, Sendable {
    static let defaultTargetMl = 2_800
    static let minimumTargetMl = 1_000
    static let maximumTargetMl = 6_000
    static let workoutBonusMl = 500
    static let hotClimateBonusMl = 400
    static let mlPerKg = 33.0
    /// Daily fluid per square metre of body surface area; uses height as well as weight.
    static let mlPerSquareMetre = 1_500.0
    /// Active energy Apple Health counts on an ordinary day of moving around. Only the
    /// part above this is treated as exercise, like MyFitnessPal's exercise calories.
    static let everydayActiveKcal = 300.0
    /// Roughly 1 ml of sweat to replace per exercise kcal.
    static let sweatMlPerActiveKcal = 1.0
    static let maximumActivityMl = 3_000
    /// Typical mineral losses per litre of sweat.
    static let sweatSodiumMgPerLitre = 900.0
    static let sweatPotassiumMgPerLitre = 200.0
    static let sweatMagnesiumMgPerLitre = 20.0

    var weightKg: Double?
    var heightCm: Double?
    var activityLevel: HydrationActivityLevel = .moderate
    var hotClimate: Bool = false
    /// When set, replaces the computed base target (activity still adds on top).
    var manualTargetMl: Int?
    /// Day keys ("yyyy-MM-dd") the user marked as training days.
    var workoutDayKeys: Set<String> = []
    var healthKitSyncEnabled: Bool = false
    var defaultElectrolytePresetID: String?
    /// Apple Health active energy per day key, refreshed while the app is open.
    var healthActiveKcalByDay: [String: Int]?
    /// Exercise the user logged in the app, per day key.
    var exerciseLogsByDay: [String: [HydrationExerciseLog]]?

    static let `default` = HydrationGoalProfile()

    private enum CodingKeys: String, CodingKey {
        case weightKg, heightCm, activityLevel, hotClimate, manualTargetMl, workoutDayKeys
        case healthKitSyncEnabled, defaultElectrolytePresetID, healthActiveKcalByDay, exerciseLogsByDay
    }

    init() {}

    // Tolerates profiles saved by older builds (and Firestore copies) that lack newer keys.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        weightKg = try container.decodeIfPresent(Double.self, forKey: .weightKg)
        heightCm = try container.decodeIfPresent(Double.self, forKey: .heightCm)
        activityLevel = try container.decodeIfPresent(HydrationActivityLevel.self, forKey: .activityLevel) ?? .moderate
        hotClimate = try container.decodeIfPresent(Bool.self, forKey: .hotClimate) ?? false
        manualTargetMl = try container.decodeIfPresent(Int.self, forKey: .manualTargetMl)
        workoutDayKeys = try container.decodeIfPresent(Set<String>.self, forKey: .workoutDayKeys) ?? []
        healthKitSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .healthKitSyncEnabled) ?? false
        defaultElectrolytePresetID = try container.decodeIfPresent(String.self, forKey: .defaultElectrolytePresetID)
        healthActiveKcalByDay = try container.decodeIfPresent([String: Int].self, forKey: .healthActiveKcalByDay)
        exerciseLogsByDay = try container.decodeIfPresent([String: [HydrationExerciseLog]].self, forKey: .exerciseLogsByDay)
    }

    var usesBodySize: Bool {
        (weightKg ?? 0) > 0
    }

    var computedBaseTargetMl: Int {
        guard let weightKg, weightKg > 0 else {
            return Self.defaultTargetMl
        }

        let fromBody: Double
        if let heightCm, heightCm > 0 {
            // Mosteller body surface area: taller people at the same weight need more.
            let surfaceArea = (heightCm * weightKg / 3_600).squareRoot()
            fromBody = surfaceArea * Self.mlPerSquareMetre
        } else {
            fromBody = weightKg * Self.mlPerKg
        }
        return Int(fromBody.rounded()) + activityLevel.baseAdjustmentMl + (hotClimate ? Self.hotClimateBonusMl : 0)
    }

    var baseTargetMl: Int {
        Self.clamp(manualTargetMl ?? computedBaseTargetMl)
    }

    func isWorkoutDay(_ dayKey: String) -> Bool {
        workoutDayKeys.contains(dayKey)
    }

    /// True when anything (Health, logged exercise or the training-day toggle) raised the day's targets.
    func hasActivityAdjustment(forDayKey dayKey: String) -> Bool {
        activityAdjustment(forDayKey: dayKey).ml > 0
    }

    func exerciseLogs(forDayKey dayKey: String) -> [HydrationExerciseLog] {
        (exerciseLogsByDay?[dayKey] ?? []).sorted { $0.loggedAt > $1.loggedAt }
    }

    func loggedExerciseMinutes(forDayKey dayKey: String) -> Int {
        exerciseLogs(forDayKey: dayKey).reduce(0) { $0 + $1.minutes }
    }

    func healthActiveKcal(forDayKey dayKey: String) -> Int? {
        healthActiveKcalByDay?[dayKey]
    }

    /// Bigger bodies sweat more for the same session.
    private var bodySweatScale: Double {
        guard let weightKg, weightKg > 0 else { return 1 }
        return min(max(weightKg / 70, 0.75), 1.4)
    }

    /// Extra fluid for the day's activity. Apple Health and logged exercise usually
    /// describe the same workout, so the larger estimate wins instead of adding both.
    func activityAdjustment(forDayKey dayKey: String) -> (ml: Int, source: HydrationTargetBreakdown.ActivitySource) {
        let climate = hotClimate ? 1.2 : 1
        var best: (ml: Int, source: HydrationTargetBreakdown.ActivitySource) = (0, .none)

        if let kcal = healthActiveKcal(forDayKey: dayKey) {
            let exerciseKcal = max(0, Double(kcal) - Self.everydayActiveKcal)
            let ml = Int((exerciseKcal * Self.sweatMlPerActiveKcal * climate).rounded())
            if ml > best.ml { best = (ml, .appleHealth(activeKcal: kcal)) }
        }

        let logs = exerciseLogs(forDayKey: dayKey)
        if !logs.isEmpty {
            let sweat = logs.reduce(0.0) { $0 + $1.kind.sweatMlPerHour * Double($1.minutes) / 60 }
            let ml = Int((sweat * bodySweatScale * climate).rounded())
            if ml > best.ml { best = (ml, .logged(minutes: loggedExerciseMinutes(forDayKey: dayKey))) }
        }

        if workoutDayKeys.contains(dayKey), Self.workoutBonusMl > best.ml {
            best = (Self.workoutBonusMl, .trainingDay)
        }

        // Round to 50 ml so the target doesn't twitch with every Health refresh.
        let rounded = Int((Double(best.ml) / 50).rounded()) * 50
        return (min(rounded, Self.maximumActivityMl), best.source)
    }

    func targetMl(forDayKey dayKey: String) -> Int {
        Self.clamp(baseTargetMl + activityAdjustment(forDayKey: dayKey).ml)
    }

    func targetBreakdown(forDayKey dayKey: String) -> HydrationTargetBreakdown {
        let activity = activityAdjustment(forDayKey: dayKey)
        return HydrationTargetBreakdown(
            baseMl: baseTargetMl,
            activityMl: activity.ml,
            totalMl: targetMl(forDayKey: dayKey),
            activitySource: activity.source,
            usesBodySize: usesBodySize,
            isManual: manualTargetMl != nil
        )
    }

    func electrolyteTargets(forDayKey dayKey: String) -> ElectrolyteTargets {
        var targets = ElectrolyteTargets.standard

        // Potassium and magnesium needs track body size; sodium's floor does not.
        if let weightKg, weightKg > 0 {
            let scale = min(max(weightKg / 75, 0.8), 1.25)
            targets.potassiumMg = Self.roundTo50(Double(targets.potassiumMg) * scale)
            targets.magnesiumMg = Self.roundTo10(Double(targets.magnesiumMg) * scale)
        }
        if hotClimate || activityLevel == .high {
            targets.sodiumMg += 500
        }

        // Replace what the day's sweat takes out.
        let sweatLitres = Double(activityAdjustment(forDayKey: dayKey).ml) / 1_000
        targets.sodiumMg += Self.roundTo50(sweatLitres * Self.sweatSodiumMgPerLitre)
        targets.potassiumMg += Self.roundTo50(sweatLitres * Self.sweatPotassiumMgPerLitre)
        targets.magnesiumMg += Self.roundTo10(sweatLitres * Self.sweatMagnesiumMgPerLitre)
        return targets
    }

    /// Drops per-day markers older than two weeks so the profile stays small.
    mutating func pruneWorkoutDays(now: Date = .now) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: now) else {
            return
        }
        let cutoffKey = HydrationDayKey.value(for: cutoff)
        workoutDayKeys = workoutDayKeys.filter { $0 >= cutoffKey }
        healthActiveKcalByDay = healthActiveKcalByDay?.filter { $0.key >= cutoffKey }
        exerciseLogsByDay = exerciseLogsByDay?.filter { $0.key >= cutoffKey }
    }

    static func clamp(_ value: Int) -> Int {
        min(max(value, minimumTargetMl), maximumTargetMl)
    }

    private static func roundTo50(_ value: Double) -> Int {
        Int((value / 50).rounded()) * 50
    }

    private static func roundTo10(_ value: Double) -> Int {
        Int((value / 10).rounded()) * 10
    }
}

/// Shared "yyyy-MM-dd" key used across hydration, electrolytes and the widget.
enum HydrationDayKey {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let lock = NSLock()

    static func value(for date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    static func namespace(for userID: String?) -> String {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }
}

/// Expected share of the daily target by a given time of day, used for pace reminders
/// and the "behind pace" hint. Drinking is assumed to happen between 07:00 and 21:00.
enum HydrationPace {
    static let startHour = 7.0
    static let endHour = 21.0

    static func expectedFraction(at date: Date, calendar: Calendar = .current) -> Double {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let hour = Double(components.hour ?? 0) + Double(components.minute ?? 0) / 60
        return min(max((hour - startHour) / (endHour - startHour), 0), 1)
    }

    /// True when intake trails the expected pace by more than 15% of the target.
    static func isBehind(creditMl: Int, targetMl: Int, at date: Date, calendar: Calendar = .current) -> Bool {
        guard targetMl > 0 else { return false }
        let expected = expectedFraction(at: date, calendar: calendar)
        let actual = Double(creditMl) / Double(targetMl)
        return expected - actual > 0.15
    }
}
