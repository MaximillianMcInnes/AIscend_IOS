//
//  LoopGuides.swift
//  AIscend
//
//  The 60-day plan's guides: the weekly two-minute check-in (one reminder, pauses after
//  two missed weeks), "My routine" (bring your own products, clash flags, change one
//  thing first), the barber card, the shaving-bump plan and how steady your scans are.
//  Everything here stays on the phone.
//

import Foundation
import UserNotifications

// MARK: - Weekly check-in

/// A check-in week starts on the user's chosen weekday. Any progress photo inside the
/// week counts; two finished weeks in a row without one pauses the check-ins.
struct WeeklyCheckInSchedule: Codable, Equatable, Sendable {
    /// `Calendar` weekday, 1 = Sunday ... 7 = Saturday.
    var weekday: Int
    var hour: Int
    var minute: Int
    /// Weeks before this aren't counted as missed.
    var countsFrom: Date
    var pausedAt: Date?

    static let missedWeeksBeforePause = 2

    /// Start of the check-in week containing `now`.
    func weekStart(containing now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        let back = (calendar.component(.weekday, from: today) - weekday + 7) % 7
        return calendar.date(byAdding: .day, value: -back, to: today) ?? today
    }

    func hasPhoto(inWeekStarting start: Date, photoDays: Set<String>, calendar: Calendar = .current) -> Bool {
        (0..<7).contains { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return false }
            return photoDays.contains(DailyPhotoStore.ymd(for: day))
        }
    }

    /// Finished weeks in a row, newest first, with no photo. Stops at `countsFrom`.
    func missedWeeksInARow(photoDays: Set<String>, now: Date, calendar: Calendar = .current) -> Int {
        let floor = calendar.startOfDay(for: countsFrom)
        var start = calendar.date(byAdding: .day, value: -7, to: weekStart(containing: now, calendar: calendar)) ?? now
        var missed = 0
        // Only whole weeks that started on or after countsFrom can count as missed.
        while start >= floor, missed < 52 {
            if hasPhoto(inWeekStarting: start, photoDays: photoDays, calendar: calendar) { break }
            missed += 1
            start = calendar.date(byAdding: .day, value: -7, to: start) ?? start
        }
        return missed
    }

    func isDue(photoDays: Set<String>, now: Date, calendar: Calendar = .current) -> Bool {
        pausedAt == nil && !hasPhoto(inWeekStarting: weekStart(containing: now, calendar: calendar), photoDays: photoDays, calendar: calendar)
    }

    var weekdayName: String {
        Calendar.current.weekdaySymbols[(weekday - 1 + 7) % 7]
    }

    var timeText: String {
        let date = Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

@MainActor
final class WeeklyCheckInStore: ObservableObject {
    nonisolated static let reminderID = "aiscend.weeklyCheckIn"

    @Published private(set) var schedule: WeeklyCheckInSchedule?
    /// Set by the host; reminders go through its Cendi limits.
    weak var notifier: NotificationManager?

    private let defaults: UserDefaults
    private var userID: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var key: String { "aiscend.weeklyCheckIn.\(userID ?? "local")" }

    func applyAuthenticatedUserID(_ userID: String?) {
        self.userID = userID
        schedule = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WeeklyCheckInSchedule.self, from: $0) }
    }

    var isPaused: Bool { schedule?.pausedAt != nil }

    func isDue(photoDays: Set<String>, now: Date = .now) -> Bool {
        schedule?.isDue(photoDays: photoDays, now: now) ?? false
    }

    func setUp(weekday: Int, hour: Int, minute: Int, now: Date = .now) {
        let start = Calendar.current.startOfDay(for: now)
        save(WeeklyCheckInSchedule(weekday: weekday, hour: hour, minute: minute, countsFrom: start, pausedAt: nil))
        Task { await scheduleReminder() }
    }

    func turnOff() {
        save(nil)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
    }

    func resume(now: Date = .now) {
        guard var schedule else { return }
        schedule.pausedAt = nil
        schedule.countsFrom = Calendar.current.startOfDay(for: now)
        save(schedule)
        Task { await scheduleReminder() }
    }

    /// Pauses after two missed weeks and keeps the one weekly reminder in place otherwise.
    /// Returns true when this call paused the check-ins.
    @discardableResult
    func refresh(photoDays: Set<String>, now: Date = .now) async -> Bool {
        guard var schedule, schedule.pausedAt == nil else { return false }
        if schedule.missedWeeksInARow(photoDays: photoDays, now: now) >= WeeklyCheckInSchedule.missedWeeksBeforePause {
            schedule.pausedAt = now
            save(schedule)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
            AnalyticsManager.logRaw("weekly_checkin_auto_paused", parameters: [:])
            return true
        }
        await scheduleReminder()
        return false
    }

    private func scheduleReminder() async {
        guard let schedule, schedule.pausedAt == nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "Weekly check-in"
        content.body = "One two-minute photo, same light and angle as last week."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: schedule.hour, minute: schedule.minute, weekday: schedule.weekday),
            repeats: true
        )
        let request = UNNotificationRequest(identifier: Self.reminderID, content: content, trigger: trigger)
        await notifier?.addReminder(request, kind: .scheduled, throwing: true)
    }

    private func save(_ schedule: WeeklyCheckInSchedule?) {
        self.schedule = schedule
        if let schedule, let data = try? JSONEncoder().encode(schedule) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

// MARK: - My routine

enum MyRoutineTime: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning, evening, both

    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: "Morning"
        case .evening: "Evening"
        case .both: "Both"
        }
    }
    var inMorning: Bool { self != .evening }
    var inEvening: Bool { self != .morning }
}

