//
//  ActiveLevelsView.swift
//  AIscend
//

import Charts
import SwiftUI

struct ActiveLevelsView: View {
    @ObservedObject var service: ProtocolTrackerService
    let onAddPeptides: () -> Void
    @State private var selectedRange: ActiveLevelGraphRange = .thirtyDays
    @State private var selectedProtocolID: String?
    @State private var showBloodTestOverlay = true
    @State private var displayMode: ActiveLevelDisplayMode = .individual
    @State private var showsMoreStats = false

    private var trackedProtocols: [AIScendProtocol] {
        service.protocols
            .filter { $0.status == .active }
            .sorted { $0.name < $1.name }
    }

    private var selectedProtocol: AIScendProtocol? {
        if let selectedProtocolID,
           let protocolItem = trackedProtocols.first(where: { $0.id == selectedProtocolID }) {
            return protocolItem
        }
        return trackedProtocols.first
    }

    private var selectedPoints: [ActiveLevelGraphPoint] {
        guard let selectedProtocol else { return [] }
        let rawPoints = service.activeLevelGraphPoints(for: selectedProtocol, range: selectedRange)
        guard showBloodTestOverlay else { return rawPoints }
        return rawPoints.map { point in
            var updated = point
            updated.isBloodTestDay = service.bloodTests.contains { Calendar.current.isDate($0.testDate, inSameDayAs: point.date) }
            return updated
        }
    }

    private var selectedLevelModelPoints: [LevelModelPoint] {
        selectedPoints.map {
            LevelModelPoint(time: $0.date, estimatedActiveAmount: $0.estimatedAmount, relativeLevelPercent: $0.relativeLevelPercent)
        }
    }

    private var selectedSummary: ActiveLevelSummary? {
        selectedProtocol.map(service.activeLevelSummary)
    }

