//
//  HydrationTrackingPageSections.swift
//  AIscend
//
//  Created by Codex on 5/10/26.
//

import SwiftUI
import UIKit

struct HydrationPageHeader: View {
    let summary: HydrationDaySummary
    let hydrationState: HydrationState
    var isBehindPace = false
    var onEditGoal: (() -> Void)?
    var onToggleWorkout: (() -> Void)?

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                ViewThatFits(in: .horizontal) {
                    horizontalLayout
                    verticalLayout
                }

                controls
            }
        }
    }

    private var ring: some View {
        HydrationCreditProgressRing(
            progress: summary.dailyGoalProgress,
            hydrationCreditMl: summary.hydrationCreditMl,
            targetHydrationMl: summary.targetHydrationMl,
            state: hydrationState
        )
    }

    private var horizontalLayout: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.large) {
            copy
            Spacer(minLength: AIscendTheme.Spacing.medium)
            ring
        }
    }

    private var verticalLayout: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            copy
            ring.frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(title: "Today", symbol: "drop.degreesign.fill", style: .accent)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("Hydration")
                    .aiscendTextStyle(.screenTitle, color: AIscendTheme.Colors.textPrimary)

                Text(statusLine)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                HydrationStatePill(state: hydrationState)
                ElectrolyteBalancePill(state: summary.electrolyteBalanceStatus)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusLine: String {
        if summary.hasReachedGoal {
            return "Goal hit. Anything more is a bonus."
        }
        let remaining = HydrationTrackingEngine.formatWater(summary.remainingMl, prefersCompact: true)
        return isBehindPace
            ? "\(remaining) to go, a little behind pace."
            : "\(remaining) to go today."
    }

    @ViewBuilder
    private var controls: some View {
        if onEditGoal != nil || onToggleWorkout != nil {
            HStack(spacing: AIscendTheme.Spacing.small) {
                if let onEditGoal {
                    Button(action: onEditGoal) {
                        Label(
                            "Goal \(HydrationTrackingEngine.formatWater(summary.targetHydrationMl, prefersCompact: true))",
                            systemImage: "target"
                        )
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                    }
                    .buttonStyle(HydrationChipButtonStyle(isActive: false))
                    .accessibilityHint("Edit your daily hydration goal")
                }

                if let onToggleWorkout {
                    Button(action: onToggleWorkout) {
                        Label("Training day", systemImage: summary.isWorkoutDay ? "figure.run.circle.fill" : "figure.run.circle")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    }
                    .buttonStyle(HydrationChipButtonStyle(isActive: summary.isWorkoutDay))
                    .accessibilityValue(summary.isWorkoutDay ? "On" : "Off")
                    .accessibilityHint("Adds \(HydrationGoalProfile.workoutBonusMl)ml and raises electrolyte targets for today")
                }

                Spacer(minLength: 0)
            }
        }
    }
}

struct HydrationChipButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(
                Capsule(style: .continuous)
                    .fill(isActive ? AIscendTheme.Colors.accentMint.opacity(0.22) : AIscendTheme.Colors.surfaceHighlight.opacity(0.8))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(isActive ? AIscendTheme.Colors.accentMint.opacity(0.5) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct HydrationQuickWaterLogSection: View {
    @ObservedObject var store: HydrationTrackingStore
    var onCustomAmount: (() -> Void)?

    @State private var highlightedAmount: Int?

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                sectionHeader

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: AIscendTheme.Spacing.small), GridItem(.flexible())],
                    spacing: AIscendTheme.Spacing.small
                ) {
                    ForEach(store.quickAddAmountsMl, id: \.self) { amount in
                        Button {
                            log(amount)
                        } label: {
                            HydrationQuickAddButton(amountMl: amount, highlighted: highlightedAmount == amount)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log \(amount) millilitres of water")
                    }
                }

                if let onCustomAmount {
                    Button(action: onCustomAmount) {
                        Label("Custom amount", systemImage: "plus.circle")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(HydrationChipButtonStyle(isActive: false))
                }
            }
        }
    }

    private var sectionHeader: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("Quick Water Log")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                Text("One tap for common amounts of plain water.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)

            Image(systemName: "bolt.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentCyan)
                .frame(width: 36, height: 36)
                .background(Circle().fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.78)))
        }
    }

    private func log(_ amount: Int) {
        withAnimation(AIscendTheme.Motion.reveal) {
            store.addWater(amountMl: amount)
            highlightedAmount = amount
        }
        AIscendHaptics.selection()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            withAnimation(AIscendTheme.Motion.soft) {
                highlightedAmount = nil
            }
        }
    }
}