struct MyRoutineProduct: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var actives: Set<SkinActive>
    var isSunscreen: Bool
    var time: MyRoutineTime
    /// When the user started using it; `.distantPast` for products they already used.
    var addedAt: Date
}

struct MyRoutineFlag: Identifiable, Hashable, Sendable {
    enum Level: Int, Comparable, Sendable {
        case clash = 0, caution = 1
        static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    let id: String
    let level: Level
    let title: String
    let detail: String
    /// The one change to make, phrased as an instruction.
    let change: String
}

/// Plain cosmetic rules for common product clashes. Not medical advice: a prescriber's
/// instructions win, and the view says so.
enum MyRoutineCheck {
    static let settleDays = 14

    static func flags(for products: [MyRoutineProduct], now: Date = .now) -> [MyRoutineFlag] {
        var flags: [MyRoutineFlag] = []
        func names(_ items: [MyRoutineProduct]) -> String {
            items.map(\.name).formatted(.list(type: .and))
        }

        for (label, inSession) in [("morning", \MyRoutineTime.inMorning), ("evening", \MyRoutineTime.inEvening)] {
            let session = products.filter { $0.time[keyPath: inSession] }
            let strong = session.filter { $0.actives.contains { $0.isExfoliatingOrRetinoid && $0 != .benzoylPeroxide } }
            if strong.count >= 2 {
                flags.append(MyRoutineFlag(
                    id: "stack-\(label)", level: .clash,
                    title: "\(names(strong)) in the same \(label)",
                    detail: "Two exfoliants or retinoids in one go is the most common cause of stinging, peeling and redness.",
                    change: "Use \(strong[0].name) and \(strong[1].name) on alternate \(label == "morning" ? "days" : "nights")."
                ))
            }
            let retinoid = session.filter { $0.actives.contains(.prescriptionRetinoid) || $0.actives.contains(.retinol) }
            let peroxide = session.filter { $0.actives.contains(.benzoylPeroxide) }
            if let r = retinoid.first, let b = peroxide.first, r.id != b.id {
                flags.append(MyRoutineFlag(
                    id: "bpo-retinoid-\(label)", level: .clash,
                    title: "\(b.name) with \(r.name)",
                    detail: "Benzoyl peroxide can break down some retinoids (like tretinoin) and the pair dries skin out.",
                    change: "Move \(b.name) to the morning and keep \(r.name) at night."
                ))
            }
            let vitaminC = session.filter { $0.actives.contains(.vitaminC) }
            let acids = session.filter { $0.actives.contains(.glycolicOrLacticAcid) || $0.actives.contains(.salicylicAcid) }
            if let c = vitaminC.first, let a = acids.first(where: { $0.id != c.id }) {
                flags.append(MyRoutineFlag(
                    id: "vitc-acid-\(label)", level: .caution,
                    title: "\(c.name) with \(a.name)",
                    detail: "Vitamin C and acids together often sting.",
                    change: "Keep \(c.name) in the morning and \(a.name) in the evening."
                ))
            }
        }

        if let r = products.first(where: { $0.time.inMorning && ($0.actives.contains(.prescriptionRetinoid) || $0.actives.contains(.retinol)) }) {
            flags.append(MyRoutineFlag(
                id: "retinoid-morning", level: .caution,
                title: "\(r.name) in the morning",
                detail: "Retinoids break down in sunlight, so they work best at night.",
                change: "Move \(r.name) to your evening routine."
            ))
        }

        let sensitising = products.filter { $0.actives.contains { $0 != .niacinamide } }
        let hasMorningSPF = products.contains { $0.isSunscreen && $0.time.inMorning }
        if !sensitising.isEmpty, !hasMorningSPF {
            flags.append(MyRoutineFlag(
                id: "no-spf", level: .clash,
                title: "No morning sunscreen",
                detail: "\(names(Array(sensitising.prefix(2)))) can make skin more sun-sensitive, and without SPF you can undo the progress.",
                change: "Add SPF 30 or higher every morning."
            ))
        }

        var seen: [SkinActive: MyRoutineProduct] = [:]
        for product in products {
            for active in product.actives.sorted(by: { $0.rawValue < $1.rawValue }) {
                if let first = seen[active], first.id != product.id {
                    flags.append(MyRoutineFlag(
                        id: "dup-\(active.rawValue)", level: .caution,
                        title: "\(active.shortTitle.capitalized) twice",
                        detail: "\(first.name) and \(product.name) both contain \(active.shortTitle).",
                        change: "Keep one product with \(active.shortTitle) and drop the other."
                    ))
                } else {
                    seen[active] = product
                }
            }
        }

        let cutoff = Calendar.current.date(byAdding: .day, value: -settleDays, to: now) ?? now
        let recent = products.filter { $0.addedAt > cutoff && !$0.actives.isEmpty }.sorted { $0.addedAt < $1.addedAt }
        if recent.count >= 2, let newest = recent.last {
            flags.append(MyRoutineFlag(
                id: "one-at-a-time", level: .caution,
                title: "\(recent.count) new actives in two weeks",
                detail: "If your skin reacts or improves, you won't know which one did it.",
                change: "Pause \(newest.name) until \(recent[0].name) has had two weeks."
            ))
        }

        var ids = Set<String>()
        return flags.filter { ids.insert($0.id).inserted }.sorted { $0.level < $1.level }
    }

