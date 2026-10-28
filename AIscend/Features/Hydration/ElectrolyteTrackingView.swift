//
//  ElectrolyteTrackingView.swift
//  AIscend
//
//  Created by Codex on 4/19/26.
//

import SwiftUI
import UIKit

struct ElectrolyteTrackingView: View {
    @ObservedObject var store: ElectrolyteTrackingStore
    var onOpenChat: (String) -> Void

    @State private var showingCustomEntry = false
    @State private var showingGoalEditor = false
    @State private var selectedDrink: DrinkItem?
    @State private var highlightedPresetID: String?

    private var summary: ElectrolyteDailySummary {
        store.todaySummary()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            ElectrolyteOverviewCard(
                summary: summary,
                breakdown: store.hydration.targetBreakdown(),
                profile: store.hydration.goalProfile,
                onEditBody: { showingGoalEditor = true }
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(ElectrolyteMineral.allCases) { mineral in
                    ElectrolyteMineralCard(
                        mineral: mineral,
                        valueMg: mineral.amount(in: summary),
                        targetMg: mineral.target(in: summary.targets),
                        sources: store.sources(of: mineral)
                    )
                }
            }

            HydrationActivityCard(store: store.hydration)

            drinksSection

            foodSection

            actionRow

            if !summary.entries.isEmpty {
                recentEntries
            }
        }
        .accessibilityIdentifier("electrolyte-tracking-view")
        .sheet(isPresented: $showingCustomEntry) {
            ElectrolyteCustomEntrySheet(store: store)
        }
        .sheet(item: $selectedDrink) { drink in
            ElectrolyteDrinkAmountSheet(drink: drink) { amountMl in
                store.logDrink(drink, amountMl: amountMl)
            }
        }
        .sheet(isPresented: $showingGoalEditor) {
            HydrationGoalEditorSheet(store: store.hydration)
        }
    }

    // MARK: Drinks

    private var drinksSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ElectrolyteSectionHeader(
                title: "Drinks with electrolytes",
                detail: "Tap to pick an amount · counts toward water too"
            )

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: AIscendTheme.Spacing.small), GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)],
                spacing: AIscendTheme.Spacing.small
            ) {
                ForEach(store.electrolyteDrinks) { drink in
                    Button {
                        AIscendHaptics.selection()
                        selectedDrink = drink
                    } label: {
                        ElectrolyteDrinkTile(drink: drink)
                    }
                    .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
                    .accessibilityLabel("\(drink.name), \(drink.servingSizeMl) millilitres")
                    .accessibilityHint("Choose an amount to log")
                }
            }
        }
    }

    // MARK: Food & supplements

    private var foodSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ElectrolyteSectionHeader(
                title: "Food, salt & supplements",
                detail: "One tap logs it · long-press to set your widget default"
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(store.presets) { preset in
                        Button {
                            store.addPreset(preset)
                            AIscendHaptics.selection()
                            highlightedPresetID = preset.id
                            resetPresetHighlight()
                        } label: {
                            ElectrolytePresetChip(
                                preset: preset,
                                highlighted: highlightedPresetID == preset.id,
                                isDefault: store.defaultPreset.id == preset.id
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                store.setDefaultPreset(preset)
                            } label: {
                                Label("Use as widget & quick-add default", systemImage: "star")
                            }

                            Button {
                                onOpenChat(store.chatPrompt(for: .presetInfo(preset)))
                            } label: {
                                Label("Ask AI about this", systemImage: "message.fill")
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                showingCustomEntry = true
            } label: {
                AIscendButtonLabel(title: "Enter my own", leadingSymbol: "square.and.pencil")
            }
            .buttonStyle(AIscendButtonStyle(variant: .ghost))
            .accessibilityIdentifier("electrolyte-custom-entry")

            Button {
                onOpenChat(store.chatPrompt(for: .estimateToday))
            } label: {
                AIscendButtonLabel(title: "Ask AI", leadingSymbol: "message.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
    }

    private var recentEntries: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ElectrolyteSectionHeader(title: "Today's log", detail: nil)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(store.recentEntries(limit: 12)) { entry in
                    ElectrolyteRecentEntryRow(entry: entry) {
                        withAnimation(AIscendTheme.Motion.soft) {
                            store.delete(entry)
                        }
                    }
                }
            }
        }
    }

    private func resetPresetHighlight() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            highlightedPresetID = nil
        }
    }
}

