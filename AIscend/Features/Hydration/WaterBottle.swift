//
//  WaterBottle.swift
//  AIscend
//
//  Hydration as a bottle that fills as drinks are logged. The fill, the numbers
//  and the VoiceOver description all read the same summary value (hydration
//  credit against today's target), so they can't disagree.
//
//  Cendi cheers progress up to the target and then stops pushing: once the
//  bottle is full, extra logs get no celebration.
//

import SwiftUI
import UIKit

// MARK: - Target and dialogue

enum WaterTargetSource: Equatable {
    case userSet
    case bodySize
    case starting

    init(profile: HydrationGoalProfile) {
        if profile.manualTargetMl != nil {
            self = .userSet
        } else if profile.usesBodySize {
            self = .bodySize
        } else {
            self = .starting
        }
    }

    var caption: String {
        switch self {
        case .userSet: "The target you set."
        case .bodySize: "Suggested from your weight and activity. An estimate, not a rule."
        case .starting: "A starting estimate. Set your own; needs vary from person to person."
        }
    }
}

/// The general guidance behind the suggestion, checked on 2026-11-03.
enum WaterGuidanceSource {
    static let publisher = "NHS"
    static let title = "Water, drinks and hydration"
    static let url = URL(string: "https://www.nhs.uk/live-well/eat-well/food-guidelines-and-food-labels/water-drinks-nutrition/")!
    static let summary = "The NHS gives 6 to 8 glasses of fluid a day as a general guide, and says you may need more in hot weather or during long periods of activity. Water, lower-fat milk and lower-sugar drinks, including tea and coffee, all count."
}

enum WaterBottleDialogue {
    /// Fraction of the target, 0... (can exceed 1).
    static func line(creditMl: Int, targetMl: Int, justAddedMl: Int?, justReachedTarget: Bool, unit: WaterUnit) -> CendiLine {
        let fraction = targetMl > 0 ? Double(creditMl) / Double(targetMl) : 0
        if justReachedTarget {
            return CendiLine(text: "Bottle full! That’s your target. No need to keep going today.", mood: .celebrating)
        }
        if fraction >= 1.5 {
            return CendiLine(text: "That’s well past your target. More isn’t better, so just sip when you’re thirsty.", mood: .happy)
        }
        if fraction >= 1 {
            return CendiLine(text: "Bottle’s full for today. Drink when you’re thirsty, no pushing from me.", mood: .proud)
        }
        if creditMl == 0 {
            return CendiLine(text: "Empty bottle, fresh day. First sip whenever you’re ready.", mood: .happy)
        }
        let remaining = WaterUnitFormatter.format(ml: max(targetMl - creditMl, 0), unit: unit)
        if let added = justAddedMl {
            let amount = WaterUnitFormatter.format(ml: added, unit: unit)
            let seed = creditMl / 50
            if fraction >= 0.8 {
                return CendiLine(text: "Nearly full. \(remaining) to go, if you want it.", mood: .proud)
            }
            if fraction >= 0.5 {
                return CendiLine(text: ["Past halfway. Nice and easy.", "Over half! The bottle’s looking good."][seed % 2], mood: .happy)
            }
            return CendiLine(text: ["Glug. \(amount) in.", "Splash! \(amount) logged.", "\(amount) in the bottle. Lovely."][seed % 3], mood: .happy)
        }
        return CendiLine(text: "\(remaining) to your target. No rush.", mood: .curious)
    }
}

// MARK: - Shapes

struct WaterBottleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let neckWidth = w * 0.42
        let neckTop = h * 0.06
        let shoulder = h * 0.24
        let neckLeft = rect.midX - neckWidth / 2
        let neckRight = rect.midX + neckWidth / 2
        let radius = w * 0.2
        var path = Path()
        path.move(to: CGPoint(x: neckLeft, y: rect.minY + neckTop))
        path.addLine(to: CGPoint(x: neckRight, y: rect.minY + neckTop))
        path.addLine(to: CGPoint(x: neckRight, y: rect.minY + h * 0.13))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + shoulder), control: CGPoint(x: rect.maxX, y: rect.minY + h * 0.14))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + shoulder))
        path.addQuadCurve(to: CGPoint(x: neckLeft, y: rect.minY + h * 0.13), control: CGPoint(x: rect.minX, y: rect.minY + h * 0.14))
        path.closeSubpath()
        return path
    }
}

/// Water up to `level` (0...1 of the bottle's height) with a gentle wave on top.
struct WaterFillShape: Shape {
    var level: CGFloat
    var phase: CGFloat
    var amplitude: CGFloat

