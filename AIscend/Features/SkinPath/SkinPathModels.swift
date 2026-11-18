//
//  SkinPathModels.swift
//  AIscend
//
//  The Skin path: a kind, score-free track for people who came for their skin.
//  Picking it hides every face rating, score and Mog Battle for that user. The
//  free product is one breakout map on the user's own close-up photo; checking
//  whether the fix works (more maps, types, weekly counts, side-by-side, plan) is
//  Premium. Breakout types are always "likely, not a medical diagnosis".
//

import Foundation

// MARK: - Path

enum AppPath: String, CaseIterable, Codable, Identifiable, Sendable {
    case face
    case skin

    var id: String { rawValue }

    static let storageKey = "aiscend.appPath.v1"

    /// Existing installs that never chose keep the face path they already use.
    static func current(defaults: UserDefaults = .standard) -> AppPath {
        if ProcessInfo.processInfo.arguments.contains("--uitest-skin-path") { return .skin }
        return defaults.string(forKey: storageKey).flatMap(AppPath.init(rawValue:)) ?? .face
    }

    static func hasChosen(defaults: UserDefaults = .standard) -> Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest-skin-path") || defaults.string(forKey: storageKey) != nil
    }

    static func choose(_ path: AppPath, defaults: UserDefaults = .standard) {
        defaults.set(path.rawValue, forKey: storageKey)
    }

    /// The skin path never shows a face rating, score or Mog Battle.
    var showsFaceScores: Bool { self == .face }

    /// For screens seen before the choice (the launch loader): no scores until someone picks face.
    static func faceScoresChosen(defaults: UserDefaults = .standard) -> Bool {
        hasChosen(defaults: defaults) && current(defaults: defaults) == .face
    }

    /// DEBUG only: shows the Premium skin screens without a subscription, for simulator checks.
    static var previewsSkinPremium: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--uitest-skin-premium")
        #else
        false
        #endif
    }
}

// MARK: - Areas and types

enum SkinArea: String, CaseIterable, Codable, Identifiable, Sendable {
    case forehead
    case cheeks
    case nose
    case jawChin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .forehead: "Forehead"
        case .cheeks: "Cheeks"
        case .nose: "Nose"
        case .jawChin: "Jaw & chin"
        }
    }

    var symbol: String {
        switch self {
        case .forehead: "rectangle.portrait.tophalf.inset.filled"
        case .cheeks: "circle.lefthalf.filled"
        case .nose: "triangle"
        case .jawChin: "rectangle.portrait.bottomhalf.inset.filled"
        }
    }
}

enum BreakoutType: String, CaseIterable, Codable, Identifiable, Sendable {
    case hormonal
    case cloggedPores
    case inflamed
    case possibleFungal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hormonal: "Hormonal pattern"
        case .cloggedPores: "Clogged pores"
        case .inflamed: "Inflamed spots"
        case .possibleFungal: "Possible fungal-type bumps"
        }
    }

    /// One kind sentence on what this usually is.
    var explanation: String {
        switch self {
        case .hormonal:
            "Spots that gather along the jaw and chin often follow hormone changes, like your cycle. Really common, and very treatable."
        case .cloggedPores:
            "Small bumps or dark dots where oil and dead skin sit in the pore. Gentle exfoliation usually helps them clear."
        case .inflamed:
            "Red, raised spots where a clogged pore has become irritated. Calming them and not picking makes the biggest difference."
        case .possibleFungal:
            "Lots of small, same-sized bumps close together can be a yeast-type breakout rather than usual spots. It needs a different fix."
        }
    }

    /// The one fix to try. Product types only: any brand, nothing to buy from us.
    var fixToTry: String {
        switch self {
        case .hormonal:
            "Try an azelaic acid cream on your jaw and chin every evening, starting every other night. Give it 8 to 12 weeks."
        case .cloggedPores:
            "Try a salicylic acid (BHA) product on the area 3 evenings a week, with moisturiser after."
        case .inflamed:
            "Try a 2.5% benzoyl peroxide gel on the spots once a day, then moisturiser. Hands off: picking makes marks last longer."
        case .possibleFungal:
            "Try an anti-dandruff wash with ketoconazole as a 5-minute mask on the area 3 times a week, then rinse well."
        }
    }

    /// The treatment step used in the day-by-day plan.
    var treatmentProduct: String {
        switch self {
        case .hormonal: "Azelaic acid cream"
        case .cloggedPores: "Salicylic acid (BHA)"
        case .inflamed: "Benzoyl peroxide 2.5% gel"
        case .possibleFungal: "Ketoconazole wash, 5-minute mask"
        }
    }

    /// Evenings in a 7-day week that carry the treatment, so skin can settle in between.
    var treatmentDays: Set<Int> {
        switch self {
        case .hormonal, .inflamed: [1, 3, 5, 7]
        case .cloggedPores, .possibleFungal: [1, 3, 5]
        }
    }

    /// When several types tie, the one that most needs its own fix wins.
    fileprivate var priority: Int {
        switch self {
        case .possibleFungal: 0
        case .hormonal: 1
        case .inflamed: 2
        case .cloggedPores: 3
        }
    }
}

