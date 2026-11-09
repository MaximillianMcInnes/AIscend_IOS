//
//  HealthWidgetViews.swift
//  AIscendShared
//
//  Premium widgets fed by Apple Health and the streak system: Steps & Streak,
//  the configurable single-metric Health Stat, the Daily Stack combo, and the
//  Consistency Grid heatmap.
//

import SwiftUI
import WidgetKit

enum WidgetHealthMetric: String, CaseIterable {
    case steps
    case sleep
    case activeEnergy
    case weight

    var title: String {
        switch self {
        case .steps: "Steps"
        case .sleep: "Sleep"
        case .activeEnergy: "Active energy"
        case .weight: "Weight"
        }
    }

    var symbol: String {
        switch self {
        case .steps: "shoeprints.fill"
        case .sleep: "bed.double.fill"
        case .activeEnergy: "flame.fill"
        case .weight: "scalemass.fill"
        }
    }

    var tint: Color {
        switch self {
        case .steps: WidgetPalette.success
        case .sleep: WidgetPalette.sleep
        case .activeEnergy: WidgetPalette.energy
        case .weight: WidgetPalette.glowEnd
        }
    }
}

private let stepColors = [WidgetPalette.successLight, WidgetPalette.success]

private func streakDays(_ snapshot: AIscendWidgetSnapshot) -> Int {
    max(snapshot.checkInStreakDays, snapshot.photoStreakDays)
}

/// Shown in Health widgets until Apple Health is connected in the app.
private struct HealthConnectPrompt: View {
    let compact: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.system(size: compact ? 13 : 15, weight: .bold))
                .foregroundStyle(WidgetPalette.energy)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text("Connect Apple Health")
                    .font(.system(size: compact ? 12 : 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textPrimary)
                if !compact {
                    Text("Steps, sleep and workouts show up here.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(WidgetPalette.textMuted)
                }
            }
            .lineLimit(2)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Steps & Streak

struct StepsStreakWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        content
            .premiumGated(snapshot, title: "Steps & Streak", source: "steps_streak")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                FlameBadge(count: streakDays(snapshot), iconSize: 26)
                Spacer(minLength: 0)
                Image(systemName: "figure.walk")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(WidgetPalette.textSecondary)
            }

            Rectangle()
                .fill(WidgetPalette.hairline)
                .frame(height: 1)
                .padding(.vertical, 7)

            WeekDots(days: snapshot.currentWeek?.days, dotSize: 20)

            Spacer(minLength: 6)

            if let health = snapshot.healthToday {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    WidgetSectionLabel(text: "Steps")
                    Text(WidgetFormat.steps(health.steps))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                        .contentTransition(.numericText())
                    Text("/\(WidgetFormat.steps(health.stepGoal))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(WidgetPalette.textMuted)
                    Spacer(minLength: 0)
                    Text("\(WidgetFormat.percent(health.stepProgress))%")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(WidgetPalette.textSecondary)
                }
                GlowBar(progress: health.stepProgress, height: 8, colors: stepColors)
                    .padding(.top, 5)
            } else if snapshot.health == nil {
                HealthConnectPrompt(compact: true)
            } else {
                HStack {
                    WidgetSectionLabel(text: "Steps")
                    Text("0")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                    Spacer(minLength: 0)
                }
                GlowBar(progress: 0, height: 8, colors: stepColors)
                    .padding(.top, 5)
            }
        }
        .widgetURL(snapshot.health == nil ? WidgetDeepLink.health : WidgetDeepLink.routine)
    }
}

// MARK: - Health Stat

struct HealthStatWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily
    let metric: WidgetHealthMetric

    var body: some View {
        content
            .premiumGated(snapshot, title: metric.title, source: "health_\(metric.rawValue)", compact: true)
    }

    @ViewBuilder
    private var content: some View {
        if snapshot.health == nil {
            if family == .accessoryRectangular {
                Label("Connect Apple Health", systemImage: "heart.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .widgetURL(WidgetDeepLink.health)
            } else {
                VStack(alignment: .leading) {
                    header
                    Spacer(minLength: 0)
                    HealthConnectPrompt(compact: false)
                }
                .widgetURL(WidgetDeepLink.health)
            }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 2) {
                Label(metric.title, systemImage: metric.symbol)
                    .font(.system(size: 12, weight: .semibold))
                Text(value)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .widgetURL(WidgetDeepLink.health)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                header
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text(detail)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                footer
                    .padding(.top, 4)
            }
            .widgetURL(WidgetDeepLink.health)
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: metric.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(metric.tint)
                .widgetAccentable()
            WidgetSectionLabel(text: metric.title)
            Spacer(minLength: 0)
        }
    }

    private var health: WidgetHealthSnapshot? {
        snapshot.healthToday
    }

    private var value: String {
        switch metric {
        case .steps:
            return WidgetFormat.steps(health?.steps ?? 0)
        case .sleep:
            return WidgetFormat.hours(health?.sleepSeconds)
        case .activeEnergy:
            return "\(health?.activeKcal ?? 0) kcal"
        case .weight:
            // Weight isn't a daily value, so fall back to the last stored reading.
            return WidgetFormat.weight(snapshot.health?.weightKg)
        }
    }

    private var detail: String {
        switch metric {
        case .steps:
            return "of \(WidgetFormat.steps(health?.stepGoal ?? snapshot.health?.stepGoal ?? 10_000)) goal"
        case .sleep:
            return "7-day avg \(WidgetFormat.hours(health?.sleepWeekAvgSeconds ?? snapshot.health?.sleepWeekAvgSeconds))"
        case .activeEnergy:
            let workouts = health?.workoutsThisWeek ?? 0
            return workouts == 1 ? "1 workout this week" : "\(workouts) workouts this week"
        case .weight:
            guard let delta = snapshot.health?.weightDelta30d else { return "Last 30 days" }
            let sign = delta > 0 ? "+" : (delta < 0 ? "−" : "±")
            return "\(sign)\(String(format: "%.1f", abs(delta))) kg · 30 days"
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch metric {
        case .steps:
            GlowBar(progress: health?.stepProgress ?? 0, height: 8, colors: stepColors)
        case .sleep:
            GlowBar(
                progress: min((health?.sleepSeconds ?? 0) / (8 * 3600), 1),
                height: 8,
                colors: [WidgetPalette.sleep.opacity(0.7), WidgetPalette.sleep]
            )
        case .activeEnergy:
            // 500 kcal is a common daily Move goal.
            GlowBar(
                progress: Double(health?.activeKcal ?? 0) / 500,
                height: 8,
                colors: [WidgetPalette.flameCore, WidgetPalette.energy]
            )
        case .weight:
            Sparkline(values: snapshot.health?.weightTrend ?? [], color: metric.tint)
                .frame(height: 18)
        }
    }
}