    var animatableData: CGFloat {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(max(level, 0), 1)
        guard clamped > 0 else { return Path() }
        let surface = rect.maxY - rect.height * clamped
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: surface))
        let steps = 24
        for step in 0...steps {
            let x = rect.minX + rect.width * CGFloat(step) / CGFloat(steps)
            let angle = CGFloat(step) / CGFloat(steps) * .pi * 2 + phase
            path.addLine(to: CGPoint(x: x, y: surface + sin(angle) * amplitude))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Graphic

struct WaterBottleGraphic: View {
    /// 0...1, already clamped by the caller's summary.
    let fraction: Double
    var isFull = false
    /// Bumps on each log so the water sloshes briefly, then rests.
    var sloshToken = 0
    var celebrationToken = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sloshing = false
    @State private var bubblesUp = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                WaterBottleShape()
                    .fill(Color.white.opacity(0.06))

                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !sloshing || reduceMotion)) { context in
                    let phase = reduceMotion ? 0 : CGFloat(context.date.timeIntervalSinceReferenceDate * 3)
                    WaterFillShape(level: CGFloat(fraction), phase: phase, amplitude: sloshing && !reduceMotion ? 5 : 2)
                        .fill(
                            LinearGradient(
                                colors: isFull
                                    ? [Color(hex: "7FE7FF"), Color(hex: "3BA7FF")]
                                    : [Color(hex: "5CC8FF"), Color(hex: "2B6CFF")],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
                .clipShape(WaterBottleShape())

                // The distinctive "bottle full" moment: bubbles rise through the water.
                if bubblesUp {
                    ZStack {
                    ForEach(0..<9, id: \.self) { index in
                        Circle()
                            .fill(Color.white.opacity(0.7))
                            .frame(width: CGFloat(4 + index % 3 * 3))
                            .position(
                                x: size.width * (0.2 + 0.075 * CGFloat(index)),
                                y: size.height * 0.2
                            )
                            .transition(.asymmetric(insertion: .offset(y: size.height * 0.7).combined(with: .opacity), removal: .opacity))
                    }
                    }
                    .clipShape(WaterBottleShape())
                }

                ForEach([0.25, 0.5, 0.75], id: \.self) { mark in
                    Rectangle()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: size.width * 0.16, height: 1.5)
                        .position(x: size.width * 0.86, y: size.height * (1 - mark))
                }

                WaterBottleShape()
                    .stroke(isFull ? Color(hex: "7FE7FF") : Color.white.opacity(0.35), lineWidth: isFull ? 3 : 2)
                    .shadow(color: isFull ? Color(hex: "7FE7FF").opacity(0.6) : .clear, radius: 10)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(isFull ? Color(hex: "7FE7FF") : AIscendTheme.Colors.accentGlow)
                    .frame(width: size.width * 0.5, height: size.height * 0.07)
                    .position(x: size.width / 2, y: size.height * 0.035)
            }
        }
        .aspectRatio(0.55, contentMode: .fit)
        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.75), value: fraction)
        .onChange(of: sloshToken) { _, _ in
            guard !reduceMotion else { return }
            sloshing = true
            Task {
                try? await Task.sleep(for: .seconds(2.2))
                sloshing = false
            }
        }
        .onChange(of: celebrationToken) { _, _ in
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.2)) { bubblesUp = true }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeIn(duration: 0.4)) { bubblesUp = false }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Hero

/// The water bottle with Cendi beside it: quick add, custom amounts, undo,
/// target source and settings. Used at the top of the hydration page.
struct WaterBottleHero: View {
    @ObservedObject var store: HydrationTrackingStore
    var waterReminderEnabled: Bool?
    var onSetWaterReminder: ((Bool) -> Void)?
    var onReachedTarget: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var prefs = WaterDisplayPreferences.load()
    @State private var lastAdded: (id: String, ml: Int)?
    @State private var justReached = false
    @State private var cendiEvent: CendiEvent?
    @State private var sloshToken = 0
    @State private var celebrationToken = 0
    @State private var glance = 0
    @State private var showingSettings = false
    @State private var showingCustom = false
    /// Re-read at local midnight so a bottle left open rolls over to the new day.
    @State private var dayKey = PlanDay.key(for: .now)

    private var summary: HydrationDaySummary { store.todayHydrationSummary }

    private static let glancePoints = [CGPoint(x: -0.85, y: -0.4), CGPoint(x: -0.85, y: 0.35), CGPoint(x: -0.6, y: 0.7), CGPoint(x: 0, y: 0)]