    private var chartSeries: [ActiveLevelSeries] {
        let protocolsWithPK = trackedProtocols.filter { ($0.halfLifeHours ?? 0) > 0 }
        switch displayMode {
        case .individual:
            guard let selectedProtocol else { return [] }
            return [
                ActiveLevelSeries(
                    id: selectedProtocol.id,
                    name: selectedProtocol.name,
                    tint: tint(for: selectedProtocol),
                    points: selectedPoints
                )
            ]
        case .combined:
            return combinedSeries(from: protocolsWithPK)
        case .overlay:
            return protocolsWithPK.map { protocolItem in
                ActiveLevelSeries(
                    id: protocolItem.id,
                    name: protocolItem.name,
                    tint: tint(for: protocolItem),
                    points: overlayPoints(for: protocolItem)
                )
            }
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                if trackedProtocols.isEmpty {
                    emptyLevelsState
                } else {
                    controlsCard
                    graphCard
                    modelStats
                    protocolCards
                    bloodWorkCorrelation
                    levelsDisclaimer
                    PeptideSourcesCard(
                        sources: (selectedProtocol.map { PeptideSourceLibrary.sources(forName: $0.name) } ?? [])
                            + PeptideSourceLibrary.pharmacokinetics,
                        title: "Half-life & research sources"
                    )
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if selectedProtocolID == nil {
                selectedProtocolID = trackedProtocols.first?.id
            }
            persistSelectedLevelModel()
        }
        .onChange(of: selectedRange) { _, _ in
            persistSelectedLevelModel()
        }
        .onChange(of: selectedProtocolID) { _, _ in
            persistSelectedLevelModel()
        }
    }

    private var header: some View {
        ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.accentBlue) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Blood Levels")
                            .font(.system(size: 28, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text("Modelled exposure from logged doses and half-life assumptions.")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 23, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        .frame(width: 48, height: 48)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.16)))
                }

                Label("Estimated active level only - not measured blood concentration.", systemImage: "info.circle.fill")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.warning)
            }
        }
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if trackedProtocols.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(trackedProtocols) { protocolItem in
                            compoundChip(protocolItem)
                        }
                    }
                }
            }

            ProtocolTrackerSegmentedControl(
                options: [ActiveLevelGraphRange.sevenDays, .thirtyDays, .ninetyDays],
                selection: $selectedRange,
                title: \.title
            )

            if trackedProtocols.filter({ ($0.halfLifeHours ?? 0) > 0 }).count > 1 {
                ProtocolTrackerSegmentedControl(
                    options: ActiveLevelDisplayMode.allCases,
                    selection: $displayMode,
                    title: \.title
                )
            }
        }
    }

    private func compoundChip(_ protocolItem: AIScendProtocol) -> some View {
        let isSelected = selectedProtocol?.id == protocolItem.id
        let tint = tint(for: protocolItem)
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedProtocolID = protocolItem.id
                displayMode = .individual
            }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(protocolItem.name)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Capsule(style: .continuous).fill(isSelected ? tint.opacity(0.2) : Color.white.opacity(0.05)))
            .overlay(Capsule(style: .continuous).stroke(isSelected ? tint.opacity(0.5) : ProtocolTrackerTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var graphCard: some View {
        ProtocolTrackerHeroCard(accent: tintForSelected) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayMode == .individual ? (selectedProtocol?.name ?? "No protocol selected") : displayMode.chartTitle)
                            .font(.system(size: 19, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .lineLimit(1)
                        Text(chartSubtitle)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(selectedProtocol?.halfLifeHours == nil && displayMode == .individual ? ProtocolTrackerTheme.warning : ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    if displayMode == .individual {
                        levelStateBadge
                    }
                }

                if chartSeries.isEmpty || chartSeries.allSatisfy({ $0.points.allSatisfy { $0.estimatedAmount <= 0 } }) {
                    unavailableCard
                } else {
                    ActiveCompoundLevelChart(
                        series: chartSeries,
                        usesPercent: displayMode != .individual,
                        unit: selectedProtocol?.doseUnit ?? "",
                        bloodTestDates: showBloodTestOverlay ? service.bloodTests.map(\.testDate) : []
                    )
                    .frame(height: 230)
                    .animation(.easeInOut(duration: 0.28), value: selectedRange)
                    .animation(.easeInOut(duration: 0.28), value: selectedProtocolID)
                    .animation(.easeInOut(duration: 0.28), value: displayMode)

                    chartLegend
                }
            }
        }
    }

    private var chartSubtitle: String {
        if displayMode != .individual {
            return "Each compound as % of its own peak"
        }
        guard let selectedProtocol, let halfLife = selectedProtocol.halfLifeHours, halfLife > 0 else {
            return "Add a half-life to estimate levels"
        }
        let halfLifeText = halfLife < 48
            ? "\(halfLife.formatted(.number.precision(.fractionLength(0...1))))h"
            : "\((halfLife / 24).formatted(.number.precision(.fractionLength(0...1))))d"
        return "Estimated · half-life \(halfLifeText) · tap and drag to inspect"
    }

    private var chartLegend: some View {
        HStack(spacing: 14) {
            if chartSeries.count > 1 {
                ForEach(chartSeries) { item in
                    legendItem(item.name, color: item.tint, dashed: false)
                }
            } else {
                legendItem("Logged", color: tintForSelected, dashed: false)
                legendItem("Projected", color: tintForSelected, dashed: true)
                if showBloodTestOverlay && !service.bloodTests.isEmpty {
                    legendItem("Blood test", color: ProtocolTrackerTheme.accentPurple, dashed: true)
                }
            }
            Spacer(minLength: 0)
            Button {
                showBloodTestOverlay.toggle()
            } label: {
                Image(systemName: showBloodTestOverlay ? "drop.fill" : "drop")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(showBloodTestOverlay ? ProtocolTrackerTheme.accentPurple : ProtocolTrackerTheme.textMuted)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.05)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showBloodTestOverlay ? "Hide blood test markers" : "Show blood test markers")
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(ProtocolTrackerTheme.textMuted)
    }

    private func legendItem(_ title: String, color: Color, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Capsule()
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: dashed ? [3, 3] : []))
                .frame(width: 14, height: 2)
            Text(title).lineLimit(1)
        }
    }

    private var modelStats: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                statCard("Now", value: percentLabel(selectedSummary?.percentageRemaining), detail: "of modelled peak", tint: ProtocolTrackerTheme.accentBlue)
                statCard("Steady state", value: steadyStateLabel, detail: "about 5 half-lives", tint: ProtocolTrackerTheme.accentPurple)
                statCard("Peak", value: amountLabel(selectedSummary?.peakAmount), detail: "highest estimate", tint: ProtocolTrackerTheme.accentGreen)
                statCard("Trough", value: amountLabel(selectedSummary?.troughAmount), detail: "lowest before a dose", tint: ProtocolTrackerTheme.warning)
                if showsMoreStats {
                    statCard("Average", value: amountLabel(selectedSummary?.averageAmount), detail: "modelled average", tint: ProtocolTrackerTheme.accentPurple)
                    statCard("Next decline", value: nextDeclineLabel, detail: "approximate", tint: ProtocolTrackerTheme.accentBlue)
                    statCard("Clearance", value: clearanceLabel, detail: "from last dose", tint: ProtocolTrackerTheme.textSecondary)
                    statCard("Accumulation", value: accumulationLabel, detail: "peak vs single dose", tint: ProtocolTrackerTheme.accentGreen)
                }
            }

            Button {
                withAnimation(.easeInOut(duration: 0.22)) { showsMoreStats.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(showsMoreStats ? "Fewer stats" : "More stats")
                    Image(systemName: showsMoreStats ? "chevron.up" : "chevron.down")
                }
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyLevelsState: some View {
        ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.accentBlue) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "waveform.path.ecg.rectangle")
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                    .frame(width: 54, height: 54)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.15)))

                Text("Track Active Compound Levels")
                    .font(.system(size: 25, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                Text("Create your first protocol to visualise accumulation, decay, peak concentrations and steady-state progression.")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: onAddPeptides) {
                    Label("Add Peptides", systemImage: "plus.circle.fill")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.22)))
                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var protocolCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            BloodSectionHeader(title: "Active compounds", detail: "Each card uses logged completed doses")

            ForEach(trackedProtocols) { protocolItem in
                Button {
                    selectedProtocolID = protocolItem.id
                } label: {
                    levelCard(protocolItem)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var bloodWorkCorrelation: some View {
        VStack(alignment: .leading, spacing: 12) {
            BloodSectionHeader(title: "Blood Work x Levels", detail: "Correlation view - not proof of cause")

            if service.bloodTests.isEmpty {
                ProtocolTrackerGlassCard {
                    Text("Add blood work to view possible context between estimated active levels and biomarkers.")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                }
            } else {
                ForEach(service.bloodTests.sorted { $0.testDate > $1.testDate }) { test in
                    bloodCorrelationCard(test)
                }
            }
        }
    }

    private var levelsDisclaimer: some View {
        ProtocolTrackerGlassCard(padding: 14) {
            Label(
                "Level modelling is an approximation based on dose logs and half-life assumptions. It does not represent measured blood concentration and should not be used to make medical decisions.",
                systemImage: "cross.case.fill"
            )
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var levelStateBadge: some View {
        if let selectedProtocol, selectedProtocol.halfLifeHours != nil {
            badge(service.activeLevelStatus(for: selectedProtocol).title.capitalized, tint: statusTint(service.activeLevelStatus(for: selectedProtocol)))
        } else {
            badge("Cannot estimate", tint: ProtocolTrackerTheme.warning)
        }
    }

    private var unavailableCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cannot estimate level yet")
                .font(.system(size: 16, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Text("Add a half-life in hours and completed dose logs to model estimated active levels.")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .center)
    }

    private var tintForSelected: Color {
        guard let selectedProtocol else { return ProtocolTrackerTheme.accentBlue }
        return tint(for: selectedProtocol)
    }

    private var steadyStateLabel: String {
        guard let summary = selectedSummary else {
            return "Insufficient data"
        }

        if summary.reason != nil {
            return "Half-life data unavailable"
        }

        guard let date = summary.estimatedSteadyStateDate else {
            return "Log dose data"
        }

        return summary.steadyStateAchieved ? "Achieved" : date.formatted(.dateTime.month(.abbreviated).day())
    }

    private var nextDeclineLabel: String {
        guard let date = selectedSummary?.nextDeclineDate else {
            return "Insufficient data"
        }

        return date.formatted(.dateTime.hour().minute())
    }

    private var clearanceLabel: String {
        guard let date = selectedSummary?.estimatedClearanceDate else {
            return "Insufficient data"
        }

        let days = max(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: date)).day ?? 0, 0)
        return days == 0 ? "Today" : "\(days)d"
    }

    private var accumulationLabel: String {
        guard let factor = selectedSummary?.accumulationFactor else {
            return "Insufficient data"
        }

        return "\(factor.formatted(.number.precision(.fractionLength(1))))x"
    }

    private func statCard(_ title: String, value: String, detail: String, tint: Color) -> some View {
        ProtocolTrackerGlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                Text(value)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(detail)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func levelCard(_ protocolItem: AIScendProtocol) -> some View {
        let summary = service.activeLevelSummary(for: protocolItem)
        let tint = tint(for: protocolItem)

        return ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    ProtocolTrackerStatusDot(color: tint, size: 7)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(protocolItem.name)
                            .font(.system(size: 16, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text("\(protocolItem.category.title) - \(protocolItem.route)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    if protocolItem.halfLifeHours == nil {
                        badge("Cannot estimate", tint: ProtocolTrackerTheme.warning)
                    } else {
                        badge(service.activeLevelStatus(for: protocolItem).title.capitalized, tint: statusTint(service.activeLevelStatus(for: protocolItem)))
                    }
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(activeAmountLabel(summary, protocolItem: protocolItem))
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(protocolItem.halfLifeHours == nil ? ProtocolTrackerTheme.warning : tint)
                        Text(lastDoseText(for: protocolItem))
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    }
                    Spacer()
                    if summary.currentActiveAmount != nil {
                        MiniLevelSparkline(points: service.activeLevelGraphPoints(for: protocolItem, range: .sevenDays).map(\.estimatedAmount), tint: tint)
                            .frame(width: 96, height: 38)
                    } else {
                        badge("Request Compound Review", tint: ProtocolTrackerTheme.accentBlue)
                    }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusMedium, style: .continuous).stroke(selectedProtocol?.id == protocolItem.id ? tint.opacity(0.45) : .clear, lineWidth: 1))
    }

    private func bloodCorrelationCard(_ test: BloodTest) -> some View {
        let contexts = ActiveLevelCalculator.bloodTestLevelContexts(
            protocols: trackedProtocols,
            logs: service.doseLogs,
            testDate: test.testDate
        )

        return ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(test.testName)
                            .font(.system(size: 17, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text("\(test.testDate.formatted(.dateTime.month(.abbreviated).day().year())) - Possible context")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    badge("\(test.outOfRangeCount) outside", tint: test.outOfRangeCount > 0 ? ProtocolTrackerTheme.warning : ProtocolTrackerTheme.accentGreen)
                }

                ForEach(contexts.prefix(4)) { context in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.compoundName)
                                .font(.system(size: 13, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            Text(context.hoursSinceLastDose.map { "Last dose \($0.formatted(.number.precision(.fractionLength(0...1))))h before test" } ?? context.reason)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(ProtocolTrackerTheme.textMuted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(context.estimatedActiveAmount.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) \(context.doseUnit)" } ?? "Cannot estimate")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            badge(context.confidence.title, tint: confidenceTint(context.confidence))
                        }
                    }
                }

                Text("Tracked alongside biomarkers. Not proof of cause.")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.warning)
            }
        }
    }

    private func amountLabel(_ value: Double) -> String {
        guard let unit = selectedProtocol?.doseUnit, !selectedPoints.isEmpty else {
            return "Insufficient data"
        }
        return "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
    }

    private func amountLabel(_ value: Double?) -> String {
        guard let value, let unit = selectedProtocol?.doseUnit else {
            return "Insufficient data"
        }
        return "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
    }

    private func percentLabel(_ value: Double?) -> String {
        guard let value else {
            return "Insufficient data"
        }
        return "\(value.formatted(.number.precision(.fractionLength(0...0))))%"
    }

    private func activeAmountLabel(_ summary: ActiveLevelSummary, protocolItem: AIScendProtocol) -> String {
        if summary.reason != nil {
            return "Half-life data unavailable"
        }
        guard let amount = summary.currentActiveAmount else {
            return "Log dose data"
        }
        return "\(amount.formatted(.number.precision(.fractionLength(0...2)))) \(protocolItem.doseUnit)"
    }

    private func lastDoseText(for protocolItem: AIScendProtocol) -> String {
        guard let date = ActiveLevelCalculator.activeDoses(for: protocolItem, logs: service.doseLogs).map(\.takenAt).max() else {
            return "No dose logged"
        }
        let hours = max(Date.now.timeIntervalSince(date) / 3600, 0)
        if hours < 24 {
            return "Last dose \(hours.formatted(.number.precision(.fractionLength(0...1))))h ago"
        }
        return "Last dose \((hours / 24).formatted(.number.precision(.fractionLength(0...1))))d ago"
    }

    private func tint(for protocolItem: AIScendProtocol) -> Color {
        switch protocolItem.category {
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

    private func statusTint(_ status: ActiveLevelStatus) -> Color {
        switch status {
        case .rising:
            ProtocolTrackerTheme.accentGreen
        case .declining:
            ProtocolTrackerTheme.warning
        case .peak:
            ProtocolTrackerTheme.accentPurple
        case .trough, .nearZero:
            ProtocolTrackerTheme.textMuted
        case .nearSteadyState, .steady:
            ProtocolTrackerTheme.accentBlue
        }
    }

    private func confidenceTint(_ confidence: LevelModelConfidence) -> Color {
        switch confidence {
        case .high:
            ProtocolTrackerTheme.accentGreen
        case .medium:
            ProtocolTrackerTheme.warning
        case .low:
            ProtocolTrackerTheme.accentRed
        }
    }

    private func overlayPoints(for protocolItem: AIScendProtocol) -> [ActiveLevelGraphPoint] {
        let rawPoints = service.activeLevelGraphPoints(for: protocolItem, range: selectedRange)
        guard showBloodTestOverlay else { return rawPoints }
        return rawPoints.map { point in
            var updated = point
            updated.isBloodTestDay = service.bloodTests.contains { Calendar.current.isDate($0.testDate, inSameDayAs: point.date) }
            return updated
        }
    }

    /// Average relative load across compounds. Each series samples its own dose times, so
    /// values are looked up by time (last point at or before) rather than by index.
    private func combinedSeries(from protocols: [AIScendProtocol]) -> [ActiveLevelSeries] {
        let allSeries = protocols.map { overlayPoints(for: $0) }.filter { !$0.isEmpty }
        guard !allSeries.isEmpty else { return [] }

        let times = Array(Set(allSeries.flatMap { $0.map(\.date) })).sorted()
        var cursors = Array(repeating: 0, count: allSeries.count)
        let combined = times.map { time -> ActiveLevelGraphPoint in
            var values: [Double] = []
            var isBloodTestDay = false
            for (seriesIndex, points) in allSeries.enumerated() {
                while cursors[seriesIndex] + 1 < points.count, points[cursors[seriesIndex] + 1].date <= time {
                    cursors[seriesIndex] += 1
                }
                let point = points[cursors[seriesIndex]]
                values.append(point.date <= time ? point.relativeLevelPercent : 0)
                isBloodTestDay = isBloodTestDay || point.isBloodTestDay
            }
            let average = values.reduce(0, +) / Double(values.count)
            return ActiveLevelGraphPoint(
                date: time,
                estimatedAmount: average,
                relativeLevelPercent: average,
                isBloodTestDay: isBloodTestDay
            )
        }

        return [
            ActiveLevelSeries(
                id: "combined-active-load",
                name: "Combined",
                tint: ProtocolTrackerTheme.accentBlue,
                points: combined
            )
        ]
    }

    private func persistSelectedLevelModel() {
        guard let selectedProtocol else { return }
        Task {
            await service.generateAndStoreLevelModel(for: selectedProtocol, range: selectedRange)
        }
    }

    private func badge(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.13)))
    }
}

