//
//  HydrationActivityViews.swift
//  AIscend
//
//  "Activity & sweat": like exercise calories in MyFitnessPal, today's movement raises
//  the water and electrolyte targets. Apple Health active energy feeds it automatically
//  and workouts can be logged by hand.
//

import SwiftUI

struct HydrationActivityCard: View {
    @ObservedObject var store: HydrationTrackingStore

    @State private var showingLogSheet = false

    private var breakdown: HydrationTargetBreakdown {
        store.targetBreakdown()
    }

    private var electrolyteTargets: ElectrolyteTargets {
        store.todayHydrationSummary.electrolyteTargets
    }

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text("Activity & sweat")
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("Moving more raises today's water and electrolyte targets.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "figure.run")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(AIscendTheme.Colors.accentAmber.opacity(0.14)))
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    HydrationActivityStat(
                        value: "+\(HydrationTrackingEngine.formatWater(breakdown.activityMl))",
                        label: "water",
                        tint: AIscendTheme.Colors.accentCyan
                    )
                    HydrationActivityStat(
                        value: "+\(max(0, electrolyteTargets.sodiumMg - baselineTargets.sodiumMg))mg",
                        label: "sodium",
                        tint: AIscendTheme.Colors.accentAmber
                    )
                    HydrationActivityStat(
                        value: "+\(max(0, electrolyteTargets.potassiumMg - baselineTargets.potassiumMg))mg",
                        label: "potassium",
                        tint: AIscendTheme.Colors.accentMint
                    )
                }

                healthRow

                ForEach(store.exerciseLogs()) { log in
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: log.kind.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(log.kind.title)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                            Text("\(log.minutes) min · \(log.loggedAt.formatted(date: .omitted, time: .shortened))")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        }

                        Spacer(minLength: 0)

                        Button {
                            withAnimation(AIscendTheme.Motion.soft) {
                                store.deleteExercise(log)
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(log.kind.title)")
                    }
                }

                Button {
                    showingLogSheet = true
                } label: {
                    AIscendButtonLabel(title: "Log exercise", leadingSymbol: "plus")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("hydration-log-exercise")
            }
        }
        .accessibilityIdentifier("hydration-activity-card")
        .sheet(isPresented: $showingLogSheet) {
            HydrationExerciseLogSheet(store: store)
        }
    }

    /// Today's targets with no activity, to show what activity added.
    private var baselineTargets: ElectrolyteTargets {
        var profile = store.goalProfile
        profile.healthActiveKcalByDay = nil
        profile.exerciseLogsByDay = nil
        profile.workoutDayKeys = []
        return profile.electrolyteTargets(forDayKey: HydrationDayKey.value(for: .now))
    }

    @ViewBuilder
    private var healthRow: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "heart.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color.pink)

            if let kcal = store.healthActiveKcal() {
                Text("Apple Health: \(kcal) active kcal today")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            } else {
                Text("Connect Apple Health to count your workouts and steps automatically.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct HydrationActivityStat: View {
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(label)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(tint.opacity(0.1))
        )
    }
}

struct HydrationExerciseLogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HydrationTrackingStore

    @State private var kind: HydrationExerciseKind = .weights
    @State private var minutes = 45

    private var dayKey: String {
        HydrationDayKey.value(for: .now)
    }

    /// Exactly what logging this would add, computed from a copy of the goal profile.
    private var preview: (waterMl: Int, sodiumMg: Int) {
        let current = store.goalProfile
        var draft = current
        var byDay = draft.exerciseLogsByDay ?? [:]
        byDay[dayKey, default: []].append(HydrationExerciseLog(kind: kind, minutes: minutes))
        draft.exerciseLogsByDay = byDay
        return (
            draft.targetMl(forDayKey: dayKey) - current.targetMl(forDayKey: dayKey),
            draft.electrolyteTargets(forDayKey: dayKey).sodiumMg - current.electrolyteTargets(forDayKey: dayKey).sodiumMg
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text("Log exercise")
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("We estimate your sweat from the type, time, your weight and climate.")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 96), spacing: AIscendTheme.Spacing.small)],
                        spacing: AIscendTheme.Spacing.small
                    ) {
                        ForEach(HydrationExerciseKind.allCases) { option in
                            Button {
                                AIscendHaptics.selection()
                                kind = option
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: option.symbol)
                                        .font(.system(size: 20, weight: .semibold))
                                    Text(option.title)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                .foregroundStyle(kind == option ? Color.black : AIscendTheme.Colors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 72)
                                .background(
                                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                        .fill(kind == option ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.07))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(kind == option ? .isSelected : [])
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Stepper(value: $minutes, in: 5...300, step: 5) {
                            Text("\(minutes) min")
                                .font(.system(size: 24, weight: .heavy, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }

                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            ForEach([20, 30, 45, 60, 90], id: \.self) { option in
                                Button("\(option)") {
                                    minutes = option
                                }
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(minutes == option ? Color.black : AIscendTheme.Colors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(Capsule().fill(minutes == option ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.07)))
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    let preview = preview
                    Text(preview.waterMl > 0
                         ? "Adds about \(preview.waterMl) ml of water and \(preview.sodiumMg) mg of sodium to today's targets."
                         : "Apple Health already counts more activity than this today, so targets stay the same.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        store.logExercise(kind: kind, minutes: minutes)
                        AIscendHaptics.success()
                        dismiss()
                    } label: {
                        AIscendButtonLabel(title: "Log \(minutes) min \(kind.title.lowercased())", leadingSymbol: "checkmark")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground(.ultraThinMaterial)
    }
}
