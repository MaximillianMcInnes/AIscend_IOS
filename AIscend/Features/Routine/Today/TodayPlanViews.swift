//
//  TodayPlanViews.swift
//  AIscend
//
//  The Today page's plan: a hero with the one next action and a Start/Continue
//  button, a quick checklist grouped by part of the day, and the guided flow.
//  Both modes call the same actions, so they can't drift apart.
//

import SwiftUI

/// Everything the Today views can ask the owner to do. Completion returns whether
/// the source store actually recorded it, so a failed save is shown, not hidden.
struct TodayPlanActions {
    var complete: (TodayStep, TodayPlanAnalytics.Mode) -> Bool
    var skip: (TodayStep, TodayPlanAnalytics.Mode) -> Void
    var reopen: (TodayStep) -> Void
    var startGuided: (TodayStep?) -> Void
    var openFeedback: (TodayStep) -> Void
    var askCoach: (TodayCoachRequest) -> Void
    var openSkinCareSession: (SkinCareSessionPeriod) -> Void
    var isMissingProduct: (TodayStep) -> Bool
    /// Nil for items whose source has no "later today" (skin care has its own reminders).
    var remindLater: ((TodayStep) -> Void)?
}

/// Whether a guided routine is on screen, so app-wide prompts can wait until it closes.
@MainActor
enum TodayGuidedPresence {
    static var isActive = false
}

/// One run of the guided flow; a new id each time it opens.
struct TodayGuidedSession: Identifiable {
    let id = UUID()
    let startItemID: String?
}

enum TodayCoachRequest {
    case explainFinding(TodayStep)
    case helpWithStep(TodayStep)
    case adjustPlan
}

// MARK: - Basis chip

struct TodayPlanBasisChip: View {
    let basis: TodayPlanBasis

    var body: some View {
        Label(basis.label, systemImage: basis.symbol)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(basis == .general ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.accentGlow)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.white.opacity(0.06), in: Capsule())
            .accessibilityLabel(basis.label)
    }
}

// MARK: - Hero

struct TodayPlanHeroCard: View {
    let summary: TodayPlanSummary
    let hasScan: Bool
    let isWeeklyReviewDue: Bool
    /// Cendi's line for the plan as it stands, and its reaction to the latest real completion.
    let cendiLine: CendiLine
    let cendiEvent: CendiEvent?
    let actions: TodayPlanActions
    let onToggleShortVersion: () -> Void
    let onOpenSettings: () -> Void
    let onStartScan: () -> Void
    let onOpenWeeklyReview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            if summary.totalCount > 0 {
                progressHeader
            }

            RoutineCendiRow(line: cendiLine, event: cendiEvent, outfit: RoutineCendiRow.outfit(for: summary.nextItem))

            if summary.totalCount == 0 {
                emptyState
            } else if summary.isClosed {
                closedState
            } else if let next = summary.nextItem {
                openState(next: next)
            }