    /// The one thing to change first, or why nothing needs to change.
    static func changeFirst(_ flags: [MyRoutineFlag]) -> String {
        flags.first?.change ?? "Nothing clashes. Keep your routine as it is and let your weekly photos show whether it's working."
    }

    // MARK: Paste a plan

    private static let keywords: [(SkinActive, [String])] = [
        (.prescriptionRetinoid, ["tretinoin", "adapalene", "differin", "tazarotene", "trifarotene", "retin-a", "isotretinoin"]),
        (.retinol, ["retinol", "retinal", "retinaldehyde", "retinoid", "granactive"]),
        (.salicylicAcid, ["salicylic", "bha"]),
        (.glycolicOrLacticAcid, ["glycolic", "lactic", "mandelic", "aha"]),
        (.benzoylPeroxide, ["benzoyl", "bpo"]),
        (.vitaminC, ["vitamin c", "ascorbic", "ascorbyl"]),
        (.niacinamide, ["niacinamide"]),
        (.azelaicAcid, ["azelaic"])
    ]
    private static let sunscreenWords = ["spf", "sunscreen", "sun cream", "suncream", "sunblock"]
    private static let productWords = ["cleanser", "moisturiser", "moisturizer", "serum", "toner", "cream", "gel", "lotion", "wash", "balm", "oil"]

    private static func contains(_ text: String, _ word: String) -> Bool {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func actives(in text: String) -> Set<SkinActive> {
        Set(keywords.filter { _, words in words.contains { contains(text, $0) } }.map(\.0))
    }

    static func isSunscreen(_ text: String) -> Bool {
        sunscreenWords.contains { contains(text, $0) }
    }

    /// Reads a pasted routine (from ChatGPT, a creator, notes) line by line. Headings with
    /// morning/AM or night/PM set the time for the lines under them. Runs on the phone.
    /// A pasted plan is what the user already uses, so nothing counts as newly started.
    static func importPlan(_ text: String) -> [MyRoutineProduct] {
        var time = MyRoutineTime.both
        var products: [MyRoutineProduct] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"^([-•*·]|\d+[.)])\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let lower = line.lowercased()
            let morning = contains(lower, "morning") || contains(lower, "am")
            let evening = contains(lower, "night") || contains(lower, "evening") || contains(lower, "pm") || contains(lower, "bedtime")
            let found = actives(in: line)
            let spf = isSunscreen(line)
            let isProduct = !found.isEmpty || spf || productWords.contains { contains(lower, $0) }
            if !isProduct, morning != evening, line.count <= 40 {
                time = morning ? .morning : .evening   // a heading
                continue
            }
            guard isProduct else { continue }
            let lineTime: MyRoutineTime = morning == evening ? time : (morning ? .morning : .evening)
            products.append(MyRoutineProduct(
                name: String(line.prefix(60)),
                actives: found,
                isSunscreen: spf,
                time: spf ? .morning : lineTime,
                addedAt: .distantPast
            ))
        }
        return products
    }
}

@MainActor
final class MyRoutineStore: ObservableObject {
    @Published private(set) var products: [MyRoutineProduct] = []