    var body: some View {
        let summary = summary
        let fraction = summary.targetHydrationMl > 0 ? min(Double(summary.hydrationCreditMl) / Double(summary.targetHydrationMl), 1) : 0
        let line = WaterBottleDialogue.line(
            creditMl: summary.hydrationCreditMl,
            targetMl: summary.targetHydrationMl,
            justAddedMl: lastAdded?.ml,
            justReachedTarget: justReached,
            unit: prefs.unit
        )

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                WaterBottleGraphic(
                    fraction: fraction,
                    isFull: summary.hasReachedGoal,
                    sloshToken: sloshToken,
                    celebrationToken: celebrationToken
                )
                .frame(height: 210)
                .accessibilityElement()
                .accessibilityLabel("Water bottle")
                .accessibilityValue(accessibilityValue(summary))
                .accessibilityIdentifier("water-bottle")

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    CendiView(
                        mood: line.mood,
                        size: 66,
                        role: .water,
                        event: cendiEvent,
                        lookAt: reduceMotion ? CGPoint(x: -0.8, y: 0.2) : Self.glancePoints[glance % Self.glancePoints.count]
                    )
                    Text(line.text)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Cendi: \(line.text)")
                    VStack(alignment: .leading, spacing: 0) {
                        Text(WaterUnitFormatter.format(ml: summary.hydrationCreditMl, unit: prefs.unit))
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                        Text("of \(WaterUnitFormatter.format(ml: summary.targetHydrationMl, unit: prefs.unit)) target")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .monospacedDigit()
                    }
                    .accessibilityHidden(true)
                }
            }

            quickAdd(summary)

            HStack(alignment: .top, spacing: 6) {
                Text(WaterTargetSource(profile: store.goalProfile).caption + (summary.logs.contains { !store.goalEngine.isWaterLog($0) } ? " Other drinks count by their water content." : ""))
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { showingSettings = true } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .accessibilityLabel("Bottle settings: target, units, sizes and reminders")
                .accessibilityIdentifier("water-settings")
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "13204A"), Color(hex: "140B2A")], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color(hex: "5CC8FF").opacity(0.25), lineWidth: 1))
        )
        .sheet(isPresented: $showingSettings) {
            WaterBottleSettingsSheet(
                store: store,
                prefs: $prefs,
                reminderEnabled: waterReminderEnabled,
                onSetReminder: onSetWaterReminder
            )
        }
        .sheet(isPresented: $showingCustom) {
            WaterCustomAmountSheet(unit: prefs.unit) { ml in add(ml) }
        }
        .task(id: reduceMotion) {
            // Cendi glances around the bottle every few seconds while it's on screen.
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.6))
                glance += 1
            }
        }
        .task(id: dayKey) {
            let calendar = Calendar.current
            guard let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)) else { return }
            try? await Task.sleep(for: .seconds(max(midnight.timeIntervalSinceNow, 1) + 1))
            guard !Task.isCancelled else { return }
            lastAdded = nil
            justReached = false
            dayKey = PlanDay.key(for: .now)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            let today = PlanDay.key(for: .now)
            if today != dayKey {
                lastAdded = nil
                justReached = false
                dayKey = today
            }
        }
    }

    private func quickAdd(_ summary: HydrationDaySummary) -> some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(prefs.servingsMl, id: \.self) { ml in
                    Button { add(ml) } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .heavy))
                            Text(WaterUnitFormatter.format(ml: ml, unit: prefs.unit))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color(hex: "5CC8FF").opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(WaterUnitFormatter.format(ml: ml, unit: prefs.unit)) of water")
                }
                Button { showingCustom = true } label: {
                    Text("Custom")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a custom amount")
                .accessibilityIdentifier("water-custom")
            }

            if let lastAdded, store.todayDrinkLogs().contains(where: { $0.id == lastAdded.id }) {
                Button(action: undoLastAdd) {
                    Label("Undo \(WaterUnitFormatter.format(ml: lastAdded.ml, unit: prefs.unit))", systemImage: "arrow.uturn.backward")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("water-undo")
            }
        }
    }

    private func accessibilityValue(_ summary: HydrationDaySummary) -> String {
        let percent = summary.targetHydrationMl > 0 ? Int((Double(summary.hydrationCreditMl) / Double(summary.targetHydrationMl) * 100).rounded()) : 0
        return "\(WaterUnitFormatter.format(ml: summary.hydrationCreditMl, unit: prefs.unit)) of \(WaterUnitFormatter.format(ml: summary.targetHydrationMl, unit: prefs.unit)) target, \(percent) percent\(summary.hasReachedGoal ? ", target reached" : "")"
    }

    private func add(_ ml: Int) {
        let wasFull = summary.hasReachedGoal
        guard let entry = store.addWater(amountMl: ml) else { return }
        lastAdded = (entry.id, ml)
        sloshToken += 1
        let isFull = store.todayHydrationSummary.hasReachedGoal
        justReached = !wasFull && isFull
        if justReached {
            celebrationToken += 1
            cendiEvent = CendiEvent(.routineComplete)
            AIscendHaptics.success()
            onReachedTarget?()
        } else if !wasFull {
            cendiEvent = CendiEvent(.smallSuccess)
            AIscendSound.pour(fill: store.todayHydrationSummary.dailyGoalProgress)
            AIscendHaptics.lightTap()
        } else {
            // Past the target: log it quietly, no reward for drinking more.
            AIscendHaptics.selection()
        }
        UIAccessibility.post(notification: .announcement, argument: accessibilityValue(store.todayHydrationSummary))
    }

    private func undoLastAdd() {
        guard let lastAdded, let entry = store.todayDrinkLogs().first(where: { $0.id == lastAdded.id }) else { return }
        store.deleteLog(entry)
        store.dismissUndo()
        self.lastAdded = nil
        justReached = false
        sloshToken += 1
        AIscendSound.undo.play()
        AIscendHaptics.selection()
        UIAccessibility.post(notification: .announcement, argument: "Removed. \(accessibilityValue(store.todayHydrationSummary))")
    }
}

