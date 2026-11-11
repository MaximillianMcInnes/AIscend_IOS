//
//  RoutineHomeComponents.swift
//  AIscend
//
//  Building blocks for the Routine tab: greeting header, week strip, inline
//  trackers and the reminders sheet.
//

import SwiftUI
import UserNotifications
import UIKit

enum RoutineHomePalette {
    static let sunrise = Color(hex: "F2A65A")
    static let moon = Color(hex: "A39BFF")
    static let water = Color(hex: "5AB0FF")
    static let electrolyte = Color(hex: "6FD6A8")
    static let nutrition = Color(hex: "F28C6B")
    static let flame = Color(hex: "FF8A4C")
    static let routinePurple = Color(hex: "8B5CF6")
    static let routinePurpleLight = Color(hex: "C4B5FD")
    static let routinePurpleDeep = Color(hex: "5B21B6")
    static let card = Color(hex: "1A1132")
    static let cardStroke = Color.white.opacity(0.07)
}

private struct RoutineHomeCardModifier: ViewModifier {
    var padding: CGFloat = AIscendTheme.Spacing.medium
    var radius: CGFloat = 26

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoutineHomePalette.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(RoutineHomePalette.cardStroke, lineWidth: 1)
            )
    }
}

extension View {
    func routineHomeCard(padding: CGFloat = AIscendTheme.Spacing.medium, radius: CGFloat = 26) -> some View {
        modifier(RoutineHomeCardModifier(padding: padding, radius: radius))
    }
}

struct RoutineHomeSectionTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            if let detail {
                Text(detail)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            Spacer(minLength: 0)
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// A thin ring used by every tracker card.
struct RoutineHomeRing: View {
    let progress: Double
    let tint: Color
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: progress)
        }
    }
}

// MARK: - Header

struct RoutineHomeHeader: View {
    let name: String
    let streakDays: Int
    let remindersOn: Bool
    let onOpenReminders: () -> Void
    let onOpenStreak: () -> Void

    private var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? ""
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                // First name only, and allowed to wrap, so it is never cut to "Clim…".
                Text(firstName.isEmpty ? greeting : "\(greeting), \(firstName)")
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)

            Spacer(minLength: 0)

            Button(action: onOpenStreak) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(streakDays > 0 ? RoutineHomePalette.flame : AIscendTheme.Colors.textMuted)
                    Text("\(streakDays)")
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Capsule().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(streakDays) day streak. Open streak history")

            Button(action: onOpenReminders) {
                Image(systemName: remindersOn ? "bell.fill" : "bell")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(alignment: .topTrailing) {
                        if !remindersOn {
                            Circle()
                                .fill(RoutineHomePalette.flame)
                                .frame(width: 9, height: 9)
                                .offset(x: -3, y: 3)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(remindersOn ? "Reminders on. Edit reminders" : "Set up reminders")
            .accessibilityIdentifier("routine-reminders-button")
        }
    }
}

// MARK: - Week strip

struct RoutineWeekDayProgress: Identifiable {
    let date: Date
    let progress: Double
    var id: Date { date }
}

struct RoutineWeekProgressStrip: View {
    let days: [RoutineWeekDayProgress]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                let isToday = Calendar.current.isDateInToday(day.date)
                let isFuture = day.date > .now && !isToday
                VStack(spacing: 7) {
                    Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                    RoutineDayFillRing(
                        progress: isFuture ? 0 : day.progress,
                        dayNumber: day.date.formatted(.dateTime.day()),
                        isToday: isToday,
                        isFuture: isFuture
                    )
                    .frame(width: 40, height: 40)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide))), \(Int((day.progress * 100).rounded())) percent complete")
            }
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.small)
    }
}

