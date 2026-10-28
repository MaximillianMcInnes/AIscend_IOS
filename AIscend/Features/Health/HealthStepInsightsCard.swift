//
//  HealthStepInsightsCard.swift
//  AIscend
//
//  Steps section on the routine Insights tab: the last 7 days against the
//  (smart) goal, goal hits, typical day and a one-line insight, plus the
//  MyFitnessPal link guide. Shows a connect prompt until Health is connected.
//

import SwiftUI

struct HealthStepInsightsCard: View {
    @ObservedObject private var health = HealthDataManager.shared
    @State private var showingHealthConnect = false

    var body: some View {
        if health.isAvailable {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                RoutineHomeSectionTitle(title: "Steps", detail: sectionDetail)
                if health.isConnected {
                    connectedContent
                } else {
                    connectPrompt
                }
                MyFitnessPalLinkButton()
            }
            .task {
                await health.refresh()
            }
            .sheet(isPresented: $showingHealthConnect) {
                HealthConnectView(onDismiss: { showingHealthConnect = false })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var sectionDetail: String? {
        guard health.isConnected else { return nil }
        return health.stepGoalIsCustom ? "Your goal" : "Smart goal"
    }

    @ViewBuilder
    private var connectedContent: some View {
        if let insight = health.stepInsight {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(health.stepGoal.formatted())
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                    Text("steps a day")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Spacer()
                }

                StepWeekBars(days: insight.lastSevenDays, goal: health.stepGoal)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    metric("Goal hit", "\(insight.goalHitsLast7)/7")
                    metric("7-day avg", insight.averageLast7.map(Self.compact) ?? "–")
                    metric("Best (4 wk)", insight.bestDay.map { Self.compact($0.steps) } ?? "–")
                }

                Text(insight.headline)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if health.stepGoalIsCustom,
                   let recommendation = health.stepGoalRecommendation,
                   recommendation.goal != health.stepGoal {
                    Button {
                        health.useSmartStepGoal()
                    } label: {
                        Label("Switch to smart goal: \(recommendation.goal.formatted())", systemImage: "sparkles")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .buttonStyle(.plain)
                }
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        } else {
            Text("No steps from Apple Health yet. Carry your iPhone or wear your Watch for a few days and AIscend will set a goal from your own data.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        }
    }

    private var connectPrompt: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Connect Apple Health and AIscend sets a daily step goal from your own walking, then tracks how often you hit it.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showingHealthConnect = true
            } label: {
                AIscendButtonLabel(title: "Connect Apple Health", leadingSymbol: "heart.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// 8,420 → "8.4k"; under 1,000 stays exact.
    private static func compact(_ steps: Int) -> String {
        steps < 1_000 ? "\(steps)" : String(format: "%.1fk", Double(steps) / 1_000)
    }
}

/// Seven daily bars with a dashed goal line; today is the last bar.
private struct StepWeekBars: View {
    let days: [HealthStepDay]
    let goal: Int

    private let chartHeight: CGFloat = 84

    var body: some View {
        let scale = Double(max(days.map(\.steps).max() ?? 0, goal, 1)) * 1.08
        let goalY = chartHeight * (1 - CGFloat(Double(goal) / scale))

        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(days) { day in
                        let isToday = Calendar.current.isDateInToday(day.date)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(barColor(day, isToday: isToday))
                            .frame(height: max(4, chartHeight * CGFloat(Double(day.steps) / scale)))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: chartHeight, alignment: .bottom)

                Rectangle()
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(AIscendTheme.Colors.textMuted.opacity(0.7))
                    .frame(height: 1)
                    .offset(y: goalY)
            }
            .frame(height: chartHeight)

            HStack(spacing: 8) {
                ForEach(days) { day in
                    Text(Calendar.current.isDateInToday(day.date) ? "Today" : day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func barColor(_ day: HealthStepDay, isToday: Bool) -> Color {
        let base = day.steps >= goal ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow
        return isToday ? base : base.opacity(0.55)
    }

    private var accessibilitySummary: String {
        let parts = days.map { day in
            "\(day.date.formatted(.dateTime.weekday(.wide))) \(day.steps.formatted()) steps"
        }
        return "Last 7 days against a goal of \(goal.formatted()) steps. " + parts.joined(separator: ", ")
    }
}
