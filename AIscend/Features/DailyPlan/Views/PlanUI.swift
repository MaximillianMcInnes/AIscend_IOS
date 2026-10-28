//
//  PlanUI.swift
//  AIscend
//
//  Small shared pieces for the plan screens, built on the existing theme tokens.
//

import SwiftUI

/// Raised charcoal surface matching the dashboard cards.
struct PlanCardBackground: ViewModifier {
    var cornerRadius: CGFloat = 28
    var highlight: Color? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                shape.fill(
                    LinearGradient(
                        colors: [Color(hex: "2B2640"), Color(hex: "17131F")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            )
            .overlay(
                shape.stroke(
                    highlight.map { AnyShapeStyle($0.opacity(0.55)) }
                        ?? AnyShapeStyle(
                            LinearGradient(
                                colors: [Color.white.opacity(0.22), Color.white.opacity(0.04)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        ),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.45), radius: 22, x: 0, y: 14)
    }
}

extension View {
    func planCard(cornerRadius: CGFloat = 28, highlight: Color? = nil) -> some View {
        modifier(PlanCardBackground(cornerRadius: cornerRadius, highlight: highlight))
    }
}

struct PlanChip: View {
    let title: String
    var symbol: String? = nil
    var tint: Color = AIscendTheme.Colors.textSecondary

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(tint.opacity(0.12)))
        .overlay(Capsule().stroke(tint.opacity(0.3), lineWidth: 1))
    }
}

extension PlanCadence {
    var tint: Color {
        switch self {
        case .daily: AIscendTheme.Colors.accentGlow
        case .weekly: AIscendTheme.Colors.accentCyan
        case .oneOff: AIscendTheme.Colors.accentMint
        case .experiment: AIscendTheme.Colors.accentAmber
        }
    }
}

extension PlanConfidence {
    var tint: Color {
        switch self {
        case .low: AIscendTheme.Colors.accentAmber
        case .moderate: AIscendTheme.Colors.accentCyan
        case .high: AIscendTheme.Colors.success
        }
    }

    var symbol: String {
        switch self {
        case .low: "questionmark.circle.fill"
        case .moderate: "circle.lefthalf.filled"
        case .high: "checkmark.circle.fill"
        }
    }
}

struct PlanProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double
    var tint: Color = AIscendTheme.Colors.accentGlow
    var height: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.09))
                Capsule()
                    .fill(LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: clamped == 0 ? 0 : max(height, proxy.size.width * clamped))
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: progress)
        .accessibilityHidden(true)
    }
}

struct PlanSectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Sheets the home plan section can show. Deep links and the mascot request them too.
enum PlanSheet: Identifiable, Equatable {
    case sleepCheckIn(SleepLogEntry?)
    case sleepSettings
    case waterSettings
    case waterEntries
    case item(TodayPlanItem)
    case dismiss(PlanRecommendation)
    case replace(PlanRecommendation)
    case reminders

    var id: String {
        switch self {
        case .sleepCheckIn(let entry): "sleep-\(entry?.id ?? "new")"
        case .sleepSettings: "sleep-settings"
        case .waterSettings: "water-settings"
        case .waterEntries: "water-entries"
        case .item(let item): "item-\(item.id)"
        case .dismiss(let recommendation): "dismiss-\(recommendation.id)"
        case .replace(let recommendation): "replace-\(recommendation.id)"
        case .reminders: "reminders"
        }
    }
}

/// Deep-link requests routed from the tab container into the home plan section.
enum PlanSheetRequest: Equatable {
    case sleepCheckIn
    case water
    case reminders
}