/// A day in the week strip: a purple ring that closes as the routine is done, with
/// purple liquid rising from the bottom to the same level. A finished day glows.
struct RoutineDayFillRing: View {
    let progress: Double
    let dayNumber: String
    var isToday = false
    var isFuture = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clamped: Double { min(max(progress, 0), 1) }
    private var isComplete: Bool { clamped >= 0.999 }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(isFuture ? 0.03 : 0.06))

            // Liquid fill, clipped to the inside of the ring.
            RoutineLiquidFillShape(level: clamped)
                .fill(
                    LinearGradient(
                        colors: [RoutineHomePalette.routinePurpleLight, RoutineHomePalette.routinePurple, RoutineHomePalette.routinePurpleDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .opacity(isComplete ? 1 : 0.78)
                .clipShape(Circle().inset(by: 3.5))
                .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.8), value: clamped)

            Circle()
                .stroke(isToday ? Color.white.opacity(0.22) : Color.white.opacity(0.08), lineWidth: 3)

            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    AngularGradient(
                        colors: [RoutineHomePalette.routinePurpleLight, RoutineHomePalette.routinePurple, RoutineHomePalette.routinePurpleLight],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: RoutineHomePalette.routinePurple.opacity(clamped > 0 ? 0.7 : 0), radius: 4)
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85), value: clamped)

            Text(dayNumber)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(isFuture ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                .shadow(color: .black.opacity(clamped > 0.35 ? 0.35 : 0), radius: 2, y: 1)
                .monospacedDigit()
        }
        .padding(isToday ? 0 : 1)
        .overlay {
            if isToday {
                Circle()
                    .stroke(Color.white.opacity(0.9), lineWidth: 1.5)
                    .padding(-3)
            }
        }
        .shadow(color: RoutineHomePalette.routinePurple.opacity(isComplete ? 0.65 : 0), radius: isComplete ? 9 : 0)
    }
}

/// Fills from the bottom up to `level` (0...1) with a soft wave on the surface.
private struct RoutineLiquidFillShape: Shape {
    var level: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard level > 0 else { return path }
        guard level < 0.999 else { return Path(rect) }

        let surfaceY = rect.maxY - rect.height * level
        // Calmer wave near empty/full so the surface never pokes outside the circle.
        let amplitude = rect.height * 0.05 * sin(.pi * level)
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: surfaceY))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: surfaceY),
            control1: CGPoint(x: rect.minX + rect.width * 0.35, y: surfaceY - amplitude),
            control2: CGPoint(x: rect.minX + rect.width * 0.65, y: surfaceY + amplitude)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Trackers

struct RoutineElectrolyteTrackerCard: View {
    let progress: Double
    let stateTitle: String
    let presetTitle: String
    let onQuickAdd: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onOpen) {
                VStack(spacing: AIscendTheme.Spacing.small) {
                    RoutineTrackerCardTitle(symbol: "bolt.heart.fill", title: "Electrolytes", tint: RoutineHomePalette.electrolyte)
                    ZStack {
                        RoutineHomeRing(progress: progress, tint: RoutineHomePalette.electrolyte, lineWidth: 9)
                        VStack(spacing: 0) {
                            Text("\(Int((min(progress, 1) * 100).rounded()))%")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text("of target")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                    .frame(width: 100, height: 100)
                    Text(stateTitle)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Electrolytes, \(Int((min(progress, 1) * 100).rounded())) percent of target, \(stateTitle)")
            .accessibilityHint("Opens electrolyte tracking")

            Button(action: onQuickAdd) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                    Text(presetTitle)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundStyle(RoutineHomePalette.electrolyte)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
            .accessibilityLabel("Log \(presetTitle)")
        }
        .routineHomeCard(padding: 14)
        .accessibilityIdentifier("routine-electrolyte-card")
    }
}

/// Calories eaten and burned today, read from Apple Health (MyFitnessPal, Lose It!, etc. write
/// food there). AIscend no longer logs meals itself.
struct RoutineHealthCaloriesRow: View {
    let isConnected: Bool
    let isAvailable: Bool
    let eaten: Int
    let burned: Int
    let onConnect: () -> Void

    @Environment(\.openURL) private var openURL

    private var progress: Double { burned > 0 ? Double(eaten) / Double(burned) : 0 }

    private var subtitle: String {
        guard isConnected else { return "Connect Apple Health to see calories" }
        if eaten == 0 && burned == 0 { return "Nothing in Apple Health yet today" }
        if eaten == 0 { return "No food logged in Apple Health" }
        let net = eaten - burned
        return net >= 0 ? "\(net.formatted()) kcal surplus" : "\((-net).formatted()) kcal deficit"
    }

    var body: some View {
        Button {
            if isConnected {
                if let url = URL(string: "x-apple-health://") { openURL(url) }
            } else {
                onConnect()
            }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoutineHomeRing(progress: progress, tint: RoutineHomePalette.nutrition, lineWidth: 5)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(RoutineHomePalette.nutrition)
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Calories")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 0)

                if isConnected {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(eaten.formatted())
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                        Text("/ \(burned.formatted()) burned")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .fixedSize()
                } else if isAvailable {
                    Text("Connect")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(RoutineHomePalette.nutrition)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(RoutineHomePalette.nutrition.opacity(0.14)))
                }
            }
            .routineHomeCard(padding: 14, radius: 22)
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
        .disabled(!isAvailable)
        .accessibilityLabel(isConnected
            ? "Calories from Apple Health, \(eaten) eaten, \(burned) burned"
            : "Connect Apple Health for calories")
        .accessibilityIdentifier("routine-health-calories-row")
    }
}