/// Estimated level over time: solid for what's logged, dashed for the projection, with a
/// "Now" rule, dose markers, blood test days and a scrub-to-inspect readout.
private struct ActiveCompoundLevelChart: View {
    let series: [ActiveLevelSeries]
    let usesPercent: Bool
    let unit: String
    let bloodTestDates: [Date]

    @State private var selectedDate: Date?

    private struct Segment: Identifiable {
        let id: String
        let seriesID: String
        let tint: Color
        let isProjection: Bool
        let points: [ActiveLevelGraphPoint]
    }

    private struct DoseMarker: Identifiable {
        let id: String
        let date: Date
        let value: Double
        let tint: Color
        let isFuture: Bool
    }

    private var now: Date { .now }

    private func value(_ point: ActiveLevelGraphPoint) -> Double {
        usesPercent ? point.relativeLevelPercent : point.estimatedAmount
    }

    /// Splits each series at "now" so the projection can be drawn dashed; both halves
    /// share the boundary point so the line stays continuous.
    private var segments: [Segment] {
        series.flatMap { item -> [Segment] in
            let past = item.points.filter { $0.date <= now }
            let future = item.points.filter { $0.date >= now }
            let bridge = past.last.map { [$0] } ?? []
            return [
                Segment(id: "\(item.id)-past", seriesID: item.id, tint: item.tint, isProjection: false, points: past),
                Segment(id: "\(item.id)-future", seriesID: item.id, tint: item.tint, isProjection: true, points: bridge + future)
            ].filter { $0.points.count > 1 }
        }
    }

