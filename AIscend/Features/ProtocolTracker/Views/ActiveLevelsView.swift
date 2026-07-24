//
//  ActiveLevelsView.swift
//  AIscend
//

import SwiftUI

struct ActiveLevelsView: View {
    @ObservedObject var service: ProtocolTrackerService
    let onAddPeptides: () -> Void
    @State private var selectedRange: ActiveLevelGraphRange = .thirtyDays
    @State private var selectedProtocolID: String?
    @State private var showBloodTestOverlay = true
    @State private var displayMode: ActiveLevelDisplayMode = .individual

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
                        Text("Active Blood Levels")
                            .font(.system(size: 31, weight: .black))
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
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                BloodSectionHeader(title: "Model controls", detail: "Select compound, protocol, and graph horizon")

                Picker("Protocol", selection: Binding(
                    get: { selectedProtocol?.id ?? "" },
                    set: { selectedProtocolID = $0 }
                )) {
                    ForEach(trackedProtocols) { protocolItem in
                        Text(protocolItem.name).tag(protocolItem.id)
                    }
                }
                .pickerStyle(.menu)
                .tint(ProtocolTrackerTheme.textPrimary)

                HStack(spacing: 8) {
                    rangeButton("Week", .sevenDays)
                    rangeButton("Month", .thirtyDays)
                    rangeButton("Year", .ninetyDays)
                }

                HStack(spacing: 8) {
                    displayModeButton(.individual)
                    displayModeButton(.combined)
                    displayModeButton(.overlay)
                }