// MARK: - Spots and reading

/// One breakout found on the photo. Positions are 0...1 of the photo's width and height.
struct BreakoutSpot: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    /// Radius as a fraction of the photo's shorter side.
    var radius: Double
    /// Darker than the skin around it (a blackhead-type dot) rather than redder.
    var isDark: Bool
}

struct SkinMapReading: Hashable, Sendable {
    /// One likely type per spot, same order as the spots.
    let spotTypes: [BreakoutType]
    let mainType: BreakoutType?
    /// A see-a-GP-or-pharmacist note when the pattern calls for one.
    let checkInNote: String?

    var spotCount: Int { spotTypes.count }

    func count(of type: BreakoutType) -> Int {
        spotTypes.filter { $0 == type }.count
    }

    static let disclaimer = "Likely, not a medical diagnosis."
}

enum BreakoutLabeller {
    static let hormonalMinimumSpots = 3
    static let fungalMinimumSpots = 12
    static let manyInflamedSpots = 10
    /// About a pea on a close-up: bigger, deeper spots are worth a GP's look.
    static let largeSpotRadius = 0.06

    static func read(area: SkinArea, spots: [BreakoutSpot]) -> SkinMapReading {
        var types = spots.map { $0.isDark ? BreakoutType.cloggedPores : .inflamed }
        let redIndices = types.indices.filter { types[$0] == .inflamed }

        if looksFungal(area: area, spots: redIndices.map { spots[$0] }) {
            redIndices.forEach { types[$0] = .possibleFungal }
        } else if area == .jawChin, redIndices.count >= hormonalMinimumSpots {
            redIndices.forEach { types[$0] = .hormonal }
        }

        let mainType = Dictionary(grouping: types, by: { $0 })
            .max { lhs, rhs in
                lhs.value.count == rhs.value.count
                    ? lhs.key.priority > rhs.key.priority
                    : lhs.value.count < rhs.value.count
            }?
            .key

        return SkinMapReading(
            spotTypes: types,
            mainType: mainType,
            checkInNote: checkInNote(types: types, spots: spots)
        )
    }

    /// Many small, same-sized red bumps on the forehead or cheeks.
    private static func looksFungal(area: SkinArea, spots: [BreakoutSpot]) -> Bool {
        guard [.forehead, .cheeks].contains(area), spots.count >= fungalMinimumSpots else { return false }
        let radii = spots.map(\.radius)
        let mean = radii.reduce(0, +) / Double(radii.count)
        guard mean > 0, mean < 0.025 else { return false }
        let variance = radii.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(radii.count)
        return variance.squareRoot() / mean < 0.35
    }

