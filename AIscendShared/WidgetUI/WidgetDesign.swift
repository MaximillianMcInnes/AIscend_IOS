//
//  WidgetDesign.swift
//  AIscendShared
//
//  Visual language for the Home Screen widgets: dark glass cards, glowing
//  lime→cyan progress bars, a flame streak badge, Mon–Sun check dots and a
//  habit heat grid. Shared so the in-app widget gallery renders the real views.
//

import SwiftUI
import WidgetKit

enum WidgetPalette {
    static let cardTop = Color(red: 0.102, green: 0.102, blue: 0.118)       // #1A1A1E
    static let cardBottom = Color(red: 0.063, green: 0.063, blue: 0.071)    // #101012
    static let glowStart = Color(red: 0.776, green: 1.0, blue: 0.420)       // #C6FF6B
    static let glowEnd = Color(red: 0.373, green: 0.949, blue: 0.863)       // #5FF2DC
    static let flame = Color(red: 1.0, green: 0.290, blue: 0.110)           // #FF4A1C
    static let flameCore = Color(red: 1.0, green: 0.62, blue: 0.25)
    static let success = Color(red: 0.263, green: 0.757, blue: 0.267)       // #43C144
    static let successLight = Color(red: 0.45, green: 0.86, blue: 0.40)
    static let sleep = Color(red: 0.55, green: 0.52, blue: 1.0)
    static let energy = Color(red: 1.0, green: 0.36, blue: 0.45)
    static let water = Color(red: 0.36, green: 0.78, blue: 1.0)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.62)
    static let textMuted = Color.white.opacity(0.42)
    static let track = Color.white.opacity(0.08)
    static let hairline = Color.white.opacity(0.07)

    static var glowGradient: LinearGradient {
        LinearGradient(colors: [glowStart, glowEnd], startPoint: .leading, endPoint: .trailing)
    }

    static var cardBackground: some View {
        LinearGradient(colors: [cardTop, cardBottom], startPoint: .top, endPoint: .bottom)
    }
}

enum WidgetDeepLink {
    static let progress = URL(string: "aiscend://growth/progress")!
    static let routine = URL(string: "aiscend://routine")!
    static let water = URL(string: "aiscend://routine/water")!
    static let scan = URL(string: "aiscend://scan")!
    static let health = URL(string: "aiscend://health")!

    static func premium(source: String) -> URL {
        URL(string: "aiscend://premium?source=widget_\(source)")!
    }
}

// MARK: - Rendering mode

extension View {
    /// A soft coloured glow. Callers pass `renderingMode == .fullColor` so tinted/clear
    /// Home Screens and the Lock Screen drop it and let `.widgetAccentable()` tint instead.
    func widgetGlow(_ color: Color, radius: CGFloat, enabled: Bool) -> some View {
        shadow(color: enabled ? color.opacity(0.55) : .clear, radius: radius)
    }
}

// MARK: - Glow bar

struct GlowBar: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let progress: Double
    var height: CGFloat = 12
    var trailingLabel: String?
    var colors: [Color] = [WidgetPalette.glowStart, WidgetPalette.glowEnd]

    var body: some View {
        let isFullColor = renderingMode == .fullColor
        GeometryReader { proxy in
            let clamped = min(max(progress, 0), 1)
            let fillWidth = max(height, proxy.size.width * clamped)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(WidgetPalette.track)
                    .overlay(alignment: .trailing) {
                        if let trailingLabel, clamped < 0.72 {
                            Text(trailingLabel)
                                .font(.system(size: max(9, height * 0.55), weight: .semibold, design: .rounded))
                                .foregroundStyle(WidgetPalette.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, height * 0.6)
                        }
                    }
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: fillWidth)
                    .widgetGlow(colors.last ?? WidgetPalette.glowEnd, radius: height * 0.8, enabled: isFullColor)
                    .widgetAccentable()
                    .overlay(alignment: .trailing) {
                        // Not enough track left for the label, so it rides inside the fill.
                        if let trailingLabel, clamped >= 0.72 {
                            Text(trailingLabel)
                                .font(.system(size: max(9, height * 0.55), weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.black.opacity(0.72))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, height * 0.6)
                        }
                    }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Ring

struct GlowRing: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let progress: Double
    var lineWidth: CGFloat = 8
    var colors: [Color] = [WidgetPalette.glowStart, WidgetPalette.glowEnd]

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        ZStack {
            Circle()
                .stroke(WidgetPalette.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, clamped))
                .stroke(
                    AngularGradient(colors: colors + [colors.first ?? .white], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .widgetGlow(colors.last ?? .white, radius: lineWidth * 0.8, enabled: renderingMode == .fullColor)
                .widgetAccentable()
        }
        .padding(lineWidth / 2)
    }
}

// MARK: - Flame