struct HydrationTodayTotalsSection: View {
    let summary: HydrationDaySummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                Text("Today’s Totals")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                if HydrationTotalsPresentation.usesSingleColumn(dynamicTypeSize: dynamicTypeSize) {
                    metricGrid(columns: [GridItem(.flexible())])
                } else {
                    ViewThatFits(in: .horizontal) {
                        metricGrid(
                            columns: [GridItem(.flexible()), GridItem(.flexible())]
                        )
                        .frame(minWidth: HydrationTotalsPresentation.minimumTwoColumnWidth)

                        metricGrid(columns: [GridItem(.flexible())])
                    }
                }
            }
        }
    }

    private func metricGrid(columns: [GridItem]) -> some View {
        LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
            ForEach(HydrationTotalsPresentation.metrics(for: summary)) { metric in
                HydrationTotalTile(metric: metric)
            }
        }
        .accessibilityIdentifier("hydration-totals-grid")
    }
}

enum HydrationMetricID: String, CaseIterable, Identifiable, Sendable {
    case totalFluid = "total-fluid"
    case hydrationCredit = "hydration-credit"
    case waterOnly = "water-only"
    case sodium
    case potassium
    case magnesium
    case caffeine
    case calories
    case sugar

    var id: String { rawValue }
}

struct HydrationMetricPresentation: Identifiable {
    let id: HydrationMetricID
    let title: String
    let value: String
    let symbol: String
    let tint: Color
    let progress: Double
}

enum HydrationTotalsPresentation {
    static let minimumMetricWidth: CGFloat = 138
    static let minimumTwoColumnWidth = (minimumMetricWidth * 2) + AIscendTheme.Spacing.small

    static func usesSingleColumn(dynamicTypeSize: DynamicTypeSize) -> Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    static func usesSingleColumn(
        availableWidth: CGFloat,
        dynamicTypeSize: DynamicTypeSize
    ) -> Bool {
        usesSingleColumn(dynamicTypeSize: dynamicTypeSize)
            || availableWidth < minimumTwoColumnWidth
    }

    static func clampedProgress(_ value: Double, target: Double) -> Double {
        guard target > 0 else { return 0 }
        return min(max(value / target, 0), 1)
    }

    static func metrics(for summary: HydrationDaySummary) -> [HydrationMetricPresentation] {
        [
            metric(.totalFluid, "Total fluid", HydrationTrackingEngine.formatWater(summary.totalFluidMl, prefersCompact: true), "drop.fill", AIscendTheme.Colors.accentCyan, Double(summary.totalFluidMl), Double(summary.targetHydrationMl)),
            metric(.hydrationCredit, "Hydration credit", HydrationTrackingEngine.formatWater(summary.hydrationCreditMl, prefersCompact: true), "gauge.with.dots.needle.50percent", AIscendTheme.Colors.accentMint, summary.dailyGoalProgress, 1),
            metric(.waterOnly, "Water-only", HydrationTrackingEngine.formatWater(summary.waterOnlyMl, prefersCompact: true), "waterbottle.fill", AIscendTheme.Colors.success, Double(summary.waterOnlyMl), Double(summary.targetHydrationMl)),
            metric(.sodium, "Sodium", "\(summary.sodiumMg)mg", "waveform.path.ecg", AIscendTheme.Colors.accentAmber, Double(summary.sodiumMg), 2_300),
            metric(.potassium, "Potassium", "\(summary.potassiumMg)mg", "leaf.fill", AIscendTheme.Colors.accentMint, Double(summary.potassiumMg), 3_400),
            metric(.magnesium, "Magnesium", "\(summary.magnesiumMg)mg", "capsule.fill", AIscendTheme.Colors.accentCyan, Double(summary.magnesiumMg), 420),
            metric(.caffeine, "Caffeine", "\(summary.caffeineMg)mg", "cup.and.saucer.fill", AIscendTheme.Colors.textSecondary, Double(summary.caffeineMg), 400),
            metric(.calories, "Calories", "\(summary.calories)", "flame.fill", AIscendTheme.Colors.accentAmber, Double(summary.calories), 2_400),
            metric(.sugar, "Sugar", "\(formattedSugar(summary.sugarG))g", "cube.fill", AIscendTheme.Colors.textMuted, summary.sugarG, 50)
        ]
    }