// MARK: - Daily Stack

struct DailyStackWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        content
            .premiumGated(snapshot, title: "Daily Stack", source: "daily_stack")
    }

    private var routineProgress: Double {
        if let plan = snapshot.todayPlan { return plan.progress }
        return snapshot.isRoutineDataFromToday ? snapshot.routineProgress : 0
    }

    private var waterProgress: Double {
        snapshot.isHydrationDataFromToday ? snapshot.hydrationProgress : 0
    }

    private var stepProgress: Double {
        snapshot.healthToday?.stepProgress ?? 0
    }

    @ViewBuilder
    private var content: some View {
        if family == .systemLarge {
            VStack(alignment: .leading, spacing: 12) {
                header
                rings(size: 78)
                divider
                statsRow
                divider
                scanRow
                Spacer(minLength: 0)
                WeekDots(days: snapshot.currentWeek?.days, dotSize: 22)
            }
            .widgetURL(WidgetDeepLink.routine)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                header
                rings(size: 66)
            }
            .widgetURL(WidgetDeepLink.routine)
        }
    }

    private var header: some View {
        HStack {
            WidgetSectionLabel(text: "Today")
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(WidgetPalette.textMuted)
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                FlameIcon(size: 12)
                Text("\(streakDays(snapshot))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textSecondary)
            }
        }
    }

    private func rings(size: CGFloat) -> some View {
        HStack(spacing: 0) {
            ringColumn(
                "Routine",
                progress: routineProgress,
                colors: [WidgetPalette.glowStart, WidgetPalette.glowEnd],
                size: size
            )
            ringColumn(
                "Water",
                progress: waterProgress,
                colors: [WidgetPalette.glowEnd, WidgetPalette.water],
                size: size
            )
            ringColumn(
                "Steps",
                progress: stepProgress,
                colors: stepColors,
                size: size
            )
        }
    }

    private func ringColumn(_ title: String, progress: Double, colors: [Color], size: CGFloat) -> some View {
        VStack(spacing: 5) {
            ZStack {
                GlowRing(progress: progress, lineWidth: size * 0.12, colors: colors)
                Text("\(WidgetFormat.percent(progress))%")
                    .font(.system(size: size * 0.24, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: size, height: size)
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(WidgetPalette.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle().fill(WidgetPalette.hairline).frame(height: 1)
    }

    private var statsRow: some View {
        let health = snapshot.healthToday
        return HStack(spacing: 0) {
            stat(symbol: "bed.double.fill", tint: WidgetPalette.sleep, title: "Sleep", value: WidgetFormat.hours(health?.sleepSeconds))
            stat(symbol: "flame.fill", tint: WidgetPalette.energy, title: "Active", value: "\(health?.activeKcal ?? 0) kcal")
            stat(symbol: "shoeprints.fill", tint: WidgetPalette.success, title: "Steps", value: WidgetFormat.steps(health?.steps ?? 0))
        }
    }

    private func stat(symbol: String, tint: Color, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(tint)
                    .widgetAccentable()
                WidgetSectionLabel(text: title)
            }
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(WidgetPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var scanRow: some View {
        if let scan = snapshot.scan {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    WidgetSectionLabel(text: "Scan progress")
                    Spacer(minLength: 0)
                    Text("\(WidgetFormat.percent(scan.percentOfPotential))% of potential")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textSecondary)
                }
                GlowBar(progress: scan.percentOfPotential, height: 14)
            }
        } else {
            HStack {
                WidgetSectionLabel(text: "Scan progress")
                Spacer(minLength: 0)
                Text("Take your first scan")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.textMuted)
            }
        }
    }
}

// MARK: - Consistency Grid

struct ConsistencyGridWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        content
            .premiumGated(snapshot, title: "Consistency Grid", source: "consistency_grid")
    }

    private let weeks = 20

    private var activeDays: Int {
        (snapshot.consistency ?? []).suffix(weeks * 7).filter { $0 }.count
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                ZStack {
                    Circle()
                        .fill(WidgetPalette.glowGradient)
                        .frame(width: 26, height: 26)
                        .widgetAccentable()
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.black)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Consistency")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                    Text("LAST \(weeks) WEEKS · \(activeDays) DAYS")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(WidgetPalette.textMuted)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(spacing: 2) {
                        Text("\(streakDays(snapshot))")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(WidgetPalette.textPrimary)
                        FlameIcon(size: 12)
                    }
                    Text("DAYS")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(WidgetPalette.textMuted)
                }
            }
            HeatGrid(cells: snapshot.consistency ?? [], weeks: weeks)
        }
        .widgetURL(WidgetDeepLink.routine)
    }
}
