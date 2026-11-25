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

// MARK: - Cendi outfit

extension AIscendMascot.Outfit {
    /// Dresses Cendi for what's next: spa band before skin care, sweatband before
    /// movement, night cap late in the evening.
    static func routine(for next: TodayStep?, now: Date = .now) -> AIscendMascot.Outfit {
        if let next {
            if next.kind == .skinCare { return .skincare }
            if next.section == .movement { return .training }
            let text = "\(next.analyticsCategory) \(next.title)".lowercased()
            if ["workout", "training", "movement", "exercise", "gym", "walk", "run", "stretch"].contains(where: text.contains) {
                return .training
            }
        }
        let hour = Calendar.current.component(.hour, from: now)
        return hour >= 21 || hour < 4 ? .sleep : .none
    }
}

extension CendiOutfit {
    /// Roles the flat mascot outfits can't show: Mentor before a lesson, the hydration coach
    /// before a water step. nil keeps the outfit from `AIscendMascot.Outfit.routine(for:)`.
    static func routineRole(for next: TodayStep?) -> CendiOutfit? {
        guard let next else { return nil }
        if next.kind == .knowledge { return .chat }
        let text = "\(next.analyticsCategory) \(next.title)".lowercased()
        if ["water", "hydrat"].contains(where: text.contains) { return .water }
        return nil
    }
}

// MARK: - Hero

/// Today's one hero: Cendi inside the day's progress ring, one line on what today is
/// for, one progress line and one button. The steps themselves are in the list below.
struct TodayCendiHero: View {
    let summary: TodayPlanSummary
    let hasScan: Bool
    let isWeeklyReviewDue: Bool
    /// Cendi's reaction to the latest real completion.
    let cendiEvent: CendiEvent?
    let onStart: () -> Void
    let onSetUp: () -> Void
    let onStartScan: () -> Void
    let onOpenWeeklyReview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                ZStack {
                    RoutineHomeRing(
                        progress: summary.progress,
                        tint: summary.isComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow,
                        lineWidth: 5
                    )
                    CendiView(
                        mood: mood,
                        size: 66,
                        showsHalo: false,
                        outfit: .routine(for: summary.nextItem),
                        role: .routineRole(for: summary.nextItem),
                        event: cendiEvent
                    )
                }
                .frame(width: 92, height: 92)

