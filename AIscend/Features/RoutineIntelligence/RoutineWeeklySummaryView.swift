//
//  RoutineWeeklySummaryView.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct RoutineWeeklySummaryView: View {
    let snapshot: RoutineAnalyticsSnapshot
    var onDismiss: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private var summary: RoutineWeeklySummary {
        snapshot.weeklySummary
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                DashboardAmbientLayer()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        hero

                        if snapshot.hasEnoughData {
                            metricGrid
                            WeeklyComparisonCard(
                                currentRate: summary.completionRate,
                                previousRate: summary.previousWeekCompletionRate
                            )
                            RoutineConsistencyGraph(days: snapshot.daySummaries)
                            RoutineCompletionHeatmap(days: snapshot.daySummaries)
                            insightCards
                            HabitCategoryBreakdownView(stats: snapshot.categoryStats)
                        } else {
                            emptyState
                        }
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.large)
                    .padding(.bottom, AIscendTheme.Spacing.xxLarge)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onDismiss()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.78))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private var hero: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "Weekly analytics", symbol: "chart.xyaxis.line", style: .accent)

                        Text("Routine summary")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(snapshot.insightText)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    RoutineProgressRing(
                        progress: summary.completionRate,
                        valueText: "\(Int((summary.completionRate * 100).rounded()))%",
                        label: "week",
                        size: 116,
                        lineWidth: 12
                    )
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        AnalyticsHeroChip(title: "Streak", value: "\(summary.currentStreak)d", symbol: "flame.fill")
                        AnalyticsHeroChip(title: "Full days", value: "\(summary.fullRoutineCompletionDays)", symbol: "checkmark.seal.fill")
                        AnalyticsHeroChip(title: "Missed", value: "\(summary.missedHabitCount)", symbol: "clock.badge.exclamationmark")
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        AnalyticsHeroChip(title: "Streak", value: "\(summary.currentStreak)d", symbol: "flame.fill")
                        AnalyticsHeroChip(title: "Full days", value: "\(summary.fullRoutineCompletionDays)", symbol: "checkmark.seal.fill")
                        AnalyticsHeroChip(title: "Missed", value: "\(summary.missedHabitCount)", symbol: "clock.badge.exclamationmark")
                    }
                }
            }
        }
    }

    private var metricGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
            RoutineAnalyticsCard(
                title: "Weekly rate",
                value: "\(Int((summary.completionRate * 100).rounded()))%",
                detail: "Completion across expected routine items.",
                symbol: "target",
                accent: .sky
            )

            RoutineAnalyticsCard(
                title: "Completed items",
                value: "\(summary.totalCompletedRoutineItems)",
                detail: "Routine items finished this week.",
                symbol: "checkmark.circle.fill",
                accent: .mint
            )

            RoutineAnalyticsCard(
                title: "Best habit",
                value: summary.bestHabit?.title ?? "Open",
                detail: "Highest completion lane with available data.",
                symbol: summary.bestHabit?.symbol ?? "sparkles",
                accent: .dawn
            )

            RoutineAnalyticsCard(
                title: "Weakest area",
                value: summary.weakestArea?.title ?? "Open",
                detail: "Lowest completion lane with enough signal.",
                symbol: summary.weakestArea?.symbol ?? "scope",
                accent: .sky
            )
        }
    }

    private var insightCards: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            if let best = summary.bestHabit {
                HabitInsightCard(
                    title: "\(best.title) is your strongest habit",
                    detail: "This is the lane with the cleanest follow-through this week.",
                    category: best,
                    accent: .mint
                )
            }

            if let weakest = summary.weakestArea {
                HabitInsightCard(
                    title: "\(weakest.title) may need less friction",
                    detail: "Try an earlier time, a smaller version, or a gentler reminder before changing the whole routine.",
                    category: weakest,
                    accent: .sky
                )
            }

            if let improved = summary.mostImprovedHabit {
                HabitInsightCard(
                    title: "\(improved.title) is improving",
                    detail: "This category moved up compared with last week. Keep the same setup for a few more days.",
                    category: improved,
                    accent: .dawn
                )
            }
        }
    }

    private var emptyState: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "sparkles.rectangle.stack", accent: .sky, size: 52)

                Text("Your weekly analytics will appear after a few completed routines.")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("Complete your first mission and AIscend will start showing completion rate, best habit, weakest area, and week-over-week movement.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }
        }
    }
}

private struct AnalyticsHeroChip: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(value)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

#Preview {
    RoutineWeeklySummaryView(snapshot: .empty)
}
