//
//  GlowPlanScreens.swift
//  AIscend
//
//  Today is the default surface. The personalised plan adds Week, Month and
//  Projects; the starter stays a plain checklist with simple upcoming upkeep.
//

import SwiftUI

// MARK: - Today filter

/// Which of today's glow-up rows are plain tick-off habits. Those appear in the Routine
/// tab's unified Today checklist; projects, decisions and blocked steps stay here.
enum GlowPlanTodayFilter {
    static func isSimpleHabit(_ occurrence: GlowPlanOccurrence, in plan: GlowPlan) -> Bool {
        guard occurrence.slot != .appointment,
              [.pending, .snoozed, .completed, .skipped].contains(occurrence.status),
              let action = plan.action(occurrence.actionID), action.isActive, !action.alreadyHandled,
              let template = GlowPlanCatalogue.template(action.templateID) else { return false }
        return template.decisions.isEmpty
    }
}

// MARK: - Day list

struct GlowPlanDayList: View {
    @ObservedObject var store: GlowPlanStore
    let date: String
    /// False on Today, where simple habits live in the unified checklist instead.
    var includesSimpleHabits = true

    private var isToday: Bool { date == store.todayKey }

    var body: some View {
        let all = store.occurrences(on: date)
        let occurrences = includesSimpleHabits || store.plan == nil
            ? all
            : all.filter { !GlowPlanTodayFilter.isSimpleHabit($0, in: store.plan!) }
        let habits = occurrences.filter { $0.slot != .appointment }
        let projects = occurrences.filter { $0.slot == .appointment }

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            if occurrences.isEmpty, includesSimpleHabits {
                Text(GlowPlanDates.days(from: store.plan?.startDate ?? date, to: date, calendar: store.calendar) < 0
                     ? "Your plan starts on \(GlowPlanDates.display(store.plan?.startDate ?? date, calendar: store.calendar))."
                     : "Nothing scheduled. A quiet day is fine.")
                    .font(.system(size: 14))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            ForEach([GlowPlanSlot.morning, .daytime, .evening], id: \.self) { slot in
                let items = habits.filter { $0.slot == slot }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        GlowPlanSectionLabel(title: slot.title, detail: "\(items.filter(\.isDone).count)/\(items.count)")
                        ForEach(items) { occurrence in
                            GlowPlanTaskRow(store: store, occurrence: occurrence, isActionable: isToday)
                        }
                    }
                }
            }

            if !projects.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    GlowPlanSectionLabel(title: GlowPlanSlot.appointment.title, detail: "Optional · one at a time")
                    ForEach(projects) { occurrence in
                        GlowPlanTaskRow(store: store, occurrence: occurrence, isActionable: isToday || isPastOneOff(occurrence))
                    }
                }
            }
        }
    }

    private func isPastOneOff(_ occurrence: GlowPlanOccurrence) -> Bool {
        GlowPlanDates.days(from: occurrence.localDate, to: store.todayKey, calendar: store.calendar) > 0
    }
}

// MARK: - Header

struct GlowPlanHeader: View {
    @ObservedObject var store: GlowPlanStore
    let date: String