    private static func checkInNote(types: [BreakoutType], spots: [BreakoutSpot]) -> String? {
        if types.contains(.possibleFungal) {
            return "Fungal-type bumps look a lot like other spots. A pharmacist or GP can confirm what they are before you treat them."
        }
        let redCount = types.filter { $0 == .inflamed || $0 == .hormonal }.count
        if redCount >= manyInflamedSpots || spots.contains(where: { $0.radius >= largeSpotRadius && !$0.isDark }) {
            return "Lots of sore or deep spots can leave marks. A GP can offer stronger treatments, so it's worth booking a chat."
        }
        if types.contains(.hormonal) {
            return "If these spots are painful, leave marks, or come with irregular periods, see a GP. Some of the best treatments are prescription only."
        }
        return nil
    }
}

// MARK: - Saved maps

struct SkinMapRecord: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let createdAt: Date
    let area: SkinArea
    let spots: [BreakoutSpot]
    /// File name of the photo inside the user's map folder.
    let photoFileName: String

    var reading: SkinMapReading { BreakoutLabeller.read(area: area, spots: spots) }
}

// MARK: - Free vs Premium

struct SkinMapAccess: Hashable, Sendable {
    /// Free users get one breakout map, ever. Later maps are Premium.
    static let freeMapLimit = 1

    let isPremium: Bool
    let savedMapCount: Int

    var canTakeNewMap: Bool { isPremium || savedMapCount < Self.freeMapLimit }
    /// Per-spot types on the map, the type breakdown, weekly counts, side-by-side and the plan.
    var showsTracking: Bool { isPremium }
}

// MARK: - Weekly counts and side-by-side

struct SkinAreaWeek: Identifiable, Hashable, Sendable {
    var id: SkinArea { area }
    let area: SkinArea
    let count: Int
    /// The count from the most recent earlier week, if there is one.
    let previousCount: Int?
}

enum SkinProgress {
    /// The latest count per area this week, against that area's most recent earlier week.
    static func weeklyCounts(
        _ records: [SkinMapRecord],
        calendar: Calendar = .current
    ) -> [SkinAreaWeek] {
        SkinArea.allCases.compactMap { area in
            let byWeek = Dictionary(grouping: records.filter { $0.area == area }) {
                calendar.dateInterval(of: .weekOfYear, for: $0.createdAt)?.start ?? $0.createdAt
            }
            let weeks = byWeek.keys.sorted(by: >)
            guard let latestWeek = weeks.first,
                  let latest = byWeek[latestWeek]?.max(by: { $0.createdAt < $1.createdAt })
            else { return nil }
            let previous = weeks.dropFirst().first
                .flatMap { byWeek[$0]?.max(by: { $0.createdAt < $1.createdAt }) }
            return SkinAreaWeek(area: area, count: latest.spots.count, previousCount: previous?.spots.count)
        }
    }

    /// The newest photo of an area next to the newest one at least 6 days older.
    static func weeklyPair(_ records: [SkinMapRecord], area: SkinArea) -> (before: SkinMapRecord, after: SkinMapRecord)? {
        let sorted = records.filter { $0.area == area }.sorted { $0.createdAt > $1.createdAt }
        guard let after = sorted.first,
              let before = sorted.first(where: { after.createdAt.timeIntervalSince($0.createdAt) >= 6 * 86_400 })
        else { return nil }
        return (before, after)
    }
}

// MARK: - Day-by-day plan

struct SkinPlanDay: Identifiable, Hashable, Sendable {
    var id: Int { day }
    let day: Int
    let morning: [String]
    let evening: [String]
}

enum SkinPlan {
    static let note = "Product types only: any brand works, and there is nothing to buy from us. Pregnant or breastfeeding? Ask a pharmacist before starting a new treatment."

    static func week(for mainType: BreakoutType?) -> [SkinPlanDay] {
        (1...7).map { day in
            var evening = ["Gentle cleanser"]
            if let mainType, mainType.treatmentDays.contains(day) {
                evening.append(mainType.treatmentProduct)
            }
            evening.append("Moisturiser")
            return SkinPlanDay(
                day: day,
                morning: ["Gentle cleanser", "Light moisturiser", "SPF 30 or higher"],
                evening: evening
            )
        }
    }
}
