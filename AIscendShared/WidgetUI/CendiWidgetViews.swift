//
//  CendiWidgetViews.swift
//  AIscendShared
//
//  Cendi widgets. Free: one card (next step, water, bedtime or daily completion)
//  with Cendi dressed for it. Premium: "Cendi's Day", all four in one summary.
//  Cendi is drawn still (`animated: false`); WidgetKit can't animate him.
//

import AppIntents
import SwiftUI
import WidgetKit

enum CendiWidgetMode: String, CaseIterable, Codable, Sendable {
    case nextStep
    case water
    case bedtime
    case daily

    var title: String {
        switch self {
        case .nextStep: "Next step"
        case .water: "Water"
        case .bedtime: "Bedtime"
        case .daily: "Today"
        }
    }
}

extension WidgetDeepLink {
    static let sleep = URL(string: "aiscend://sleep")!
    /// Opens Routine and starts the guided flow at the next open step.
    static let nextStep = URL(string: "aiscend://routine/next")!

    static func skinCare(evening: Bool) -> URL {
        URL(string: "aiscend://routine/skincare/\(evening ? "pm" : "am")")!
    }
}

/// Everything one Cendi card shows, decided from the snapshot alone so the widget,
/// the in-app gallery and tests all agree.
struct CendiWidgetContent: Equatable {
    var mode: CendiWidgetMode
    var eyebrow: String
    var headline: String
    var detail: String
    var progress: Double?
    var mood: AIscendMascot.Mood
    var outfit: AIscendMascot.Outfit
    var url: URL
    /// The data is from an earlier day; the card asks to open the app instead of guessing.
    var isStale = false
    /// Shows the one-tap "+ glass" button (water only, never behind a paywall).
    var offersWaterLog = false