// MARK: - Compact tracker card

/// The bottle on the Tracking page: one-tap add of the first serving, undo, and open.
struct WaterBottleTrackerCard: View {
    @ObservedObject var store: HydrationTrackingStore
    let onOpen: () -> Void
    var onReachedTarget: (() -> Void)?

    @State private var prefs = WaterDisplayPreferences.load()
    @State private var lastAdded: String?
    @State private var sloshToken = 0
    @State private var celebrationToken = 0

    var body: some View {
        let summary = store.todayHydrationSummary
        let fraction = summary.targetHydrationMl > 0 ? min(Double(summary.hydrationCreditMl) / Double(summary.targetHydrationMl), 1) : 0
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            WaterBottleGraphic(fraction: fraction, isFull: summary.hasReachedGoal, sloshToken: sloshToken, celebrationToken: celebrationToken)
                .frame(height: 112)
                .accessibilityElement()
                .accessibilityLabel("Water bottle")
                .accessibilityValue("\(WaterUnitFormatter.format(ml: summary.hydrationCreditMl, unit: prefs.unit)) of \(WaterUnitFormatter.format(ml: summary.targetHydrationMl, unit: prefs.unit)) target")

            VStack(alignment: .leading, spacing: 6) {
                Text("Water")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("\(WaterUnitFormatter.format(ml: summary.hydrationCreditMl, unit: prefs.unit)) / \(WaterUnitFormatter.format(ml: summary.targetHydrationMl, unit: prefs.unit))")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityHidden(true)
                Text(summary.hasReachedGoal ? "Target reached. No need for more." : "\(WaterUnitFormatter.format(ml: summary.remainingMl, unit: prefs.unit)) to go")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                HStack(spacing: 8) {
                    Button {
                        let wasFull = summary.hasReachedGoal
                        lastAdded = store.addWater(amountMl: prefs.primaryServingMl)?.id
                        sloshToken += 1
                        if !wasFull && store.todayHydrationSummary.hasReachedGoal {
                            celebrationToken += 1
                            AIscendHaptics.success()
                            onReachedTarget?()
                        } else {
                            if !wasFull { AIscendSound.pour(fill: store.todayHydrationSummary.dailyGoalProgress) }
                            AIscendHaptics.lightTap()
                        }
                    } label: {
                        Label(WaterUnitFormatter.format(ml: prefs.primaryServingMl, unit: prefs.unit), systemImage: "plus")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .background(Color(hex: "5CC8FF").opacity(0.18), in: Capsule())
                    }
                    .accessibilityLabel("Add \(WaterUnitFormatter.format(ml: prefs.primaryServingMl, unit: prefs.unit)) of water")
                    .accessibilityIdentifier("tracker-water-add")

                    if let lastAdded, let entry = store.todayDrinkLogs().first(where: { $0.id == lastAdded }) {
                        Button {
                            store.deleteLog(entry)
                            store.dismissUndo()
                            self.lastAdded = nil
                            sloshToken += 1
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.07), in: Circle())
                        }
                        .accessibilityLabel("Undo last water")
                    }
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button(action: onOpen) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Open water tracker")
        }
        .routineHomeCard()
        .onAppear { prefs = WaterDisplayPreferences.load() }
        .accessibilityIdentifier("tracker-water")
    }
}

