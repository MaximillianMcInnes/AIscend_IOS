//
//  HydrationTrackingView.swift
//  AIscend
//
//  Created by Codex on 4/19/26.
//

import Charts
import SwiftUI
import UIKit

struct HydrationTrackingView: View {
    @ObservedObject var store: HydrationTrackingStore
    @ObservedObject var electrolyteStore: ElectrolyteTrackingStore
    var onOpenElectrolytes: (() -> Void)?
    var onOpenChat: ((String) -> Void)?

    @State private var showingGoalEditor = false
    @State private var showingCustomAmount = false

    private var summary: HydrationDaySummary {
        store.todayHydrationSummary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HydrationPageHeader(
                summary: summary,
                hydrationState: store.hydrationState(for: summary),
                isBehindPace: store.isBehindPace(),
                onEditGoal: { showingGoalEditor = true },
                onToggleWorkout: { store.setWorkoutDay(!summary.isWorkoutDay) }
            )

            HydrationQuickWaterLogSection(store: store) {
                showingCustomAmount = true
            }

            HydrationActivityCard(store: store)

            HydrationElectrolyteMeterCard(
                summary: summary,
                defaultPreset: electrolyteStore.defaultPreset,
                hasActivity: store.targetBreakdown().activityMl > 0,
                onQuickAdd: {
                    electrolyteStore.addPreset(electrolyteStore.defaultPreset)
                    AIscendHaptics.selection()
                },
                onOpenElectrolytes: onOpenElectrolytes
            )

            DrinkSearchView(store: store)

            HydrationTimelineSection(store: store, summary: summary)

            HydrationWeeklyHistoryCard(days: store.weeklySummary())

            HydrationTodayTotalsSection(summary: summary)

            HydrationSmartSuggestionCard(
                summary: summary,
                onAskAI: onOpenChat.map { open in { open(store.chatPrompt()) } }
            )

            HydrationHealthSyncCard(store: store)
        }
        .accessibilityIdentifier("hydration-tracking-view")
        .sheet(isPresented: $showingGoalEditor) {
            HydrationGoalEditorSheet(store: store)
        }
        .sheet(isPresented: $showingCustomAmount) {
            HydrationCustomAmountSheet(store: store)
        }
    }
}

struct HydrationStatePill: View {
    let state: HydrationState

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)

            Text(state.title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(tint.opacity(0.22), lineWidth: 1)
        )
    }

    private var tint: Color {
        HydrationStateTint.color(for: state)
    }
}

enum HydrationStateTint {
    static func color(for state: HydrationState) -> Color {
        switch state {
        case .optimal:
            AIscendTheme.Colors.success
        case .onTrack:
            AIscendTheme.Colors.accentCyan
        case .high:
            AIscendTheme.Colors.accentAmber
        case .low, .behind:
            AIscendTheme.Colors.accentGlow
        }
    }
}

struct HydrationQuickAddButton: View {
    let amountMl: Int
    let highlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("+\(amountMl)ml")
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                .monospacedDigit()

            Text(label)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(highlighted ? 0.94 : 0.78),
                            AIscendTheme.Colors.surfaceInteractive.opacity(highlighted ? 0.92 : 0.74)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(
                    highlighted ? AIscendTheme.Colors.accentGlow.opacity(0.42) : AIscendTheme.Colors.borderSubtle,
                    lineWidth: 1
                )
        )
        .scaleEffect(highlighted ? 1.02 : 1)
        .shadow(color: highlighted ? AIscendTheme.Colors.accentPrimary.opacity(0.18) : .clear, radius: 16, x: 0, y: 10)
    }

    private var label: String {
        switch amountMl {
        case ..<300: "Glass"
        case ..<400: "Can"
        case ..<600: "Bottle"
        default: "Large bottle"
        }
    }
}

// MARK: - Electrolyte meters