            if !hasScan {
                noScanNote
            }
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("today-plan-hero")
    }

    // MARK: Progress

    /// "How am I doing today?": done, skipped and left, counted over today's steps only.
    private var progressHeader: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoutineHomeRing(progress: summary.progress, tint: summary.isComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow, lineWidth: 6)
                Text("\(Int((summary.progress * 100).rounded()))%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text("Today: \(summary.doneCount) of \(summary.totalCount) done")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 8) {
                    if summary.skippedCount > 0 { Text("\(summary.skippedCount) skipped") }
                    Text(summary.openCount == 0 ? "nothing left" : "\(summary.openCount) left, \(TodayPlanSummary.durationText(seconds: summary.remainingSeconds))")
                }
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Today: \(summary.doneCount) of \(summary.totalCount) done, \(summary.skippedCount) skipped, \(summary.openCount) left. Skipped steps don't count as done.")
        .accessibilityIdentifier("today-plan-progress")
    }

    // MARK: Open

    private func openState(next: TodayStep) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Next up")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(next.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(nextMetaLine(next))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if next.why.basis != .general {
                        TodayPlanBasisChip(basis: next.why.basis)
                    }
                }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                if !next.summary.isEmpty {
                    Text(next.summary)
                        .font(.system(size: 13))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                actions.startGuided(nil)
            } label: {
                AIscendButtonLabel(
                    title: next.kind.opensOwnSession ? "Start session" : (summary.hasStarted ? "Continue routine" : "Start routine"),
                    leadingSymbol: "play.fill"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityHint("Walks you through it with instructions. You can also pick any step from the list below.")
            .accessibilityIdentifier("today-plan-start")

            if !summary.hasStarted {
                Text(next.kind.opensOwnSession
                     ? "Opens a guided session with a timer. Just follow along."
                     : "Cendi walks you through one step at a time. Tap Done after each.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            shortVersionRow
        }
    }

    /// "Next this evening, 2 min, timed": when and how long, in plain words.
    private func nextMetaLine(_ next: TodayStep) -> String {
        let when = next.period == .daytime ? "Next today" : "Next this \(next.period.title.lowercased())"
        var parts = [when, next.durationLabel]
        if next.timerSeconds != nil { parts.append("timed") }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var shortVersionRow: some View {
        if summary.isShortVersion {
            VStack(alignment: .leading, spacing: 6) {
                Label("Short version on for today", systemImage: "bolt.heart.fill")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(shortVersionDetail)
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Back to the full routine", action: onToggleShortVersion)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
            }
            .padding(.top, AIscendTheme.Spacing.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) {
                Rectangle().fill(AIscendTheme.Colors.divider).frame(height: 1)
            }
        } else if summary.items.contains(where: { $0.isOpen && !$0.survivesShortVersion }) {
            Button(action: onToggleShortVersion) {
                Label("Short on time? Essentials only", systemImage: "bolt.heart.fill")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Keeps the essentials and any treatment that's due. Nothing is marked skipped.")
            .accessibilityIdentifier("today-plan-short-version")
        }
    }

    private var shortVersionDetail: String {
        let count = summary.setAside.count
        let steps = count == 1 ? "1 step is" : "\(count) steps are"
        return count == 0
            ? "Only essentials are left today."
            : "\(steps) set aside for a fuller day. Treatments stay on their schedule."
    }

    // MARK: Closed

    private var closedState: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(summary.isComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                        .accessibilityHidden(true)
                    Text(closedHeadline)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(summary.isComplete ? "Today's plan is done. \(closedHeadline)" : "Nothing left for today. \(closedHeadline)")
                Text("Tomorrow's plan starts fresh. There's nothing to catch up on.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if isWeeklyReviewDue {
                    Button("Open this week's review", action: onOpenWeeklyReview)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .buttonStyle(.plain)
                }
        }
    }

    private var closedHeadline: String {
        if summary.isComplete {
            return summary.skippedCount > 0
                ? "\(summary.doneCount) done, \(summary.skippedCount) skipped"
                : "All \(summary.doneCount) steps done"
        }
        return "You skipped today's steps"
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("No steps planned for today")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Set your wake, work and bed times so your routine can be placed around your day.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onOpenSettings) {
                AIscendButtonLabel(title: "Set up my plan", leadingSymbol: "slider.horizontal.3")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }

    // MARK: No scan

    private var noScanNote: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "viewfinder")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            VStack(alignment: .leading, spacing: 4) {
                Text("These are general steps for now. A face scan lets the plan point to what it actually saw.")
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Take a face scan", action: onStartScan)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - Sync notice

struct TodayPlanSyncNotice: View {
    let onRetry: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "icloud.slash")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
            Text("Your progress is saved on this iPhone but hasn't reached your account yet.")
                .font(.system(size: 12.5))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Retry", action: onRetry)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .buttonStyle(.plain)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(AIscendTheme.Colors.accentAmber.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today-plan-sync-notice")
    }
}