// MARK: - Sheets

struct WaterCustomAmountSheet: View {
    let unit: WaterUnit
    let onAdd: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    static let maximumMl = 2_000

    private var parsedMl: Int? {
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), value > 0 else { return nil }
        let ml = unit == .ml ? Int(value.rounded()) : WaterUnitFormatter.ml(fromOunces: value)
        return (1...Self.maximumMl).contains(ml) ? ml : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Amount", text: $text)
                            .keyboardType(.decimalPad)
                            .focused($focused)
                            .accessibilityLabel("Amount in \(unit.title.lowercased())")
                        Text(unit == .ml ? "ml" : "oz").foregroundStyle(.secondary)
                    }
                } footer: {
                    if !text.isEmpty, parsedMl == nil {
                        Text("Enter an amount up to \(WaterUnitFormatter.format(ml: Self.maximumMl, unit: unit)) per entry.")
                            .foregroundStyle(AIscendTheme.Colors.warning)
                    }
                }
            }
            .navigationTitle("Custom amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let parsedMl else { return }
                        onAdd(parsedMl)
                        dismiss()
                    }
                    .disabled(parsedMl == nil)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}

struct WaterBottleSettingsSheet: View {
    @ObservedObject var store: HydrationTrackingStore
    @Binding var prefs: WaterDisplayPreferences
    let reminderEnabled: Bool?
    let onSetReminder: ((Bool) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var reminderOn = false

    private var unitStepMl: Int { prefs.unit == .ml ? 50 : 59 }

    var body: some View {
        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Units", selection: Binding(
                        get: { prefs.unit },
                        set: { unit in
                            let isDefaultServings = prefs.servingsMl == WaterDisplayPreferences.defaults(for: prefs.unit).servingsMl
                            prefs.unit = unit
                            if isDefaultServings { prefs.servingsMl = WaterDisplayPreferences.defaults(for: unit).servingsMl }
                            prefs.save()
                        }
                    )) {
                        ForEach(WaterUnit.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Stepper(
                        "Target: \(WaterUnitFormatter.format(ml: store.target(), unit: prefs.unit))",
                        value: Binding(
                            get: { store.goalProfile.manualTargetMl ?? store.target() },
                            set: { store.setTarget($0) }
                        ),
                        in: HydrationGoalProfile.minimumTargetMl...HydrationGoalProfile.maximumTargetMl,
                        step: unitStepMl * 2
                    )
                    .accessibilityIdentifier("water-target-stepper")
                    if store.goalProfile.manualTargetMl != nil {
                        Button("Use the suggested target instead") { store.clearManualTarget() }
                    }
                } header: {
                    Text("Daily target")
                } footer: {
                    Text(WaterTargetSource(profile: store.goalProfile).caption)
                }

                Section {
                    ForEach(prefs.servingsMl.indices, id: \.self) { index in
                        Stepper(
                            "Button \(index + 1): \(WaterUnitFormatter.format(ml: prefs.servingsMl[index], unit: prefs.unit))",
                            value: Binding(
                                get: { prefs.servingsMl[index] },
                                set: { prefs.servingsMl[index] = $0; prefs.save() }
                            ),
                            in: 50...WaterCustomAmountSheet.maximumMl,
                            step: unitStepMl
                        )
                    }
                } header: {
                    Text("Quick-add sizes")
                }

                if let onSetReminder {
                    Section {
                        Toggle("Water reminders", isOn: Binding(
                            get: { reminderOn },
                            set: { reminderOn = $0; onSetReminder($0) }
                        ))
                    } footer: {
                        Text("Optional. They stop for the day once you reach your target. Times are in Routine › Reminders.")
                    }
                }

                Section("About the target") {
                    Text(WaterGuidanceSource.summary)
                        .font(.footnote)
                    Link(destination: WaterGuidanceSource.url) {
                        Label("\(WaterGuidanceSource.publisher): \(WaterGuidanceSource.title)", systemImage: "link")
                    }
                    Text("If a health condition or medication affects how much you should drink, follow your doctor’s advice over any number here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Water bottle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { reminderOn = reminderEnabled ?? false }
        }
        .preferredColorScheme(.dark)
    }
}
