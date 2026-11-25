//
//  TodayPlanSheets.swift
//  AIscend
//
//  "This step isn't working for me", plan settings, and the prompts that carry
//  a step or finding into the existing AI Coach chat.
//

import SwiftUI

// MARK: - Step feedback

struct TodayStepFeedbackSheet: View {
    let item: TodayStep
    let isShortVersion: Bool
    let onRecord: (TodayStepFeedbackReason) -> Void
    let onSkipToday: () -> Void
    let onUseShortVersion: () -> Void
    let onEasierOption: (() -> Void)?
    let onMarkNotOwned: ((TodayProductKind) -> Void)?
    let onAskCoach: () -> Void
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    @State private var reason: TodayStepFeedbackReason?

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        Text(item.title)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        if let reason {
                            response(for: reason)
                        } else {
                            Text("What's getting in the way? Your answer is saved with your account and helps your weekly review.")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(TodayStepFeedbackReason.allCases) { option in
                                Button {
                                    onRecord(option)
                                    withAnimation(.easeOut(duration: 0.2)) { reason = option }
                                } label: {
                                    HStack(spacing: AIscendTheme.Spacing.small) {
                                        Image(systemName: option.symbol)
                                            .frame(width: 24)
                                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                        Text(option.title)
                                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                        Spacer(minLength: 0)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                                    }
                                    .padding(AIscendTheme.Spacing.medium)
                                    .frame(minHeight: 52)
                                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                }
            }
            .navigationTitle("This step isn't working")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onClose)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func response(for reason: TodayStepFeedbackReason) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Label(reason.title, systemImage: reason.symbol)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text(message(for: reason))
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if reason == .unclear {
                TodayPlanInstructions(item: item, isMissingProduct: false)
                    .padding(AIscendTheme.Spacing.medium)
                    .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if (reason == .tooExpensive || reason == .unavailable), let alternative = item.noPurchaseAlternative {
                Text("No-purchase option: \(alternative)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(options(for: reason), id: \.title) { option in
                    Button {
                        option.action()
                    } label: {
                        AIscendButtonLabel(title: option.title, leadingSymbol: option.symbol)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: option.isPrimary ? .primary : .secondary))
                }
            }

            Button("Choose a different reason") {
                withAnimation(.easeOut(duration: 0.2)) { self.reason = nil }
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .buttonStyle(.plain)
        }
    }

    private func message(for reason: TodayStepFeedbackReason) -> String {
        switch reason {
        case .tooLong:
            return "You don't need the full routine every day. The short version keeps the essentials and any treatment that's due."
        case .tooExpensive:
            return item.noPurchaseAlternative == nil
                ? "Skip it until it fits your budget. Setting a budget in plan settings keeps paid steps out of your glow-up plan."
                : "There's a way to do this without buying anything."
        case .unclear:
            return "Here's the step again. If it's still unclear, the coach can walk you through it with this step's details already filled in."
        case .unavailable:
            return "Skip it for today. If you don't own it, mark it so the plan stops assuming you do."
        case .discomfort:
            return "Stop this step for now. If a product is on your skin, rinse it off with cool water. If irritation is severe, spreading, or hasn't settled within a day or two, speak to a pharmacist or doctor. AIscend won't swap in another product or treatment for you."
        }
    }

    private struct Option {
        let title: String
        let symbol: String
        var isPrimary = false
        let action: () -> Void
    }

    private func options(for reason: TodayStepFeedbackReason) -> [Option] {
        var options: [Option] = []
        let skip = Option(title: "Skip it today", symbol: "forward", action: { onSkipToday(); onClose() })
        let coach = Option(title: "Ask the coach about this step", symbol: "bubble.left.and.text.bubble.right", action: { onClose(); onAskCoach() })

        switch reason {
        case .tooLong:
            if !isShortVersion, !item.survivesShortVersion {
                options.append(Option(title: "Use the short version today", symbol: "bolt.heart.fill", isPrimary: true, action: { onUseShortVersion(); onClose() }))
            }
            if let onEasierOption {
                options.append(Option(title: "Switch to the easier option", symbol: "arrow.down.right.circle", isPrimary: options.isEmpty, action: { onEasierOption(); onClose() }))
            }
            options.append(skip)
        case .tooExpensive:
            options.append(Option(title: "Set my budget", symbol: "slider.horizontal.3", isPrimary: true, action: { onClose(); onOpenSettings() }))
            options.append(skip)
        case .unclear:
            options.append(Option(title: "Ask the coach about this step", symbol: "bubble.left.and.text.bubble.right", isPrimary: true, action: { onClose(); onAskCoach() }))
            options.append(skip)
        case .unavailable:
            if let product = item.productKind, let onMarkNotOwned {
                options.append(Option(title: "I don't have a \(product.title.lowercased())", symbol: "bag.badge.minus", isPrimary: true, action: { onMarkNotOwned(product); onSkipToday(); onClose() }))
            }
            options.append(skip)
        case .discomfort:
            options.append(Option(title: "Skip it today", symbol: "forward", isPrimary: true, action: { onSkipToday(); onClose() }))
            options.append(coach)
        }
        return options
    }
}