// MARK: - Checklist

struct TodayPlanChecklist: View {
    let summary: TodayPlanSummary
    let actions: TodayPlanActions
    /// Folded by default so Today has one obvious button (Start); remembered once opened.
    @AppStorage("aiscend.today.checklistExpanded") private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            toggleRow
            if expanded {
                ForEach(summary.sections) { section in
                    sectionView(section)
                }
            }
        }
        .accessibilityIdentifier("today-plan-checklist")
    }

    private var toggleRow: some View {
        Button {
            AIscendHaptics.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88)) {
                expanded.toggle()
            }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "checklist")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(expanded ? "Hide the full list" : "See all \(summary.totalCount) steps")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer(minLength: 0)
                Text("tick any step yourself")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .opacity(expanded ? 0 : 1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .frame(minHeight: 50)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(Color.white.opacity(0.055), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(expanded ? "Hide the full list of today's steps" : "See all \(summary.totalCount) of today's steps")
        .accessibilityIdentifier("today-plan-checklist-toggle")
    }

    /// One section per kind of activity, its steps in day order.
    private func sectionView(_ section: TodayPlanSection) -> some View {
        let items = summary.items(in: section)
        let done = items.filter { $0.status == .done }.count
        let remaining = items.filter { $0.isOpen && !$0.isScheduleAnchor }.reduce(0) { $0 + $1.estimatedSeconds }

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
                Label(section.title, systemImage: section.symbol)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("\(done)/\(items.count)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Spacer(minLength: 0)
                if remaining > 0 {
                    Text(TodayPlanSummary.durationText(seconds: remaining))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ForEach(groups(in: items), id: \.key) { group in
                if let skinPeriod = group.skinCarePeriod {
                    skinCareGroupHeader(title: group.key, period: skinPeriod, items: group.items)
                }
                rowGroup(group.items)
            }
        }
        .accessibilityIdentifier("today-plan-section-\(section.rawValue)")
    }

    /// One surface per group, rows split by hairlines, so the plan reads as a list
    /// rather than a stack of separate cards.
    private func rowGroup(_ items: [TodayStep]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(AIscendTheme.Colors.divider)
                        .frame(height: 1)
                        .padding(.leading, 68)
                }
                TodayPlanItemRow(item: item, actions: actions)
            }
        }
        .background(
            Color.white.opacity(0.045),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(Color.white.opacity(0.055), lineWidth: 1)
        )
    }

    private struct Group {
        let key: String
        let items: [TodayStep]
        let skinCarePeriod: SkinCareSessionPeriod?
    }

    /// Keeps each skin care session's steps together under one header with its Start button.
    private func groups(in items: [TodayStep]) -> [Group] {
        var result: [Group] = []
        for item in items {
            let key = item.kind == .skinCare ? (item.groupTitle ?? "skin") : "steps"
            if let last = result.last, last.key == key {
                result[result.count - 1] = Group(key: key, items: last.items + [item], skinCarePeriod: last.skinCarePeriod)
            } else {
                let skin: SkinCareSessionPeriod? = item.kind == .skinCare
                    ? (item.period == .evening ? .evening : .morning)
                    : nil
                result.append(Group(key: key, items: [item], skinCarePeriod: skin))
            }
        }
        return result
    }

    private func skinCareGroupHeader(title: String, period: SkinCareSessionPeriod, items: [TodayStep]) -> some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Spacer(minLength: 0)
            Button {
                actions.openSkinCareSession(period)
            } label: {
                Label("Start session", systemImage: "play.fill")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 32)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the skin care session with a big guide and timer for each step")
        }
        .padding(.top, 4)
    }
}