                CendiBubble(text: summary.gainLine)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Cendi: \(summary.gainLine)")
                    .accessibilityIdentifier("routine-cendi-row")
            }

            if summary.totalCount > 0 {
                Text(progressText)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel(progressText + ". Skipped steps don't count as done.")
                    .accessibilityIdentifier("today-plan-progress")
            }

            primaryAction

            if !hasScan, summary.totalCount > 0, !summary.isClosed {
                Button(action: onStartScan) {
                    Label("General steps for now. Scan to personalise", systemImage: "viewfinder")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.plain)
                .accessibilityHint("A face scan lets the plan point to what it actually saw")
            }
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("today-plan-hero")
    }

    private var mood: AIscendMascot.Mood {
        if summary.totalCount == 0 { return .thinking }
        return summary.isComplete ? .proud : .happy
    }

    /// "Short version · 3 of 9 done · 2 optional · about 8 min left".
    private var progressText: String {
        var parts = ["\(summary.doneCount) of \(summary.countedCount) done"]
        if summary.skippedCount > 0 { parts.append("\(summary.skippedCount) skipped") }
        if summary.optionalOpenCount > 0 { parts.append("\(summary.optionalOpenCount) optional") }
        if !summary.isClosed {
            parts.append(summary.remainingSeconds > 0 ? "\(TodayPlanSummary.durationText(seconds: summary.remainingSeconds)) left" : "\(summary.openCount - summary.optionalOpenCount) left")
        }
        if summary.isShortVersion { parts.insert("Short version", at: 0) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var primaryAction: some View {
        if summary.totalCount == 0 {
            Button(action: onSetUp) {
                AIscendButtonLabel(title: "Set up my plan", leadingSymbol: "slider.horizontal.3")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        } else if summary.isClosed {
            if isWeeklyReviewDue {
                Button(action: onOpenWeeklyReview) {
                    AIscendButtonLabel(title: "Open this week's review", leadingSymbol: "calendar")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        } else {
            Button(action: onStart) {
                AIscendButtonLabel(title: startTitle, leadingSymbol: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityHint(summary.nextItem?.kind.opensOwnSession == true
                ? "Opens a guided session with a timer for \(summary.nextItem?.title ?? "the next step")"
                : "Cendi walks you through one step at a time")
            .accessibilityIdentifier("today-plan-start")
        }
    }

    /// "Start today · 14 min" / "Continue · 8 min".
    private var startTitle: String {
        let title = summary.hasStarted ? "Continue" : "Start today"
        let seconds = summary.remainingSeconds
        guard seconds > 0 else { return title }
        return "\(title) · \(Int((Double(seconds) / 60).rounded(.up))) min"
    }
}

// MARK: - Sync notice

enum TodayPlanSyncIssue: Equatable {
    /// Saved on this iPhone; the account copy returned an error.
    case notSynced
    /// The latest change didn't save on the device itself.
    case localSaveFailed
}

/// Shown only for real problems: Firestore queues writes while offline instead of
/// failing, so plain background syncing never raises this. Stays until resolved.
struct TodayPlanSyncNotice: View {
    let issue: TodayPlanSyncIssue?
    let onRetry: () async -> Bool

    enum Phase: Equatable { case idle, retrying, waiting, failedAgain, synced }
    @State private var phase: Phase = .idle

    var body: some View {
        Group {
            if let issue {
                row(issue)
            } else if phase == .synced {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "checkmark.icloud")
                        .foregroundStyle(AIscendTheme.Colors.success)
                    Text("Saved to your account.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, AIscendTheme.Spacing.small)
                .frame(minHeight: 36)
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        }
        .animation(AIscendTheme.Motion.soft, value: phase)
        .animation(AIscendTheme.Motion.soft, value: issue)
        .onChange(of: issue) { oldIssue, newIssue in
            // A fresh problem starts from the plain message, not a stale outcome.
            if oldIssue == nil, newIssue != nil, phase != .retrying, phase != .waiting { phase = .idle }
        }
        .accessibilityIdentifier("today-plan-sync-notice")
    }

    private func row(_ issue: TodayPlanSyncIssue) -> some View {
        let isLocal = issue == .localSaveFailed
        let busy = phase == .retrying || phase == .waiting
        return HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            if busy {
                SwiftUI.ProgressView().controlSize(.small)
            } else {
                Image(systemName: isLocal ? "exclamationmark.triangle" : "icloud.slash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isLocal ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.textMuted)
            }
            Text(message(isLocal: isLocal))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !busy {
                Button(phase == .failedAgain ? "Try again" : "Retry", action: retry)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityHint(isLocal ? "Saves your latest change on this iPhone" : "Sends your progress to your account")
                    .accessibilityIdentifier("today-plan-sync-retry")
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .background(
            (isLocal ? AIscendTheme.Colors.accentAmber.opacity(0.1) : Color.white.opacity(0.04)),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }

    private func message(isLocal: Bool) -> String {
        if isLocal {
            return phase == .retrying || phase == .waiting
                ? "Saving your latest change…"
                : "Your latest change didn’t save on this iPhone."
        }
        switch phase {
        case .retrying: return "Copying your progress to your account…"
        case .waiting: return "Waiting for a connection. It’ll finish when you’re online."
        case .failedAgain: return "Still not in your account. It’s safe on this iPhone."
        case .idle, .synced: return "Saved on this iPhone. Not in your account yet."
        }
    }

    private func retry() {
        guard phase != .retrying, phase != .waiting else { return }
        phase = .retrying
        Task { @MainActor in
            // Firestore waits for a connection rather than failing, so say so after a while.
            let slow = Task { @MainActor in
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled, phase == .retrying { phase = .waiting }
            }
            let sent = await onRetry()
            slow.cancel()
            phase = sent ? .synced : .failedAgain
            UIAccessibility.post(
                notification: .announcement,
                argument: sent ? "Saved to your account." : "Still not in your account. It’s safe on this iPhone."
            )
            if sent {
                try? await Task.sleep(for: .seconds(3))
                if phase == .synced { phase = .idle }
            }
        }
    }
}

// MARK: - Steps

/// Today's steps by part of the day (at most three sections). A part of the day with
/// nothing left folds to its header. Tap a circle to tick, a row to be guided, and
/// touch and hold (or VoiceOver actions) to skip, delay or ask for help.
struct TodayStepsList: View {
    let summary: TodayPlanSummary
    let actions: TodayPlanActions
    @State private var expandedPeriods: Set<TodayPlanPeriod> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            ForEach(summary.periods) { period in
                periodSection(period)
            }
        }
        .accessibilityIdentifier("today-plan-checklist")
    }

    private func periodSection(_ period: TodayPlanPeriod) -> some View {
        let items = summary.items(in: period)
        let done = items.filter { $0.status == .done }.count
        let isClosed = summary.openCount(in: period) == 0
        let isFolded = isClosed && !expandedPeriods.contains(period)
        let remaining = summary.remainingSeconds(in: period)

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
                Label(period.title, systemImage: period.symbol)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("\(done)/\(items.count)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(isClosed ? AIscendTheme.Colors.success : AIscendTheme.Colors.textSecondary)
                Spacer(minLength: 0)
                if isClosed {
                    Button(isFolded ? "Show" : "Hide") {
                        AIscendHaptics.selection()
                        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88)) {
                            if isFolded { expandedPeriods.insert(period) } else { expandedPeriods.remove(period) }
                        }
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 32)
                    .accessibilityLabel(isFolded ? "Show \(period.title.lowercased()) steps" : "Hide \(period.title.lowercased()) steps")
                } else if remaining > 0 {
                    Text(TodayPlanSummary.durationText(seconds: remaining))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isHeader)

            if !isFolded {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Rectangle()
                                .fill(AIscendTheme.Colors.divider)
                                .frame(height: 1)
                                .padding(.leading, 60)
                        }
                        TodayTaskRow(
                            model: item.rowModel,
                            isNext: item.id == summary.nextItem?.id,
                            onCheck: { check(item) },
                            onOpen: item.isOpen ? { actions.startGuided(item) } : nil
                        )
                        .contextMenu { secondaryActions(item) }
                        .accessibilityActions { secondaryActions(item) }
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
                .transition(.opacity)
            }
        }
        .accessibilityIdentifier("today-plan-section-\(period.rawValue)")
    }

    private func check(_ item: TodayStep) {
        if item.isOpen {
            if actions.complete(item, .checklist) {
                AIscendHaptics.success()
            } else {
                AIscendHaptics.error()
            }
        } else {
            actions.reopen(item)
            AIscendHaptics.selection()
        }
    }

    @ViewBuilder
    private func secondaryActions(_ item: TodayStep) -> some View {
        if item.isOpen {
            Button("Skip today", systemImage: "forward.end") {
                actions.skip(item, .checklist)
                AIscendHaptics.selection()
            }
            if let remindLater = actions.remindLater, !item.kind.opensOwnSession, item.kind != .knowledge {
                Button("Later today", systemImage: "clock") { remindLater(item) }
            }
        }
        Button("This isn't working for me", systemImage: "hand.raised") { actions.openFeedback(item) }
        Button("Help with this step", systemImage: "bubble.left") { actions.askCoach(.helpWithStep(item)) }
    }
}

/// One Today step. Draws only from `TodayTaskRowModel`, so any task source can use it.
struct TodayTaskRow: View {
    let model: TodayTaskRowModel
    var isNext = false
    let onCheck: () -> Void
    /// Nil when the step is closed; the row is then read-only apart from the circle.
    var onOpen: (() -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.xSmall) {
            Button(action: onCheck) {
                checkIcon
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(checkLabel)

            if let onOpen {
                Button(action: onOpen) { content }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilitySummary)
                    .accessibilityHint("Opens it with instructions. More options in actions.")
            } else {
                content
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilitySummary)
            }
        }
        .padding(.vertical, 6)
        .padding(.leading, AIscendTheme.Spacing.xSmall)
        .padding(.trailing, AIscendTheme.Spacing.small)
        .accessibilityIdentifier("today-plan-item-\(model.id)")
    }

    private var content: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(model.status == .open ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                    .strikethrough(model.status == .done, color: AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Image(systemName: model.symbol)
                        .font(.system(size: 10, weight: .semibold))
                    Text(metaText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if isNext, model.status == .open {
                        Text("Next")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(AIscendTheme.Colors.accentGlow.opacity(0.14), in: Capsule())
                            .fixedSize()
                    }
                }
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(model.status == .done ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if onOpen != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var metaText: String {
        switch model.status {
        case .done: "Done"
        case .skipped: "Skipped today"
        case .open: model.isOptional ? "\(model.durationLabel), optional" : model.durationLabel
        }
    }

    @ViewBuilder
    private var checkIcon: some View {
        switch model.status {
        case .open:
            Image(systemName: "circle")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(AIscendTheme.Colors.borderStrong)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.success)
        case .skipped:
            Image(systemName: "arrow.uturn.backward.circle")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private var checkLabel: String {
        switch model.status {
        case .open: "Mark \(model.title) done"
        case .done: "\(model.title), done. Double-tap to undo."
        case .skipped: "\(model.title), skipped today. Double-tap to bring it back."
        }
    }

    private var accessibilitySummary: String {
        "\(model.title), \(metaText)\(isNext && model.status == .open ? ", next up" : "")"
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
