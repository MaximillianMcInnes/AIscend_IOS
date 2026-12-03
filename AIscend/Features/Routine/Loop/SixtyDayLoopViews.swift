//
//  SixtyDayLoopViews.swift
//  AIscend
//
//  The Routine tab as one 60-day loop: a day ring, one Cendi line, today's steps by focus
//  area and one button. The done screen, the day 30 / 60 rundown and "My plan" live here too.
//

import SwiftUI

// MARK: - Primary action

/// The one thing the big button does right now.
enum LoopPrimaryAction: Equatable {
    case rescan
    case rundown
    case start(title: String, minutes: Int)
    case photo
    case checkIn
    case seeToday

    var title: String {
        switch self {
        case .rescan: "Re-scan · 2 min"
        case .rundown: "See what changed"
        case .start(let title, let minutes): "\(title) · \(minutes) min"
        case .photo: "Optional progress photo"
        case .checkIn: "Weekly check-in · 2 min"
        case .seeToday: "See today"
        }
    }

    var symbol: String {
        switch self {
        case .rescan: "faceid"
        case .rundown: "rectangle.split.2x1"
        case .start: "play.fill"
        case .photo, .checkIn: "camera.fill"
        case .seeToday: "checkmark.seal.fill"
        }
    }
}

// MARK: - Home

struct LoopHomeView: View {
    let loop: SixtyDayLoop
    let cendiLine: String
    let cendiEvent: CendiEvent?
    let groups: [LoopFocusGroup]
    /// Earlier parts of the day, folded into one row.
    let earlierItems: [TodayStep]
    let primary: LoopPrimaryAction
    let onPrimary: () -> Void
    let onOpenItem: (TodayStep) -> Void
    let onUnlock: () -> Void
    let onOpenMyPlan: () -> Void

    @State private var showsEarlier = false
    @AppStorage(LoopTodayBlocks.tipSeenKey) private var tipSeen = false

