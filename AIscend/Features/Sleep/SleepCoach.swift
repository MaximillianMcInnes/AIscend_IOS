//
//  SleepCoach.swift
//  AIscend
//
//  The logic behind Cendi's sleep coach: progress from the user's own logs,
//  observations that only appear when there's enough data to support them,
//  Cendi's lines for the sleep screen, the cited general guidance, and the
//  opt-in wind-down and bedtime notifications.
//
//  Two kinds of statement are kept apart on purpose:
//  - observations come only from the user's logs ("you averaged 6h 40m in bed");
//  - general guidance comes from the sources below and is always linked.
//  Logged times are time in bed, not measured sleep. Missing nights are gaps,
//  never counted as bad nights.
//

import Foundation
import UserNotifications

// MARK: - Sources

/// A reputable source behind a piece of general guidance. Each `supports` line is
/// what the page actually says, checked on 2026-11-03.
struct SleepAdviceSource: Identifiable, Hashable {
    let id: String
    let publisher: String
    let title: String
    let url: URL
    let supports: [String]

    static let nhsSleepTips = SleepAdviceSource(
        id: "nhs-sleep-tips",
        publisher: "NHS Every Mind Matters",
        title: "How to fall asleep faster and sleep better",
        url: URL(string: "https://www.nhs.uk/every-mind-matters/mental-wellbeing-tips/how-to-fall-asleep-faster-and-sleep-better/")!,
        supports: [
            "Keep a regular routine: bed and up at similar times each day, including days off.",
            "A calm bedtime routine (reading, breathing exercises, calm music) helps you prepare for sleep.",
            "Try not to use phones, tablets or computers for an hour before bed.",
            "A quiet, dark and cool bedroom may help.",
            "Writing down worries or a to-do list for tomorrow can help clear your mind."
        ]
    )

    static let nhsInsomnia = SleepAdviceSource(
        id: "nhs-insomnia",
        publisher: "NHS",
        title: "Insomnia",
        url: URL(string: "https://www.nhs.uk/conditions/insomnia/")!,
        supports: [
            "Keep a fixed wake-up time.",
            "Avoid tea and coffee for at least 6 hours before bed.",
            "See a GP if changing sleep habits hasn't helped, you've had trouble sleeping for months, or it's making daily life hard to cope with."
        ]
    )

    static let cdcAboutSleep = SleepAdviceSource(
        id: "cdc-about-sleep",
        publisher: "CDC",
        title: "About Sleep",
        url: URL(string: "https://www.cdc.gov/sleep/about/index.html")!,
        supports: [
            "Teens (13–17) need 8–10 hours a day; adults (18–60) need 7 or more.",
            "Go to bed and get up at the same time every day.",
            "Turn off electronic devices at least 30 minutes before bedtime.",
            "Avoid caffeine in the afternoon or evening."
        ]
    )

    static let all = [nhsSleepTips, nhsInsomnia, cdcAboutSleep]

    static func with(ids: [String]) -> [SleepAdviceSource] {
        all.filter { ids.contains($0.id) }
    }
}

/// One manageable step for tonight's wind-down, with the source it comes from.
struct SleepWindDownAction: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let sourceIDs: [String]

    static let all = [
        SleepWindDownAction(id: "screens", title: "Screens away", detail: "Phone on charge out of reach. The NHS suggests an hour before bed; even 30 minutes counts.", symbol: "iphone.slash", sourceIDs: ["nhs-sleep-tips", "cdc-about-sleep"]),
        SleepWindDownAction(id: "room", title: "Dark, quiet, cool room", detail: "Lights low, curtains closed, window or fan if it's warm.", symbol: "moon.haze.fill", sourceIDs: ["nhs-sleep-tips"]),
        SleepWindDownAction(id: "calm", title: "Something calm", detail: "Read, stretch or a few slow breaths.", symbol: "book.closed.fill", sourceIDs: ["nhs-sleep-tips"]),
        SleepWindDownAction(id: "list", title: "Tomorrow's list", detail: "Write down what's on your mind so it can wait till morning.", symbol: "list.bullet.clipboard.fill", sourceIDs: ["nhs-sleep-tips"])
    ]
}