    private let defaults: UserDefaults
    private var userID: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var key: String { "aiscend.myRoutine.\(userID ?? "local")" }

    func applyAuthenticatedUserID(_ userID: String?) {
        self.userID = userID
        products = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([MyRoutineProduct].self, from: $0) } ?? []
    }

    func add(_ new: [MyRoutineProduct]) {
        products.append(contentsOf: new)
        persist()
    }

    func remove(_ product: MyRoutineProduct) {
        products.removeAll { $0.id == product.id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(products) {
            defaults.set(data, forKey: key)
        }
    }
}

// MARK: - Barber card, shaving plan, scan steadiness

enum BarberCard {
    /// What to say at the barber, from the latest scan's hair and face-framing findings.
    static func lines(from payload: ScanPayload) -> [String] {
        var seen = Set<String>()
        var lines: [String] = []
        for finding in ScanGlowupFindings.findings(in: payload) where finding.section == .haircut && finding.kind != .keep {
            let actions = [finding.daily?.howTo, finding.weekly?.howTo].compactMap { $0 }
                .filter { text in ["barber", "beard", "stubble", "trim", "fringe", "fade", "taper"].contains { text.lowercased().contains($0) } }
            for text in [finding.note].compactMap({ $0 }) + actions where seen.insert(text.scanGlowupKey).inserted {
                lines.append(text)
            }
        }
        return lines
    }

    static func faceShape(from payload: ScanPayload) -> String? {
        payload.scanRoutineStrings(at: ["front_profile", "face", "face_shape"]).first?.trimmingCharacters(in: .whitespaces)
    }
}

enum ShavingBumpPlan {
    static func scanFoundBumps(_ payload: ScanPayload?) -> Bool {
        guard let payload else { return false }
        let paths = [["Skin_features"], ["skin_features"], ["skinFeatures"], ["front_profile", "skin", "features"]]
        return paths.contains { path in
            payload.scanRoutineStrings(at: path).contains { $0.lowercased().replacingOccurrences(of: "_", with: " ").contains("razor bump") }
        }
    }

    static let steps: [(title: String, detail: String)] = [
        ("Before", "Wash with warm water and a gentle cleanser, then leave the lather on for a minute to soften the hair."),
        ("Razor", "Use a sharp single-blade razor or an electric trimmer that leaves a little stubble. Swap blades often."),
        ("Shave", "Go in the direction the hair grows, with light strokes. Don't stretch the skin or go over the same spot again and again."),
        ("After", "Rinse with cool water and use a fragrance-free moisturiser."),
        ("Between shaves", "A salicylic acid (BHA) wash or pad 2–3 times a week can stop hairs getting trapped, if your skin tolerates it."),
        ("Bumps", "Don't pick, squeeze or dig out ingrown hairs. Shaving less often, or growing it out for a few weeks, lets them settle.")
    ]

    static let whenToGetHelp = "See a pharmacist or GP if bumps are painful, infected, leave dark marks or scars, or haven't settled after a month."
    static let source = "Based on NHS advice on ingrown hairs."
}

struct ScanSteadiness: Equatable {
    struct Row: Equatable, Identifiable {
        let label: String
        let older: Double
        let newer: Double
        var id: String { label }
        var change: Double { newer - older }
    }

    let daysApart: Int
    let rows: [Row]

    /// Scans close enough together that the gap is mostly scan noise, not change.
    var isSameSession: Bool { daysApart <= 2 }

    /// Compares the two latest scans on the scores the user can see.
    static func make(scans: [PersistedScanRecord], isPremium: Bool, calendar: Calendar = .current) -> ScanSteadiness? {
        let sorted = scans.filter(\.isDisplayable).filter { $0.savedAt != nil }.sorted { $0.savedAt! > $1.savedAt! }
        guard sorted.count >= 2, let newDate = sorted[0].savedAt, let oldDate = sorted[1].savedAt else { return nil }
        let newer: ScanScoreSummary = sorted[0].payload.result.scores
        let older: ScanScoreSummary = sorted[1].payload.result.scores
        var fields: [(String, KeyPath<ScanScoreSummary, Double?>)] = [("Overall", \.overall), ("Eyes", \.eyes)]
        if isPremium { fields += [("Skin", \.skin), ("Jaw", \.jaw), ("Side profile", \.sideProfile)] }
        let rows: [Row] = fields.compactMap { field -> Row? in
            guard let a = older[keyPath: field.1], let b = newer[keyPath: field.1] else { return nil }
            return Row(label: field.0, older: a, newer: b)
        }
        guard !rows.isEmpty else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: oldDate), to: calendar.startOfDay(for: newDate)).day ?? 0
        return ScanSteadiness(daysApart: max(days, 0), rows: rows)
    }
}