    /// Dose moments: where the level jumps up from the previous sample.
    private var doseMarkers: [DoseMarker] {
        series.flatMap { item in
            zip(item.points, item.points.dropFirst()).compactMap { previous, point in
                guard value(point) > value(previous) + 0.0001,
                      point.date.timeIntervalSince(previous.date) <= 120 else { return nil }
                return DoseMarker(id: "\(item.id)-\(point.date.timeIntervalSince1970)", date: point.date, value: value(point), tint: item.tint, isFuture: point.date > now)
            }
        }
    }

    private var maxValue: Double {
        max(series.flatMap { $0.points.map(value) }.max() ?? 0, 0.001)
    }

    private var dateRange: ClosedRange<Date> {
        let dates = series.flatMap { $0.points.map(\.date) }
        guard let first = dates.min(), let last = dates.max(), first < last else {
            return now.addingTimeInterval(-86_400)...now
        }
        return first...last
    }

    private var selectedPoint: ActiveLevelGraphPoint? {
        guard let selectedDate, let first = series.first else { return nil }
        return first.points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        Chart {
            ForEach(segments) { segment in
                if series.count == 1 && !segment.isProjection {
                    ForEach(segment.points) { point in
                        AreaMark(
                            x: .value("Time", point.date),
                            y: .value("Level", value(point)),
                            series: .value("Segment", segment.id)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [segment.tint.opacity(0.32), segment.tint.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                }
                ForEach(segment.points) { point in
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("Level", value(point)),
                        series: .value("Segment", segment.id)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(segment.tint.opacity(segment.isProjection ? 0.55 : 1))
                    .lineStyle(StrokeStyle(
                        lineWidth: series.count > 1 ? 2 : 2.6,
                        lineCap: .round,
                        lineJoin: .round,
                        dash: segment.isProjection ? [4, 4] : []
                    ))
                }
            }

            ForEach(bloodTestDates.filter { dateRange.contains($0) }, id: \.self) { date in
                RuleMark(x: .value("Blood test", date))
                    .foregroundStyle(ProtocolTrackerTheme.accentPurple.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }

            if series.count == 1 {
                ForEach(doseMarkers) { marker in
                    PointMark(x: .value("Dose", marker.date), y: .value("Level", marker.value))
                        .symbolSize(marker.isFuture ? 18 : 26)
                        .foregroundStyle(marker.isFuture ? marker.tint.opacity(0.45) : marker.tint)
                }
            }

            RuleMark(x: .value("Now", now))
                .foregroundStyle(Color.white.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .annotation(position: .top, alignment: .center, spacing: 2) {
                    Text("Now")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                }

            if let selectedPoint {
                RuleMark(x: .value("Selected", selectedPoint.date))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(
                        position: .top,
                        alignment: .center,
                        spacing: 4,
                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                    ) {
                        selectionReadout(selectedPoint)
                    }
                PointMark(x: .value("Selected", selectedPoint.date), y: .value("Level", value(selectedPoint)))
                    .symbolSize(60)
                    .foregroundStyle(series.first?.tint ?? .white)
            }
        }
        .chartXScale(domain: dateRange)
        .chartYScale(domain: 0...(maxValue * 1.15))
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.white.opacity(0.06))
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: false)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { axisValue in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.white.opacity(0.06))
                AxisValueLabel {
                    if let number = axisValue.as(Double.self) {
                        Text(usesPercent ? "\(Int(number))%" : number.formatted(.number.precision(.fractionLength(0...1))))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    }
                }
            }
        }
        .padding(.top, 14)
        .accessibilityLabel("Estimated active level chart")
    }

    private func selectionReadout(_ point: ActiveLevelGraphPoint) -> some View {
        VStack(spacing: 2) {
            Text(usesPercent
                 ? "\(Int(value(point).rounded()))%"
                 : "\(value(point).formatted(.number.precision(.fractionLength(0...2)))) \(unit)")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Text(point.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            if point.date > now {
                Text("Projected")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ProtocolTrackerTheme.background.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
    }
}

private enum ActiveLevelDisplayMode: String, CaseIterable, Identifiable {
    case individual
    case combined
    case overlay

    var id: String { rawValue }
    var title: String {
        switch self {
        case .individual: "Single"
        case .combined: "Combined"
        case .overlay: "Compare"
        }
    }

    var chartTitle: String {
        switch self {
        case .individual: "Single compound"
        case .combined: "Combined load"
        case .overlay: "All compounds"
        }
    }
}

/// Pill-style segmented control matching the tracker's look.
private struct ProtocolTrackerSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: KeyPath<Option, String>

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { selection = option }
                } label: {
                    Text(option[keyPath: title])
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(isSelected ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.12) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(Capsule(style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }
}

private struct ActiveLevelSeries: Identifiable {
    let id: String
    let name: String
    let tint: Color
    let points: [ActiveLevelGraphPoint]
}

private struct MiniLevelSparkline: View {
    let points: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                for (index, value) in normalizedPoints.enumerated() {
                    let x = CGFloat(index) / CGFloat(max(normalizedPoints.count - 1, 1)) * proxy.size.width
                    let y = (1 - CGFloat(value)) * proxy.size.height
                    if index == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(tint.opacity(0.72), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }

    private var normalizedPoints: [Double] {
        guard !points.isEmpty else {
            return []
        }
        let maxValue = max(points.max() ?? 0, 0.001)
        return points.map { min(max($0 / maxValue, 0), 1) }
    }
}
