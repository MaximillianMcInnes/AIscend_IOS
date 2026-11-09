//
//  CoreWidgetViews.swift
//  AIscendShared
//
//  The free widgets: routine completion, water & electrolytes, and the streak.
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Routine

struct RoutineProgressWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    // Prefer the unified Today plan (what the Routine tab and Cendi widgets count);
    // fall back to the lifestyle routine counts written by older builds.
    private var progress: Double {
        if let plan = snapshot.todayPlan { return plan.progress }
        return snapshot.isRoutineDataFromToday ? snapshot.routineProgress : 0
    }

    private var completedCount: Int {
        if let plan = snapshot.todayPlan { return plan.doneCount }
        return snapshot.isRoutineDataFromToday ? snapshot.routineCompletedCount : 0
    }

    private var totalCount: Int {
        if let plan = snapshot.todayPlan { return plan.totalCount }
        return snapshot.isRoutineDataFromToday ? snapshot.routineTotalCount : 0
    }

    private var percentText: String {
        "\(WidgetFormat.percent(progress))%"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "checklist")
            } currentValueLabel: {
                Text(percentText)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetURL(WidgetDeepLink.routine)
        case .systemMedium:
            HStack(spacing: 18) {
                ZStack {
                    GlowRing(progress: progress, lineWidth: 11)
                    Text(percentText)
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: 6) {
                    WidgetSectionLabel(text: "Today's routine")
                    Text("\(completedCount) of \(totalCount)")
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                    Text("tasks done")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(WidgetPalette.textSecondary)
                    if snapshot.routineStreakDays > 0 {
                        HStack(spacing: 5) {
                            FlameIcon(size: 13)
                            Text("\(snapshot.routineStreakDays)-day streak")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(WidgetPalette.textSecondary)
                        }
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .widgetURL(WidgetDeepLink.routine)
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    WidgetSectionLabel(text: "Routine")
                    Spacer(minLength: 0)
                    Text("\(completedCount)/\(totalCount)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textMuted)
                }
                ZStack {
                    GlowRing(progress: progress, lineWidth: 10)
                    Text(percentText)
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .widgetURL(WidgetDeepLink.routine)
        }
    }
}

// MARK: - Hydration

struct HydrationWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    private static let waterColors = [WidgetPalette.glowEnd, WidgetPalette.water]

    private var totalMl: Int {
        snapshot.isHydrationDataFromToday ? snapshot.hydrationTotalMl : 0
    }

    private var targetMl: Int {
        snapshot.hydrationTargetMl > 0 ? snapshot.hydrationTargetMl : 2800
    }

    private var progress: Double {
        min(max(Double(totalMl) / Double(targetMl), 0), 1)
    }

    private var electrolytesMg: Int {
        guard snapshot.electrolyteDateKey == AIscendWidgetDateKey.today() else { return 0 }
        return snapshot.electrolyteSodiumMg + snapshot.electrolytePotassiumMg + snapshot.electrolyteMagnesiumMg
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                Label("\(WidgetFormat.steps(totalMl)) ml", systemImage: "drop.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Gauge(value: progress) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                Text("of \(WidgetFormat.steps(targetMl)) ml · \(electrolytesMg) mg electrolytes")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .widgetURL(WidgetDeepLink.water)
        case .systemMedium:
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    WidgetSectionLabel(text: "Hydration")
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(WidgetFormat.steps(totalMl))
                            .font(.system(size: 32, weight: .semibold, design: .rounded))
                            .foregroundStyle(WidgetPalette.textPrimary)
                            .contentTransition(.numericText())
                        Text("/\(WidgetFormat.steps(targetMl)) ml")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(WidgetPalette.textMuted)
                    }
                    GlowBar(progress: progress, height: 12, colors: Self.waterColors)
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(WidgetPalette.flameCore)
                        Text("\(electrolytesMg) mg electrolytes")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(WidgetPalette.textSecondary)
                        Spacer(minLength: 0)
                        Text("\(WidgetFormat.percent(progress))%")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WidgetPalette.textMuted)
                    }
                }
                VStack(spacing: 8) {
                    Button(intent: LogWaterIntent(amountMl: 250)) {
                        actionLabel("+250", symbol: "drop.fill", tint: WidgetPalette.water)
                    }
                    .buttonStyle(.plain)
                    Button(intent: LogElectrolytesIntent()) {
                        actionLabel("Salts", symbol: "bolt.fill", tint: WidgetPalette.flameCore)
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 78)
            }
            .widgetURL(WidgetDeepLink.water)
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    WidgetSectionLabel(text: "Water")
                    Spacer(minLength: 0)
                    Image(systemName: "drop.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WidgetPalette.water)
                        .widgetAccentable()
                }
                Text(WidgetFormat.steps(totalMl))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .contentTransition(.numericText())
                Text("of \(WidgetFormat.steps(targetMl)) ml")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(WidgetPalette.textMuted)
                GlowBar(progress: progress, height: 9, colors: Self.waterColors)
                Spacer(minLength: 0)
                Button(intent: LogWaterIntent(amountMl: 250)) {
                    actionLabel("+250 ml", symbol: "plus", tint: WidgetPalette.water)
                }
                .buttonStyle(.plain)
            }
            .widgetURL(WidgetDeepLink.water)
        }
    }

    private func actionLabel(_ title: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Capsule().fill(tint.opacity(0.14)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.3), lineWidth: 1))
        .widgetAccentable()
    }
}

// MARK: - Streak

struct StreakCheckInWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    private var streak: Int {
        max(snapshot.checkInStreakDays, snapshot.photoStreakDays)
    }

    private var needsPhoto: Bool {
        !snapshot.hasPhotoToday
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: needsPhoto ? "camera.fill" : "flame.fill")
                        .font(.system(size: 14))
                    Text("\(streak)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                }
            }
        case .accessoryRectangular:
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(streak)-day streak")
                        .font(.system(size: 13, weight: .semibold))
                    Text(needsPhoto ? "Take today's photo" : "Today locked in")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    FlameIcon(size: 34)
                    Spacer(minLength: 0)
                    if needsPhoto {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(WidgetPalette.flameCore)
                            .padding(6)
                            .background(Circle().fill(WidgetPalette.flame.opacity(0.16)))
                    }
                }
                Spacer(minLength: 0)
                WidgetSectionLabel(text: "Streak")
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(streak)")
                        .font(.system(size: 38, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                        .contentTransition(.numericText())
                    Text("DAYS")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textSecondary)
                }
                Text(needsPhoto ? "Take today's photo" : "Today locked in")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(needsPhoto ? WidgetPalette.flameCore : WidgetPalette.textMuted)
                    .lineLimit(1)
            }
        }
    }
}