struct TodayPlanItemRow: View {
    let item: TodayStep
    let actions: TodayPlanActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                checkControl

                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                        expanded.toggle()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(item.isOpen ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                            .strikethrough(item.status == .done, color: AIscendTheme.Colors.textMuted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        metaLine
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(expanded ? "Hides details" : "Shows how to do it and why it's in your plan")

                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, AIscendTheme.Spacing.small)

            if expanded {
                TodayPlanItemDetail(item: item, actions: actions)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.bottom, AIscendTheme.Spacing.small)
                    .transition(.opacity)
            }
        }
        .accessibilityIdentifier("today-plan-item-\(item.id)")
    }

    private var metaLine: some View {
        HStack(spacing: 6) {
            switch item.status {
            case .done:
                Text("Done")
                    .foregroundStyle(AIscendTheme.Colors.success)
            case .skipped:
                Text("Skipped today")
            case .open:
                openMetaText
            }
        }
        .font(.system(size: 11.5, weight: .medium, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.textMuted)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    /// "Glow-up plan, 4 min, From your scan", with the basis in the accent.
    private var openMetaText: Text {
        var plain = [item.durationLabel]
        if let group = item.groupTitle, item.kind != .skinCare {
            plain.insert(group, at: 0)
        }
        if item.kind != .skinCare, !item.isScheduleAnchor {
            plain.insert(item.period.title, at: 0)
        }
        if item.isOptional { plain.append("optional") }
        let base = Text(plain.joined(separator: ", "))
        guard item.why.basis != .general else { return base }
        return base
            + Text(", ")
            + Text(item.why.basis.label).foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.85))
    }

    @ViewBuilder
    private var checkControl: some View {
        switch item.status {
        case .open:
            Button {
                if actions.complete(item, .checklist) {
                    AIscendHaptics.success()
                } else {
                    AIscendHaptics.error()
                }
            } label: {
                Image(systemName: "circle")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(AIscendTheme.Colors.borderStrong)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mark \(item.title) done")
        case .done:
            Button {
                actions.reopen(item)
                AIscendHaptics.selection()
            } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.success)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.title), done. Double-tap to undo.")
        case .skipped:
            Button {
                actions.reopen(item)
                AIscendHaptics.selection()
            } label: {
                Image(systemName: "arrow.uturn.backward.circle")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.title), skipped today. Double-tap to bring it back.")
        }
    }
}

/// Instructions, the "why", and controls. Shared by the checklist row; the guided
/// flow shows the same content one step per screen.
struct TodayPlanItemDetail: View {
    let item: TodayStep
    let actions: TodayPlanActions

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            TodayPlanInstructions(item: item, isMissingProduct: actions.isMissingProduct(item))
            TodayPlanWhyBlock(item: item, startsExpanded: false, onExplain: explainAction)

            GlowPlanFlowRow(spacing: 8) {
                if item.isOpen {
                    Button {
                        actions.startGuided(item)
                    } label: {
                        Label(item.kind.opensOwnSession ? "Start session" : "Guide me", systemImage: "play.fill")
                    }
                    .buttonStyle(GlowPlanChipButtonStyle(prominent: true))
                    Button("Skip today") {
                        actions.skip(item, .checklist)
                        AIscendHaptics.selection()
                    }
                    .buttonStyle(GlowPlanChipButtonStyle())
                    if let remindLater = actions.remindLater, !item.kind.opensOwnSession {
                        Button("Later today") {
                            remindLater(item)
                        }
                        .buttonStyle(GlowPlanChipButtonStyle())
                    }
                }
                Button("This isn't working for me") { actions.openFeedback(item) }
                    .buttonStyle(GlowPlanChipButtonStyle())
                Button {
                    actions.askCoach(.helpWithStep(item))
                } label: {
                    Label("Help with this step", systemImage: "bubble.left")
                }
                .buttonStyle(GlowPlanChipButtonStyle())
            }
        }
    }

    private var explainAction: (() -> Void)? {
        guard item.why.basis == .scan || item.why.basis == .scanAndPreference else { return nil }
        return { actions.askCoach(.explainFinding(item)) }
    }
}

