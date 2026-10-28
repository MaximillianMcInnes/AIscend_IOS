//
//  ProtocolDashboardView.swift
//  AIscend
//

import Charts
import SwiftUI

struct ProtocolDashboardView: View {
    @ObservedObject var service: ProtocolTrackerService
    @ObservedObject var stackStore: ProtocolStackPreferenceStore
    let notificationManager: NotificationManager?
    let onAddPeptides: () -> Void
    var onOpenLevels: () -> Void = {}

    @State private var isChecklistExpanded = false
    @State private var isInsightsExpanded = false

    private let checklistPreviewCount = 3

    private var dailyActions: [ProtocolDailyAction] {
        ProtocolDailyActionEngine.actions(
            protocols: activeProtocols,
            doseLogs: service.doseLogs,
            metrics: service.metrics,
            followedStacks: stackStore.followedStacks,
            userId: service.userId
        )
    }

    private var notificationDigest: String {
        [
            service.userId,
            stackStore.followedStackIDs.sorted().joined(separator: ","),
            "\(service.doseLogs.count)",
            "\(service.metrics.count)",
            dailyActions.map { "\($0.id):\($0.isCompleted)" }.joined(separator: "|")
        ].joined(separator: "#")
    }

    private var activeProtocols: [AIScendProtocol] {
        service.protocols
            .filter { $0.status == .active && !isElectrolyte($0) }
            .sorted { $0.startDate > $1.startDate }
    }

    private var displayProtocolIDs: Set<String> {
        Set(activeProtocols.map(\.id))
    }

    private var nextDose: DoseLog? {
        service.upcomingDoseLogs()
            .filter { displayProtocolIDs.contains($0.protocolId) }
            .sorted { $0.scheduledFor < $1.scheduledFor }
            .first
    }

    private var latestWeight: Metric? {
        weightMetrics.first
    }

    private var previousWeight: Metric? {
        guard weightMetrics.count > 1 else { return nil }
        return weightMetrics[1]
    }

    private var weightMetrics: [Metric] {
        service.metrics
            .filter { $0.type == .weight }
            .sorted { $0.loggedAt > $1.loggedAt }
    }

    private var recentDoseLogs: [DoseLog] {
        service.doseLogs
            .filter { $0.type == "dose" && $0.status == .completed && displayProtocolIDs.contains($0.protocolId) }
            .sorted { ($0.takenAt ?? $0.scheduledFor) > ($1.takenAt ?? $1.scheduledFor) }
    }