/// The in-app calorie tracker was removed; clears any reminders it had scheduled.
enum CalorieReminderCleanup {
    static func removeLegacyReminders() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "aiscend.nutrition.calorie.midday",
            "aiscend.nutrition.calorie.evening",
            "aiscend.nutrition.calorie.midday.next",
            "aiscend.nutrition.calorie.evening.next"
        ])
    }
}

private struct RoutineTrackerCardTitle: View {
    let symbol: String
    let title: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(Circle().fill(tint.opacity(0.14)))
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Reminders

struct RoutineRemindersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @Binding var preferences: RoutineReminderPreferences
    let authorizationState: NotificationManager.AuthorizationState
    let onRequestPermission: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                if authorizationState == .denied {
                    Section {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        } label: {
                            Label("Notifications are off for AIscend. Open Settings to allow them.", systemImage: "bell.slash.fill")
                                .foregroundStyle(RoutineHomePalette.sunrise)
                        }
                    }
                }

                Section {
                    reminderToggle(
                        "Morning skin care",
                        symbol: "sun.max.fill",
                        tint: RoutineHomePalette.sunrise,
                        isOn: $preferences.skinCareMorningEnabled
                    )
                    if preferences.skinCareMorningEnabled {
                        timePicker("Time", minutes: $preferences.skinCareMorningMinutes)
                    }
                    reminderToggle(
                        "Evening skin care",
                        symbol: "moon.stars.fill",
                        tint: RoutineHomePalette.moon,
                        isOn: $preferences.skinCareEveningEnabled
                    )
                    if preferences.skinCareEveningEnabled {
                        timePicker("Time", minutes: $preferences.skinCareEveningMinutes)
                    }
                } header: {
                    Text("Skin care")
                } footer: {
                    Text("Tapping the reminder opens the guided session. Today's reminder is skipped once that routine is done.")
                }

                Section {
                    reminderToggle(
                        "Water reminders",
                        symbol: "drop.fill",
                        tint: RoutineHomePalette.water,
                        isOn: $preferences.waterEnabled
                    )
                    if preferences.waterEnabled {
                        timePicker("From", minutes: $preferences.waterStartMinutes)
                        timePicker("Until", minutes: $preferences.waterEndMinutes)
                        Picker("Every", selection: $preferences.waterIntervalHours) {
                            Text("2 hours").tag(2)
                            Text("3 hours").tag(3)
                            Text("4 hours").tag(4)
                        }
                    }
                } header: {
                    Text("Hydration")
                } footer: {
                    if preferences.waterEnabled {
                        Text("Reminds at \(preferences.waterSlotMinutes.map(RoutineReminderClock.label).joined(separator: ", ")). Stops for the day once you hit your target.")
                    }
                }

                Section {
                    reminderToggle(
                        "\"Remind me later\" alerts",
                        symbol: "clock.arrow.circlepath",
                        tint: AIscendTheme.Colors.accentGlow,
                        isOn: $preferences.taskRemindersEnabled
                    )
                } footer: {
                    Text("When you snooze a routine task, you'll get a nudge an hour later.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onChange(of: preferences) { oldValue, newValue in
                preferences.hasConfigured = true
                if !oldValue.anyScheduledEnabled && newValue.anyScheduledEnabled {
                    onRequestPermission()
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func reminderToggle(_ title: String, symbol: String, tint: Color, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn.animation()) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
        }
        .tint(tint)
    }

    private func timePicker(_ title: String, minutes: Binding<Int>) -> some View {
        DatePicker(
            title,
            selection: Binding(
                get: { RoutineReminderClock.date(minutes: minutes.wrappedValue) },
                set: { minutes.wrappedValue = RoutineReminderClock.minutes(from: $0) }
            ),
            displayedComponents: .hourAndMinute
        )
    }
}