/// Daytime and general guidance shown in "Why this advice?", separate from anything personal.
struct SleepGeneralTip: Identifiable, Hashable {
    let id: String
    let text: String
    let sourceIDs: [String]

    static let all = [
        SleepGeneralTip(id: "hours", text: "Most adults need 7 or more hours of sleep; teens 13–17 need 8–10.", sourceIDs: ["cdc-about-sleep"]),
        SleepGeneralTip(id: "regular", text: "Going to bed and getting up at similar times every day, days off included, is one of the most repeated tips.", sourceIDs: ["nhs-sleep-tips", "cdc-about-sleep"]),
        SleepGeneralTip(id: "caffeine", text: "Tea and coffee can keep you up: the NHS suggests none for at least 6 hours before bed.", sourceIDs: ["nhs-insomnia", "cdc-about-sleep"]),
        SleepGeneralTip(id: "gp", text: "If changing habits hasn't helped, poor sleep has gone on for months, or it's making daily life hard, see a GP.", sourceIDs: ["nhs-insomnia"])
    ]
}

// MARK: - Progress

struct SleepProgress: Equatable {
    /// Logged nights in the window, newest first.
    let nights: [SleepLogEntry]
    let windowDays: Int
    let averageInBedMinutes: Int?
    /// Latest minus earliest wake time across the window.
    let wakeRangeMinutes: Int?
    let bedRangeMinutes: Int?
    let averageQuality: Double?
    let ratedCount: Int

    var loggedCount: Int { nights.count }
}

struct SleepCoachInsight: Identifiable, Equatable {
    enum Kind: String {
        case duration
        case consistency
        case bedtime
        case freeDayShift
        case qualityAndTime
        case roughStretch
    }

    let kind: Kind
    let title: String
    /// What the logs show. Facts only.
    let observation: String
    /// A possible explanation, worded as one. Nil when there's nothing honest to add.
    let possibleReason: String?
    /// One small, practical step.
    let suggestion: String?
    let sourceIDs: [String]

    var id: String { kind.rawValue }
}

enum SleepCoach {
    static let windowDays = 14
    /// Fewer nights than this and Cendi says nothing about averages.
    static let minimumForAverages = 3
    /// Spread and schedule patterns need a few more.
    static let minimumForPatterns = 5
    static let minimumRatedForQuality = 6

    static func progress(entries: [SleepLogEntry], now: Date = .now, calendar: Calendar = .current) -> SleepProgress {
        let cutoff = calendar.date(byAdding: .day, value: -windowDays, to: calendar.startOfDay(for: now)) ?? now
        let nights = entries.filter { $0.wakeTime > cutoff && $0.wakeTime <= now.addingTimeInterval(300) }
            .sorted { $0.wakeTime > $1.wakeTime }
        let rated = nights.compactMap(\.quality)
        func range(_ values: [Int]) -> Int? {
            guard values.count >= 2, let low = values.min(), let high = values.max() else { return nil }
            return high - low
        }
        return SleepProgress(
            nights: nights,
            windowDays: windowDays,
            averageInBedMinutes: nights.isEmpty ? nil : nights.map(\.timeInBedMinutes).reduce(0, +) / nights.count,
            wakeRangeMinutes: range(nights.map(\.wakeMinutesOfDay)),
            bedRangeMinutes: range(nights.map(\.bedMinutesRelativeToWakeDay)),
            averageQuality: rated.isEmpty ? nil : Double(rated.reduce(0, +)) / Double(rated.count),
            ratedCount: rated.count
        )
    }

    /// Why there are no observations yet, or nil when there's enough to say something.
    static func dataNeed(for progress: SleepProgress) -> String? {
        switch progress.loggedCount {
        case 0:
            "No nights logged in the last two weeks. Log a morning and I’ll start keeping track."
        case 1..<minimumForAverages:
            "\(progress.loggedCount) of \(minimumForAverages) nights logged. I’ll start describing your nights after \(minimumForAverages), and look at your rhythm after \(minimumForPatterns)."
        default:
            nil
        }
    }