    var body: some View {
        let occurrences = store.occurrences(on: date).filter { $0.status != .cancelled && $0.status != .blocked }
        let done = occurrences.filter(\.isDone).count
        let minutes = store.plan.map { GlowPlanCalendar.minutes(for: occurrences, in: $0) } ?? (0, 0)
        let isPersonal = store.plan?.mode == .personalised

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack(alignment: .firstTextBaseline) {
                Text(GlowPlanDates.display(date, calendar: store.calendar))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                if isPersonal, let day = programmeDay {
                    Text("· Day \(day) of 28")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                Spacer()
                Text(isPersonal ? "Personal plan" : "Starter")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(isPersonal ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.07), in: Capsule())
            }

            if let priority = priorityLine {
                Text(priority)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GlowPlanProgressBar(progress: occurrences.isEmpty ? 0 : Double(done) / Double(occurrences.count))

            Text(timeLine(done: done, total: occurrences.count, grooming: minutes.0, fitness: minutes.1))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private var programmeDay: Int? {
        guard let plan = store.plan else { return nil }
        let day = GlowPlanDates.days(from: plan.startDate, to: date, calendar: store.calendar) + 1
        return (1...28).contains(day) ? day : nil
    }

    /// The one useful next action: the day's project step if there is one, else the next open habit.
    private var priorityLine: String? {
        guard let plan = store.plan else { return nil }
        let open = store.occurrences(on: date).filter { $0.status == .pending }
        let next = open.first { $0.slot == .appointment } ?? open.first
        guard let next, let action = plan.action(next.actionID),
              let template = GlowPlanCatalogue.template(action.templateID) else {
            return open.isEmpty && date == store.todayKey ? "All done for today. Nice work." : nil
        }
        return "Next: \(template.title)"
    }

    private func timeLine(done: Int, total: Int, grooming: Int, fitness: Int) -> String {
        var line = "\(done) of \(total) done · about \(grooming) min"
        if fitness > 0 { line += " + \(fitness) min activity" }
        return line
    }
}

// MARK: - Inline section (Routine tab)

struct GlowPlanTodaySection: View {
    @ObservedObject var store: GlowPlanStore
    @State private var showsUpgrade = false
    let onStartScan: () -> Void
    let onUnlock: () -> Void
    let onOpenFullPlan: () -> Void
    let onOpenIntake: () -> Void
    /// False when the Today checklist already lists the day's simple habits.
    var showsDailyHabits = true

    var body: some View {
        let _ = store.tick
        if showsDailyHabits || hasExtraContent {
            content
        }
    }

    /// Anything this section adds beyond the habits shown in the Today checklist.
    private var hasExtraContent: Bool {
        if store.renderState != .personalised { return true }
        if store.shouldShowValueCard || store.plan?.mode == .personalised { return true }
        guard let plan = store.plan else { return false }
        return store.occurrences(on: store.todayKey).contains { !GlowPlanTodayFilter.isSimpleHabit($0, in: plan) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Text("Your plan")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                if store.plan?.mode == .personalised {
                    Button("Week · Month · Projects", action: onOpenFullPlan)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
            }
            .accessibilityAddTraits(.isHeader)

            GlowPlanStateBanners(store: store, onStartScan: onStartScan, onOpenIntake: onOpenIntake)

            if store.plan != nil {
                GlowPlanHeader(store: store, date: store.todayKey)
                if store.plan?.mode == .personalised {
                    GlowPlanChosenForYou(store: store)
                }
                GlowPlanDayList(store: store, date: store.todayKey, includesSimpleHabits: showsDailyHabits)
                GlowPlanAlreadyHandled(store: store)
            }

            if store.plan?.mode == .basic {
                GlowPlanUpcoming(store: store)
            } else if store.plan?.mode == .personalised {
                Button(action: onOpenFullPlan) {
                    AIscendButtonLabel(title: "Open full plan", leadingSymbol: "calendar")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

            if store.shouldShowValueCard {
                GlowPlanUpgradeRow(isGated: store.renderState == .gatedPreview) {
                    showsUpgrade = true
                }
            }
        }
        .sheet(isPresented: $showsUpgrade) {
            NavigationStack {
                ScrollView {
                    GlowPlanValueCard(
                        store: store,
                        onStartScan: { closeUpgrade(then: onStartScan) },
                        onUnlock: { closeUpgrade(then: onUnlock) }
                    )
                    .padding(AIscendTheme.Spacing.medium)
                }
                .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
                .navigationTitle("Your personalised plan")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showsUpgrade = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
            .onChange(of: store.shouldShowValueCard) { _, shows in
                if !shows { showsUpgrade = false } // "Keep basic routine" snoozes the card
            }
        }
        .accessibilityIdentifier("glow-plan-section")
    }

    /// Paywall and scan are full-screen; open them after the sheet has gone.
    private func closeUpgrade(then action: @escaping () -> Void) {
        showsUpgrade = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: action)
    }
}

/// Compact stand-in for the value card in the Routine flow; the full card opens on demand.
struct GlowPlanUpgradeRow: View {
    let isGated: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isGated ? "sparkles" : "faceid")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(isGated ? "Turn your scan into a plan" : "Start with a free face scan")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(isGated ? "Scan is free. Personalised plan is Premium." : "Free to scan. Results guide your routine.")
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows what the personalised plan adds")
        .accessibilityIdentifier("glow-plan-upgrade-row")
    }
}

// MARK: - Banners

struct GlowPlanStateBanners: View {
    @ObservedObject var store: GlowPlanStore
    let onStartScan: () -> Void
    let onOpenIntake: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            switch store.renderState {
            case .checking:
                banner(symbol: "hourglass", title: "Checking your latest scan…", body: "Your starter tasks below keep working meanwhile.", tint: AIscendTheme.Colors.textSecondary)
            case .scanUnusable:
                VStack(alignment: .leading, spacing: 8) {
                    banner(
                        symbol: "camera.metering.unknown",
                        title: "Your last scan couldn't be used for a plan",
                        body: unusableDetail,
                        tint: AIscendTheme.Colors.accentAmber
                    )
                    Button {
                        store.trackCTA(.retryScan, source: "scan_unusable_banner")
                        onStartScan()
                    } label: {
                        AIscendButtonLabel(title: "Retry my scan", leadingSymbol: "camera")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            case .generationFailed(let hasPrevious):
                VStack(alignment: .leading, spacing: 8) {
                    banner(
                        symbol: "exclamationmark.arrow.triangle.2.circlepath",
                        title: "Your personalised plan couldn't be built",
                        body: hasPrevious
                            ? "Your previous plan is kept and still works. Nothing was charged again."
                            : "This starter is temporary while we retry. You won't be asked to pay again.",
                        tint: AIscendTheme.Colors.accentAmber
                    )
                    Button("Try again") { store.retryGeneration() }
                        .buttonStyle(GlowPlanChipButtonStyle(prominent: true))
                }
            default:
                EmptyView()
            }

            if let assessment = store.plan?.assessment, assessment.status == .limited, !assessment.excludedObservations.isEmpty {
                banner(
                    symbol: "info.circle",
                    title: "Some scan readings weren't used",
                    body: assessment.excludedObservations.compactMap(\.unusableReason).joined(separator: " ") + " A better-lit, straight-on scan can add them.",
                    tint: AIscendTheme.Colors.textSecondary
                )
            }

            if let notice = store.state.changeNotice {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(notice.title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Spacer()
                        Button {
                            store.dismissChangeNotice()
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .accessibilityLabel("Dismiss")
                    }
                    ForEach(notice.lines, id: \.self) { line in
                        Text("• \(line)")
                            .font(.system(size: 13))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                }
                .padding(AIscendTheme.Spacing.small)
                .background(AIscendTheme.Colors.accentPrimary.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if store.state.proposal != nil {
                VStack(alignment: .leading, spacing: 8) {
                    banner(
                        symbol: "arrow.triangle.branch",
                        title: "Your new scan suggests changes",
                        body: store.state.proposalSummary.joined(separator: " · ") + ". Completed tasks and bookings are kept either way.",
                        tint: AIscendTheme.Colors.accentGlow
                    )
                    HStack {
                        Button("Apply changes") { store.acceptProposal() }
                            .buttonStyle(GlowPlanChipButtonStyle(prominent: true))
                        Button("Keep current plan") { store.declineProposal() }
                            .buttonStyle(GlowPlanChipButtonStyle())
                    }
                }
            }

            if store.shouldShowIntakeCard {
                VStack(alignment: .leading, spacing: 8) {
                    banner(
                        symbol: "slider.horizontal.3",
                        title: "Tell us what you want",
                        body: "A few quick questions (texture, facial hair, time, budget) add the projects that fit you. Unknown answers stay unknown — nothing is guessed from your face.",
                        tint: AIscendTheme.Colors.accentCyan
                    )
                    HStack {
                        Button("Answer now", action: onOpenIntake)
                            .buttonStyle(GlowPlanChipButtonStyle(prominent: true))
                        Button("Later") { store.dismissIntakeCard() }
                            .buttonStyle(GlowPlanChipButtonStyle())
                    }
                }
            }

            ForEach(store.needsReschedule.prefix(3)) { action in
                if let template = GlowPlanCatalogue.template(action.templateID) {
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "calendar.badge.exclamationmark")
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        Text("“\(template.title)” was missed.")
                            .font(.system(size: 13))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Tomorrow") {
                            store.reschedule(actionID: action.id, to: GlowPlanDates.adding(1, to: store.todayKey, calendar: store.calendar))
                        }
                        .buttonStyle(GlowPlanChipButtonStyle())
                        Button("Drop") { store.remove(actionID: action.id) }
                            .buttonStyle(GlowPlanChipButtonStyle())
                    }
                }
            }
        }
    }

    private var unusableDetail: String {
        let flags = store.state.lastAssessment?.flags ?? []
        let reasons = flags.map(\.explanation)
        let because = reasons.isEmpty ? "the photo didn't give reliable readings" : reasons.joined(separator: ", ")
        return "Because \(because), no readings were used. Payment won't change this — a clearer scan will: face a window, phone at eye level, arm's length away. Your basic routine below keeps working."
    }

    private func banner(symbol: String, title: String, body: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(body)
                    .font(.system(size: 13))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Chosen for you

struct GlowPlanChosenForYou: View {
    @ObservedObject var store: GlowPlanStore

    var body: some View {
        if let priorities = store.plan?.chosenPriorities, !priorities.isEmpty {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                GlowPlanSectionLabel(title: "Chosen for you")
                ForEach(priorities) { priority in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(priority.title)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Spacer()
                            GlowPlanBasisChip(basis: priority.basis)
                        }
                        Text(priority.explanation)
                            .font(.system(size: 12))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(AIscendTheme.Spacing.small)
                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

struct GlowPlanAlreadyHandled: View {
    @ObservedObject var store: GlowPlanStore
    @State private var expanded = false

    var body: some View {
        let handled = store.plan?.actions.filter { $0.isActive && $0.alreadyHandled } ?? []
        if !handled.isEmpty {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(handled) { action in
                        HStack {
                            Text(GlowPlanCatalogue.template(action.templateID)?.title ?? action.id)
                                .font(.system(size: 13))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            Spacer()
                            Button("Track it here") { store.setAlreadyHandled(actionID: action.id, false) }
                                .buttonStyle(GlowPlanChipButtonStyle())
                        }
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("Already part of your routine (\(handled.count))")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .tint(AIscendTheme.Colors.textMuted)
        }
    }
}

struct GlowPlanUpcoming: View {
    @ObservedObject var store: GlowPlanStore

    var body: some View {
        let upcoming = upcomingItems
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                GlowPlanSectionLabel(title: "Coming up")
                ForEach(upcoming.indices, id: \.self) { index in
                    let item = upcoming[index]
                    HStack {
                        Text(item.1)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .lineLimit(2)
                        Spacer()
                        Text(GlowPlanDates.display(item.0, calendar: store.calendar, style: "d MMM"))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }
        }
    }

    /// The next weekly and monthly upkeep dates, without a project calendar.
    private var upcomingItems: [(String, String)] {
        guard let plan = store.plan else { return [] }
        var found: [String: String] = [:]
        for offset in 1...62 {
            let day = GlowPlanDates.adding(offset, to: store.todayKey, calendar: store.calendar)
            for occurrence in GlowPlanCalendar.occurrences(in: plan, on: day, today: store.todayKey) {
                guard let action = plan.action(occurrence.actionID), action.recurrence.rule != .daily,
                      found.values.contains(action.id) == false else { continue }
                found[day] = action.id
            }
            if found.count >= 2 { break }
        }
        return found.sorted { $0.key < $1.key }.compactMap { day, id in
            plan.action(id).flatMap { GlowPlanCatalogue.template($0.templateID) }.map { (day, $0.title) }
        }
    }
}

// MARK: - Full screen

struct GlowPlanScreen: View {
    @ObservedObject var store: GlowPlanStore
    let onStartScan: () -> Void
    let onUnlock: () -> Void
    let onClose: () -> Void

    enum Tab: String, CaseIterable, Identifiable {
        case today = "Today", week = "Week", month = "Month", projects = "Projects"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .today
    @State private var selectedDate: String?
    @State private var showingIntake = false

    private var date: String { selectedDate ?? store.todayKey }

    var body: some View {
        let _ = store.tick
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    if store.plan?.mode == .personalised {
                        Picker("View", selection: $tab) {
                            ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }

                    GlowPlanStateBanners(store: store, onStartScan: onStartScan, onOpenIntake: { showingIntake = true })

                    switch store.plan?.mode == .personalised ? tab : .today {
                    case .today: todayTab
                    case .week: GlowPlanWeekView(store: store, anchor: date) { day in select(day) }
                    case .month: GlowPlanMonthView(store: store, anchor: date) { day in select(day) }
                    case .projects: GlowPlanProjectsView(store: store, onEditAnswers: { showingIntake = true })
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.medium)
            }
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .navigationTitle(store.plan?.mode == .personalised ? "Your plan" : "Your starter routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onClose)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingIntake = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Edit my answers")
                }
            }
            .sheet(isPresented: $showingIntake) {
                GlowPlanIntakeView(initial: store.preferences) { preferences in
                    store.savePreferences(preferences)
                    showingIntake = false
                } onCancel: {
                    showingIntake = false
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("glow-plan-screen")
    }

    private var todayTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            GlowPlanWeekStrip(store: store, selected: date) { select($0, switchTab: false) }
            GlowPlanHeader(store: store, date: date)
            if store.plan?.mode == .personalised, date == store.todayKey {
                GlowPlanChosenForYou(store: store)
            }
            GlowPlanDayList(store: store, date: date)
            if date == store.todayKey {
                GlowPlanAlreadyHandled(store: store)
            }
            if store.shouldShowValueCard {
                GlowPlanValueCard(store: store, onStartScan: onStartScan, onUnlock: onUnlock)
            }
            if store.plan?.mode == .basic {
                GlowPlanUpcoming(store: store)
            }
        }
    }

    private func select(_ day: String, switchTab: Bool = true) {
        selectedDate = day
        if switchTab { tab = .today }
    }
}

struct GlowPlanWeekStrip: View {
    @ObservedObject var store: GlowPlanStore
    let selected: String
    let onSelect: (String) -> Void

    var body: some View {
        let start = weekStart(selected)
        HStack(spacing: 6) {
            Button { onSelect(GlowPlanDates.adding(-7, to: selected, calendar: store.calendar)) } label: {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel("Previous week")
            ForEach(0..<7, id: \.self) { offset in
                let day = GlowPlanDates.adding(offset, to: start, calendar: store.calendar)
                let items = store.occurrences(on: day).filter { $0.status != .cancelled }
                let done = items.filter(\.isDone).count
                Button { onSelect(day) } label: {
                    VStack(spacing: 4) {
                        Text(GlowPlanDates.shortWeekdayName(GlowPlanDates.weekday(of: day, calendar: store.calendar)).prefix(1))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                        Text("\(GlowPlanDates.dayOfMonth(of: day))")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                        Circle()
                            .fill(items.isEmpty ? Color.clear : (done == items.count ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted))
                            .frame(width: 5, height: 5)
                    }
                    .foregroundStyle(day == selected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(day == selected ? AIscendTheme.Colors.accentPrimary.opacity(0.4) : Color.white.opacity(day == store.todayKey ? 0.08 : 0.03))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(GlowPlanDates.display(day, calendar: store.calendar)), \(done) of \(items.count) done")
            }
            Button { onSelect(GlowPlanDates.adding(7, to: selected, calendar: store.calendar)) } label: {
                Image(systemName: "chevron.right")
            }
            .accessibilityLabel("Next week")
        }
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
    }

    private func weekStart(_ day: String) -> String {
        let weekday = GlowPlanDates.weekday(of: day, calendar: store.calendar)
        let offset = (weekday + 5) % 7 // Monday-first
        return GlowPlanDates.adding(-offset, to: day, calendar: store.calendar)
    }
}

// MARK: - Week

struct GlowPlanWeekView: View {
    @ObservedObject var store: GlowPlanStore
    let anchor: String
    let onOpenDay: (String) -> Void

    @State private var offsetWeeks = 0

    var body: some View {
        let start = GlowPlanDates.adding(offsetWeeks * 7, to: anchor, calendar: store.calendar)
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Button { offsetWeeks -= 1 } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous week")
                Spacer()
                Text("Week of \(GlowPlanDates.display(start, calendar: store.calendar, style: "d MMM"))")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                Button { offsetWeeks += 1 } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next week")
            }
            .foregroundStyle(AIscendTheme.Colors.textSecondary)

            ForEach(0..<7, id: \.self) { offset in
                let day = GlowPlanDates.adding(offset, to: start, calendar: store.calendar)
                let items = store.occurrences(on: day)
                VStack(alignment: .leading, spacing: 6) {
                    Button { onOpenDay(day) } label: {
                        HStack {
                            Text(GlowPlanDates.display(day, calendar: store.calendar, style: "EEEE d MMM"))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(day == store.todayKey ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textPrimary)
                            Spacer()
                            Text("\(items.filter(\.isDone).count)/\(items.count)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                    .buttonStyle(.plain)
                    ForEach(items) { occurrence in
                        GlowPlanCompactRow(store: store, occurrence: occurrence)
                    }
                    if items.isEmpty {
                        Text("Nothing scheduled.")
                            .font(.system(size: 12))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .padding(AIscendTheme.Spacing.small)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

struct GlowPlanCompactRow: View {
    @ObservedObject var store: GlowPlanStore
    let occurrence: GlowPlanOccurrence

    var body: some View {
        if let action = store.plan?.action(occurrence.actionID), let template = GlowPlanCatalogue.template(action.templateID) {
            HStack(spacing: 8) {
                Image(systemName: occurrence.isDone ? "checkmark.circle.fill" : (occurrence.slot == .appointment ? "star.circle" : "circle"))
                    .foregroundStyle(occurrence.isDone ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                    .font(.system(size: 14))
                Text(template.title)
                    .font(.system(size: 13))
                    .foregroundStyle(occurrence.isClosed ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text("\(action.estimatedMinutes)m")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Month

struct GlowPlanMonthView: View {
    @ObservedObject var store: GlowPlanStore
    let anchor: String
    let onOpenDay: (String) -> Void

    @State private var monthOffset = 0

    var body: some View {
        let first = firstOfMonth()
        let daysInMonth = GlowPlanDates.daysInMonth(of: first, calendar: store.calendar)
        let leading = (GlowPlanDates.weekday(of: first, calendar: store.calendar) + 5) % 7
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Button { monthOffset -= 1 } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous month")
                Spacer()
                Text(GlowPlanDates.display(first, calendar: store.calendar, style: "MMMM yyyy"))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                Button { monthOffset += 1 } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next month")
            }
            .foregroundStyle(AIscendTheme.Colors.textSecondary)

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"].indices, id: \.self) { index in
                    Text(["M", "T", "W", "T", "F", "S", "S"][index])
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 44) }
                ForEach(0..<daysInMonth, id: \.self) { offset in
                    let day = GlowPlanDates.adding(offset, to: first, calendar: store.calendar)
                    let items = store.occurrences(on: day)
                    let special = items.filter { store.plan?.action($0.actionID)?.recurrence.rule != .daily }
                    Button { onOpenDay(day) } label: {
                        VStack(spacing: 3) {
                            Text("\(offset + 1)")
                                .font(.system(size: 13, weight: day == store.todayKey ? .heavy : .semibold, design: .rounded))
                                .foregroundStyle(day == store.todayKey ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
                            HStack(spacing: 2) {
                                ForEach(special.prefix(3)) { occurrence in
                                    Circle()
                                        .fill(occurrence.isDone ? AIscendTheme.Colors.success : (occurrence.slot == .appointment ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentCyan))
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .frame(height: 5)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.white.opacity(items.isEmpty ? 0.01 : 0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(GlowPlanDates.display(day, calendar: store.calendar)), \(special.count) scheduled beyond daily habits")
                }
            }

            HStack(spacing: 12) {
                legend(AIscendTheme.Colors.accentGlow, "Project step")
                legend(AIscendTheme.Colors.accentCyan, "Weekly / monthly")
                legend(AIscendTheme.Colors.success, "Done")
            }
            Text("Daily habits repeat every day and aren't dotted.")
                .font(.system(size: 11))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.system(size: 11)).foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private func firstOfMonth() -> String {
        let calendar = store.calendar
        guard let base = GlowPlanDates.date(from: anchor, calendar: calendar),
              let shifted = calendar.date(byAdding: .month, value: monthOffset, to: base) else { return anchor }
        let key = GlowPlanDates.key(for: shifted, calendar: calendar)
        return GlowPlanDates.adding(1 - GlowPlanDates.dayOfMonth(of: key), to: key, calendar: calendar)
    }
}

// MARK: - Projects

struct GlowPlanProjectsView: View {
    @ObservedObject var store: GlowPlanStore
    let onEditAnswers: () -> Void

    @State private var bookingAction: GlowPlanAction?
    @State private var bookingDate = Date()
    @State private var showsMewing = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            ForEach(projectIDs, id: \.self) { projectID in
                projectCard(projectID)
            }

            readingsCard

            Button(action: onEditAnswers) {
                AIscendButtonLabel(title: "Edit my answers", leadingSymbol: "slider.horizontal.3")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))

            DisclosureGroup(isExpanded: $showsMewing) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(GlowPlanCatalogue.mewingAnswer)
                        .font(.system(size: 13))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(GlowPlanCatalogue.mewingSourceIDs, id: \.self) { id in
                        if let source = GlowPlanSources.source(id), let url = URL(string: source.url) {
                            Link(source.title, destination: url)
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                }
                .padding(.top, 6)
            } label: {
                Text(GlowPlanCatalogue.mewingQuestion)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            .tint(AIscendTheme.Colors.textSecondary)
            .accessibilityIdentifier("glow-plan-mewing")
        }
        .sheet(item: $bookingAction) { action in
            NavigationStack {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text("Enter the date you actually booked. Nothing is assumed until you confirm it.")
                        .font(.system(size: 14))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    DatePicker("Date", selection: $bookingDate, in: Date()..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    Spacer()
                }
                .padding(AIscendTheme.Spacing.large)
                .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
                .navigationTitle("Booking date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { bookingAction = nil } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            store.confirmAppointment(actionID: action.id, date: GlowPlanDates.key(for: bookingDate, calendar: store.calendar))
                            bookingAction = nil
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private var projectIDs: [String] {
        guard let plan = store.plan else { return [] }
        var ordered: [String] = []
        for action in plan.actions.sorted(by: { $0.priorityRank < $1.priorityRank }) {
            if let project = GlowPlanCatalogue.template(action.templateID)?.projectID, !ordered.contains(project) {
                ordered.append(project)
            }
        }
        return ordered
    }

    private func projectCard(_ projectID: String) -> some View {
        let actions = (store.plan?.actions ?? []).filter { GlowPlanCatalogue.template($0.templateID)?.projectID == projectID }
        let paused = actions.allSatisfy(\.deferred)
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Image(systemName: GlowPlanCatalogue.project(projectID)?.category.symbol ?? "star")
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(GlowPlanCatalogue.project(projectID)?.title ?? projectID)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                if paused {
                    Text("Paused · low-time mode")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                }
            }
            if let reason = actions.first?.reason {
                Text(reason)
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(actions) { action in
                stepRow(action)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
    }

    @ViewBuilder
    private func stepRow(_ action: GlowPlanAction) -> some View {
        if let plan = store.plan, let template = GlowPlanCatalogue.template(action.templateID) {
            let done = GlowPlanCalendar.lastCompletion(of: action.id, in: plan, calendar: store.calendar)
            let gate = GlowPlanCalendar.gate(for: action.id, in: plan)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: done != nil ? "checkmark.circle.fill" : (action.removedByUser ? "minus.circle" : "circle"))
                    .foregroundStyle(done != nil ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(template.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(action.removedByUser ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                    Text(stepStatus(action: action, template: template, done: done, gate: gate, plan: plan))
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if action.removedByUser {
                    Button("Restore") { store.restore(actionID: action.id) }
                        .buttonStyle(GlowPlanChipButtonStyle())
                } else if template.needsConfirmedDate, action.confirmedAppointmentDate == nil, done == nil {
                    let ready = GlowPlanCalendar.prerequisiteGate(for: action.id, in: plan) == .ready
                    Button("Add booking date") {
                        bookingDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
                        bookingAction = action
                    }
                    .buttonStyle(GlowPlanChipButtonStyle(prominent: ready))
                    .disabled(!ready)
                    .accessibilityHint(ready ? "" : "Available once the earlier steps are done")
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func stepStatus(action: GlowPlanAction, template: GlowPlanTemplate, done: String?, gate: GlowPlanGate, plan: GlowPlan) -> String {
        if action.removedByUser { return "Removed" }
        if let done { return "Done \(GlowPlanDates.display(done, calendar: store.calendar, style: "d MMM"))" }
        switch gate {
        case .cancelled(let reason): return "Cancelled — \(reason)"
        case .blocked(let reason):
            if template.needsConfirmedDate, action.confirmedAppointmentDate == nil,
               GlowPlanCalendar.prerequisiteGate(for: action.id, in: plan) == .ready {
                return "Ready to book — add the real date once you have it."
            }
            return reason
        case .ready: break
        }
        switch action.recurrence.rule {
        case .once:
            if let date = action.scheduledDate {
                return GlowPlanDates.display(date, calendar: store.calendar, style: "EEE d MMM")
            }
            return "Waiting on an earlier step"
        case .everyDays:
            return GlowPlanCalendar.nextDue(action, in: plan, calendar: store.calendar).map {
                "Next due \(GlowPlanDates.display($0, calendar: store.calendar, style: "d MMM"))"
            } ?? action.recurrence.cadenceText
        default:
            return action.recurrence.cadenceText
        }
    }

    @ViewBuilder
    private var readingsCard: some View {
        if let assessment = store.plan?.assessment {
            VStack(alignment: .leading, spacing: 6) {
                GlowPlanSectionLabel(title: "Scan readings used")
                ForEach(assessment.usableObservations) { observation in
                    Text("✓ \(observation.label): \(observation.value)")
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                ForEach(assessment.excludedObservations) { observation in
                    Text("✕ \(observation.unusableReason ?? observation.label)")
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                Text("Only readings with a practical, reversible action are used. Scores and ratios on their own never create tasks. Clothes, posture and fitness weren't assessed by your face scan.")
                    .font(.system(size: 11))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