    private var openGroups: [LoopFocusGroup] { groups.filter { !$0.isLocked && !$0.items.isEmpty } }
    private var lockedGroups: [LoopFocusGroup] { groups.filter(\.isLocked) }
    private var todayItems: [TodayStep] { openGroups.flatMap(\.items) + earlierItems }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            header
            hero
            todayCard
        }
    }

    private var header: some View {
        HStack {
            Text("Routine")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Spacer()
            Button(action: onOpenMyPlan) {
                Label("My plan", systemImage: "calendar")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Color.white.opacity(0.07), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("loop-my-plan")
        }
    }

    /// Compact daily summary: a small Cendi line, where the user is in the 60 days, and the one button. Time shows only on the button; completion only in the Today card.
    private var hero: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                CendiView(mood: .happy, size: 40, event: cendiEvent)
                Text(cendiLine)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Cendi: \(cendiLine)")
                    .accessibilityIdentifier("loop-cendi-line")
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Day \(loop.day) of \(SixtyDayLoop.length)")
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    Label(loop.rescanChipText, systemImage: "faceid")
                        .foregroundStyle(loop.isRescanDue ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.accentGlow)
                        .accessibilityIdentifier("loop-rescan-chip")
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)

                SwiftUI.ProgressView(value: loop.progress)
                    .tint(AIscendTheme.Colors.accentGlow)
            }
            .accessibilityElement(children: .combine)

            Button(action: onPrimary) {
                AIscendButtonLabel(title: primary.title, leadingSymbol: primary.symbol)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("loop-primary")
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.medium)
    }

    /// Every step for today in one card: what's left now, then the earlier fold, then one locked row.
    private var todayCard: some View {
        let done = todayItems.filter { $0.status == .done }.count
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                if !todayItems.isEmpty {
                    Text("\(done) of \(todayItems.count) done")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(done == todayItems.count ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if !tipSeen, upcoming.contains(where: \.isOpen) {
                tip
            }

            if upcoming.isEmpty && earlierItems.isEmpty {
                Text(lockedGroups.isEmpty ? "Nothing planned for today yet." : "Nothing left for now. Nice.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44, alignment: .leading)
            } else {
                ForEach(blocks, id: \.period) { block in
                    periodBlock(block.period, items: block.items)
                }
            }

            if !earlierItems.isEmpty {
                divider
                earlierRow
            }

            if !lockedGroups.isEmpty {
                divider
                lockedRow
            }
        }
        .routineHomeCard()
    }

    // MARK: Time-of-day blocks

    private var currentPeriod: TodayPlanPeriod { TodayPlanPeriod.current(at: .now) }
    /// Unlocked steps from now on, in the order the plan gives them.
    private var upcoming: [TodayStep] { openGroups.flatMap(\.items) }
    private var blocks: [LoopTodayBlocks.Block] { LoopTodayBlocks.blocks(upcoming, current: currentPeriod) }
    private var nextItem: TodayStep? { LoopTodayBlocks.next(in: blocks) }

    private func periodBlock(_ period: TodayPlanPeriod, items: [TodayStep]) -> some View {
        let isNow = period == currentPeriod
        let done = items.filter { $0.status == .done }.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: period.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(isNow ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                Text(period.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(isNow ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                if isNow {
                    Text("Now")
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(AIscendTheme.Colors.accentGlow.opacity(0.16), in: Capsule())
                }
                Spacer(minLength: 0)
                if !items.isEmpty {
                    Text("\(done) of \(items.count)")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }
            .padding(.top, AIscendTheme.Spacing.xSmall)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if items.isEmpty {
                Text(LoopTodayBlocks.emptyLine(for: period, next: nextItem))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 40, alignment: .leading)
            }
            ForEach(items) { item in
                LoopStepRow(item: item, isNext: item.id == nextItem?.id) {
                    tipSeen = true
                    onOpenItem(item)
                }
            }
        }
        .accessibilityIdentifier("loop-period-\(period.rawValue)")
    }

    /// Shown once: what tapping a step does.
    private var tip: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            CendiStill(mood: .happy, size: 32)
            Text("Tap a step to start it. I'll walk you through it and tick it off when you're done.")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                withAnimation(AIscendTheme.Motion.reveal) { tipSeen = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss tip")
        }
        .padding(.leading, AIscendTheme.Spacing.small)
        .background(
            AIscendTheme.Colors.accentGlow.opacity(0.10),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
        )
        .accessibilityIdentifier("loop-today-tip")
    }

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
    }

    private var earlierRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(AIscendTheme.Motion.reveal) { showsEarlier.toggle() }
            } label: {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: earlierItems.contains(where: \.isOpen) ? "sun.max.fill" : "checkmark.circle.fill")
                        .foregroundStyle(earlierItems.contains(where: \.isOpen) ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.success)
                        .frame(width: 24)
                    Text(earlierTitle)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Spacer(minLength: 0)
                    Text("\(earlierItems.filter { $0.status == .done }.count) of \(earlierItems.count)")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .fixedSize()
                    Image(systemName: showsEarlier ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("loop-earlier-row")

            if showsEarlier {
                ForEach(earlierItems) { item in
                    LoopStepRow(item: item) { onOpenItem(item) }
                }
            }
        }
    }

    private var earlierTitle: String {
        let periods = Set(earlierItems.map(\.period))
        return periods.count == 1 ? "This \(periods.first!.title.lowercased())" : "Earlier today"
    }

    /// Locked areas and the upgrade share one row instead of a block each.
    private var lockedRow: some View {
        let steps = lockedGroups.reduce(0) { $0 + $1.items.count }
        return Button(action: onUnlock) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lockedGroups.map(\.area.shortTitle).formatted(.list(type: .and)))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(steps > 0 ? "\(steps) more \(steps == 1 ? "step" : "steps") in the 60-Day Plan" : "Unlock with the 60-Day Plan")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the 60-Day Plan")
        .accessibilityIdentifier("loop-get-plan")
    }
}