struct HydrationElectrolyteMeterCard: View {
    let summary: HydrationDaySummary
    let defaultPreset: ElectrolytePreset
    var hasActivity = false
    let onQuickAdd: () -> Void
    let onOpenElectrolytes: (() -> Void)?

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text("Electrolytes")
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                        Text(hasActivity ? "Raised for today's activity" : "Today's targets")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }

                    Spacer(minLength: 0)

                    ElectrolyteBalancePill(state: summary.electrolyteBalanceStatus)
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ElectrolyteMeterRow(
                        title: "Sodium",
                        valueMg: summary.sodiumMg,
                        targetMg: summary.electrolyteTargets.sodiumMg,
                        tint: AIscendTheme.Colors.accentAmber
                    )
                    ElectrolyteMeterRow(
                        title: "Potassium",
                        valueMg: summary.potassiumMg,
                        targetMg: summary.electrolyteTargets.potassiumMg,
                        tint: AIscendTheme.Colors.accentMint
                    )
                    ElectrolyteMeterRow(
                        title: "Magnesium",
                        valueMg: summary.magnesiumMg,
                        targetMg: summary.electrolyteTargets.magnesiumMg,
                        tint: AIscendTheme.Colors.accentCyan
                    )
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onQuickAdd) {
                        AIscendButtonLabel(title: "+ \(defaultPreset.title)", leadingSymbol: defaultPreset.iconName)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .accessibilityHint("Logs your default electrolyte preset")

                    if let onOpenElectrolytes {
                        Button(action: onOpenElectrolytes) {
                            AIscendButtonLabel(title: "Breakdown", leadingSymbol: "chart.bar.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    }
                }
            }
        }
        .accessibilityIdentifier("hydration-electrolyte-meters")
    }
}

struct ElectrolyteMeterRow: View {
    let title: String
    let valueMg: Int
    let targetMg: Int
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard targetMg > 0 else { return 0 }
        return min(Double(valueMg) / Double(targetMg), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                Spacer(minLength: 0)

                Text("\(valueMg) / \(targetMg)mg")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.82))

                    Capsule(style: .continuous)
                        .fill(tint)
                        .frame(width: proxy.size.width * progress)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: progress)
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(valueMg) of \(targetMg) milligrams")
    }
}

// MARK: - Weekly history

struct HydrationWeeklyHistoryCard: View {
    let days: [HydrationDaySummary]

    private var daysOnTarget: Int {
        days.filter(\.hasReachedGoal).count
    }

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Last 7 days")
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                    Spacer(minLength: 0)

                    Text("\(daysOnTarget)/7 on target")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                }

                Chart(days) { day in
                    BarMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Litres", Double(day.hydrationCreditMl) / 1_000)
                    )
                    .foregroundStyle(day.hasReachedGoal ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentCyan)
                    .cornerRadius(4)

                    RuleMark(y: .value("Target", Double(day.targetHydrationMl) / 1_000))
                        .foregroundStyle(AIscendTheme.Colors.textMuted.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisValueLabel {
                            if let litres = value.as(Double.self) {
                                Text("\(litres, specifier: "%.1f")L")
                            }
                        }
                    }
                }
                .frame(height: 150)
            }
        }
        .accessibilityIdentifier("hydration-weekly-history")
    }
}

// MARK: - Apple Health

struct HydrationHealthSyncCard: View {
    @ObservedObject var store: HydrationTrackingStore

    @State private var isWorking = false
    @State private var failed = false

    var body: some View {
        if HealthKitHydrationSync.shared.isAvailable {
            DashboardGlassCard(tone: .subtle) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Toggle(isOn: binding) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "heart.fill")
                                .foregroundStyle(Color.pink)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Sync to Apple Health")
                                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)

                                Text("Water, sodium, potassium, magnesium and caffeine")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            }
                        }
                    }
                    .disabled(isWorking)
                    .tint(AIscendTheme.Colors.accentCyan)

                    if failed {
                        Text("Couldn't connect. Allow AIscend in Settings › Health › Data Access.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
                    }
                }
            }
        }
    }

    private var binding: Binding<Bool> {
        Binding(
            get: { store.goalProfile.healthKitSyncEnabled },
            set: { enabled in
                isWorking = true
                failed = false
                Task {
                    let success = await store.setHealthKitSyncEnabled(enabled)
                    failed = !success
                    isWorking = false
                }
            }
        )
    }
}

// MARK: - Sheets