    static func make(
        mode: CendiWidgetMode,
        snapshot: AIscendWidgetSnapshot,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> CendiWidgetContent {
        let hidden = snapshot.hidesPersonalDetails == true
        let hour = calendar.component(.hour, from: now)
        let lateEvening = hour >= 21 || hour < 4

        switch mode {
        case .nextStep:
            guard let plan = snapshot.todayPlan else {
                return stalePlan(mode: mode)
            }
            if plan.totalCount == 0 {
                return CendiWidgetContent(
                    mode: mode, eyebrow: "Next step", headline: "No plan yet",
                    detail: "Tap to set up today with Cendi.", mood: .curious, outfit: .none,
                    url: WidgetDeepLink.routine
                )
            }
            guard let next = plan.nextTitle else {
                return CendiWidgetContent(
                    mode: mode, eyebrow: "Next step", headline: plan.isComplete ? "All done today" : "Nothing left today",
                    detail: "\(plan.doneCount) of \(plan.totalCount) done.", progress: plan.progress,
                    mood: .proud, outfit: lateEvening ? .sleep : .none, url: WidgetDeepLink.routine
                )
            }
            let stepOutfit = plan.nextOutfit.flatMap(AIscendMascot.Outfit.init(rawValue:)) ?? .none
            let remaining = plan.totalCount - plan.doneCount
            return CendiWidgetContent(
                mode: mode,
                eyebrow: "Next step",
                headline: hidden ? "Your next step" : next,
                detail: remaining == 1 ? "Last one today." : "\(remaining) left today.",
                progress: plan.progress,
                mood: .happy,
                outfit: stepOutfit == .none && lateEvening ? .sleep : stepOutfit,
                url: plan.nextKind == "skin_care"
                    ? WidgetDeepLink.skinCare(evening: plan.nextIsEvening == true)
                    : WidgetDeepLink.nextStep
            )

        case .water:
            // Folded with not-yet-drained widget taps; resets to zero on a new day.
            let today = snapshot.hydrationDateKey == AIscendWidgetDateKey.value(for: now, calendar: calendar)
            let total = today ? snapshot.hydrationTotalMl : 0
            let target = snapshot.hydrationTargetMl > 0 ? snapshot.hydrationTargetMl : 2800
            let progress = min(max(Double(total) / Double(target), 0), 1)
            let reached = total >= target
            return CendiWidgetContent(
                mode: mode,
                eyebrow: "Water",
                headline: reached ? "Goal reached 💧" : "\(WidgetFormat.liters(total)) of \(WidgetFormat.liters(target))",
                detail: reached ? "\(WidgetFormat.liters(total)) today." : (total == 0 ? "Nothing logged yet today." : "\(WidgetFormat.percent(progress))% of today’s goal."),
                progress: progress,
                mood: reached ? .proud : .happy,
                outfit: .none,
                url: WidgetDeepLink.water,
                offersWaterLog: !reached
            )

        case .bedtime:
            guard let upcoming = snapshot.bedtime?.upcoming(after: now, calendar: calendar) else {
                return CendiWidgetContent(
                    mode: mode, eyebrow: "Bedtime", headline: "Set your bedtime",
                    detail: "Plan your evening with Cendi in Sleep.", mood: .curious, outfit: .sleep,
                    url: WidgetDeepLink.sleep
                )
            }
            let winding = now >= upcoming.windDown
            let bed = upcoming.bed.formatted(date: .omitted, time: .shortened)
            let windDown = upcoming.windDown.formatted(date: .omitted, time: .shortened)
            return CendiWidgetContent(
                mode: mode,
                eyebrow: winding ? "Wind-down" : "Tonight",
                headline: winding ? "Wind-down time" : (hidden ? "Evening plan" : "Bed \(bed)"),
                detail: hidden ? "Tap for tonight’s plan." : (winding ? "Bed around \(bed)." : "Wind-down from \(windDown)."),
                mood: winding ? .sleepy : .happy,
                outfit: .sleep,
                url: WidgetDeepLink.sleep
            )

        case .daily:
            guard let plan = snapshot.todayPlan else {
                return stalePlan(mode: mode)
            }
            if plan.totalCount == 0 {
                return CendiWidgetContent(
                    mode: mode, eyebrow: "Today", headline: "No plan yet",
                    detail: "Tap to set up today.", progress: 0, mood: .curious, outfit: .none,
                    url: WidgetDeepLink.routine
                )
            }
            return CendiWidgetContent(
                mode: mode,
                eyebrow: "Today",
                headline: plan.isComplete ? "Day complete" : "\(plan.doneCount) of \(plan.totalCount) done",
                detail: plan.isComplete ? "Every step ticked off." : (plan.doneCount == 0 ? "Start with the easiest one." : "\(WidgetFormat.percent(plan.progress))% of today."),
                progress: plan.progress,
                mood: plan.isComplete ? .celebrating : (plan.doneCount > 0 ? .proud : .happy),
                outfit: lateEvening && !plan.isComplete ? .sleep : .none,
                url: WidgetDeepLink.routine
            )
        }
    }

    /// The stored plan is from another day (the app hasn't loaded today's yet).
    private static func stalePlan(mode: CendiWidgetMode) -> CendiWidgetContent {
        CendiWidgetContent(
            mode: mode,
            eyebrow: mode == .daily ? "Today" : "Next step",
            headline: "Open today’s plan",
            detail: "Cendi updates this when you open Routine.",
            mood: .curious,
            outfit: .none,
            url: WidgetDeepLink.routine,
            isStale: true
        )
    }
}

extension WidgetFormat {
    static func liters(_ ml: Int) -> String {
        String(format: "%.1f L", Double(ml) / 1000)
    }
}

// MARK: - Free card

struct CendiWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let content: CendiWidgetContent
    let family: WidgetFamily

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                if let progress = content.progress {
                    Gauge(value: progress) {
                        Image(systemName: symbol)
                    } currentValueLabel: {
                        Text("\(WidgetFormat.percent(progress))%")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                } else {
                    ZStack {
                        AccessoryWidgetBackground()
                        Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                    }
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label(content.eyebrow, systemImage: symbol)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                    Text(content.headline)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .privacySensitive()
                    if let progress = content.progress {
                        Gauge(value: progress) { EmptyView() }
                            .gaugeStyle(.accessoryLinearCapacity)
                    } else {
                        Text(content.detail).font(.caption2).lineLimit(1).privacySensitive()
                    }
                }
            case .systemMedium:
                HStack(spacing: 14) {
                    cendi(size: 92)
                    VStack(alignment: .leading, spacing: 6) {
                        WidgetSectionLabel(text: content.eyebrow)
                        headline(size: 20, lines: 2)
                        detail
                        if let progress = content.progress {
                            GlowBar(progress: progress, height: 9)
                        }
                        if content.offersWaterLog {
                            waterButton
                        }
                    }
                    Spacer(minLength: 0)
                }
            default:
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top) {
                        cendi(size: 46)
                        Spacer(minLength: 0)
                        WidgetSectionLabel(text: content.eyebrow)
                    }
                    Spacer(minLength: 0)
                    headline(size: 16, lines: 2)
                    if content.offersWaterLog {
                        waterButton
                    } else if let progress = content.progress {
                        GlowBar(progress: progress, height: 7)
                    } else {
                        detail
                    }
                }
            }
        }
        .widgetURL(content.url)
    }

    private var symbol: String {
        switch content.mode {
        case .nextStep: "checklist"
        case .water: "drop.fill"
        case .bedtime: "moon.zzz.fill"
        case .daily: "circle.dotted.circle"
        }
    }

    private func cendi(size: CGFloat) -> some View {
        AIscendMascot(mood: content.mood, size: size, showsHalo: renderingMode == .fullColor, animated: false, outfit: content.outfit)
    }

    private func headline(size: CGFloat, lines: Int) -> some View {
        Text(content.headline)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(WidgetPalette.textPrimary)
            .lineLimit(lines)
            .minimumScaleFactor(0.75)
            .privacySensitive()
    }

    private var detail: some View {
        Text(content.detail)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(WidgetPalette.textSecondary)
            .lineLimit(2)
            .privacySensitive()
    }

    private var waterButton: some View {
        Button(intent: LogWaterIntent(amountMl: 250)) {
            Label("+250 ml", systemImage: "plus")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(WidgetPalette.water)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(Capsule().fill(WidgetPalette.water.opacity(0.14)))
                .widgetAccentable()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Premium summary

/// Premium: all four cards in one glance. Each row deep-links to its own activity.
struct CendiDayWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily
    var now: Date = .now

    private var cards: [CendiWidgetContent] {
        [.nextStep, .daily, .water, .bedtime].map { CendiWidgetContent.make(mode: $0, snapshot: snapshot, now: now) }
    }

    /// Cendi's look follows the most relevant card: wind-down at night, a party when the day's done.
    private var lead: CendiWidgetContent {
        let all = cards
        if let bedtime = all.first(where: { $0.mode == .bedtime }), bedtime.mood == .sleepy { return bedtime }
        if let daily = all.first(where: { $0.mode == .daily }), daily.mood == .celebrating { return daily }
        return all[0]
    }

    var body: some View {
        let rows = family == .systemLarge ? cards : Array(cards.prefix(3))
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                AIscendMascot(mood: lead.mood, size: family == .systemLarge ? 84 : 64, showsHalo: renderingMode == .fullColor, animated: false, outfit: lead.outfit)
                Text("Cendi’s day")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textMuted)
            }
            VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 6) {
                ForEach(rows, id: \.mode) { row in
                    Link(destination: row.url) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                WidgetSectionLabel(text: row.eyebrow)
                                Spacer(minLength: 0)
                                if let progress = row.progress {
                                    Text("\(WidgetFormat.percent(progress))%")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(WidgetPalette.textMuted)
                                }
                            }
                            Text(row.headline)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(WidgetPalette.textPrimary)
                                .lineLimit(1)
                                .privacySensitive()
                            if family == .systemLarge {
                                Text(row.detail)
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(WidgetPalette.textSecondary)
                                    .lineLimit(1)
                                    .privacySensitive()
                                if let progress = row.progress {
                                    GlowBar(progress: progress, height: 6)
                                }
                            }
                        }
                    }
                }
                if family == .systemLarge, let water = cards.first(where: { $0.mode == .water }), water.offersWaterLog {
                    Button(intent: LogWaterIntent(amountMl: 250)) {
                        Label("Log a glass", systemImage: "drop.fill")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(WidgetPalette.water)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .widgetURL(snapshot.hasPremium ? WidgetDeepLink.routine : nil)
        .premiumGated(snapshot, title: "Cendi’s Day", source: "cendi_day")
    }
}