private struct LoopStepRow: View {
    let item: TodayStep
    var isNext = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: statusSymbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(item.status == .done ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                    .frame(width: 24)
                Text(item.title)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(item.isOpen ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                    .strikethrough(item.status == .done, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(2)
                if isNext {
                    Text("Next")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(AIscendTheme.Colors.accentGlow.opacity(0.14), in: Capsule())
                        .fixedSize()
                }
                Spacer(minLength: 0)
                Text(item.durationLabel)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.isOpen)
        .accessibilityValue(item.status.rawValue)
    }

    private var statusSymbol: String {
        switch item.status {
        case .open: "circle"
        case .done: "checkmark.circle.fill"
        case .skipped: "arrow.uturn.right.circle"
        }
    }
}

/// Today's remaining steps split by part of the day. The current part always shows (empty
/// or not) so the Now marker has a home; later parts show only when they hold steps.
enum LoopTodayBlocks {
    static let tipSeenKey = "aiscend.routine.todayTipSeen"

    struct Block: Equatable {
        let period: TodayPlanPeriod
        let items: [TodayStep]
    }

    static func blocks(_ items: [TodayStep], current: TodayPlanPeriod) -> [Block] {
        TodayPlanPeriod.allCases
            .filter { $0.sortRank >= current.sortRank }
            .map { period in Block(period: period, items: items.filter { $0.period == period }) }
            .filter { $0.period == current || !$0.items.isEmpty }
    }

    /// The first open step, earliest part of the day first.
    static func next(in blocks: [Block]) -> TodayStep? {
        blocks.lazy.flatMap(\.items).first(where: \.isOpen)
    }

    /// For an empty part of the day: point at what's coming rather than leave a blank.
    static func emptyLine(for period: TodayPlanPeriod, next: TodayStep?) -> String {
        let now = period == .daytime ? "right now" : "this \(period.title.lowercased())"
        guard let next else { return "Nothing left \(now)." }
        let when = next.period == .evening ? "this evening" : "later"
        return "Nothing \(now). Next up \(when): \(next.title)."
    }
}

// MARK: - Photos

/// Day 1 next to today, 3:4 each.
struct LoopPhotoPair: View {
    let first: DailyPhotoEntry?
    let latest: DailyPhotoEntry?
    let latestLabel: String
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            tile(first, label: "Day 1")
            tile(latest, label: latestLabel)
        }
    }

    private func tile(_ entry: DailyPhotoEntry?, label: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.05))
            if let entry {
                AIscendCachedImage(localURL: store.imageURL(for: entry), remoteURL: entry.remotePhotoURL, maxPixelDimension: 900, contentMode: .fill) {
                    SwiftUI.ProgressView().tint(AIscendTheme.Colors.textMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            } else {
                Image(systemName: "person.crop.rectangle")
                    .font(.system(size: 28))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(label)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(10)
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry == nil ? "\(label): no photo" : "\(label) photo")
    }
}

// MARK: - Done

struct LoopDoneView: View {
    let day: Int
    let first: DailyPhotoEntry?
    let today: DailyPhotoEntry?
    @ObservedObject var store: DailyPhotoStore
    let giftLine: String?
    let onOpenGift: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        CendiView(mood: .proud, size: 96, event: CendiEvent(.routineComplete, id: "loop-done-\(day)"))
                        CendiBubble(text: note, tailEdge: .top, alignment: .center)
                    }
                    Text("Day \(day) done")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    LoopPhotoPair(first: first, latest: today, latestLabel: "Today", store: store)
                    if let giftLine {
                        Button { onOpenGift?() } label: {
                            Label(giftLine, systemImage: "gift.fill")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(onOpenGift == nil)
                        .accessibilityIdentifier("loop-done-gift")
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xLarge)
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: onClose) {
                    AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.medium)
                .accessibilityIdentifier("loop-done-close")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var note: String {
        if first == nil || today == nil || first?.ymd == today?.ymd {
            return "Day \(day) is logged. Each photo makes the next comparison more honest."
        }
        return "Same light, same angle, and let the days do the work. Day 1 is right there for proof."
    }
}