// MARK: - Overview

private struct ElectrolyteOverviewCard: View {
    let summary: ElectrolyteDailySummary
    let breakdown: HydrationTargetBreakdown
    let profile: HydrationGoalProfile
    let onEditBody: () -> Void

    private var overall: Double {
        summary.targets.overallProgress(
            sodiumMg: summary.totalSodiumMg,
            potassiumMg: summary.totalPotassiumMg,
            magnesiumMg: summary.totalMagnesiumMg
        )
    }

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    Text("Today's balance")
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    ElectrolyteBalancePill(state: summary.balanceState)
                        .fixedSize()
                }

                HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                    ElectrolyteTriRing(summary: summary)
                        .frame(width: 92, height: 92)
                        .overlay {
                            VStack(spacing: 0) {
                                Text("\(Int((overall * 100).rounded()))%")
                                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                Text("of target")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                            }
                        }

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(ElectrolyteMineral.allCases) { mineral in
                            HStack(spacing: 6) {
                                Circle().fill(mineral.tint).frame(width: 7, height: 7)
                                Text(mineral.title)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                Spacer(minLength: 0)
                                Text("\(Int((Double(mineral.amount(in: summary)) / Double(max(mineral.target(in: summary.targets), 1)) * 100).rounded()))%")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }

                Text(summary.shortInsight)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: onEditBody) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "person.crop.circle.badge.checkmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(bodyLine)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            Text(activityLine)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 0)

                        Text("Edit")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .padding(AIscendTheme.Spacing.small)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Edit height, weight and activity")
            }
        }
    }

    private var bodyLine: String {
        var parts: [String] = []
        if let weightKg = profile.weightKg {
            parts.append(HydrationBodyFormat.weight(weightKg))
        }
        if let heightCm = profile.heightCm {
            parts.append(HydrationBodyFormat.height(heightCm))
        }
        guard !parts.isEmpty else {
            return "Add your height & weight for personal targets"
        }
        return "Sized for " + parts.joined(separator: " · ")
    }

    private var activityLine: String {
        guard breakdown.activityMl > 0 else {
            return "No activity yet today. Targets rise as you train or move."
        }
        let sodiumExtra = Int((Double(breakdown.activityMl) / 1_000 * HydrationGoalProfile.sweatSodiumMgPerLitre / 50).rounded()) * 50
        return "+\(sodiumExtra)mg sodium for ~\(breakdown.activityMl)ml of sweat (\(breakdown.activitySource.shortLabel))"
    }
}

/// Three concentric rings, one per mineral.
private struct ElectrolyteTriRing: View {
    let summary: ElectrolyteDailySummary

    var body: some View {
        let progress = summary.targets.progress(
            sodiumMg: summary.totalSodiumMg,
            potassiumMg: summary.totalPotassiumMg,
            magnesiumMg: summary.totalMagnesiumMg
        )
        ZStack {
            ring(progress.sodium, tint: ElectrolyteMineral.sodium.tint, inset: 0)
            ring(progress.potassium, tint: ElectrolyteMineral.potassium.tint, inset: 10)
            ring(progress.magnesium, tint: ElectrolyteMineral.magnesium.tint, inset: 20)
        }
    }