struct HydrationCustomAmountSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: HydrationTrackingStore

    @State private var amountText = ""

    private var parsedAmount: Int? {
        Int(amountText.filter(\.isNumber))
    }

    var body: some View {
        HydrationNumericEntrySheet(
            badgeTitle: "Custom amount",
            title: "Log a custom amount of water",
            subtitle: "For when the quick amounts are close but not quite right.",
            valueText: $amountText,
            buttonTitle: "Log water",
            onSave: {
                guard let parsedAmount, parsedAmount > 0, parsedAmount <= 3_000 else {
                    AIscendHaptics.warning()
                    return
                }

                store.addWater(amountMl: parsedAmount)
                AIscendHaptics.success()
                dismiss()
            }
        )
    }
}

struct HydrationGoalEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: HydrationTrackingStore

    @State private var usesMetric: Bool
    @State private var weightText: String
    @State private var heightCmText: String
    @State private var heightFeet: Int
    @State private var heightInches: Int
    /// Imperial height is a stepper with a default value, so only save it once touched.
    @State private var heightTouched: Bool
    @State private var activity: HydrationActivityLevel
    @State private var hotClimate: Bool
    @State private var usesManualTarget: Bool
    @State private var manualTargetMl: Int

    init(store: HydrationTrackingStore) {
        self.store = store
        let profile = store.goalProfile
        let metric = HydrationBodyFormat.usesMetric
        _usesMetric = State(initialValue: metric)
        _weightText = State(initialValue: profile.weightKg.map {
            String(Int((metric ? $0 : $0 / 0.453_592).rounded()))
        } ?? "")
        _heightCmText = State(initialValue: profile.heightCm.map { String(Int($0.rounded())) } ?? "")
        let totalInches = profile.heightCm.map { Int(($0 / 2.54).rounded()) } ?? 0
        _heightFeet = State(initialValue: totalInches > 0 ? totalInches / 12 : 5)
        _heightInches = State(initialValue: totalInches > 0 ? totalInches % 12 : 9)
        _heightTouched = State(initialValue: profile.heightCm != nil)
        _activity = State(initialValue: profile.activityLevel)
        _hotClimate = State(initialValue: profile.hotClimate)
        _usesManualTarget = State(initialValue: profile.manualTargetMl != nil)
        _manualTargetMl = State(initialValue: profile.manualTargetMl ?? profile.baseTargetMl)
    }

    private var parsedWeightKg: Double? {
        guard let value = Double(weightText.filter(\.isNumber)), value > 0 else { return nil }
        let kg = usesMetric ? value : value * 0.453_592
        return (30...250).contains(kg) ? (kg * 10).rounded() / 10 : nil
    }

    private var parsedHeightCm: Double? {
        let cm: Double
        if usesMetric {
            guard let value = Double(heightCmText.filter(\.isNumber)) else { return store.goalProfile.heightCm }
            cm = value
        } else {
            guard heightTouched else { return store.goalProfile.heightCm }
            cm = (Double(heightFeet * 12 + heightInches) * 2.54).rounded()
        }
        return (120...230).contains(cm) ? cm : nil
    }

    private var draftProfile: HydrationGoalProfile {
        var profile = store.goalProfile
        profile.weightKg = parsedWeightKg
        profile.heightCm = parsedHeightCm
        profile.activityLevel = activity
        profile.hotClimate = hotClimate
        profile.manualTargetMl = usesManualTarget ? manualTargetMl : nil
        return profile
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    let dayKey = HydrationDayKey.value(for: .now)
                    let breakdown = draftProfile.targetBreakdown(forDayKey: dayKey)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(HydrationTrackingEngine.formatWater(breakdown.totalMl, prefersCompact: true))
                            .font(.largeTitle.weight(.bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())

                        Text(breakdown.activityMl > 0
                             ? "Today · \(HydrationTrackingEngine.formatWater(breakdown.baseMl, prefersCompact: true)) base + \(breakdown.activityMl)ml for activity"
                             : "Daily target · rises automatically on active days")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Picker("Units", selection: $usesMetric) {
                        Text("Metric").tag(true)
                        Text("Imperial").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: usesMetric) { _, metric in
                        convertWeightText(toMetric: metric)
                    }

                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField(usesMetric ? "kg" : "lb", text: $weightText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text(usesMetric ? "kg" : "lb").foregroundStyle(.secondary)
                    }

                    if usesMetric {
                        HStack {
                            Text("Height")
                            Spacer()
                            TextField("cm", text: $heightCmText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                            Text("cm").foregroundStyle(.secondary)
                        }
                    } else {
                        Stepper("Height  \(heightFeet)′ \(heightInches)″", onIncrement: {
                            adjustHeight(by: 1)
                        }, onDecrement: {
                            adjustHeight(by: -1)
                        })
                        .monospacedDigit()
                    }

                    Picker("Everyday activity", selection: $activity) {
                        ForEach(HydrationActivityLevel.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }

                    Toggle("Hot climate", isOn: $hotClimate)
                } header: {
                    Text("Your body")
                } footer: {
                    Text("Your base target uses height and weight (body surface area). Workouts from Apple Health or logged here add sweat replacement on top, for water and for sodium, potassium and magnesium.")
                }
                .disabled(usesManualTarget)

                Section {
                    Toggle("Set my own base target", isOn: $usesManualTarget)

                    if usesManualTarget {
                        Stepper(
                            HydrationTrackingEngine.formatWater(manualTargetMl, prefersCompact: true),
                            value: $manualTargetMl,
                            in: HydrationGoalProfile.minimumTargetMl...HydrationGoalProfile.maximumTargetMl,
                            step: 100
                        )
                        .monospacedDigit()
                    }
                }
            }
            .navigationTitle("Hydration goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let profile = draftProfile
                        store.updateGoalProfile { $0 = profile }
                        AIscendHaptics.success()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func adjustHeight(by inches: Int) {
        heightTouched = true
        let total = min(max(heightFeet * 12 + heightInches + inches, 48), 90)
        heightFeet = total / 12
        heightInches = total % 12
    }

    private func convertWeightText(toMetric metric: Bool) {
        if let value = Double(weightText.filter(\.isNumber)), value > 0 {
            weightText = String(Int((metric ? value * 0.453_592 : value / 0.453_592).rounded()))
        }
        if metric {
            guard heightTouched else { return }
            heightCmText = String(Int((Double(heightFeet * 12 + heightInches) * 2.54).rounded()))
        } else if let cm = Double(heightCmText.filter(\.isNumber)), cm > 0 {
            let total = Int((cm / 2.54).rounded())
            heightFeet = total / 12
            heightInches = total % 12
            heightTouched = true
        }
    }
}

private struct HydrationNumericEntrySheet: View {
    let badgeTitle: String
    let title: String
    let subtitle: String
    @Binding var valueText: String
    let buttonTitle: String
    let onSave: () -> Void

    @FocusState private var isFocused: Bool

    private var canSave: Bool {
        (Int(valueText.filter(\.isNumber)) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendBadge(title: badgeTitle, symbol: "drop.fill", style: .accent)

                Text(title)
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                Text(subtitle)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Amount (ml)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    TextField("Enter ml", text: $valueText)
                        .keyboardType(.numberPad)
                        .focused($isFocused)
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

                Button(action: onSave) {
                    AIscendButtonLabel(title: buttonTitle, leadingSymbol: "checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .opacity(canSave ? 1 : 0.5)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { isFocused = true }
        }
        .presentationDetents([.fraction(0.52)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground(.ultraThinMaterial)
    }
}

#Preview("Hydration Tracking") {
    HydrationTrackingPreviewContainer()
}

private struct HydrationTrackingPreviewContainer: View {
    @StateObject private var store = HydrationTrackingStore(
        defaults: UserDefaults(suiteName: "HydrationTrackingPreview-\(UUID().uuidString)") ?? .standard,
        userID: "preview-\(UUID().uuidString)",
        syncsExternally: false
    )

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                HydrationTrackingView(
                    store: store,
                    electrolyteStore: store.electrolytes,
                    onOpenElectrolytes: {},
                    onOpenChat: { _ in }
                )
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard store.todayDrinkLogs().isEmpty else { return }
            store.addWater(amountMl: 500)
            if let coffee = DrinkLibrary.shared.drink(id: "black-coffee") {
                store.logDrink(coffee, amountMl: 240)
            }
            store.electrolytes.addPreset(store.electrolytes.defaultPreset)
        }
    }
}