// MARK: - Rundown (day 30 / 60)

struct LoopRundownView: View {
    let day: Int
    let areas: [AnalysisGoal]
    let first: DailyPhotoEntry?
    let today: DailyPhotoEntry?
    @ObservedObject var photoStore: DailyPhotoStore
    let answers: [String: LoopRundownAnswer]
    let onAnswer: (AnalysisGoal, LoopRundownAnswer) -> Void
    let onClose: () -> Void

    @State private var isSharing = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                        CendiView(mood: .thinking, size: 56)
                        CendiBubble(text: "Day \(day). Look at both photos, then tell me honestly what changed. No scores here.")
                    }
                    LoopPhotoPair(first: first, latest: today, latestLabel: "Day \(day)", store: photoStore)
                    ForEach(areas) { area in
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            Label(area.shortTitle, systemImage: area.symbol)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Picker(area.shortTitle, selection: Binding(
                                get: { answers[area.rawValue] },
                                set: { if let value = $0 { onAnswer(area, value) } }
                            )) {
                                ForEach(LoopRundownAnswer.allCases) { answer in
                                    Text(answer.title).tag(Optional(answer))
                                }
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("loop-rundown-\(area.rawValue)")
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xLarge)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Button(action: share) {
                        AIscendButtonLabel(title: isSharing ? "Making your card…" : "Share my progress", leadingSymbol: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .disabled(!isAnswered || isSharing)
                    .accessibilityIdentifier("loop-rundown-share")
                    Button("Done", action: onClose)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("loop-rundown-close")
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.small)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var isAnswered: Bool { areas.allSatisfy { answers[$0.rawValue] != nil } }

    private func share() {
        isSharing = true
        Task { @MainActor in
            var code = AIscendShareLinks.cachedReferralCode
            if code == nil, let created = try? await ReferralService().createReferralCode().referralCode?.uppercased(), !created.isEmpty {
                AIscendShareLinks.cachedReferralCode = created
                code = created
            }
            let card = LoopShareCard(day: day, rows: areas.compactMap { area in answers[area.rawValue].map { (area, $0) } }, referralCode: code)
            let renderer = ImageRenderer(content: card)
            renderer.scale = 3
            var items: [Any] = [AIscendShareLinks.caption("Day \(day) of my 60-day glow-up with AIscend.")]
            if let image = renderer.uiImage { items.insert(image, at: 0) }
            AnalyticsManager.logRaw("loop_rundown_shared", parameters: ["day": day, "has_code": code != nil])
            AIscendShareLinks.presentShareSheet(items: items)
            isSharing = false
        }
    }
}

/// Score-free: the day, what the user said changed, and their code.
struct LoopShareCard: View {
    let day: Int
    let rows: [(AnalysisGoal, LoopRundownAnswer)]
    let referralCode: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("AIscend")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.7))
            Text("Day \(day) of 60")
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack {
                        Text(rows[index].0.shortTitle)
                            .foregroundStyle(Color.white.opacity(0.85))
                        Spacer()
                        Text(rows[index].1.title)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                    }
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                }
            }
            Spacer(minLength: 0)
            Text(referralCode.map { "Join with my code \($0)" } ?? "Start your 60 days on AIscend")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.14), in: Capsule())
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .topLeading)
        .background(
            LinearGradient(colors: [Color(red: 0.24, green: 0.12, blue: 0.48), Color(red: 0.04, green: 0.02, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}

// MARK: - My plan

struct LoopMyPlanView<Tracking: View, Tools: View>: View {
    let loop: SixtyDayLoop
    let groups: [LoopFocusGroup]
    let first: DailyPhotoEntry?
    let latest: DailyPhotoEntry?
    @ObservedObject var photoStore: DailyPhotoStore
    let isPremium: Bool
    let guides: LoopGuidesSection
    /// The next open step in today's plan (unlocked areas only); nil when none is left.
    let nextItem: TodayStep?
    /// False when the next step belongs to a later part of the day, which the loop holds back.
    let canStartNext: Bool
    let onStartNext: () -> Void
    let onEditPlan: () -> Void
    let onOpenPhotos: () -> Void
    let onUnlock: () -> Void
    @ViewBuilder let tracking: () -> Tracking
    @ViewBuilder let tools: () -> Tools

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    nextUp
                    timeline
                    section("Photos") {
                        Button(action: onOpenPhotos) {
                            LoopPhotoPair(first: first, latest: latest, latestLabel: "Latest", store: photoStore)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens all your daily photos")
                    }
                    section("Focus areas") {
                        ForEach(groups) { group in
                            HStack(spacing: AIscendTheme.Spacing.small) {
                                Image(systemName: group.area.symbol)
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    .frame(width: 24)
                                Text(group.area.title)
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                Spacer()
                                Image(systemName: group.isLocked ? "lock.fill" : "checkmark")
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                            }
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .frame(minHeight: 40)
                        }
                        if !isPremium {
                            Button("Get the 60-Day Plan", action: onUnlock)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .frame(minHeight: 40)
                        }
                    }
                    section("Your guides") {
                        guides
                    }
                    section("More") {
                        linkRow("Edit plan", symbol: "slider.horizontal.3", action: onEditPlan)
                            .accessibilityIdentifier("loop-myplan-edit")
                        NavigationLink {
                            tools()
                        } label: {
                            rowLabel("Tools and guides", symbol: "square.grid.2x2")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("loop-myplan-tools")
                        NavigationLink {
                            ZStack {
                                AIscendBackdrop()
                                ScrollView(showsIndicators: false) {
                                    tracking()
                                        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                                        .padding(.vertical, AIscendTheme.Spacing.medium)
                                        .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
                                }
                            }
                            .navigationTitle("Tracking")
                            .toolbar(.visible, for: .navigationBar)
                        } label: {
                            rowLabel("Tracking", symbol: "chart.bar.fill")
                        }
                        .buttonStyle(.plain)
                        Text("Reminders and preferences are in More.")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .navigationTitle("My plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .preferredColorScheme(.dark)
    }

    /// Leads the page: the plan's next scheduled step, startable when its time has come.
    private var nextUp: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Next up")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textSecondary)
                Text(nextItem?.title ?? "All of today's steps are done.")
                    .aiscendTextStyle(.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)
                if let nextItem {
                    Text(nextItem.timeLabel ?? nextItem.period.title)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
            if nextItem != nil, canStartNext {
                Button(action: onStartNext) {
                    Text("Start")
                        .aiscendTextStyle(.buttonLabel, color: .white)
                        .padding(.horizontal, AIscendTheme.Spacing.medium)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityIdentifier("loop-myplan-start-next")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard()
    }

    private var timeline: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach([1, 30, 60], id: \.self) { day in
                VStack(spacing: 6) {
                    Circle()
                        .fill(loop.day >= day ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.12))
                        .frame(width: 14, height: 14)
                    Text(day == 1 ? "Start" : "Day \(day)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(day == 1 ? "First scan" : "Re-scan")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    Text(loop.date(ofDay: day).formatted(.dateTime.month(.abbreviated).day()))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .background(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 2)
                .padding(.horizontal, 60)
                .padding(.top, AIscendTheme.Spacing.medium + 6)
        }
        .routineHomeCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Day \(loop.day) of 60. Re-scans on day 30 and day 60.")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func linkRow(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, symbol: symbol) }
            .buttonStyle(.plain)
    }

    private func rowLabel(_ title: String, symbol: String) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 24)
            Text(title)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .font(.system(size: 15, weight: .medium, design: .rounded))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
