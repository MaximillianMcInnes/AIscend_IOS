//
//  ProtocolDashboardView.swift
//  AIscend
//

import SwiftUI

struct ProtocolDashboardView: View {
    @ObservedObject var service: ProtocolTrackerService
    @ObservedObject var stackStore: ProtocolStackPreferenceStore
    let notificationManager: NotificationManager?
    let onAddPeptides: () -> Void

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

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    todayChecklistCard
                    activeProtocolsCard
                    exploreTemplatesCard

                    HStack(spacing: 14) {
                        nextDoseTile
                        bodyweightTile
                    }

                    weekStrip

                    HStack(spacing: 14) {
                        snapshotTile
                        documentsTile
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 28)
                .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
            }
        }
        .task(id: notificationDigest) {
            await rescheduleProtocolNotifications()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.48))

            Text("Welcome back, \(firstName)")
                .font(.system(size: 27, weight: .black))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var activeProtocolsCard: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Active Protocols")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))

                if activeProtocols.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Create your first protocol to unlock active level modelling.")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)

                        Text("Track compounds to visualise accumulation and clearance.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.42))

                        Button(action: onAddPeptides) {
                            Text("Add Peptides")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(activeProtocols.prefix(4).enumerated()), id: \.element.id) { index, protocolItem in
                            protocolRow(protocolItem)

                            if index < min(activeProtocols.count, 4) - 1 {
                                Divider()
                                    .overlay(Color.white.opacity(0.06))
                                    .padding(.vertical, 11)
                            }
                        }
                    }
                }
            }
        }
    }

    private var exploreTemplatesCard: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Explore Protocol Templates")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Educational tracker templates — no dosing guidance")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                    Spacer()
                    Button(action: onAddPeptides) {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open peptide catalogue")
                }

                VStack(alignment: .leading, spacing: 9) {
                    Label(exploreTemplatePrompts[0], systemImage: "cross.case.fill")
                    Label(exploreTemplatePrompts[1], systemImage: "sparkles")
                    Label("Compare evidence and regulatory status", systemImage: "checkmark.shield.fill")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.68))
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onAddPeptides)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        }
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
                    ForEach(dailyActions) { action in
                        todayActionRow(action)
                    }
                }
            }
        }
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

    private var nextDoseTile: some View {
        controlCard {
            VStack(alignment: .leading, spacing: 20) {
                Text("Next Dose")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 5) {
                    Text(nextDose.map(protocolName(for:)) ?? "Create protocol")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)

                    Text(nextDoseTimeLabel)
                        .font(.system(size: 24, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 102, alignment: .leading)
        }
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

                            Circle()
                                .fill(weekDotColor(for: day))
                                .frame(width: day.isToday ? 8 : 6, height: day.isToday ? 8 : 6)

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

    private func protocolRow(_ protocolItem: AIScendProtocol) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(compactProtocolName(for: protocolItem))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(protocolItem.doseLabel)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text("Day \(protocolItem.currentDay)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.42))
                .lineLimit(1)
        }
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