    private func ring(_ value: Double, tint: Color, inset: CGFloat) -> some View {
        ZStack {
            Circle().stroke(tint.opacity(0.14), lineWidth: 7)
            Circle()
                .trim(from: 0, to: min(max(value, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: value)
        }
        .padding(inset)
    }
}

// MARK: - Per mineral

private struct ElectrolyteMineralCard: View {
    let mineral: ElectrolyteMineral
    let valueMg: Int
    let targetMg: Int
    let sources: [ElectrolyteSourceShare]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard targetMg > 0 else { return 0 }
        return Double(valueMg) / Double(targetMg)
    }

    private var remainingMg: Int {
        max(0, targetMg - valueMg)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                Text(mineral.symbol)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(mineral.tint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(mineral.tint.opacity(0.15)))

                VStack(alignment: .leading, spacing: 1) {
                    Text(mineral.title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    Text(mineral.role)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(valueMg.formatted()) mg")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("of \(targetMg.formatted())")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.82))

                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [mineral.tint.opacity(0.75), mineral.tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: proxy.size.width * min(progress, 1))
                        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85), value: progress)
                }
            }
            .frame(height: 8)

            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text(statusText)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(progress >= 1 ? AIscendTheme.Colors.success : mineral.tint)
                Spacer(minLength: 0)
            }

            if sources.isEmpty {
                Text("Try: \(mineral.bestSources)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(sources.prefix(5)) { source in
                            HStack(spacing: 4) {
                                Text(source.name)
                                    .lineLimit(1)
                                Text("\(source.mg)")
                                    .foregroundStyle(mineral.tint)
                                    .monospacedDigit()
                            }
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.06)))
                        }
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mineral.title), \(valueMg) of \(targetMg) milligrams. \(statusText)")
    }

    private var statusText: String {
        if progress >= 1.6, mineral == .sodium {
            return "Well over target — go easy on salt"
        }
        if progress >= 1 {
            return "Target hit"
        }
        return "\(remainingMg.formatted()) mg to go"
    }
}

// MARK: - Drinks

private struct ElectrolyteDrinkTile: View {
    let drink: DrinkItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: drink.category.electrolyteSymbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(drink.name)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }

            Text("\(drink.servingSizeMl) ml")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            ElectrolyteMiniTriplet(sodium: drink.sodiumMg, potassium: drink.potassiumMg, magnesium: drink.magnesiumMg)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small + 2)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

/// "Na 250 · K 60 · Mg 0" with each value in its mineral colour.
private struct ElectrolyteMiniTriplet: View {
    let sodium: Int
    let potassium: Int
    let magnesium: Int