    static func insights(
        progress: SleepProgress,
        goalMinutes: Int,
        preferences: SleepCoachPreferences?
    ) -> [SleepCoachInsight] {
        guard progress.loggedCount >= minimumForAverages, let average = progress.averageInBedMinutes else { return [] }
        var insights: [SleepCoachInsight] = []
        let count = progress.loggedCount
        let nightsPhrase = "your last \(count) nights"

        // Duration, always phrased as time in bed.
        let gap = goalMinutes - average
        if gap > 30 {
            insights.append(SleepCoachInsight(
                kind: .duration,
                title: "Time in bed",
                observation: "Across \(nightsPhrase) you averaged \(duration(average)) in bed, about \(duration(gap)) under your \(duration(goalMinutes)) goal.",
                possibleReason: nil,
                suggestion: "Try moving bedtime 15 minutes earlier for a few nights rather than all at once, and keep the wake time steady.",
                sourceIDs: ["cdc-about-sleep", "nhs-sleep-tips"]
            ))
        } else if gap >= -30 {
            insights.append(SleepCoachInsight(
                kind: .duration,
                title: "Time in bed",
                observation: "Across \(nightsPhrase) you averaged \(duration(average)) in bed, close to your \(duration(goalMinutes)) goal.",
                possibleReason: nil,
                suggestion: "Keep the same wake time and let this settle in.",
                sourceIDs: ["nhs-sleep-tips"]
            ))
        } else {
            insights.append(SleepCoachInsight(
                kind: .duration,
                title: "Time in bed",
                observation: "Across \(nightsPhrase) you averaged \(duration(average)) in bed, more than your \(duration(goalMinutes)) goal.",
                possibleReason: "Time in bed isn’t the same as time asleep, so this doesn’t say how much you actually slept.",
                suggestion: nil,
                sourceIDs: []
            ))
        }

        // Wake-time consistency.
        if count >= minimumForPatterns, let spread = progress.wakeRangeMinutes {
            let hasPlannedFreeDays = preferences?.freeDayWakeMinutes != nil
            if spread > 90 {
                insights.append(SleepCoachInsight(
                    kind: .consistency,
                    title: "Wake-up rhythm",
                    observation: "Your wake time varied by \(duration(spread)) across these nights.",
                    possibleReason: hasPlannedFreeDays ? "Some of that is the different free-day wake time you planned." : nil,
                    suggestion: "Pick one wake time you can keep most days, days off included, and let bedtime follow it.",
                    sourceIDs: ["nhs-sleep-tips", "nhs-insomnia", "cdc-about-sleep"]
                ))
            } else if spread <= 60 {
                insights.append(SleepCoachInsight(
                    kind: .consistency,
                    title: "Wake-up rhythm",
                    observation: "Your wake time stayed within \(duration(max(spread, 1))) across these nights. That’s a steady rhythm.",
                    possibleReason: nil,
                    suggestion: nil,
                    sourceIDs: ["nhs-sleep-tips"]
                ))
            }
        }

        // Bedtime consistency: typical bedtime and how far nights usually sit from it.
        if let bedtime = bedtimeConsistency(progress.nights) {
            let steady = bedtime.typicalDeviationMinutes <= 45
            insights.append(SleepCoachInsight(
                kind: .bedtime,
                title: "Bedtime rhythm",
                observation: "Across \(nightsPhrase) you usually got into bed around \(clock(SleepCoachPreferences.normalized(bedtime.typicalBedMinutes))), typically within \(duration(max(bedtime.typicalDeviationMinutes, 1))) of that.",
                possibleReason: nil,
                suggestion: steady ? nil : "Try getting into bed at a similar time most nights, days off included.",
                sourceIDs: steady ? [] : ["nhs-sleep-tips", "cdc-about-sleep"]
            ))
        }

        // Free days vs work days, only with enough of each.
        if let preferences {
            let free = progress.nights.filter { preferences.freeWeekdays.contains($0.wakeWeekday) }
            let work = progress.nights.filter { !preferences.freeWeekdays.contains($0.wakeWeekday) }
            if free.count >= 2, work.count >= 2 {
                let freeWake = free.map(\.wakeMinutesOfDay).reduce(0, +) / free.count
                let workWake = work.map(\.wakeMinutesOfDay).reduce(0, +) / work.count
                let shift = freeWake - workWake
                if shift >= 90 {
                    insights.append(SleepCoachInsight(
                        kind: .freeDayShift,
                        title: "Days off",
                        observation: "On free days you woke about \(duration(shift)) later than on work or school days (\(free.count) free, \(work.count) other nights).",
                        possibleReason: "A big shift on days off might make the next early morning feel harder. Your logs can’t show that on their own.",
                        suggestion: "Try waking a little closer to your usual time on days off.",
                        sourceIDs: ["nhs-sleep-tips"]
                    ))
                }
            }
        }

        // How rated nights line up with time in bed.
        let rated = progress.nights.filter { $0.quality != nil }
        if rated.count >= minimumRatedForQuality {
            let threshold = goalMinutes - 30
            let longer = rated.filter { $0.timeInBedMinutes >= threshold }.compactMap(\.quality)
            let shorter = rated.filter { $0.timeInBedMinutes < threshold }.compactMap(\.quality)
            if longer.count >= 2, shorter.count >= 2 {
                let longAverage = Double(longer.reduce(0, +)) / Double(longer.count)
                let shortAverage = Double(shorter.reduce(0, +)) / Double(shorter.count)
                if longAverage - shortAverage >= 1 {
                    insights.append(SleepCoachInsight(
                        kind: .qualityAndTime,
                        title: "How nights felt",
                        observation: "Nights with at least \(duration(threshold)) in bed you rated \(oneDecimal(longAverage)) out of 5 on average, versus \(oneDecimal(shortAverage)) on shorter nights.",
                        possibleReason: "More time in bed might be part of it, but stress, caffeine or noise could matter too. A couple of weeks of logs can’t show cause.",
                        suggestion: "Protect the longer nights you already manage: same wake time, earlier wind-down.",
                        sourceIDs: ["nhs-sleep-tips"]
                    ))
                }
            }
        }

        // A run of rough nights gets the honest "talk to someone" line, never a diagnosis.
        let ratings = progress.nights.compactMap(\.quality)
        if ratings.count >= minimumForPatterns {
            let rough = ratings.filter { $0 <= 2 }.count
            if Double(rough) / Double(ratings.count) >= 0.6 {
                insights.append(SleepCoachInsight(
                    kind: .roughStretch,
                    title: "A rough stretch",
                    observation: "You rated \(rough) of your last \(ratings.count) rated nights as rough or poor.",
                    possibleReason: nil,
                    suggestion: "If sleep has been hard for months or it’s affecting daily life, the NHS recommends seeing a GP. That’s a normal thing to do.",
                    sourceIDs: ["nhs-insomnia"]
                ))
            }
        }

        return insights
    }

