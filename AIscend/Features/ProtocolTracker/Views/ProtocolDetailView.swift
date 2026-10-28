//
//  ProtocolDetailView.swift
//  AIscend
//

import SwiftUI

struct ProtocolDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService
    let protocolItem: AIScendProtocol

    @State private var showingLogDose = false
    @State private var remindersEnabled = true

    private var currentProtocol: AIScendProtocol {
        service.protocols.first(where: { $0.id == protocolItem.id }) ?? protocolItem
    }

    private var relatedLogs: [DoseLog] {
        service.doseLogs.filter { $0.protocolId == currentProtocol.id }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                topBar
                titleBlock
                quickStats
                descriptionCard
                scheduleCard
                activeLevelCard
                PeptideSourcesCard(
                    sources: PeptideSourceLibrary.sources(forName: currentProtocol.name)
                        + PeptideSourceLibrary.pharmacokinetics,
                    title: "Half-life & research sources"
                )
                metricsCard
                recentCard
                actionCard
                logButton
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingLogDose) {
            LogDoseView(service: service, protocolItem: currentProtocol)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .padding(.bottom, 10)
    }

    private var titleBlock: some View {
        ProtocolTrackerHeroCard(accent: tint) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    ProtocolTrackerStatusDot(color: tint, size: 8)
                    Text(currentProtocol.status.title)
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.statusColor(for: currentProtocol.status))

                    Text(currentProtocol.category.title)
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)

                    Spacer()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(shortName)
                        .font(.system(size: 32, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(currentProtocol.doseLabel)
                        .font(.system(size: 18, weight: .black, design: .monospaced))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                }

                Text("Educational tracking only. AIscend does not recommend or validate compound use.")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var quickStats: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                statPill("Day", "\(currentProtocol.currentDay)", tint: tint)
                statPill("Logs", "\(currentProtocol.totalLogs)", tint: ProtocolTrackerTheme.accentBlue)
                statPill("Route", currentProtocol.route, tint: ProtocolTrackerTheme.accentPurple)
            }

            VStack(spacing: 12) {
                statPill("Day", "\(currentProtocol.currentDay)", tint: tint)
                statPill("Logs", "\(currentProtocol.totalLogs)", tint: ProtocolTrackerTheme.accentBlue)
                statPill("Route", currentProtocol.route, tint: ProtocolTrackerTheme.accentPurple)
            }
        }
    }

    private var scheduleCard: some View {
        ProtocolTrackerGlassCard {
            VStack(spacing: 16) {
                cardTitle("Schedule")
                detailRow("Started", currentProtocol.startDate.formatted(.dateTime.month(.abbreviated).day().year()))
                detailRow("Status", currentProtocol.status.title)
                detailRow("Frequency", frequencyLine)

                Divider().overlay(ProtocolTrackerTheme.border)

                HStack {
                    Text("Reminders")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)

                    Spacer()

                    Toggle("", isOn: $remindersEnabled)
                        .labelsHidden()
                        .tint(ProtocolTrackerTheme.accentBlue)
                }

                HStack {
                    Text("Reminder time")
                        .font(.system(size: 15, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))

                    Spacer()
                }
            }
        }
    }

    private var descriptionCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Description")

                if currentProtocol.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("No protocol description has been added yet.")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                } else {
                    Text(currentProtocol.notes)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(ProtocolTrackerTheme.border)

                detailRow("Route", currentProtocol.route)
                detailRow("Unit", currentProtocol.doseUnit.isEmpty ? "Not set" : currentProtocol.doseUnit)
                detailRow("Half-life", currentProtocol.halfLifeHours.map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) hours" } ?? "Unavailable")
                if !currentProtocol.storageConditions.isEmpty {
                    detailRow("Storage", currentProtocol.storageConditions)
                }
            }
        }
    }

    private var activeLevelCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    cardTitle("Active Compound Estimate")
                    Spacer()
                    Text("Estimate")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.warning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.warning.opacity(0.12)))
                }

                if currentProtocol.halfLifeHours == nil {
                    Text("Half-life data unavailable")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    Text("Insufficient pharmacokinetic data. Request Compound Review before using active-level modelling.")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    Text("Request Compound Review")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.13)))
                } else {
                    let summary = service.activeLevelSummary(for: currentProtocol)
                    Text(summary.currentActiveAmount.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) \(currentProtocol.doseUnit)" } ?? "Log dose data")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    detailRow("Current active", summary.percentageRemaining.map { "\($0.formatted(.number.precision(.fractionLength(0...0))))%" } ?? "Insufficient data")
                    detailRow("Peak", summary.peakAmount.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) \(currentProtocol.doseUnit)" } ?? "Insufficient data")
                    detailRow("Trough", summary.troughAmount.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) \(currentProtocol.doseUnit)" } ?? "Insufficient data")
                    detailRow("Steady state", steadyStateLine(summary))
                    detailRow("Clearance", clearanceLine(summary))
                    detailRow("Accumulation", summary.accumulationFactor.map { "\($0.formatted(.number.precision(.fractionLength(1))))x" } ?? "Insufficient data")
                    detailRow("Time since last dose", timeSinceLastDose)
                    detailRow("Next decline", summary.nextDeclineDate?.formatted(.dateTime.hour().minute()) ?? "Insufficient data")
                }

                Text("This is a rough decay model and not medical dosing guidance.")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
            }
        }
    }

    private var metricsCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle("Wellbeing Trends")

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { metricContent }
                    VStack(spacing: 10) { metricContent }
                }
            }
        }
    }

    @ViewBuilder
    private var metricContent: some View {
        metricChip("Hunger", type: .hunger)
        metricChip("Sleep", type: .sleep)
        metricChip("Energy", type: .energy)
        metricChip("Mood", type: .mood)
    }

    private var recentCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle("Recent Activity")

                if relatedLogs.isEmpty {
                    Text("No dose logs yet. Log completed doses to build activity and consistency.")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                } else {
                    ForEach(relatedLogs.sorted { ($0.takenAt ?? $0.scheduledFor) > ($1.takenAt ?? $1.scheduledFor) }.prefix(3)) { log in
                        HStack {
                            Text((log.takenAt ?? log.scheduledFor).formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            Spacer()
                            Text("\(log.doseAmount.formatted(.number.precision(.fractionLength(0...2)))) \(log.doseUnit)")
                                .font(.system(size: 15, weight: .black, design: .monospaced))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        }
                    }
                }
            }
        }
    }

    private var actionCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Protocol Controls")

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { controlContent }
                    VStack(spacing: 8) { controlContent }
                }
            }
        }
    }

    @ViewBuilder
    private var controlContent: some View {
                    if currentProtocol.status == .paused {
                        controlButton("Resume", symbol: "play.fill", tint: ProtocolTrackerTheme.accentGreen) {
                            Task { await service.setProtocolStatus(currentProtocol, status: .active) }
                        }
                    } else if currentProtocol.status == .active {
                        controlButton("Pause", symbol: "pause.fill", tint: ProtocolTrackerTheme.warning) {
                            Task { await service.setProtocolStatus(currentProtocol, status: .paused) }
                        }
                    }

                    controlButton("Complete", symbol: "checkmark", tint: ProtocolTrackerTheme.accentBlue) {
                        Task { await service.setProtocolStatus(currentProtocol, status: .completed) }
                    }

                    controlButton("Delete", symbol: "trash", tint: ProtocolTrackerTheme.accentRed) {
                        Task {
                            await service.deleteProtocol(currentProtocol)
                            dismiss()
                        }
                    }
    }

    private var logButton: some View {
        Button {
            showingLogDose = true
        } label: {
            Text("Log Dose")
                .font(.system(size: 16, weight: .black))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.20)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var shortName: String {
        currentProtocol.name
    }

    private var tint: Color {
        switch currentProtocol.category {
        case .glp1:
            ProtocolTrackerTheme.accentGreen
        case .hormone:
            ProtocolTrackerTheme.accentPurple
        case .recovery:
            ProtocolTrackerTheme.warning
        default:
            ProtocolTrackerTheme.accentBlue
        }
    }

    private var frequencyLine: String {
        currentProtocol.frequencyLabel
    }

    private var lastLogDate: String {
        relatedLogs.compactMap(\.takenAt).max()?.formatted(.dateTime.month(.abbreviated).day().hour().minute()) ?? "No logs yet"
    }

    private var timeSinceLastDose: String {
        guard let date = relatedLogs.compactMap(\.takenAt).max() else {
            return "No dose logged"
        }
        let hours = max(Int(Date.now.timeIntervalSince(date) / 3600), 0)
        if hours < 24 {
            return "\(hours)h ago"
        }
        return "\(hours / 24)d ago"
    }

    private var approximateNextDecline: String {
        guard let halfLifeHours = currentProtocol.halfLifeHours else {
            return "Half-life data unavailable"
        }
        return "About 50% per \(halfLifeHours.formatted(.number.precision(.fractionLength(0...1))))h"
    }

    private func steadyStateLine(_ summary: ActiveLevelSummary) -> String {
        if summary.steadyStateAchieved {
            return "Achieved"
        }
        return summary.estimatedSteadyStateDate?.formatted(.dateTime.month(.abbreviated).day()) ?? "Log dose data"
    }

    private func clearanceLine(_ summary: ActiveLevelSummary) -> String {
        guard let date = summary.estimatedClearanceDate else {
            return "Insufficient data"
        }
        let days = max(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: date)).day ?? 0, 0)
        return days == 0 ? "Today" : "\(days)d"
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func metricChip(_ title: String, type: MetricType) -> some View {
        let value = service.metrics
            .filter { $0.type == type && ($0.protocolId == nil || $0.protocolId == currentProtocol.id) }
            .sorted { $0.loggedAt < $1.loggedAt }
            .last?
            .value
            .formatted(.number.precision(.fractionLength(0...1))) ?? "-"

        return VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            Text(value)
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
        }
            .frame(maxWidth: .infinity)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    private func statPill(_ title: String, _ value: String, tint: Color) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                Text(value)
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func cardTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .black))
            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
    }

    private func controlButton(_ title: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }
}
