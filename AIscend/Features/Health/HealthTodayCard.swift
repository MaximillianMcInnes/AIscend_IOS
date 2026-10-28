//
//  HealthTodayCard.swift
//  AIscend
//
//  Compact Apple Health summary for the routine dashboard: steps vs goal,
//  last night's sleep, active energy and weight. Shows a connect prompt
//  until Health is connected.
//

import SwiftUI

struct HealthTodayCard: View {
    @ObservedObject private var health = HealthDataManager.shared
    /// Nil hides the connect prompt (e.g. inside the connect sheet itself).
    let onConnect: (() -> Void)?

    var body: some View {
        if health.isConnected {
            connectedCard
        } else if let onConnect, health.isAvailable {
            connectPrompt(onConnect)
        }
    }

    private var connectedCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Label("Apple Health", systemImage: "heart.fill")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Spacer()
                if let lastRefreshed = health.lastRefreshed {
                    Text("Updated \(lastRefreshed.formatted(.relative(presentation: .named)))")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(health.steps.formatted())
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .contentTransition(.numericText())
                    Text("/ \(health.stepGoal.formatted()) steps")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    Spacer()
                    Text("\(Int((health.stepProgress * 100).rounded()))%")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                GlowBar(
                    progress: health.stepProgress,
                    height: 10,
                    colors: [WidgetPalette.successLight, WidgetPalette.success]
                )
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                tile(
                    symbol: "bed.double.fill",
                    tint: WidgetPalette.sleep,
                    title: "Sleep",
                    value: WidgetFormat.hours(health.sleepLastNight),
                    detail: health.sleepWeekAverage.map { "avg \(WidgetFormat.hours($0))" }
                )
                tile(
                    symbol: "flame.fill",
                    tint: WidgetPalette.energy,
                    title: "Active",
                    value: "\(Int(health.activeEnergyToday.rounded())) kcal",
                    detail: health.workoutsThisWeek.isEmpty ? nil : "\(health.workoutsThisWeek.count) workouts"
                )
                tile(
                    symbol: "scalemass.fill",
                    tint: WidgetPalette.glowEnd,
                    title: "Weight",
                    value: WidgetFormat.weight(health.latestWeightKg),
                    detail: health.weightDelta30d.map { delta in
                        "\(delta > 0 ? "+" : (delta < 0 ? "−" : "±"))\(String(format: "%.1f", abs(delta))) · 30d"
                    }
                )
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel()
    }

    private func tile(symbol: String, tint: Color, title: String, value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(tint)
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail ?? " ")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
    }

    private func connectPrompt(_ onConnect: @escaping () -> Void) -> some View {
        Button(action: onConnect) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 40, height: 40)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color(hex: "FF2D55"))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect Apple Health")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Bring in steps, sleep and workouts to sharpen your plan.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel()
        }
        .buttonStyle(PressableScaleButtonStyle())
    }
}