// MARK: - Plan settings

/// Time, priorities, budget and owned products, editable any time. Time, priorities and
/// budget are the glow-up plan's own preferences; owned products are kept with Today.
struct TodayPlanSettingsSheet: View {
    let initialPreferences: GlowPlanPreferences
    let initialOwnedProducts: Set<TodayProductKind>?
    let onSave: (GlowPlanPreferences, Set<TodayProductKind>?) -> Void
    let onOpenGlowUpQuestions: () -> Void
    let onOpenSchedule: () -> Void
    let onClose: () -> Void

    @State private var preferences: GlowPlanPreferences
    @State private var owned: Set<TodayProductKind>
    @State private var answeredOwned: Bool

    private static let minuteOptions = [5, 10, 15, 20, 30]

    init(
        initialPreferences: GlowPlanPreferences,
        initialOwnedProducts: Set<TodayProductKind>?,
        onSave: @escaping (GlowPlanPreferences, Set<TodayProductKind>?) -> Void,
        onOpenGlowUpQuestions: @escaping () -> Void,
        onOpenSchedule: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.initialPreferences = initialPreferences
        self.initialOwnedProducts = initialOwnedProducts
        self.onSave = onSave
        self.onOpenGlowUpQuestions = onOpenGlowUpQuestions
        self.onOpenSchedule = onOpenSchedule
        self.onClose = onClose
        _preferences = State(initialValue: initialPreferences)
        _owned = State(initialValue: initialOwnedProducts ?? [])
        _answeredOwned = State(initialValue: initialOwnedProducts != nil)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        Text("Change these any time. Nothing here restarts onboarding.")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

                        section("Time you have each day", detail: "Shapes how many glow-up actions land on a day. On a busy day, use “Short on time?” instead.") {
                            GlowPlanFlowRow(spacing: 8) {
                                ForEach(Self.minuteOptions, id: \.self) { minutes in
                                    Button("\(minutes) min") {
                                        preferences.dailyMinutes = minutes
                                        preferences.capacity = minutes <= 5 ? .low : .standard
                                    }
                                    .buttonStyle(GlowPlanChipButtonStyle(prominent: preferences.dailyMinutes == minutes))
                                    .accessibilityAddTraits(preferences.dailyMinutes == minutes ? .isSelected : [])
                                }
                            }
                        }

                        section("Main priorities", detail: "Pick what matters most. Steps for these come first.") {
                            GlowPlanFlowRow(spacing: 8) {
                                ForEach(GlowPlanPriority.allCases, id: \.self) { priority in
                                    let selected = preferences.priorities.contains(priority)
                                    Button {
                                        if selected {
                                            preferences.priorities.remove(priority)
                                        } else {
                                            preferences.priorities.insert(priority)
                                        }
                                    } label: {
                                        Label(priority.title, systemImage: priority.symbol)
                                    }
                                    .buttonStyle(GlowPlanChipButtonStyle(prominent: selected))
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                                }
                            }
                        }

                        section("Budget", detail: "Until you choose, paid steps stay out of your plan.") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(GlowPlanBudget.allCases, id: \.self) { budget in
                                    Button(budget.title) { preferences.budget = budget }
                                        .buttonStyle(GlowPlanChipButtonStyle(prominent: preferences.budget == budget))
                                        .accessibilityAddTraits(preferences.budget == budget ? .isSelected : [])
                                }
                            }
                        }

                        section("Products you already have", detail: "Used only to flag a step you have nothing for. It never swaps in a different product.") {
                            GlowPlanFlowRow(spacing: 8) {
                                ForEach(TodayProductKind.allCases) { product in
                                    let selected = owned.contains(product)
                                    Button(product.title) {
                                        answeredOwned = true
                                        if selected { owned.remove(product) } else { owned.insert(product) }
                                    }
                                    .buttonStyle(GlowPlanChipButtonStyle(prominent: selected))
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            Button {
                                onClose()
                                onOpenSchedule()
                            } label: {
                                RoutinePlanSettingsLink(title: "Wake, work and bed times", detail: "Moves your daily steps to fit your day.", symbol: "clock")
                            }
                            .buttonStyle(.plain)
                            Button {
                                onClose()
                                onOpenGlowUpQuestions()
                            } label: {
                                RoutinePlanSettingsLink(title: "More glow-up questions", detail: "Hair, brows, facial hair and glasses.", symbol: "sparkles")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                }
            }
            .navigationTitle("Plan settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onClose)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(preferences, answeredOwned ? owned : nil)
                        onClose()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("today-plan-settings")
    }

    private func section<Content: View>(_ title: String, detail: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.system(size: 12.5))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
    }
}