    /// One manageable step, never more. It comes from a supported observation when
    /// there is one, otherwise from what's missing (a schedule, this morning's log).
    struct NextStep: Equatable {
        enum Action: Equatable { case setSchedule, logNight, none }
        let text: String
        let action: Action
        let sourceIDs: [String]
    }

    static func nextStep(
        progress: SleepProgress,
        goalMinutes: Int,
        preferences: SleepCoachPreferences?,
        loggedToday: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> NextStep {
        guard preferences != nil else {
            return NextStep(text: "Tell me your usual wake time and I’ll suggest a bedtime that fits it.", action: .setSchedule, sourceIDs: [])
        }
        let hour = calendar.component(.hour, from: now)
        if !loggedToday, (4..<14).contains(hour) {
            return NextStep(text: "Log last night. It takes ten seconds and helps me spot your rhythm.", action: .logNight, sourceIDs: [])
        }
        let insights = insights(progress: progress, goalMinutes: goalMinutes, preferences: preferences)
        let priority: [SleepCoachInsight.Kind] = [.roughStretch, .consistency, .bedtime, .duration, .freeDayShift, .qualityAndTime]
        for kind in priority {
            if let insight = insights.first(where: { $0.kind == kind }), let suggestion = insight.suggestion {
                return NextStep(text: suggestion, action: .none, sourceIDs: insight.sourceIDs)
            }
        }
        if progress.loggedCount < minimumForAverages {
            let left = minimumForAverages - progress.loggedCount
            return NextStep(text: "Log \(CendiDialogue.count(left, "more morning").lowercased()) and I can start describing your nights.", action: .logNight, sourceIDs: [])
        }
        return NextStep(text: "Keep tomorrow’s wake time the same as today’s.", action: .none, sourceIDs: ["nhs-sleep-tips"])
    }

    // MARK: Bedtime consistency

    struct BedtimeConsistency: Equatable {
        /// Median bedtime, minutes from the wake day's midnight (23:00 is -60).
        let typicalBedMinutes: Int
        /// Mean distance of each night's bedtime from the median, in minutes.
        let typicalDeviationMinutes: Int
        let nights: Int
    }

    /// Nil under `minimumForPatterns` nights. Median and mean distance from it, so one
    /// late night moves the read-out a little instead of doubling a range.
    static func bedtimeConsistency(_ nights: [SleepLogEntry]) -> BedtimeConsistency? {
        guard nights.count >= minimumForPatterns else { return nil }
        let beds = nights.map(\.bedMinutesRelativeToWakeDay).sorted()
        let middle = beds.count / 2
        let median = beds.count.isMultiple(of: 2) ? (beds[middle - 1] + beds[middle]) / 2 : beds[middle]
        let deviation = Double(beds.map { abs($0 - median) }.reduce(0, +)) / Double(beds.count)
        return BedtimeConsistency(typicalBedMinutes: median, typicalDeviationMinutes: Int(deviation.rounded()), nights: beds.count)
    }

    // MARK: Apple Health

    /// One morning on the coach's chart: reported time in bed and Health's measured
    /// sleep side by side, never mixed. Either can be missing.
    struct ChartNight: Identifiable, Equatable {
        let id: String
        let date: Date
        let inBedMinutes: Int?
        let measuredMinutes: Int?
        let quality: Int?
    }

    /// The last `days` mornings, oldest first, joining logs and Health nights by wake day.
    static func chartNights(
        entries: [SleepLogEntry],
        health: [HealthSleepNight],
        days: Int = windowDays,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [ChartNight] {
        let today = calendar.startOfDay(for: now)
        var measured: [String: Int] = [:]
        for night in health where night.asleepSeconds >= 60 {
            measured[PlanDay.key(for: night.wakeDay, calendar: calendar)] = Int(night.asleepSeconds / 60)
        }
        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = PlanDay.key(for: day, calendar: calendar)
            let entry = entries.first { $0.wakeDayKey == key }
            return ChartNight(id: key, date: day, inBedMinutes: entry?.timeInBedMinutes, measuredMinutes: measured[key], quality: entry?.quality)
        }
    }

    /// The night's main block of in-bed or asleep samples (gaps under an hour joined), so
    /// a nap doesn't move the wake time. Nil unless it lasts 2–16 hours.
    static func mainBlock(of night: HealthSleepNight) -> DateInterval? {
        var blocks: [DateInterval] = []
        for interval in night.inBedOrAsleep.sorted(by: { $0.start < $1.start }) {
            if let last = blocks.last, interval.start.timeIntervalSince(last.end) < 3600 {
                blocks[blocks.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else {
                blocks.append(interval)
            }
        }
        guard let main = blocks.max(by: { $0.duration < $1.duration }),
              (2 * 3600...16 * 3600).contains(main.duration)
        else { return nil }
        return main
    }

    /// Bed and wake times to prefill this morning's log from Health's main block.
    /// Nil unless Health has a block of 2–16 hours ending today.
    static func healthPrefill(
        from nights: [HealthSleepNight],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> DateInterval? {
        guard let night = nights.first(where: { calendar.isDate($0.wakeDay, inSameDayAs: now) }),
              let main = mainBlock(of: night),
              main.end <= now.addingTimeInterval(300),
              calendar.isDate(main.end, inSameDayAs: now)
        else { return nil }
        return main
    }

    // MARK: Formatting

    /// "7h 45m", "45m", "8h".
    static func duration(_ minutes: Int) -> String {
        let value = abs(minutes)
        let hours = value / 60
        let rest = value % 60
        if hours == 0 { return "\(rest)m" }
        return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }

    /// "23:00" or "11:00 PM", following the user's locale.
    static func clock(_ minutesOfDay: Int, locale: Locale = .current) -> String {
        var components = DateComponents()
        components.hour = minutesOfDay / 60
        components.minute = minutesOfDay % 60
        let date = Calendar.current.date(from: components) ?? .now
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
    }

    private static func oneDecimal(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    static let qualityLabels = ["Rough", "Poor", "OK", "Good", "Great"]

    static func qualityLabel(_ quality: Int?) -> String? {
        guard let quality, (1...5).contains(quality) else { return nil }
        return qualityLabels[quality - 1]
    }
}

// MARK: - Cendi's lines

enum SleepCoachDialogue {
    struct Context {
        var now: Date = .now
        var hasSchedule: Bool
        var loggedLastNight: SleepLogEntry?
        var loggedCount: Int
        /// Tonight's suggested bedtime and wind-down start, minutes after midnight.
        var bedMinutes: Int?
        var windDownMinutes: Int?
        var windDownDone: Int
        var windDownTotal: Int
    }

    /// The one line beside Cendi on the sleep screen, and the face that goes with it.
    static func line(_ context: Context, calendar: Calendar = .current) -> CendiLine {
        let hour = calendar.component(.hour, from: context.now)
        let minuteOfDay = hour * 60 + calendar.component(.minute, from: context.now)
        let isMorning = (4..<12).contains(hour)

        if isMorning {
            if let night = context.loggedLastNight {
                if night.isImported {
                    return CendiLine(text: "\(night.sourceName ?? "Apple Health") synced last night for you. How did it feel?", mood: .happy)
                }
                if let quality = night.quality, quality >= 4 {
                    return CendiLine(text: "Good night logged. Same wake time tomorrow keeps it going.", mood: .proud)
                }
                if let quality = night.quality, quality <= 2 {
                    return CendiLine(text: "Thanks for logging. One rough night doesn’t decide the week.", mood: .happy)
                }
                return CendiLine(text: "Logged. That’s \(CendiDialogue.count(context.loggedCount, "night").lowercased()) I can learn from.", mood: .proud)
            }
            return CendiLine(text: "Morning! How did last night go? Logging takes ten seconds.", mood: .happy)
        }

        guard context.hasSchedule, let bed = context.bedMinutes, let windDown = context.windDownMinutes else {
            return CendiLine(text: "Tell me when you usually wake up and I’ll suggest a bedtime that fits.", mood: .curious)
        }

        // Everything is measured around the clock, so bedtimes after midnight work too.
        let sinceWindDown = SleepCoachPreferences.normalized(minuteOfDay - windDown)
        let windDownLength = SleepCoachPreferences.normalized(bed - windDown)
        let untilWindDown = SleepCoachPreferences.normalized(windDown - minuteOfDay)
        let sinceBed = SleepCoachPreferences.normalized(minuteOfDay - bed)
        if sinceBed < 240 {
            return CendiLine(text: "Bedtime was \(SleepCoach.clock(bed)). Whenever you’re ready. I’ll be here in the morning.", mood: .sleepy)
        }
        if sinceWindDown < windDownLength {
            if context.windDownTotal > 0, context.windDownDone == context.windDownTotal {
                return CendiLine(text: "Wind-down done. Lights out around \(SleepCoach.clock(bed)).", mood: .sleepy)
            }
            if context.windDownDone > 0 {
                return CendiLine(text: "Nice. \(CendiDialogue.count(context.windDownTotal - context.windDownDone, "thing")) left if you want them.", mood: .sleepy)
            }
            return CendiLine(text: "Wind-down time. Pick one thing from the list, that’s enough.", mood: .sleepy)
        }
        if untilWindDown <= 90 {
            return CendiLine(text: "Wind-down starts at \(SleepCoach.clock(windDown)), bed around \(SleepCoach.clock(bed)).", mood: .happy)
        }
        if context.loggedCount > 0, context.loggedCount < SleepCoach.minimumForAverages {
            let left = SleepCoach.minimumForAverages - context.loggedCount
            return CendiLine(text: "\(CendiDialogue.count(left, "more morning")) logged and I can start describing your nights.", mood: .curious)
        }
        return CendiLine(text: "Tonight’s plan: wind down at \(SleepCoach.clock(windDown)), bed around \(SleepCoach.clock(bed)).", mood: .happy)
    }
}

// MARK: - Reminders

/// The sleep coach's notifications. Each one is off until the user turns it on,
/// scheduled with local calendar triggers at times the user set (or that follow
/// from their schedule), and checked against what iOS has pending before the
/// screen says it's set.
enum SleepReminderScheduler {
    enum Kind: String, CaseIterable {
        case windDown
        case bedtime
        /// "How did last night go?" with Log now / Skip, one per upcoming morning.
        case morningLog
        /// Sunday evening pointer to the week's nights.
        case weeklyRecap
    }

    struct Plan: Equatable {
        let identifier: String
        let kind: Kind
        /// Calendar weekday (1 = Sunday) it fires on, or nil for every day.
        let weekday: Int?
        let minutesOfDay: Int
        /// Set for one-off reminders (morning prompts); nil means it repeats.
        var fireDate: Date?
    }

    enum Status: Equatable {
        case off
        case scheduled(count: Int, next: Date?)
        /// iOS permission was denied or is off for AIscend.
        case blockedInSettings
        /// The in-app "All notifications" switch is off.
        case offInApp
        /// iOS has nothing pending even though we asked.
        case notConfirmed
    }

    static let deepLink = "aiscend://sleep"
    private static let prefix = "aiscend.sleepcoach."
    static let morningCategoryID = "aiscend.sleepcoach.morning"
    static let logNowActionID = "aiscend.sleepcoach.logNow"
    static let skipActionID = "aiscend.sleepcoach.skip"
    /// Minutes after the wake time that the morning prompt arrives.
    static let morningPromptDelay = 30
    static let weeklyRecapMinutes = 18 * 60

    /// Log now opens the app on the sleep screen; Skip just clears the notification.
    static var morningCategory: UNNotificationCategory {
        UNNotificationCategory(
            identifier: morningCategoryID,
            actions: [
                UNNotificationAction(identifier: logNowActionID, title: "Log now", options: [.foreground]),
                UNNotificationAction(identifier: skipActionID, title: "Skip", options: [])
            ],
            intentIdentifiers: [],
            options: []
        )
    }

    static var allIdentifiers: [String] {
        Kind.allCases.flatMap { kind in
            ["\(prefix)\(kind.rawValue).daily"] + (1...7).map { "\(prefix)\(kind.rawValue).\($0)" }
        }
    }

    static func morningIdentifier(weekday: Int) -> String { "\(prefix)\(Kind.morningLog.rawValue).\(weekday)" }

    /// Wind-down and bedtime: one daily trigger when every evening matches, otherwise one
    /// per weekday. Morning prompts: one-offs for the next 7 mornings that aren't logged
    /// yet, refreshed whenever the app re-applies. Weekly recap: Sundays at 18:00.
    static func plans(
        preferences: SleepCoachPreferences,
        goalMinutes: Int,
        loggedMornings: Set<String> = [],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Plan] {
        var plans: [Plan] = []
        for kind in [Kind.windDown, .bedtime] {
            let enabled = kind == .windDown ? preferences.windDownReminderEnabled : preferences.bedtimeReminderEnabled
            guard enabled else { continue }
            let times = (1...7).map { weekday in
                kind == .windDown
                    ? preferences.windDownMinutes(eveningOf: weekday, goalMinutes: goalMinutes)
                    : preferences.bedMinutes(eveningOf: weekday, goalMinutes: goalMinutes)
            }
            if Set(times).count == 1 {
                plans.append(Plan(identifier: "\(prefix)\(kind.rawValue).daily", kind: kind, weekday: nil, minutesOfDay: times[0]))
            } else {
                for (index, minutes) in times.enumerated() {
                    let weekday = index + 1
                    // A bedtime after midnight belongs to the next calendar day.
                    let fireWeekday = minutes < 12 * 60 ? weekday % 7 + 1 : weekday
                    plans.append(Plan(identifier: "\(prefix)\(kind.rawValue).\(weekday)", kind: kind, weekday: fireWeekday, minutesOfDay: minutes))
                }
            }
        }
        if preferences.morningLogReminderEnabled {
            let today = calendar.startOfDay(for: now)
            for offset in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
                let weekday = calendar.component(.weekday, from: day)
                let minutes = min(preferences.wakeMinutes(onWeekday: weekday) + morningPromptDelay, 23 * 60 + 59)
                guard !loggedMornings.contains(PlanDay.key(for: day, calendar: calendar)),
                      let fire = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
                      fire > now
                else { continue }
                plans.append(Plan(identifier: morningIdentifier(weekday: weekday), kind: .morningLog, weekday: weekday, minutesOfDay: minutes, fireDate: fire))
            }
        }
        if preferences.weeklyRecapEnabled {
            plans.append(Plan(identifier: "\(prefix)\(Kind.weeklyRecap.rawValue).1", kind: .weeklyRecap, weekday: 1, minutesOfDay: weeklyRecapMinutes))
        }
        return plans
    }

    /// Replaces any pending sleep reminders with `preferences`, then reports what iOS confirms.
    @MainActor
    static func apply(
        preferences: SleepCoachPreferences?,
        goalMinutes: Int,
        appNotificationsEnabled: Bool,
        loggedMornings: Set<String> = []
    ) async -> Status {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: allIdentifiers)
        guard let preferences, preferences.anyReminderEnabled else { return .off }
        guard appNotificationsEnabled else { return .offInApp }

        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return .blockedInSettings
        }

        let plans = plans(preferences: preferences, goalMinutes: goalMinutes, loggedMornings: loggedMornings)
        for plan in plans {
            try? await center.add(request(for: plan, preferences: preferences))
        }
        return await currentStatus(expecting: plans.count)
    }

    @MainActor
    static func currentStatus(expecting expected: Int) async -> Status {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(prefix) }
        guard !pending.isEmpty else { return expected == 0 ? .off : .notConfirmed }
        let next = pending
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
            .min()
        return .scheduled(count: pending.count, next: next)
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: allIdentifiers)
    }