    private var weekDays: [ProtocolDashboardWeekDay] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let weekday = calendar.component(.weekday, from: today)
        let weekStart = calendar.date(byAdding: .day, value: 1 - weekday, to: today) ?? today

        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                return nil
            }

            let completedCount = recentDoseLogs.filter { log in
                calendar.isDate(log.takenAt ?? log.scheduledFor, inSameDayAs: date)
            }.count
            let dueCount = service.upcomingDoseLogs().filter { log in
                displayProtocolIDs.contains(log.protocolId) && calendar.isDate(log.scheduledFor, inSameDayAs: date)
            }.count

            return ProtocolDashboardWeekDay(
                date: date,
                weekday: date.formatted(.dateTime.weekday(.narrow)),
                day: date.formatted(.dateTime.day()),
                isToday: calendar.isDateInToday(date),
                completedCount: completedCount,
                dueCount: dueCount
            )
        }
    }

    private var firstName: String {
        let trimmed = service.userDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let namePart = trimmed
            .split(separator: "@")
            .first?
            .split(whereSeparator: \.isWhitespace)
            .first
        return namePart.map(String.init) ?? "you"
    }

    private var isFreshStart: Bool {
        activeProtocols.isEmpty && stackStore.followedStacks.isEmpty
    }

    private var completedActionCount: Int {
        dailyActions.filter(\.isCompleted).count
    }

    private var checklistProgress: Double {
        guard !dailyActions.isEmpty else { return 0 }
        return Double(completedActionCount) / Double(dailyActions.count)
    }

    private var hasWeight: Bool { latestWeight != nil }
    private var hasSnapshots: Bool { !service.journalEntries.isEmpty }
    private var hasBloodwork: Bool { !service.bloodTests.isEmpty }
    private var hasAnyInsight: Bool { hasWeight || hasSnapshots || hasBloodwork }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if isFreshStart {
                        freshStartContent
                    } else {
                        activeContent
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
                .animation(ProtocolTrackerMotion.spring, value: isFreshStart)
            }
        }
        .task(id: notificationDigest) {
            await rescheduleProtocolNotifications()
        }
    }

    // MARK: Fresh start

    @ViewBuilder
    private var freshStartContent: some View {
        header
            .staggeredAppear(index: 0)

        startHeroCard
            .staggeredAppear(index: 1)

        Text("Choose a path")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.50))
            .padding(.top, 6)
            .staggeredAppear(index: 2)

        HStack(spacing: 12) {
            pathCard(
                symbol: "square.stack.3d.up.fill",
                title: "Follow a stack",
                detail: "Get a ready-made daily checklist for a goal.",
                tint: ProtocolTrackerTheme.accentPurple
            )
            pathCard(
                symbol: "magnifyingglass",
                title: "Browse compounds",
                detail: "Look up a profile and add it to your tracker.",
                tint: ProtocolTrackerTheme.accentBlue
            )
        }
        .staggeredAppear(index: 3)
    }

    private var startHeroCard: some View {
        Button(action: onAddPeptides) {
            VStack(alignment: .leading, spacing: 18) {
                ZStack {
                    Circle()
                        .fill(ProtocolTrackerTheme.accentBlue.opacity(0.14))
                        .frame(width: 64, height: 64)
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        .symbolEffect(.pulse, options: .repeating)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Start your first protocol")
                        .font(.system(size: 22, weight: .black))
                        .foregroundStyle(.white)
                    Text("Add one thing you're tracking. Levels, reminders, and trends follow from there.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.52))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 6) {
                    Text("Get started")
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [ProtocolTrackerTheme.accentPurple.opacity(0.22), Color(red: 0.035, green: 0.035, blue: 0.045)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1)
            )
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("protocol-dashboard-start")
    }

    private func pathCard(symbol: String, title: String, detail: String, tint: Color) -> some View {
        Button(action: onAddPeptides) {
            controlCard {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .black))
                        .foregroundStyle(tint)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(tint.opacity(0.14)))

                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)

                    Text(detail)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
            }
        }
        .buttonStyle(.pressable)
    }

    // MARK: Active

    @ViewBuilder
    private var activeContent: some View {
        heroRingCard
            .staggeredAppear(index: 0)

        todayChecklistCard
            .staggeredAppear(index: 1)

        if let levelProtocol {
            bloodLevelPreviewCard(levelProtocol)
                .staggeredAppear(index: 2)
        }

        if !activeProtocols.isEmpty {
            activeProtocolsCarousel
                .staggeredAppear(index: 2)
        }

        weekStrip
            .staggeredAppear(index: 3)

        insightsSection
            .staggeredAppear(index: 4)

        exploreTemplatesCard
            .staggeredAppear(index: 5)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.48))

            Text("Welcome, \(firstName)")
                .font(.system(size: 27, weight: .black))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private var heroRingCard: some View {
        controlCard {
            HStack(spacing: 18) {
                ZStack {
                    ProtocolTrackerRing(progress: checklistProgress, lineWidth: 9)
                        .frame(width: 96, height: 96)

                    VStack(spacing: 0) {
                        Text("\(completedActionCount)")
                            .font(.system(size: 28, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .contentTransition(.numericText(value: Double(completedActionCount)))
                        Text("of \(dailyActions.count)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }
                .animation(ProtocolTrackerMotion.spring, value: completedActionCount)

                VStack(alignment: .leading, spacing: 6) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))

                    Text("Hey, \(firstName)")
                        .font(.system(size: 22, weight: .black))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Divider().overlay(Color.white.opacity(0.08))

                    Text("Next dose")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(nextDoseTimeLabel)
                            .font(.system(size: 17, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                        if let nextDose {
                            Text(protocolName(for: nextDose))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// The compound with a half-life and the most recent dose, for the home level preview.
    private var levelProtocol: AIScendProtocol? {
        activeProtocols
            .filter { ($0.halfLifeHours ?? 0) > 0 }
            .max { lhs, rhs in
                lastDoseDate(for: lhs) ?? .distantPast < lastDoseDate(for: rhs) ?? .distantPast
            }
    }

    private func lastDoseDate(for protocolItem: AIScendProtocol) -> Date? {
        recentDoseLogs.first { $0.protocolId == protocolItem.id }.map { $0.takenAt ?? $0.scheduledFor }
    }

    private func bloodLevelPreviewCard(_ protocolItem: AIScendProtocol) -> some View {
        let summary = service.activeLevelSummary(for: protocolItem)
        let status = service.activeLevelStatus(for: protocolItem)
        let points = service.activeLevelGraphPoints(for: protocolItem, range: .sevenDays)
        let now = Date.now

        return Button(action: onOpenLevels) {
            controlCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Label("Blood levels", systemImage: "waveform.path.ecg")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        Spacer()
                        Text(status.title.capitalized)
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(Color.white.opacity(0.7))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }

                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(compactProtocolName(for: protocolItem))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(summary.percentageRemaining.map { "\(Int($0.rounded()))%" } ?? "—")
                                .font(.system(size: 30, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                            Text("of modelled peak")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }

                        Chart {
                            ForEach(points.filter { $0.date <= now }) { point in
                                AreaMark(x: .value("Time", point.date), y: .value("Level", point.estimatedAmount))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(LinearGradient(
                                        colors: [ProtocolTrackerTheme.accentBlue.opacity(0.35), .clear],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ))
                                LineMark(x: .value("Time", point.date), y: .value("Level", point.estimatedAmount))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                            }
                        }
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .chartLegend(.hidden)
                        .frame(height: 64)
                        .frame(maxWidth: .infinity)
                        .allowsHitTesting(false)
                    }

                    HStack(spacing: 4) {
                        Text("Open levels graph")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Blood levels for \(protocolItem.name), \(status.title)")
        .accessibilityHint("Opens the levels graph")
    }

    private var activeProtocolsCarousel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Active Protocols")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))
                Spacer()
                Text("\(activeProtocols.count)")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.45))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(activeProtocols) { protocolItem in
                        protocolCarouselCard(protocolItem)
                            .containerRelativeFrame(.horizontal, count: activeProtocols.count == 1 ? 1 : 5, span: activeProtocols.count == 1 ? 1 : 3, spacing: 12)
                            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                view
                                    .scaleEffect(phase.isIdentity ? 1 : 0.94)
                                    .opacity(phase.isIdentity ? 1 : 0.6)
                            }
                    }

                    addProtocolCarouselCard
                        .containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: 12)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }

    private func protocolCarouselCard(_ protocolItem: AIScendProtocol) -> some View {
        controlCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Circle()
                        .fill(ProtocolTrackerTheme.accentGreen)
                        .frame(width: 7, height: 7)
                        .shadow(color: ProtocolTrackerTheme.accentGreen, radius: 4)
                    Text("Day \(protocolItem.currentDay)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.52))
                    Spacer()
                }

                Text(compactProtocolName(for: protocolItem))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(protocolItem.doseLabel)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .lineLimit(1)

                if let progress = cycleProgress(for: protocolItem) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.07))
                            Capsule()
                                .fill(LinearGradient(colors: [ProtocolTrackerTheme.accentPurple, ProtocolTrackerTheme.accentBlue], startPoint: .leading, endPoint: .trailing))
                                .frame(width: proxy.size.width * progress)
                        }
                    }
                    .frame(height: 4)
                } else {
                    Text(protocolItem.frequencyLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.38))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        }
    }

    private var addProtocolCarouselCard: some View {
        Button(action: onAddPeptides) {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(ProtocolTrackerTheme.accentBlue.opacity(0.12)))
                Text("Add")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
            )
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Add peptides")
    }

    private func cycleProgress(for protocolItem: AIScendProtocol) -> Double? {
        guard let endDate = protocolItem.endDate else { return nil }
        let total = endDate.timeIntervalSince(protocolItem.startDate)
        guard total > 0 else { return nil }
        return min(max(Date.now.timeIntervalSince(protocolItem.startDate) / total, 0), 1)
    }

    @ViewBuilder
    private var insightsSection: some View {
        let tiles = VStack(spacing: 14) {
            HStack(spacing: 14) {
                bodyweightTile
                snapshotTile
            }
            documentsTile
        }

        if hasAnyInsight {
            VStack(alignment: .leading, spacing: 10) {
                Text("Insights")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))
                tiles
            }
        } else {
            VStack(spacing: 14) {
                Button {
                    withAnimation(ProtocolTrackerMotion.spring) {
                        isInsightsExpanded.toggle()
                    }
                } label: {
                    controlCard {
                        HStack(spacing: 12) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 15, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.accentPurple)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(ProtocolTrackerTheme.accentPurple.opacity(0.14)))

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Unlock more insights")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Weight, check-ins & bloodwork")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.45))
                            }

                            Spacer()

                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .black))
                                .foregroundStyle(Color.white.opacity(0.5))
                                .rotationEffect(.degrees(isInsightsExpanded ? 180 : 0))
                        }
                    }
                }
                .buttonStyle(.pressable)

                if isInsightsExpanded {
                    tiles
                        .transition(.opacity.combined(with: .move(edge: .top)).combined(with: .scale(scale: 0.97, anchor: .top)))
                }
            }
        }
    }

    private var exploreTemplatesCard: some View {
        Button(action: onAddPeptides) {
            HStack(spacing: 12) {
                Image(systemName: "safari.fill")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Explore templates")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(exploreTemplatePrompts[0])
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.04)))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Open peptide catalogue")
    }

    private var exploreTemplatePrompts: [String] {
        let categories = Set(activeProtocols.map(\.category))
        if categories.contains(.glp1) {
            return ["Explore metabolic tracker templates", "Compare lifestyle and non-peptide entries"]
        }
        if categories.contains(.recovery) {
            return ["Commonly discussed for recovery", "Browse joint and connective-tissue research"]
        }
        if categories.contains(.skincare) {
            return ["Browse compounds associated with skin research", "Explore hair and cosmetic tracker templates"]
        }
        return ["Commonly discussed for recovery", "Browse compounds associated with skin research"]
    }

    private var todayChecklistCard: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Today")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.50))

                        Text(todaySummaryTitle)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    Spacer()

                    Button(action: onAddPeptides) {
                        Image(systemName: stackStore.followedStacks.isEmpty ? "plus.circle.fill" : "slider.horizontal.3")
                            .font(.system(size: 18, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(stackStore.followedStacks.isEmpty ? "Explore stacks" : "Adjust stacks")
                }

                VStack(spacing: 10) {
                    ForEach(visibleActions) { action in
                        todayActionRow(action)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                if dailyActions.count > checklistPreviewCount {
                    Button {
                        withAnimation(ProtocolTrackerMotion.spring) {
                            isChecklistExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(isChecklistExpanded ? "Show less" : "Show all (\(dailyActions.count))")
                                .contentTransition(.opacity)
                            Image(systemName: "chevron.down")
                                .rotationEffect(.degrees(isChecklistExpanded ? 180 : 0))
                        }
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Open actions surface first so the collapsed preview shows what's left to do.
    private var visibleActions: [ProtocolDailyAction] {
        let ordered = dailyActions.filter { !$0.isCompleted } + dailyActions.filter(\.isCompleted)
        return isChecklistExpanded ? ordered : Array(ordered.prefix(checklistPreviewCount))
    }

    private var todaySummaryTitle: String {
        let openCount = dailyActions.filter { !$0.isCompleted }.count
        if openCount == 0 {
            return "Checklist complete"
        }

        let stackTitle = stackStore.followedStacks.first?.goal.title ?? "protocol"
        return "\(openCount) \(openCount == 1 ? "action" : "actions") for \(stackTitle.lowercased())"
    }

    private func todayActionRow(_ action: ProtocolDailyAction) -> some View {
        HStack(spacing: 12) {
            Image(systemName: action.isCompleted ? "checkmark.circle.fill" : action.symbol)
                .font(.system(size: 16, weight: .black))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: action.isCompleted)
                .foregroundStyle(action.isCompleted ? ProtocolTrackerTheme.accentGreen : ProtocolTrackerTheme.accentBlue)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.white.opacity(0.06)))

            VStack(alignment: .leading, spacing: 3) {
                Text(action.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(action.detail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.46))
                    .lineLimit(2)
            }

            Spacer()

            Text(action.isCompleted ? "Done" : "Open")
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(action.isCompleted ? ProtocolTrackerTheme.accentGreen : ProtocolTrackerTheme.warning)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.055)))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.035)))
    }

    private var bodyweightTile: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 20) {
                Text("Bodyweight")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 5) {
                    if let latestWeight {
                        Text(latestWeightValue)
                            .font(.system(size: 24, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.62)

                        HStack(spacing: 4) {
                            Text(latestWeight.unit)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.42))

                            Text(weightDeltaLabel)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(weightDeltaColor)
                        }
                    } else {
                        Text("Log health metrics")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Reveal optimisation trends.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.42))
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 102, alignment: .leading)
        }
    }

    private var weekStrip: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 15) {
                Text("This Week")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))

                HStack(spacing: 0) {
                    ForEach(weekDays) { day in
                        VStack(spacing: 6) {
                            Text(day.weekday)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(day.isToday ? 0.92 : 0.44))

                            ZStack {
                                if day.isToday {
                                    Circle()
                                        .fill(weekDotColor(for: day).opacity(0.35))
                                        .frame(width: 8, height: 8)
                                        .phaseAnimator([false, true]) { view, expanded in
                                            view.scaleEffect(expanded ? 2.4 : 1).opacity(expanded ? 0 : 1)
                                        } animation: { expanded in
                                            expanded ? .easeOut(duration: 1.6) : .linear(duration: 0)
                                        }
                                }
                                Circle()
                                    .fill(weekDotColor(for: day))
                                    .frame(width: day.isToday ? 8 : 6, height: day.isToday ? 8 : 6)
                            }
                            .frame(height: 12)

                            Text(day.day)
                                .font(.system(size: 10, weight: day.isToday ? .semibold : .medium))
                                .foregroundStyle(Color.white.opacity(day.isToday ? 0.92 : 0.34))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var snapshotTile: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Snapshots")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))

                Spacer(minLength: 0)

                Text(service.journalEntries.isEmpty ? "Log check-in" : "\(service.journalEntries.count)")
                    .font(.system(size: service.journalEntries.isEmpty ? 15 : 30, weight: .semibold, design: service.journalEntries.isEmpty ? .default : .monospaced))
                    .foregroundStyle(.white)

                Text(snapshotDetail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        }
    }

    private var documentsTile: some View {
        NavigationLink {
            BloodworkDocumentsView(service: service)
        } label: {
            controlCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Blood Work")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.50))

                    Spacer(minLength: 0)

                    Text(service.bloodTests.isEmpty ? "Upload bloodwork" : "\(service.bloodTests.count)")
                        .font(.system(size: service.bloodTests.isEmpty ? 15 : 30, weight: .semibold, design: service.bloodTests.isEmpty ? .default : .monospaced))
                        .foregroundStyle(.white)

                    Text(documentsDetail)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.42))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private func controlCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.035, green: 0.035, blue: 0.045).opacity(0.98))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.09), lineWidth: 1)
            )
    }

    private var nextDoseTimeLabel: String {
        guard let nextDose else {
            return "Start tracking"
        }

        if Calendar.current.isDateInToday(nextDose.scheduledFor) {
            return nextDose.scheduledFor.formatted(.dateTime.hour().minute())
        }

        return nextDose.scheduledFor.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private var latestWeightValue: String {
        guard let latestWeight else {
            return "Log health metrics"
        }

        return latestWeight.value.formatted(.number.precision(.fractionLength(1)))
    }

    private var weightDeltaLabel: String {
        guard let latestWeight, let previousWeight else {
            return "Trend unlocks after 2 logs"
        }

        let delta = latestWeight.value - previousWeight.value
        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(delta.formatted(.number.precision(.fractionLength(1))))"
    }

    private var weightDeltaColor: Color {
        guard let latestWeight, let previousWeight else {
            return Color.white.opacity(0.42)
        }

        let delta = latestWeight.value - previousWeight.value
        if delta < 0 { return ProtocolTrackerTheme.accentGreen }
        if delta > 0 { return ProtocolTrackerTheme.warning }
        return Color.white.opacity(0.42)
    }

    private var snapshotDetail: String {
        guard let latest = service.journalEntries.sorted(by: { $0.createdAt > $1.createdAt }).first else {
            return "Log snapshots to build context"
        }

        return latest.createdAt.formatted(.dateTime.month(.abbreviated).day())
    }

    private var documentsDetail: String {
        let flagged = service.bloodTests.first?.outOfRangeCount ?? service.bloodworkResults.filter { $0.status != .normal }.count
        if flagged > 0 {
            return "\(flagged) outside range"
        }

        guard let latest = service.bloodTests.sorted(by: { $0.testDate > $1.testDate }).first else {
            return "Upload bloodwork to correlate biomarkers with protocols."
        }

        return latest.testDate.formatted(.dateTime.month(.abbreviated).day())
    }

    private func weekDotColor(for day: ProtocolDashboardWeekDay) -> Color {
        if day.completedCount > 0 {
            return ProtocolTrackerTheme.accentGreen
        }

        if day.dueCount > 0 && day.isToday {
            return ProtocolTrackerTheme.accentBlue
        }

        return Color.white.opacity(0.14)
    }

    private func protocolName(for log: DoseLog) -> String {
        guard let protocolItem = service.protocols.first(where: { $0.id == log.protocolId }) else {
            return "Dose"
        }

        return compactProtocolName(for: protocolItem)
    }

    private func compactProtocolName(for protocolItem: AIScendProtocol) -> String {
        return protocolItem.name
    }

    private func rescheduleProtocolNotifications() async {
        guard let notificationManager else {
            return
        }

        let context = ProtocolDailyActionEngine.notificationContext(
            actions: dailyActions,
            followedStacks: stackStore.followedStacks
        )
        await notificationManager.rescheduleSmartNotifications(context: context)
    }

    private func isElectrolyte(_ protocolItem: AIScendProtocol) -> Bool {
        protocolItem.id.lowercased().contains("electrolyte")
            || protocolItem.name.lowercased().contains("electrolyte")
    }
}

private struct ProtocolDashboardWeekDay: Identifiable {
    let date: Date
    let weekday: String
    let day: String
    let isToday: Bool
    let completedCount: Int
    let dueCount: Int

    var id: Date { date }
}