struct FlameIcon: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(
                LinearGradient(
                    colors: [WidgetPalette.flameCore, WidgetPalette.flame],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .widgetGlow(WidgetPalette.flame, radius: size * 0.45, enabled: renderingMode == .fullColor)
            .widgetAccentable()
    }
}

struct FlameBadge: View {
    let count: Int
    var label = "STREAK"
    var unit = "DAYS"
    var iconSize: CGFloat = 30

    var body: some View {
        HStack(spacing: 10) {
            FlameIcon(size: iconSize)
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(WidgetPalette.textMuted)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(count)")
                        .font(.system(size: iconSize * 0.8, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                        .contentTransition(.numericText())
                    Text(unit)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textSecondary)
                }
            }
        }
    }
}

// MARK: - Week dots

struct WeekDots: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    /// Monday → Sunday. Nil renders an empty (all future) week.
    let days: [WidgetDayStatus]?
    var showsLabels = true
    var dotSize: CGFloat = 26

    private static let labels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var body: some View {
        let statuses = days ?? Array(repeating: .future, count: 7)
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                VStack(spacing: 5) {
                    dot(for: index < statuses.count ? statuses[index] : .future)
                        .frame(width: dotSize, height: dotSize)
                    if showsLabels {
                        Text(Self.labels[index])
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(WidgetPalette.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func dot(for status: WidgetDayStatus) -> some View {
        switch status {
        case .completed, .protected:
            ZStack {
                Circle()
                    .fill(
                        status == .protected
                            ? AnyShapeStyle(Color.cyan.opacity(0.8))
                            : AnyShapeStyle(LinearGradient(
                                colors: [WidgetPalette.successLight, WidgetPalette.success],
                                startPoint: .top,
                                endPoint: .bottom
                            ))
                    )
                    .widgetGlow(WidgetPalette.success, radius: 4, enabled: renderingMode == .fullColor)
                    .widgetAccentable()
                Image(systemName: status == .protected ? "snowflake" : "checkmark")
                    .font(.system(size: dotSize * 0.42, weight: .heavy))
                    .foregroundStyle(Color.black.opacity(0.85))
            }
        case .pending:
            Circle()
                .strokeBorder(WidgetPalette.success, lineWidth: 2)
                .widgetAccentable()
        case .missed:
            Circle()
                .fill(WidgetPalette.track)
                .overlay(
                    Image(systemName: "xmark")
                        .font(.system(size: dotSize * 0.32, weight: .bold))
                        .foregroundStyle(WidgetPalette.textMuted)
                )
        case .future:
            Circle().fill(WidgetPalette.track)
        }
    }
}

// MARK: - Heat grid

struct HeatGrid: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    /// Oldest → newest, one cell per day (today last).
    let cells: [Bool]
    var weeks = 20
    var tint = WidgetPalette.glowStart
    var showsWeekdayLabels = true

    private static let weekdayLetters = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        let columns = layoutColumns()
        GeometryReader { proxy in
            let labelWidth: CGFloat = showsWeekdayLabels ? 12 : 0
            let spacing: CGFloat = 3
            let available = proxy.size.width - labelWidth
            let byWidth = (available - spacing * CGFloat(weeks - 1)) / CGFloat(weeks)
            let byHeight = (proxy.size.height - spacing * 6) / 7
            let side = max(2, min(byWidth, byHeight))

            HStack(alignment: .top, spacing: spacing) {
                if showsWeekdayLabels {
                    VStack(spacing: spacing) {
                        ForEach(0..<7, id: \.self) { row in
                            Text(Self.weekdayLetters[row])
                                .font(.system(size: min(8, side * 0.7), weight: .semibold, design: .rounded))
                                .foregroundStyle(WidgetPalette.textMuted)
                                .frame(width: labelWidth - 2, height: side)
                        }
                    }
                }
                ForEach(0..<columns.count, id: \.self) { column in
                    VStack(spacing: spacing) {
                        ForEach(0..<7, id: \.self) { row in
                            cell(columns[column][row], side: side)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ value: Bool?, side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
        switch value {
        case .some(true):
            shape.fill(tint)
                .widgetGlow(tint, radius: 2, enabled: renderingMode == .fullColor)
                .widgetAccentable()
                .frame(width: side, height: side)
        case .some(false):
            shape.fill(tint.opacity(0.14)).frame(width: side, height: side)
        case .none:
            shape.strokeBorder(WidgetPalette.track, lineWidth: 1).frame(width: side, height: side)
        }
    }

    /// Lays the day list out in Monday-first week columns; days after today are nil.
    private func layoutColumns(now: Date = .now) -> [[Bool?]] {
        let todayRow = (Calendar.current.component(.weekday, from: now) + 5) % 7
        let totalSlots = weeks * 7
        let filledSlots = totalSlots - (6 - todayRow)
        let history = Array(cells.suffix(filledSlots))
        let padding = filledSlots - history.count
        var slots: [Bool?] = Array(repeating: false, count: max(padding, 0)) + history.map { Optional($0) }
        slots += Array(repeating: nil, count: 6 - todayRow)
        return stride(from: 0, to: totalSlots, by: 7).map { Array(slots[$0..<min($0 + 7, slots.count)]) }
    }
}

// MARK: - Small pieces

struct WidgetPill: View {
    let text: String
    var symbol: String?
    var trailingSymbol: String?

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 9, weight: .bold))
            }
        }
        .foregroundStyle(WidgetPalette.textSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

struct DeltaChip: View {
    let name: String
    let delta: Double

    var body: some View {
        let isUp = delta > 0.05
        let isDown = delta < -0.05
        VStack(spacing: 1) {
            Text(name)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(WidgetPalette.textMuted)
            Text(Self.format(delta))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(isUp ? WidgetPalette.glowStart : (isDown ? WidgetPalette.energy : WidgetPalette.textSecondary))
                .widgetAccentable(isUp)
        }
        .frame(minWidth: 42)
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    static func format(_ delta: Double) -> String {
        let rounded = (delta * 10).rounded() / 10
        if abs(rounded) < 0.05 { return "±0" }
        let magnitude = rounded == rounded.rounded() ? String(Int(abs(rounded))) : String(format: "%.1f", abs(rounded))
        return (rounded > 0 ? "+" : "−") + magnitude
    }
}

struct WidgetSectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(WidgetPalette.textMuted)
    }
}

/// A tiny line chart for stat widgets; no axes, just the shape of the trend.
struct Sparkline: View {
    let values: [Double]
    var color: Color = WidgetPalette.glowEnd

    var body: some View {
        GeometryReader { proxy in
            if values.count >= 2, let minValue = values.min(), let maxValue = values.max() {
                let range = max(maxValue - minValue, 0.0001)
                let step = proxy.size.width / CGFloat(values.count - 1)
                let points = values.enumerated().map { index, value in
                    CGPoint(
                        x: CGFloat(index) * step,
                        y: proxy.size.height * (1 - CGFloat((value - minValue) / range))
                    )
                }
                Path { path in
                    path.addLines(points)
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .widgetAccentable()
            }
        }
    }
}

// MARK: - Premium lock

/// Shown in place of a Premium widget for free users: the real layout blurred
/// behind a lock, and the whole widget deep-links to the paywall.
struct PremiumLockedOverlay<Content: View>: View {
    let title: String
    let compact: Bool
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            content
                .blur(radius: compact ? 5 : 7)
                .opacity(0.55)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            VStack(spacing: compact ? 4 : 6) {
                ZStack {
                    Circle()
                        .fill(WidgetPalette.glowGradient)
                        .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                        .widgetAccentable()
                    Image(systemName: "lock.fill")
                        .font(.system(size: compact ? 13 : 15, weight: .bold))
                        .foregroundStyle(.black)
                }
                Text(title)
                    .font(.system(size: compact ? 12 : 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text("Unlock with Premium")
                    .font(.system(size: compact ? 10 : 11, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.textSecondary)
            }
            .padding(8)
        }
    }
}

extension View {
    /// Swaps Premium widget content for a blurred, locked preview for free users.
    @ViewBuilder
    func premiumGated(_ snapshot: AIscendWidgetSnapshot, title: String, source: String, compact: Bool = false) -> some View {
        if snapshot.hasPremium {
            self
        } else {
            PremiumLockedOverlay(title: title, compact: compact) { self }
                .widgetURL(WidgetDeepLink.premium(source: source))
        }
    }

    /// The shared dark card background every AIscend widget uses.
    func aiscendWidgetBackground() -> some View {
        containerBackground(for: .widget) {
            WidgetPalette.cardBackground
        }
    }
}

/// Widget views take the family explicitly so the in-app gallery can render any size;
/// inside a widget this reads it from the environment.
struct WidgetFamilyReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder let content: (WidgetFamily) -> Content

    var body: some View {
        content(family)
    }
}

enum WidgetFormat {
    static func steps(_ value: Int) -> String {
        value.formatted(.number.grouping(.automatic))
    }

    static func hours(_ seconds: Double?) -> String {
        guard let seconds, seconds > 0 else { return "—" }
        let totalMinutes = Int((seconds / 60).rounded())
        return "\(totalMinutes / 60)h \(String(format: "%02d", totalMinutes % 60))m"
    }

    static func weight(_ kg: Double?) -> String {
        guard let kg else { return "—" }
        let measurement = Measurement(value: kg, unit: UnitMass.kilograms)
        return measurement.formatted(.measurement(width: .abbreviated, usage: .personWeight, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    static func score(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    static func percent(_ fraction: Double) -> Int {
        Int((min(max(fraction, 0), 1) * 100).rounded())
    }
}