    private static func metric(
        _ id: HydrationMetricID,
        _ title: String,
        _ value: String,
        _ symbol: String,
        _ tint: Color,
        _ progressValue: Double,
        _ target: Double
    ) -> HydrationMetricPresentation {
        HydrationMetricPresentation(
            id: id,
            title: title,
            value: value,
            symbol: symbol,
            tint: tint,
            progress: clampedProgress(progressValue, target: target)
        )
    }

    private static func formattedSugar(_ sugar: Double) -> String {
        sugar.rounded() == sugar ? "\(Int(sugar))" : String(format: "%.1f", sugar)
    }
}

struct HydrationTimelineSection: View {
    @ObservedObject var store: HydrationTrackingStore
    let summary: HydrationDaySummary

    @State private var editingEntryID: String?

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Timeline")
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                    Spacer(minLength: 0)

                    Text("\(summary.logs.count) logged")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                }

                if let pendingUndo = store.pendingUndo {
                    HydrationUndoBanner(entry: pendingUndo.entry) {
                        withAnimation(AIscendTheme.Motion.soft) {
                            store.undoLastDelete()
                        }
                        AIscendHaptics.success()
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if summary.logs.isEmpty {
                    HydrationEmptyTimeline()
                } else {
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(summary.logs) { entry in
                            HydrationDrinkTimelineRow(
                                entry: entry,
                                store: store,
                                isEditing: Binding(
                                    get: { editingEntryID == entry.id },
                                    set: { isEditing in
                                        editingEntryID = isEditing ? entry.id : nil
                                    }
                                )
                            )
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("hydration-timeline")
    }
}

struct HydrationSmartSuggestionCard: View {
    let summary: HydrationDaySummary
    var onAskAI: (() -> Void)?

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Smart Suggestion")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text(summary.smartSuggestionText)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Calculated from today’s approximate drink log totals.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    if let onAskAI {
                        Button(action: onAskAI) {
                            Label("Ask AI coach", systemImage: "message.fill")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        }
                        .buttonStyle(HydrationChipButtonStyle(isActive: false))
                        .padding(.top, AIscendTheme.Spacing.xSmall)
                    }
                }
            }
        }
    }
}

private struct HydrationCreditProgressRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: Double
    let hydrationCreditMl: Int
    let targetHydrationMl: Int
    let state: HydrationState

    @State private var displayedProgress: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.surfaceHighlight.opacity(0.54), lineWidth: 10)

            Circle()
                .trim(from: 0, to: min(max(displayedProgress, 0.035), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 5) {
                Text(HydrationTrackingEngine.formatWater(hydrationCreditMl, prefersCompact: true))
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text("of \(HydrationTrackingEngine.formatWater(targetHydrationMl, prefersCompact: true))")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: 116, height: 116)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hydration credit")
        .accessibilityValue(
            "\(HydrationTrackingEngine.formatWater(hydrationCreditMl, prefersCompact: true)) of \(HydrationTrackingEngine.formatWater(targetHydrationMl, prefersCompact: true))"
        )
        .onAppear {
            displayedProgress = progress
        }
        .onChange(of: progress) { _, newValue in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
                displayedProgress = newValue
            }
        }
    }

    private var tint: Color {
        HydrationStateTint.color(for: state)
    }
}

private struct HydrationTotalTile: View {
    let metric: HydrationMetricPresentation

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedProgress: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: metric.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(metric.tint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(metric.tint.opacity(0.14)))
                    .overlay(Circle().stroke(metric.tint.opacity(0.26), lineWidth: 1))

                Text(metric.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            Text(metric.value)
                .font(.title2.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.82))

                    Capsule(style: .continuous)
                        .fill(metric.tint)
                        .frame(width: proxy.size.width * displayedProgress)
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.16),
                            metric.tint.opacity(0.30),
                            AIscendTheme.Colors.borderSubtle
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(metric.title)
        .accessibilityValue("\(metric.value), \(Int((metric.progress * 100).rounded())) percent of reference target")
        .accessibilityIdentifier("hydration-metric-\(metric.id.rawValue)")
        .onAppear {
            displayedProgress = metric.progress
        }
        .onChange(of: metric.progress) { _, newValue in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
                displayedProgress = newValue
            }
        }
    }
}

private struct HydrationDrinkTimelineRow: View {
    let entry: DrinkLogEntry
    @ObservedObject var store: HydrationTrackingStore