private struct RoutinePlanSettingsLink: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Coach prompts

/// Builds the draft that opens in the existing AI Coach chat. The user sees and can
/// edit it before anything is sent; it carries only the step, its stated reason and
/// the plan preferences they chose, never exclusions, age or health answers.
enum TodayCoachPrompt {
    static func explainFinding(_ item: TodayStep) -> String {
        var lines = [
            "Can you explain this part of my AIscend plan in plain language?",
            "",
            "Step: \(item.title)",
            "Why it's in my plan: \(item.why.text)"
        ]
        lines += item.why.evidence
        lines += [
            "",
            "What does this reading mean, what can this step realistically do, and how should I judge whether it's helping? I know a photo scan isn't a diagnosis."
        ]
        return lines.joined(separator: "\n")
    }

    static func helpWithStep(_ item: TodayStep) -> String {
        var lines = [
            "I need help with this step from my AIscend routine.",
            "",
            "Step: \(item.title)"
        ]
        if !item.summary.isEmpty {
            lines.append("What it says: \(item.summary)")
        }
        for (index, step) in item.instructions.enumerated() {
            lines.append("\(index + 1). \(step)")
        }
        lines.append("Why it's in my plan: \(item.why.text)")
        lines += ["", "What I'm stuck on: "]
        return lines.joined(separator: "\n")
    }

    static func adjustPlan(
        summary: TodayPlanSummary,
        preferences: GlowPlanPreferences?,
        oftenSkipped: [String],
        difficulty: TodayWeeklyDifficulty?
    ) -> String {
        var lines = [
            "Help me adjust my AIscend plan so it's easier to keep up.",
            "",
            "Today: \(summary.doneCount) of \(summary.countedCount) steps done, \(TodayPlanSummary.durationText(seconds: summary.remainingSeconds)) left."
        ]
        if let preferences {
            lines.append("Time I have: about \(preferences.dailyMinutes) min a day.")
            if let budget = preferences.budget {
                lines.append("Budget: \(budget.title).")
            }
            if !preferences.priorities.isEmpty {
                let titles = GlowPlanPriority.allCases.filter(preferences.priorities.contains).map(\.title)
                lines.append("Priorities: \(titles.joined(separator: ", ")).")
            }
        }
        if !oftenSkipped.isEmpty {
            lines.append("Often skipped this week: \(oftenSkipped.joined(separator: ", ")).")
        }
        if let difficulty, difficulty != .nothing {
            lines.append("What felt hardest: \(difficulty.title.lowercased()).")
        }
        lines += ["", "What one change would help most?"]
        return lines.joined(separator: "\n")
    }
}