struct TodayPlanInstructions: View {
    let item: TodayStep
    let isMissingProduct: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !item.summary.isEmpty {
                Text(item.summary)
                    .font(.system(size: 14))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let amount = item.amount {
                Label(amount, systemImage: "drop")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            ForEach(Array(item.instructions.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(index + 1).")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .accessibilityHidden(true)
                    Text(step)
                        .font(.system(size: 13.5))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if !item.materials.isEmpty {
                Text("You'll need: \(item.materials.joined(separator: ", "))")
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isMissingProduct, let product = item.productKind {
                Label {
                    Text("You haven't marked a \(product.title.lowercased()) as something you own. Skip it today, or update what you own in Plan settings.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "bag.badge.questionmark")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
            }
            if let safety = item.safetyNote {
                Label {
                    Text(safety).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.shield")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
            }
        }
    }
}

struct TodayPlanWhyBlock: View {
    let item: TodayStep
    var startsExpanded = false
    var onExplain: (() -> Void)?
    @State private var expanded: Bool?

    var body: some View {
        DisclosureGroup(isExpanded: Binding(
            get: { expanded ?? startsExpanded },
            set: { expanded = $0 }
        )) {
            VStack(alignment: .leading, spacing: 6) {
                TodayPlanBasisChip(basis: item.why.basis)
                Text(item.why.text)
                    .font(.system(size: 13))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(item.why.evidence, id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let review = item.why.review {
                    Text("How to review it: \(review)")
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let onExplain {
                    Button(action: onExplain) {
                        Label("Explain this finding", systemImage: "bubble.left.and.text.bubble.right")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Why this is in my plan")
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .tint(AIscendTheme.Colors.textMuted)
    }
}

// MARK: - Guided flow

struct TodayGuidedRoutineView: View {
    let summary: TodayPlanSummary
    let startItemID: String?
    let actions: TodayPlanActions
    /// Builds "This step isn't working" here: a sheet can't open from behind this cover.
    let feedbackContent: (TodayStep, @escaping () -> Void) -> AnyView
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var period: TodayPlanPeriod?
    @State private var currentID: String?
    @State private var saveFailedItemID: String?
    @State private var isFinished = false
    @State private var timerEnd: Date?
    @State private var pausedRemaining: Int?
    @State private var timerDone = false
    @State private var feedbackItem: TodayStep?

    private var activePeriod: TodayPlanPeriod {
        period ?? summary.item(id: startItemID ?? "")?.period ?? summary.nextItem?.period ?? summary.currentPeriod
    }

    private var periodItems: [TodayStep] { guidedItems(in: activePeriod) }

    /// Skin care and care sessions run full screen on their own, so this flow takes the rest.
    private func guidedItems(in period: TodayPlanPeriod) -> [TodayStep] {
        summary.items(in: period).filter { !$0.kind.opensOwnSession }
    }

    private var current: TodayStep? {
        guard let currentID, let item = summary.item(id: currentID), item.isOpen else { return nil }
        return item
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.small)

                if isFinished || current == nil {
                    finishedView
                } else if let current {
                    stepView(current)
                        .id(current.id)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $feedbackItem) { item in
            feedbackContent(item) { feedbackItem = nil }
        }
        .onAppear {
            TodayGuidedPresence.isActive = true
            begin()
        }
        .onDisappear {
            TodayGuidedPresence.isActive = false
            // Lets anything deferred while the flow was open (the notification ask) run now.
            NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
        }
        .onChange(of: summary) { _, _ in
            // A step finished elsewhere (checklist, skin care session) moves the flow on.
            guard !isFinished, currentID != nil, current == nil else { return }
            advance(from: currentID)
        }
        .task(id: timerEnd) {
            guard let end = timerEnd else { return }
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, timerEnd == end else { return }
            timerEnd = nil
            pausedRemaining = nil
            timerDone = true
            AIscendHaptics.success()
        }
        .accessibilityIdentifier("today-guided-routine")
    }

    // MARK: Flow

    private func begin() {
        guard currentID == nil else { return }
        let start = startItemID.flatMap { summary.item(id: $0) }.flatMap { $0.isOpen && !$0.kind.opensOwnSession ? $0 : nil }
            ?? summary.guidedQueue.first { !$0.kind.opensOwnSession }
        period = start?.period ?? summary.currentPeriod
        currentID = start?.id
        isFinished = start == nil
    }

    private func advance(from itemID: String?) {
        resetTimer()
        saveFailedItemID = nil
        let open = periodItems.filter(\.isOpen)
        let next: TodayStep?
        if let itemID, let index = periodItems.firstIndex(where: { $0.id == itemID }) {
            let rotated = Array(periodItems[(index + 1)...]) + Array(periodItems[..<index])
            next = rotated.first { $0.isOpen && $0.id != itemID }
        } else {
            next = open.first { $0.id != itemID }
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88)) {
            if let next {
                currentID = next.id
            } else {
                isFinished = true
            }
        }
    }

    private func markDone(_ item: TodayStep) {
        if actions.complete(item, .guided) {
            AIscendHaptics.success()
            advance(from: item.id)
        } else {
            AIscendHaptics.error()
            saveFailedItemID = item.id
        }
    }

    private func skip(_ item: TodayStep) {
        actions.skip(item, .guided)
        AIscendHaptics.selection()
        advance(from: item.id)
    }

    private func startPeriod(_ next: TodayPlanPeriod) {
        guard let first = guidedItems(in: next).first(where: \.isOpen) else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            period = next
            currentID = first.id
            isFinished = false
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        let total = periodItems.count
        let closed = periodItems.filter { !$0.isOpen }.count
        let position = current.flatMap { item in periodItems.firstIndex { $0.id == item.id } }.map { $0 + 1 }

        return VStack(spacing: AIscendTheme.Spacing.small) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close. Your progress is saved.")

                Spacer()

                VStack(spacing: 1) {
                    Text("\(activePeriod.title) routine")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    if let position, !isFinished {
                        Text("Step \(position) of \(total)")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .monospacedDigit()
                    }
                }
                .accessibilityElement(children: .combine)

                Spacer()

                Color.clear.frame(width: 44, height: 44)
            }
            GlowPlanProgressBar(progress: total == 0 ? 0 : Double(closed) / Double(total))
                .accessibilityLabel("\(closed) of \(total) steps finished or skipped")
        }
    }

    // MARK: Step

    private func stepView(_ item: TodayStep) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let group = item.groupTitle {
                            Text(group)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        }
                        Text(item.title)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        HStack(spacing: 6) {
                            Text(item.durationLabel)
                            TodayPlanBasisChip(basis: item.why.basis)
                        }
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }

                    TodayPlanInstructions(item: item, isMissingProduct: actions.isMissingProduct(item))
                        .padding(AIscendTheme.Spacing.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))

                    if let seconds = item.timerSeconds {
                        timerCard(seconds: seconds)
                    }

                    TodayPlanWhyBlock(
                        item: item,
                        startsExpanded: false,
                        onExplain: item.why.basis == .scan || item.why.basis == .scanAndPreference
                            ? { actions.askCoach(.explainFinding(item)) }
                            : nil
                    )
                    .padding(AIscendTheme.Spacing.medium)
                    .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
            }

            footer(item)
        }
    }

    private func footer(_ item: TodayStep) -> some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if saveFailedItemID == item.id {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(AIscendTheme.Colors.error)
                    Text("That step didn't save. Your other steps are safe.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Try again") { markDone(item) }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .buttonStyle(.plain)
                }
                .padding(AIscendTheme.Spacing.small)
                .background(AIscendTheme.Colors.error.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityElement(children: .combine)
            }

            Button {
                markDone(item)
            } label: {
                AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("today-guided-done")

            Button {
                skip(item)
            } label: {
                Text("Skip this step today")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Skipped steps don't count as done. You can bring it back from the list.")
            .accessibilityIdentifier("today-guided-skip")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.canvasBottom.opacity(0), AIscendTheme.Colors.canvasBottom],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
    }

    // MARK: Timer

    private var timerRunning: Bool { timerEnd != nil }

    private func timerCard(seconds: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timerEnd.map { max(Int(ceil($0.timeIntervalSince(context.date))), 0) }
                ?? pausedRemaining
                ?? seconds
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoutineHomeRing(
                        progress: timerDone ? 1 : 1 - Double(remaining) / Double(max(seconds, 1)),
                        tint: timerDone ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow,
                        lineWidth: 6
                    )
                    Text(timerDone ? "Done" : Self.clock(remaining))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
                .frame(width: 64, height: 64)

                VStack(alignment: .leading, spacing: 3) {
                    Text(timerDone ? "Time's up" : "Step timer")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(timerDone ? "Tap Done when you've finished." : "Optional. Tap Done whenever you're finished.")
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Button {
                    toggleTimer(seconds: seconds, remaining: remaining)
                } label: {
                    Image(systemName: timerRunning ? "pause.fill" : (timerDone ? "arrow.counterclockwise" : "play.fill"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(AIscendTheme.Colors.accentGlow))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(timerRunning ? "Pause timer" : (timerDone ? "Restart timer" : "Start timer"))
            }
            .accessibilityElement(children: .contain)
            .accessibilityValue(timerDone ? "Time's up" : "\(remaining) seconds left")
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }

    private func toggleTimer(seconds: Int, remaining: Int) {
        AIscendHaptics.selection()
        if timerRunning {
            pausedRemaining = remaining
            timerEnd = nil
        } else if timerDone {
            timerDone = false
            pausedRemaining = nil
            timerEnd = .now.addingTimeInterval(TimeInterval(seconds))
        } else {
            timerEnd = .now.addingTimeInterval(TimeInterval(pausedRemaining ?? seconds))
            pausedRemaining = nil
        }
    }

    private func resetTimer() {
        timerEnd = nil
        pausedRemaining = nil
        timerDone = false
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    // MARK: Finished

    private var finishedView: some View {
        let done = periodItems.filter { $0.status == .done }.count
        let skipped = periodItems.filter { $0.status == .skipped }.count
        // Only later parts of the day: offering this morning's steps at night isn't useful.
        let laterPeriod = TodayPlanPeriod.allCases.first { candidate in
            candidate.sortRank > max(activePeriod.sortRank, summary.currentPeriod.sortRank)
                && guidedItems(in: candidate).contains(where: \.isOpen)
        }

        return VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer()
            CendiView(mood: done > 0 ? .celebrating : .happy, size: 120, isInteractive: false)
                .accessibilityHidden(true)
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text(summary.isClosed
                     ? (summary.isComplete ? "Today's plan is done" : "That's everything for today")
                     : "\(activePeriod.title) routine finished")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                Text(finishedDetail(done: done, skipped: skipped))
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            Spacer()
            VStack(spacing: AIscendTheme.Spacing.small) {
                if let laterPeriod {
                    Button {
                        startPeriod(laterPeriod)
                    } label: {
                        AIscendButtonLabel(
                            title: "Go to \(laterPeriod.title.lowercased()), \(guidedItems(in: laterPeriod).filter(\.isOpen).count) left",
                            leadingSymbol: laterPeriod.symbol
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
                Button(action: onClose) {
                    AIscendButtonLabel(title: "Close")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("today-guided-close")
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.large)
        }
    }

    private func finishedDetail(done: Int, skipped: Int) -> String {
        var parts: [String] = []
        if done > 0 { parts.append("\(done) done") }
        if skipped > 0 { parts.append("\(skipped) skipped") }
        let tally = parts.isEmpty ? "" : parts.joined(separator: " · ") + ". "
        if summary.isClosed {
            return tally + "Tomorrow starts fresh."
        }
        return tally + "The rest of today's steps are waiting in your plan whenever you're ready."
    }
}
