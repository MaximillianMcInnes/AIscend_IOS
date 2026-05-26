//
//  RoutineAnalyticsComponents.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct RoutineAnalyticsCard: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

                Spacer(minLength: 0)

                Text(value)
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.22), lineWidth: 1)
        )
    }
}

struct WeeklyComparisonCard: View {
    let currentRate: Double
    let previousRate: Double

    private var delta: Double {
        currentRate - previousRate
    }

    private var deltaPercent: Int {
        Int((delta * 100).rounded())
    }

    private var title: String {
        if deltaPercent > 0 {
            return "Up \(deltaPercent)% vs last week"
        }

        if deltaPercent < 0 {
            return "\(abs(deltaPercent))% below last week"
        }

        return "Matched last week"
    }

    private var detail: String {
        if deltaPercent > 0 {
            return "Your routine consistency is trending in the right direction."
        }

        if deltaPercent < 0 {
            return "A lighter mission may help protect the next few days."
        }

        return "Stable rhythm. Keep the next mission simple and repeatable."
    }

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(
                        symbol: deltaPercent >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill",
                        accent: deltaPercent >= 0 ? .mint : .dawn,
                        size: 44
                    )

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text(title)
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text(detail)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    ComparisonBar(title: "This week", progress: currentRate, accent: .sky)
                    ComparisonBar(title: "Last week", progress: previousRate, accent: .mint)
                }
            }
        }
    }
}

struct HabitInsightCard: View {
    let title: String
    let detail: String
    let category: RoutineHabitCategory?
    let accent: RoutineAccent

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: category?.symbol ?? "sparkles", accent: accent, size: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                if let category {
                    RoutineCategoryPill(category: category)
                }

                Text(title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.22), lineWidth: 1)
        )
    }
}

struct RoutineConsistencyGraph: View {
    let days: [RoutineDaySummary]

    private var normalizedDays: [RoutineDaySummary] {
        Array(days.prefix(7))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Consistency",
                title: "Daily completion curve",
                subtitle: "Completion percentage across the current week."
            )

            HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.small) {
                ForEach(normalizedDays) { day in
                    VStack(spacing: AIscendTheme.Spacing.xSmall) {
                        GeometryReader { proxy in
                            let height = max(proxy.size.height * day.completionRate, 8)

                            VStack {
                                Spacer(minLength: 0)

                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(barGradient(for: day.completionRate))
                                    .frame(height: height)
                                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(day.completionRate > 0.7 ? 0.22 : 0.08), radius: 10, x: 0, y: 4)
                            }
                        }
                        .frame(height: 120)

                        Text(shortWeekday(for: day.date))
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .animation(AIscendTheme.Motion.reveal, value: normalizedDays)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private func barGradient(for progress: Double) -> LinearGradient {
        LinearGradient(
            colors: progress >= 0.85
                ? [AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentGlow]
                : [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentCyan],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func shortWeekday(for date: Date) -> String {
        let symbol = Calendar.current.shortWeekdaySymbols[Calendar.current.component(.weekday, from: date) - 1]
        return String(symbol.prefix(3))
    }
}

struct RoutineCompletionHeatmap: View {
    let days: [RoutineDaySummary]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Heatmap",
                title: "Mission density",
                subtitle: "Darker cells mean more of the daily routine was completed."
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(days.prefix(7))) { day in
                    VStack(spacing: AIscendTheme.Spacing.xSmall) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(heatColor(for: day.completionRate))
                            .frame(height: 46)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                            )
                            .overlay {
                                Text("\(Int((day.completionRate * 100).rounded()))")
                                    .font(.system(size: 12, weight: .black, design: .rounded))
                                    .foregroundStyle(day.completionRate > 0.52 ? .white : AIscendTheme.Colors.textMuted)
                                    .monospacedDigit()
                            }

                        Text(shortWeekday(for: day.date))
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private func heatColor(for progress: Double) -> AnyShapeStyle {
        if progress >= 0.85 {
            return AnyShapeStyle(RoutineAccent.mint.gradient)
        }

        if progress >= 0.50 {
            return AnyShapeStyle(RoutineAccent.sky.gradient.opacity(0.82))
        }

        if progress > 0 {
            return AnyShapeStyle(AIscendTheme.Colors.accentPrimary.opacity(0.32))
        }

        return AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.48))
    }

    private func shortWeekday(for date: Date) -> String {
        String(Calendar.current.shortWeekdaySymbols[Calendar.current.component(.weekday, from: date) - 1].prefix(1))
    }
}

struct HabitCategoryBreakdownView: View {
    let stats: [HabitCategoryStats]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Breakdown",
                title: "Habit categories",
                subtitle: "Completion rate by routine lane."
            )

            if stats.isEmpty {
                Text("Complete your first mission to unlock category analytics.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.58))
                    )
            } else {
                ForEach(stats) { stat in
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            RoutineCategoryPill(category: stat.category)

                            Spacer(minLength: 0)

                            Text("\(Int((stat.completionRate * 100).rounded()))%")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()
                        }

                        XPProgressBar(progress: max(stat.completionRate, 0.04), height: 8)

                        Text("\(stat.completed)/\(max(stat.expected, 1)) completed this week")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.56))
                    )
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }
}

private struct ComparisonBar: View {
    let title: String
    let progress: Double
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Spacer(minLength: 0)

                Text("\(Int((progress * 100).rounded()))%")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.55))

                    Capsule(style: .continuous)
                        .fill(accent.gradient)
                        .frame(width: max(proxy.size.width * min(max(progress, 0), 1), 8))
                }
            }
            .frame(height: 9)
        }
        .frame(maxWidth: .infinity)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.48))
        )
    }
}