    var body: some View {
        HStack(spacing: 8) {
            item(.sodium, sodium)
            item(.potassium, potassium)
            item(.magnesium, magnesium)
        }
        .font(.system(size: 11, weight: .bold, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private func item(_ mineral: ElectrolyteMineral, _ value: Int) -> some View {
        HStack(spacing: 2) {
            Text(mineral.symbol)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Text("\(value)")
                .foregroundStyle(value > 0 ? mineral.tint : AIscendTheme.Colors.textMuted)
        }
    }
}

struct ElectrolyteDrinkAmountSheet: View {
    let drink: DrinkItem
    let onLog: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var amountMl: Int

    init(drink: DrinkItem, onLog: @escaping (Int) -> Void) {
        self.drink = drink
        self.onLog = onLog
        _amountMl = State(initialValue: drink.servingSizeMl)
    }

    private var options: [Int] {
        let serving = drink.servingSizeMl
        let candidates = [serving / 2, serving, serving * 3 / 2, serving * 2]
        return Array(Set(candidates.filter { $0 >= 30 })).sorted()
    }

    private var totals: DrinkElectrolyteProfile {
        drink.electrolyteTotals(for: amountMl)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text(drink.name)
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                    Text(drink.notes)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Amount")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        ForEach(options, id: \.self) { option in
                            Button {
                                AIscendHaptics.selection()
                                amountMl = option
                            } label: {
                                Text("\(option) ml")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(amountMl == option ? Color.black : AIscendTheme.Colors.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(
                                        Capsule().fill(amountMl == option ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.07))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Stepper(value: $amountMl, in: 30...2_000, step: 10) {
                        Text("\(amountMl) ml")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(ElectrolyteMineral.allCases) { mineral in
                        let value = switch mineral {
                        case .sodium: totals.sodiumMg
                        case .potassium: totals.potassiumMg
                        case .magnesium: totals.magnesiumMg
                        }
                        VStack(spacing: 2) {
                            Text("\(value)")
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(mineral.tint)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text("mg \(mineral.symbol)")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AIscendTheme.Spacing.small)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                .fill(mineral.tint.opacity(0.1))
                        )
                    }
                }

                Text("Adds \(drink.hydrationCreditMl(for: amountMl)) ml to today's water")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                Button {
                    onLog(amountMl)
                    AIscendHaptics.success()
                    dismiss()
                } label: {
                    AIscendButtonLabel(title: "Log \(amountMl) ml", leadingSymbol: "plus")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("electrolyte-drink-log")

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground(.ultraThinMaterial)
    }
}

// MARK: - Shared pieces

struct ElectrolyteBalancePill: View {
    let state: ElectrolyteBalanceState

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)

            Text(state.title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(tint.opacity(0.24), lineWidth: 1)
        )
    }

    private var tint: Color {
        switch state {
        case .balanced:
            AIscendTheme.Colors.success
        case .moderate:
            AIscendTheme.Colors.accentCyan
        case .highSodiumLowPotassium:
            AIscendTheme.Colors.accentAmber
        case .lowSodiumHighWater, .low:
            AIscendTheme.Colors.accentGlow
        case .unknown:
            AIscendTheme.Colors.textMuted
        }
    }
}

private struct ElectrolyteSectionHeader: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
            if let detail {
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

private struct ElectrolytePresetChip: View {
    let preset: ElectrolytePreset
    let highlighted: Bool
    var isDefault = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: preset.iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text(preset.title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)

                if isDefault {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        .accessibilityLabel("Default")
                }
            }

            Text(preset.subtitle)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2)

            ElectrolyteMiniTriplet(sodium: preset.sodiumMg, potassium: preset.potassiumMg, magnesium: preset.magnesiumMg)
        }
        .frame(width: 176, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    highlighted
                        ? AIscendTheme.Colors.surfaceInteractive.opacity(0.82)
                        : AIscendTheme.Colors.surfaceHighlight.opacity(0.74)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(
                    highlighted ? AIscendTheme.Colors.accentGlow.opacity(0.46) : AIscendTheme.Colors.borderSubtle,
                    lineWidth: 1
                )
        )
        .animation(.easeOut(duration: 0.16), value: highlighted)
    }
}

private struct ElectrolyteRecentEntryRow: View {
    let entry: DrinkLogEntry
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.drinkName)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(entry.loggedAt, style: .time)
                    if entry.amountMl > 0 {
                        Text("· \(entry.amountMl) ml")
                    }
                }
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            ElectrolyteMiniTriplet(sodium: entry.sodiumMg, potassium: entry.potassiumMg, magnesium: entry.magnesiumMg)
                .fixedSize()

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .padding(10)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.7))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete \(entry.drinkName)")
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.52))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - Custom entry

private struct ElectrolyteCustomEntrySheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: ElectrolyteTrackingStore

    @State private var name = ""
    @State private var fluidText = ""
    @State private var sodiumText = ""
    @State private var potassiumText = ""
    @State private var magnesiumText = ""
    @State private var servings = 1.0

    private func value(_ text: String) -> Int {
        Int(text.filter(\.isNumber)) ?? 0
    }

    private func scaled(_ text: String) -> Int {
        Int((Double(value(text)) * servings).rounded())
    }

    private var canSave: Bool {
        value(sodiumText) + value(potassiumText) + value(magnesiumText) > 0
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(title: "Your own values", symbol: "square.and.pencil", style: .accent)

                        Text("Copy it off the label")
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                        Text("Enter per-serving numbers. Add the fluid amount if it's a drink so it counts toward water too. Leave anything you don't know empty.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }

                    VStack(spacing: AIscendTheme.Spacing.medium) {
                        ElectrolyteInputField(title: "Name", placeholder: "e.g. Electrolit, homemade salt water", text: $name, isNumeric: false)
                        ElectrolyteInputField(title: "Fluid (ml)", placeholder: "Optional · 0 for food or tablets", text: $fluidText)
                        ElectrolyteInputField(title: "Sodium (mg)", placeholder: "Optional", text: $sodiumText, tint: ElectrolyteMineral.sodium.tint)
                        ElectrolyteInputField(title: "Potassium (mg)", placeholder: "Optional", text: $potassiumText, tint: ElectrolyteMineral.potassium.tint)
                        ElectrolyteInputField(title: "Magnesium (mg)", placeholder: "Optional", text: $magnesiumText, tint: ElectrolyteMineral.magnesium.tint)

                        Stepper(value: $servings, in: 0.5...6, step: 0.5) {
                            Text("Servings: \(servings.formatted(.number.precision(.fractionLength(0...1))))")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                        }
                    }
                    .padding(AIscendTheme.Spacing.large)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.84))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )

                    if canSave {
                        Text("Logs Na \(scaled(sodiumText)) · K \(scaled(potassiumText)) · Mg \(scaled(magnesiumText)) mg\(value(fluidText) > 0 ? " and \(scaled(fluidText)) ml of fluid" : "")")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }

                    Button {
                        guard canSave else {
                            AIscendHaptics.warning()
                            return
                        }

                        store.addCustomEntry(
                            name: name,
                            fluidMl: scaled(fluidText),
                            sodiumMg: scaled(sodiumText),
                            potassiumMg: scaled(potassiumText),
                            magnesiumMg: scaled(magnesiumText)
                        )
                        AIscendHaptics.success()
                        dismiss()
                    } label: {
                        AIscendButtonLabel(title: "Save entry", leadingSymbol: "checkmark")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .opacity(canSave ? 1 : 0.5)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground(.ultraThinMaterial)
    }
}

private struct ElectrolyteInputField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var isNumeric = true
    var tint: Color = AIscendTheme.Colors.textMuted

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .aiscendTextStyle(.caption, color: tint)

            TextField(placeholder, text: $text)
                .keyboardType(isNumeric ? .numberPad : .default)
                .textInputAutocapitalization(isNumeric ? .never : .sentences)
                .font(AIscendTheme.Typography.input)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.medium)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(AIscendTheme.Colors.fieldFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
        }
    }
}

// MARK: - Helpers

extension ElectrolyteMineral {
    var tint: Color {
        switch self {
        case .sodium: AIscendTheme.Colors.accentAmber
        case .potassium: AIscendTheme.Colors.accentMint
        case .magnesium: AIscendTheme.Colors.accentCyan
        }
    }
}

extension HydrationTargetBreakdown.ActivitySource {
    var shortLabel: String {
        switch self {
        case .none: "no activity"
        case .appleHealth(let kcal): "\(kcal) active kcal from Apple Health"
        case .logged(let minutes): "\(minutes) min logged"
        case .trainingDay: "training day"
        }
    }
}

private extension DrinkCategory {
    var electrolyteSymbol: String {
        switch self {
        case .electrolyteDrink: "bolt.heart.fill"
        case .sportsDrink: "bolt.fill"
        case .juice, .smoothie: "takeoutbag.and.cup.and.straw.fill"
        case .milk, .proteinShake: "cup.and.saucer.fill"
        case .water, .sparklingWater: "drop.fill"
        default: "mug.fill"
        }
    }
}

enum HydrationBodyFormat {
    static var usesMetric: Bool {
        Locale.current.measurementSystem == .metric
    }

    static func weight(_ kg: Double) -> String {
        usesMetric ? "\(Int(kg.rounded())) kg" : "\(Int((kg / 0.453_592).rounded())) lb"
    }

    static func height(_ cm: Double) -> String {
        guard !usesMetric else { return "\(Int(cm.rounded())) cm" }
        let inches = Int((cm / 2.54).rounded())
        return "\(inches / 12)′\(inches % 12)″"
    }
}
