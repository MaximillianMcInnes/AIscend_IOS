//
//  HealthConnectView.swift
//  AIscend
//
//  Connect / manage Apple Health. Reached from Account → Apple Health, the
//  dashboard Health card and the `aiscend://health` widget deep link. Links on to
//  Connected apps (food and fitness apps that write to Apple Health).
//

import SwiftUI

struct HealthConnectView: View {
    @ObservedObject private var health = HealthDataManager.shared
    let onDismiss: () -> Void

    @State private var isConnecting = false
    @Environment(\.openURL) private var openURL

    private struct DataRow: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
        let tint: Color
    }

    private let rows: [DataRow] = [
        DataRow(id: "steps", symbol: "shoeprints.fill", title: "Steps", detail: "Daily steps vs your goal, on the dashboard and widgets", tint: AIscendTheme.Colors.success),
        DataRow(id: "sleep", symbol: "bed.double.fill", title: "Sleep", detail: "Last night and your 7-day average", tint: AIscendTheme.Colors.accentGlow),
        DataRow(id: "workouts", symbol: "figure.run", title: "Workouts & active energy", detail: "Training days raise your water target automatically", tint: AIscendTheme.Colors.error),
        DataRow(id: "weight", symbol: "scalemass.fill", title: "Weight", detail: "Keeps hydration targets and body tracking current", tint: AIscendTheme.Colors.accentCyan),
        DataRow(id: "water", symbol: "drop.fill", title: "Water (write)", detail: "Water you log in AIscend can sync back to Health", tint: AIscendTheme.Colors.accentCyan)
    ]

    var body: some View {
        ZStack {
            AIscendBackdrop()
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar
                    hero
                    if health.isConnected {
                        HealthTodayCard(onConnect: nil)
                        stepGoalCard
                    }
                    dataList
                    ConnectedAppsLinkButton()
                    actions
                    privacyNote
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await health.refresh()
        }
    }

    private var topBar: some View {
        HStack {
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .accessibilityLabel("Close")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 56, height: 56)
                Image(systemName: "heart.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(colors: [Color(hex: "FF5E7E"), Color(hex: "FF2D55")], startPoint: .top, endPoint: .bottom)
                    )
            }
            .shadow(color: Color(hex: "FF2D55").opacity(0.35), radius: 18)

            Text(health.isConnected ? "Apple Health connected" : "Connect Apple Health")
                .aiscendTextStyle(.screenTitle)
            Text("AIscend reads your steps, sleep, workouts and weight to personalise your routine, set smarter hydration targets and power your progress widgets.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private var dataList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    Image(systemName: row.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(row.tint)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(row.detail)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    Spacer(minLength: 0)
                    if health.isConnected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AIscendTheme.Colors.success)
                    }
                }
                .padding(.vertical, AIscendTheme.Spacing.small)
                if index < rows.count - 1 {
                    Divider().overlay(Color.white.opacity(0.08))
                }
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .aiscendPanel()
    }

    private var stepGoalCard: some View {
        let recommendation = health.stepGoalRecommendation
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(health.stepGoalIsCustom ? "Daily step goal" : "Daily step goal · Smart")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(health.stepGoal.formatted())
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                Spacer()
                Stepper("Daily step goal", value: $health.stepGoal, in: HealthDataManager.stepGoalRange, step: 500)
                    .labelsHidden()
            }

            Text(stepGoalDetail(recommendation))
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if health.stepGoalIsCustom, let recommendation, recommendation.goal != health.stepGoal {
                Button {
                    health.useSmartStepGoal()
                } label: {
                    Label("Use smart goal: \(recommendation.goal.formatted())", systemImage: "sparkles")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel()
    }

    private func stepGoalDetail(_ recommendation: StepGoalRecommendation?) -> String {
        guard let recommendation else {
            return "After a few days of steps, AIscend suggests a goal from your own data."
        }
        let typical = "Your typical day is \(recommendation.baseline.formatted()) steps."
        return health.stepGoalIsCustom
            ? typical
            : "\(typical) Your goal sits just above it and updates as you move more. Adjust it to set your own."
    }

    @ViewBuilder
    private var actions: some View {
        if health.connectionState == .unavailable {
            Text("Apple Health isn't available on this device.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textMuted)
        } else if health.isConnected {
            VStack(spacing: AIscendTheme.Spacing.small) {
                Button {
                    if let url = URL(string: "x-apple-health://") {
                        openURL(url)
                    }
                } label: {
                    AIscendButtonLabel(title: "Manage access in Health", leadingSymbol: "arrow.up.forward.app")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))

                Button {
                    health.disconnect()
                } label: {
                    AIscendButtonLabel(title: "Stop using Health data")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }
        } else {
            Button {
                isConnecting = true
                Task {
                    await health.connect()
                    isConnecting = false
                }
            } label: {
                AIscendButtonLabel(
                    title: isConnecting ? "Connecting…" : "Continue",
                    leadingSymbol: "heart.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isConnecting)
        }
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .padding(.top, 2)
            Text("Health data stays on your iPhone. It's never uploaded to AIscend's servers or used for ads. If something reads as zero, check the categories are switched on in Health → Sharing → Apps → AIscend.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
    }
}
