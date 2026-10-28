//
//  RoutineHomeComponents.swift
//  AIscend
//
//  Building blocks for the Routine tab's Today page: greeting header, week
//  strip, skin care launch cards, inline trackers, insights link and the
//  reminders sheet.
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

// MARK: - 9-day kickstart

struct RoutineKickstartCard: View {
    let currentStreak: Int
    let checkedInToday: Bool
    let onOpenStreak: () -> Void

    private var goal: Int { KickstartChallenge.goalDays }
    private var completed: Int { KickstartChallenge.completedDays(currentStreak: currentStreak) }
    private var today: Int { KickstartChallenge.currentDay(currentStreak: currentStreak, checkedInToday: checkedInToday) }

    private var subtitle: String {
        if checkedInToday {
            return completed >= goal - 1
                ? "Day \(today) locked. Tomorrow finishes the kickstart."
                : "Day \(today) locked. Come back tomorrow for day \(today + 1)."
        }
        return "Finish one step today to lock day \(today). Day \(goal) earns a streak freeze."
    }

    var body: some View {
        Button(action: onOpenStreak) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(goal)-day kickstart")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer(minLength: 0)
                    Text("Day \(today) of \(goal)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                }

                HStack(spacing: 6) {
                    ForEach(1...goal, id: \.self) { day in
                        dayDot(day)
                    }
                }

                Text(subtitle)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // No panel: it's context for the plan below, not a second thing to do.
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal)-day kickstart. \(completed) of \(goal) days done. \(subtitle)")
        .accessibilityIdentifier("routine-kickstart-card")
    }