    /// Once a morning is logged its prompt isn't needed. Only today's id is touched: a past
    /// morning's weekday id already points at next week.
    static func clearMorningPrompt(forWakeDay wakeDay: Date, now: Date = .now, calendar: Calendar = .current) {
        guard calendar.isDate(wakeDay, inSameDayAs: now) else { return }
        let id = morningIdentifier(weekday: calendar.component(.weekday, from: wakeDay))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    private static func request(for plan: Plan, preferences: SleepCoachPreferences) -> UNNotificationRequest {
        var components = DateComponents()
        if let fireDate = plan.fireDate {
            components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        } else {
            components.hour = plan.minutesOfDay / 60
            components.minute = plan.minutesOfDay % 60
            components.weekday = plan.weekday
        }

        let content = UNMutableNotificationContent()
        switch plan.kind {
        case .windDown:
            let bed = SleepCoachPreferences.normalized(plan.minutesOfDay + preferences.windDownMinutes)
            content.title = "Wind-down time"
            content.body = "Bed around \(SleepCoach.clock(bed)). Screens away and pick one calm thing. Cendi’s list is in the app."
        case .bedtime:
            content.title = "Bedtime"
            content.body = "This is the bedtime you planned. Sleep well, and log the night in the morning."
        case .morningLog:
            content.title = "Morning check-in"
            content.body = "How did last night go? Logging takes ten seconds, or skip today."
            content.categoryIdentifier = morningCategoryID
        case .weeklyRecap:
            content.title = "Your sleep week"
            content.body = "See the nights you logged this week and how steady your timing was."
        }
        content.sound = .default
        content.userInfo = ["deep_link": deepLink]
        return UNNotificationRequest(
            identifier: plan.identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: plan.fireDate == nil)
        )
    }
}