    @Binding var isEditing: Bool
    @State private var draftAmountMl: Int

    init(entry: DrinkLogEntry, store: HydrationTrackingStore, isEditing: Binding<Bool>) {
        self.entry = entry
        self.store = store
        _isEditing = isEditing
        _draftAmountMl = State(initialValue: entry.amountMl)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(iconTint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(iconTint.opacity(0.13)))

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.drinkName)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)

                    Text(detailText)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.xSmall)

                VStack(alignment: .trailing, spacing: 4) {
                    if !entry.isElectrolyteSupplement {
                        Text(HydrationTrackingEngine.formatWater(entry.hydrationCreditMl, prefersCompact: true))
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentCyan)
                            .monospacedDigit()
                    }

                    Text(entry.loggedAt, style: .time)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }

            if isEditing {
                DrinkAmountPicker(amountMl: $draftAmountMl, presetAmounts: entry.drinkCategory == .water ? [250, 500, 750, 1_000] : [])
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                if !entry.isElectrolyteSupplement {
                Button {
                    withAnimation(AIscendTheme.Motion.reveal) {
                        if isEditing {
                            store.updateLog(entry, amountMl: draftAmountMl)
                            AIscendHaptics.success()
                        } else {
                            draftAmountMl = entry.amountMl
                        }
                        isEditing.toggle()
                    }
                } label: {
                    Label(isEditing ? "Save" : "Edit", systemImage: isEditing ? "checkmark" : "slider.horizontal.3")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.xSmall)
                .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.74)))
                }

                Button {
                    withAnimation(AIscendTheme.Motion.soft) {
                        isEditing = false
                        store.deleteLog(entry)
                    }
                    AIscendHaptics.softImpact()
                } label: {
                    Label("Delete", systemImage: "trash")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.error)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .onChange(of: entry.amountMl) { _, newValue in
            draftAmountMl = newValue
        }
        .accessibilityIdentifier("hydration-timeline-entry-\(entry.id)")
    }

    private var detailText: String {
        if entry.isElectrolyteSupplement {
            return "Electrolytes · Na \(entry.sodiumMg) · K \(entry.potassiumMg) · Mg \(entry.magnesiumMg)mg"
        }
        let amount = "\(entry.amountMl)ml fluid"
        let category = entry.drinkCategory?.title ?? "Drink"
        let sugar = entry.sugarG > 0 ? " · sugar \(formatSugar(entry.sugarG))g" : ""
        let caffeine = entry.caffeineMg > 0 ? " · caffeine \(entry.caffeineMg)mg" : ""
        return "\(category) · \(amount)\(sugar)\(caffeine)"
    }

    private var iconName: String {
        if entry.isElectrolyteSupplement {
            return "bolt.heart.fill"
        }
        switch entry.drinkCategory {
        case .water, .sparklingWater:
            return "drop.fill"
        case .electrolyteDrink, .sportsDrink:
            return "bolt.fill"
        case .coffee:
            return "cup.and.saucer.fill"
        case .tea:
            return "leaf.fill"
        case .energyDrink, .softDrink:
            return "bubbles.and.sparkles.fill"
        default:
            return "takeoutbag.and.cup.and.straw.fill"
        }
    }

    private var iconTint: Color {
        if entry.isElectrolyteSupplement {
            return AIscendTheme.Colors.accentMint
        }
        switch entry.drinkCategory {
        case .water, .sparklingWater:
            return AIscendTheme.Colors.accentCyan
        case .electrolyteDrink, .sportsDrink:
            return AIscendTheme.Colors.accentMint
        case .coffee, .tea:
            return AIscendTheme.Colors.accentAmber
        case .energyDrink, .softDrink:
            return AIscendTheme.Colors.accentGlow
        default:
            return AIscendTheme.Colors.textSecondary
        }
    }

    private func formatSugar(_ sugar: Double) -> String {
        sugar.rounded() == sugar ? "\(Int(sugar))" : String(format: "%.1f", sugar)
    }
}

private struct HydrationEmptyTimeline: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text("No drinks logged yet")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)

            Text("Tap a quick amount or search a drink to start today’s timeline.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.48))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct HydrationUndoBanner: View {
    let entry: DrinkLogEntry
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "trash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)

            Text("Removed \(entry.drinkName)")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button("Undo", action: onUndo)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.accentCyan)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.8))
        )
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Undo", onUndo)
    }
}