    @ViewBuilder
    private func dayDot(_ day: Int) -> some View {
        let isDone = day <= completed
        let isToday = !checkedInToday && day == today
        Capsule()
            .fill(isDone ? RoutineHomePalette.flame : Color.white.opacity(0.10))
            .overlay(
                Capsule().stroke(RoutineHomePalette.flame, lineWidth: isToday ? 1.5 : 0)
            )
            .frame(maxWidth: .infinity)
            .frame(height: 8)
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

// MARK: - Skin care

struct RoutineSkinCareLaunchCard: View {
    let period: SkinCareSessionPeriod
    let timeLabel: String
    let completed: Int
    let total: Int
    let isSuggestedNow: Bool
    let isPersonalised: Bool
    let action: () -> Void

    private var isDone: Bool { total > 0 && completed >= total }
    private var progress: Double { total > 0 ? Double(completed) / Double(total) : 0 }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(alignment: .top) {
                    Image(systemName: period.symbol)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(period.tint)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(period.tint.opacity(0.14)))
                    Spacer(minLength: 0)
                    if isSuggestedNow && !isDone {
                        Text("Now")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(period.tint))
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(period.shortTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("\(timeLabel), \(isPersonalised ? "personalised" : "general")")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                HStack(spacing: 4) {
                    ForEach(0..<max(total, 1), id: \.self) { index in
                        Capsule()
                            .fill(index < completed ? AnyShapeStyle(period.tint) : AnyShapeStyle(Color.white.opacity(0.1)))
                            .frame(height: 5)
                    }
                }

                HStack {
                    Text(isDone ? "Done today" : completed > 0 ? "Continue" : "Start")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Spacer(minLength: 0)
                    Image(systemName: isDone ? "checkmark" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(isDone ? AIscendTheme.Colors.textSecondary : Color.black)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(Capsule().fill(isDone ? AnyShapeStyle(Color.white.opacity(0.07)) : AnyShapeStyle(Color.white)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .routineHomeCard(padding: 14)
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(isSuggestedNow && !isDone ? period.tint.opacity(0.35) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.94))
        .accessibilityLabel("\(period.title), \(completed) of \(total) steps done")
        .accessibilityHint("Opens the guided skin care session")
        .accessibilityIdentifier("routine-skincare-\(period.rawValue)")
    }
}

/// One skin care session as a row inside Today's plan: progress ring, time, and start.
struct RoutineSkinCarePlanRow: View {
    let period: SkinCareSessionPeriod
    let timeLabel: String
    let completed: Int
    let total: Int
    let isPersonalised: Bool
    let action: () -> Void

    private var isDone: Bool { total > 0 && completed >= total }
    private var progress: Double { total > 0 ? Double(completed) / Double(total) : 0 }

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoutineHomeRing(progress: progress, tint: period.tint, lineWidth: 5)
                    Image(systemName: isDone ? "checkmark" : period.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(period.tint)
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(period.shortTitle) skin care")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Text("\(completed)/\(total) steps, \(timeLabel), \(isPersonalised ? "personalised" : "general")")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 0)

                Text(isDone ? "Done" : completed > 0 ? "Continue" : "Start")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(isDone ? AIscendTheme.Colors.textSecondary : Color.black)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(isDone ? AnyShapeStyle(Color.white.opacity(0.07)) : AnyShapeStyle(Color.white)))
            }
            .routineHomeCard(padding: 14, radius: 22)
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
        .accessibilityLabel("\(period.title), \(completed) of \(total) steps done")
        .accessibilityHint("Opens the guided skin care session")
        .accessibilityIdentifier("routine-skincare-\(period.rawValue)")
    }
}

// MARK: - Trackers

struct RoutineWaterTrackerCard: View {
    let totalMl: Int
    let targetMl: Int
    let glassMl: Int
    let canRemove: Bool
    let onAdd: () -> Void
    let onRemove: () -> Void
    let onOpen: () -> Void

    private var progress: Double { targetMl > 0 ? Double(totalMl) / Double(targetMl) : 0 }
    private var glasses: Int { totalMl / max(glassMl, 1) }
    private var targetGlasses: Int { max(Int((Double(targetMl) / Double(max(glassMl, 1))).rounded()), 1) }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onOpen) {
                VStack(spacing: AIscendTheme.Spacing.small) {
                    RoutineTrackerCardTitle(symbol: "drop.fill", title: "Water", tint: RoutineHomePalette.water)
                    ZStack {
                        RoutineHomeRing(progress: progress, tint: RoutineHomePalette.water, lineWidth: 9)
                        VStack(spacing: 0) {
                            Text("\(glasses)/\(targetGlasses)")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text("glasses")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                    .frame(width: 100, height: 100)
                    Text("\(HydrationTrackingEngine.formatWater(totalMl, prefersCompact: true)) of \(HydrationTrackingEngine.formatWater(targetMl, prefersCompact: true))")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Water, \(glasses) of \(targetGlasses) glasses")
            .accessibilityHint("Opens hydration tracking")

            RoutineStepperControl(
                tint: RoutineHomePalette.water,
                canDecrement: canRemove,
                decrementLabel: "Remove last water log",
                incrementLabel: "Add a \(glassMl) millilitre glass",
                onDecrement: onRemove,
                onIncrement: onAdd
            )
        }
        .routineHomeCard(padding: 14)
        .accessibilityIdentifier("routine-water-card")
    }
}

/// Water on one line for Today: ring, count, and a single add button.
struct RoutineWaterRow: View {
    let totalMl: Int
    let targetMl: Int
    let glassMl: Int
    let onAdd: () -> Void
    let onOpen: () -> Void

    private var progress: Double { targetMl > 0 ? Double(totalMl) / Double(targetMl) : 0 }
    private var glasses: Int { totalMl / max(glassMl, 1) }
    private var targetGlasses: Int { max(Int((Double(targetMl) / Double(max(glassMl, 1))).rounded()), 1) }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Button(action: onOpen) {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    ZStack {
                        RoutineHomeRing(progress: progress, tint: RoutineHomePalette.water, lineWidth: 5)
                        Image(systemName: "drop.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(RoutineHomePalette.water)
                    }
                    .frame(width: 46, height: 46)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Water")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text("\(glasses) of \(targetGlasses) glasses")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Water, \(glasses) of \(targetGlasses) glasses")
            .accessibilityHint("Opens hydration tracking")

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(RoutineHomePalette.water.opacity(0.85)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add a \(glassMl) millilitre glass")
        }
        .routineHomeCard(padding: 14)
        .accessibilityIdentifier("routine-water-card")
    }
}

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

private struct RoutineStepperControl: View {
    let tint: Color
    let canDecrement: Bool
    let decrementLabel: String
    let incrementLabel: String
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onDecrement) {
                Image(systemName: "minus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(canDecrement ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.textMuted.opacity(0.5))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canDecrement)
            .accessibilityLabel(decrementLabel)

            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(width: 1, height: 20)

            Button(action: onIncrement) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(incrementLabel)
        }
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}

// MARK: - Insights link

struct RoutineInsightsLinkCard: View {
    let weeklyRate: Double
    let dayProgress: [Double]
    let headline: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    Label("Insights", systemImage: "sparkles")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }

                HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Int((weeklyRate * 100).rounded()))%")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                        Text("routine done this week")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }

                    Spacer(minLength: 0)

                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(Array(dayProgress.enumerated()), id: \.offset) { _, value in
                            Capsule()
                                .fill(value > 0 ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.1))
                                .frame(width: 8, height: max(8, 46 * min(max(value, 0), 1)))
                        }
                    }
                    .frame(height: 46, alignment: .bottom)
                    .accessibilityHidden(true)
                }

                Text(headline)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
        .accessibilityHint("Opens routine insights")
        .accessibilityIdentifier("routine-insights-link")
    }
}

// MARK: - Reminders

struct RoutineReminderPromptCard: View {
    let onEnable: () -> Void
    let onCustomise: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(RoutineHomePalette.sunrise)
                .frame(width: 44, height: 44)
                .background(Circle().fill(RoutineHomePalette.sunrise.opacity(0.14)))

            VStack(alignment: .leading, spacing: 3) {
                Text("Never miss your routine")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("Skin care and water reminders timed to your day. Skipped once you're done.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button("Turn on", action: onEnable)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 16)
                        .frame(height: 34)
                        .background(Capsule().fill(Color.white))
                    Button("Customise", action: onCustomise)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .routineHomeCard()
        .accessibilityIdentifier("routine-reminder-prompt")
    }
}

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