                Toggle("Blood test markers overlay", isOn: $showBloodTestOverlay)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .tint(ProtocolTrackerTheme.accentBlue)
            }
        }
    }

    private var graphCard: some View {
        ProtocolTrackerHeroCard(accent: tintForSelected) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selectedProtocol?.name ?? "No protocol selected")
                            .font(.system(size: 19, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(selectedProtocol?.halfLifeHours == nil ? "Cannot estimate level yet" : "Approximate trend")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(selectedProtocol?.halfLifeHours == nil ? ProtocolTrackerTheme.warning : ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    levelStateBadge
                }

                if chartSeries.isEmpty {
                    unavailableCard
                } else {
                    ActiveCompoundLevelChart(series: chartSeries)
                        .frame(height: 210)
                        .animation(.easeInOut(duration: 0.28), value: selectedRange)
                        .animation(.easeInOut(duration: 0.28), value: selectedProtocolID)
                        .animation(.easeInOut(duration: 0.28), value: displayMode)
                }

                HStack {
                    Text(rangeStartLabel)
                    Spacer()
                    if showBloodTestOverlay {
                        badge("Blood test day", tint: ProtocolTrackerTheme.accentPurple)
                    }
                    if chartSeries.contains(where: { $0.points.contains(where: \.isFutureDose) }) {
                        badge("Future dose", tint: ProtocolTrackerTheme.accentBlue)
                    }
                    Text("Now")
                }
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            }
        }
    }

    private var modelStats: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            statCard("Current Active", value: percentLabel(selectedSummary?.percentageRemaining), detail: "relative to modelled peak", tint: ProtocolTrackerTheme.accentBlue)
            statCard("Peak", value: amountLabel(selectedSummary?.peakAmount), detail: "modelled peak", tint: ProtocolTrackerTheme.accentGreen)
            statCard("Trough", value: amountLabel(selectedSummary?.troughAmount), detail: "modelled trough", tint: ProtocolTrackerTheme.warning)
            statCard("Average", value: amountLabel(selectedSummary?.averageAmount), detail: "modelled average", tint: ProtocolTrackerTheme.accentPurple)
            statCard("Steady state", value: steadyStateLabel, detail: "rough 5 half-lives", tint: ProtocolTrackerTheme.accentPurple)
            statCard("Next decline", value: nextDeclineLabel, detail: "approximate trend", tint: ProtocolTrackerTheme.accentBlue)
            statCard("Clearance", value: clearanceLabel, detail: "estimated from last dose", tint: ProtocolTrackerTheme.textSecondary)
            statCard("Accumulation", value: accumulationLabel, detail: "peak vs single dose", tint: ProtocolTrackerTheme.accentGreen)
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

    private var rangeStartLabel: String {
        switch selectedRange {
        case .sevenDays: "Past week + projection"
        case .thirtyDays: "Past month + projection"
        case .ninetyDays: "Past year + projection"
        }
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

    private func rangeButton(_ title: String, _ range: ActiveLevelGraphRange) -> some View {
        Button {
            selectedRange = range
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(selectedRange == range ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule(style: .continuous).fill(selectedRange == range ? Color.white.opacity(0.10) : Color.white.opacity(0.04)))
                .overlay(Capsule(style: .continuous).stroke(selectedRange == range ? ProtocolTrackerTheme.borderStrong : ProtocolTrackerTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func displayModeButton(_ mode: ActiveLevelDisplayMode) -> some View {
        Button {
            displayMode = mode
        } label: {
            Text(mode.title)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(displayMode == mode ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule(style: .continuous).fill(displayMode == mode ? Color.white.opacity(0.10) : Color.white.opacity(0.04)))
                .overlay(Capsule(style: .continuous).stroke(displayMode == mode ? ProtocolTrackerTheme.borderStrong : ProtocolTrackerTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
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

    private func combinedSeries(from protocols: [AIScendProtocol]) -> [ActiveLevelSeries] {
        let allSeries = protocols.map { overlayPoints(for: $0) }.filter { !$0.isEmpty }
        guard let first = allSeries.first else { return [] }

        let combined = first.indices.map { index -> ActiveLevelGraphPoint in
            let pointsAtIndex = allSeries.compactMap { $0.indices.contains(index) ? $0[index] : nil }
            let load = pointsAtIndex.map(\.relativeLevelPercent).reduce(0, +)
            let averageLoad = pointsAtIndex.isEmpty ? 0 : load / Double(pointsAtIndex.count)
            return ActiveLevelGraphPoint(
                date: first[index].date,
                estimatedAmount: averageLoad,
                relativeLevelPercent: averageLoad,
                isBloodTestDay: pointsAtIndex.contains(where: \.isBloodTestDay),
                isDoseEvent: pointsAtIndex.contains(where: \.isDoseEvent),
                isFutureDose: pointsAtIndex.contains(where: \.isFutureDose),
                isMissedDose: pointsAtIndex.contains(where: \.isMissedDose),
                isPeak: pointsAtIndex.contains(where: \.isPeak),
                isTrough: pointsAtIndex.contains(where: \.isTrough),
                isSteadyState: pointsAtIndex.contains(where: \.isSteadyState)
            )
        }

        return [
            ActiveLevelSeries(
                id: "combined-active-load",
                name: "Combined Active Load",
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

private struct ActiveCompoundLevelChart: View {
    let series: [ActiveLevelSeries]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                VStack(spacing: size.height / 5) {
                    ForEach(0..<4, id: \.self) { _ in
                        Rectangle()
                            .fill(Color.white.opacity(0.05))
                            .frame(height: 1)
                    }
                }

                ForEach(series) { item in
                    let chartPoints = plottedPoints(for: item.points, in: size)
                    Path { path in
                        guard let first = chartPoints.first else { return }
                        path.move(to: first)
                        for point in chartPoints.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(
                        LinearGradient(colors: [item.tint.opacity(0.86), item.tint.opacity(0.45)], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: series.count > 1 ? 2.2 : 3.2, lineCap: .round, lineJoin: .round)
                    )
                    .shadow(color: item.tint.opacity(0.28), radius: 10, x: 0, y: 6)
                }

                ForEach(series) { item in
                    ForEach(Array(plottedPoints(for: item.points, in: size).enumerated()), id: \.offset) { index, point in
                        if item.points.indices.contains(index) {
                            markerLayer(point: point, modelPoint: item.points[index], size: size, tint: item.tint)
                        }
                    }
                }

                if let firstSeries = series.first,
                   let last = plottedPoints(for: firstSeries.points, in: size).last {
                    Circle().fill(ProtocolTrackerTheme.background)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(firstSeries.tint, lineWidth: 3))
                        .position(last)
                }
            }
        }
    }

    @ViewBuilder
    private func markerLayer(point: CGPoint, modelPoint: ActiveLevelGraphPoint, size: CGSize, tint: Color) -> some View {
        if modelPoint.isBloodTestDay {
            verticalMarker(point: point, size: size, tint: ProtocolTrackerTheme.accentPurple, dash: [4, 4])
        }
        if modelPoint.isFutureDose {
            verticalMarker(point: point, size: size, tint: ProtocolTrackerTheme.accentBlue, dash: [2, 5])
        }
        if modelPoint.isMissedDose {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentRed)
                .position(x: point.x, y: size.height - 8)
        }
        if modelPoint.isDoseEvent {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
                .position(x: point.x, y: size.height - 8)
        }
        if modelPoint.isPeak {
            Text("Peak")
                .font(.system(size: 8, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentGreen)
                .position(x: point.x, y: max(point.y - 12, 8))
        }
        if modelPoint.isTrough {
            Text("Trough")
                .font(.system(size: 8, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.warning)
                .position(x: point.x, y: min(point.y + 14, size.height - 8))
        }
        if modelPoint.isSteadyState {
            verticalMarker(point: point, size: size, tint: ProtocolTrackerTheme.accentGreen, dash: [6, 4])
        }
    }

    private func verticalMarker(point: CGPoint, size: CGSize, tint: Color, dash: [CGFloat]) -> some View {
        Path { path in
            path.move(to: CGPoint(x: point.x, y: 6))
            path.addLine(to: CGPoint(x: point.x, y: size.height - 8))
        }
        .stroke(tint.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: dash))
    }

    private func plottedPoints(for points: [ActiveLevelGraphPoint], in size: CGSize) -> [CGPoint] {
        guard !points.isEmpty else { return [] }
        let maxValue = max(series.flatMap { $0.points.map(\.estimatedAmount) }.max() ?? 0, 0.001)
        return points.enumerated().map { index, point in
            let x = points.count == 1 ? size.width / 2 : CGFloat(index) / CGFloat(points.count - 1) * max(size.width - 16, 1) + 8
            let y = size.height - 10 - CGFloat(min(max(point.estimatedAmount / maxValue, 0), 1)) * max(size.height - 20, 1)
            return CGPoint(x: x, y: y)
        }
    }
}

private enum ActiveLevelDisplayMode: String, CaseIterable, Identifiable {
    case individual
    case combined
    case overlay

    var id: String { rawValue }
    var title: String {
        switch self {
        case .individual: "Individual"
        case .combined: "Combined"
        case .overlay: "Overlay"
        }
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
