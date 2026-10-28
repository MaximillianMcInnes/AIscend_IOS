//
//  GrowthLifecycleViews.swift
//  AIscend
//

import SwiftUI

struct InterventionTrackingListView: View {
    private enum Filter: String, CaseIterable, Identifiable {
        case active = "Active"
        case awaiting = "Awaiting recheck"
        case completed = "Completed"
        case results = "Results"

        var id: String { rawValue }
    }

    let userID: String

    @State private var filter: Filter = .active
    @State private var interventions: [InterventionTracking] = []
    @State private var isLoading = true

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Analysis to action",
                title: "Interventions",
                subtitle: "Every recommendation stays linked to its baseline, adherence, and next measurement."
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Filter.allCases) { value in
                        Button(value.rawValue) { filter = value }
                            .buttonStyle(.borderedProminent)
                            .tint(filter == value ? AIscendTheme.Colors.accentPrimary : Color.white.opacity(0.08))
                            .accessibilityValue(filter == value ? "Selected" : "Not selected")
                    }
                }
            }

            if isLoading {
                AIscendSkeletonCard(cornerRadius: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        AIscendSkeletonLine(width: 180, height: 18)
                        AIscendSkeletonLine(height: 12)
                        AIscendSkeletonLine(width: 220, height: 12)
                    }
                    .frame(height: 112, alignment: .top)
                }
            } else if filtered.isEmpty {
                AIscendLabStatusCard(
                    title: emptyTitle,
                    detail: "Skin Labs recommendations you add to your plan will appear here.",
                    symbol: "checklist",
                    accent: .sky
                )
            } else {
                LazyVStack(spacing: AIscendTheme.Spacing.medium) {
                    ForEach(filtered) { intervention in
                        interventionCard(intervention)
                    }
                }
            }
        }
        .task(id: userID) { await load() }
    }

    private var filtered: [InterventionTracking] {
        interventions.filter { value in
            switch filter {
            case .active: value.status == .active || value.status == .planned
            case .awaiting: value.status == .awaitingRecheck
            case .completed: value.status == .completed || value.status == .stopped
            case .results: value.outcome != nil
            }
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .active: "No active interventions"
        case .awaiting: "No rechecks waiting"
        case .completed: "No completed interventions"
        case .results: "No measured results yet"
        }
    }

    private func interventionCard(_ value: InterventionTracking) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(value.title)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(statusTitle(value.status).uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                Spacer()
                if let adherence = value.adherenceRate {
                    Text(adherence.formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .accessibilityLabel("Adherence \(adherence.formatted(.percent))")
                }
            }

            if let baseline = value.baselineMetrics.first {
                metricRow(label: "Baseline \(baseline.name)", value: metricValue(baseline.value, unit: baseline.unit))
            }
            if let latest = value.latestMetrics.first {
                metricRow(label: "Latest", value: metricValue(latest.value, unit: latest.unit))
            }
            if let outcome = value.outcome {
                Text(outcome.observationalSummary)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                metricRow(
                    label: "Next measurement",
                    value: value.intendedReassessmentAt.formatted(date: .abbreviated, time: .omitted)
                )
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.elevated)
    }

    private func metricRow(label: String, value: String) -> some View {
        HStack {
            Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
        }
    }

    private func statusTitle(_ status: InterventionStatus) -> String {
        switch status {
        case .planned: "Planned"
        case .active: "Active"
        case .awaitingRecheck: "Awaiting recheck"
        case .completed: "Completed"
        case .stopped: "Stopped"
        }
    }

    private func metricValue(_ value: Double, unit: String) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) \(unit.replacingOccurrences(of: "_", with: " "))"
    }

    @MainActor
    private func load() async {
        interventions = (try? await AnalysisActionLocalStore.shared.interventions(userID: userID)) ?? []
        isLoading = false
    }
}

struct GrowthProgressTimelineView: View {
    let userID: String
    let onNextMove: () -> Void

    @State private var period: GrowthTimelinePeriod = .thirtyDays
    @State private var allEvents: [GrowthProgressEvent] = []
    @State private var cursor: GrowthTimelineCursor?
    @State private var hasMore = false
    @State private var isLoading = true
    @State private var errorMessage: String?

    private let repository = GrowthTimelineFirestoreRepository()

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Long-term evidence",
                title: "Growth Timeline",
                subtitle: "Measured changes, completed interventions, and milestones in one private history."
            )

            periodPicker

            if isLoading && allEvents.isEmpty {
                AIscendSkeletonCard(cornerRadius: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        AIscendSkeletonLine(width: 130, height: 12)
                        AIscendSkeletonLine(width: 230, height: 20)
                        AIscendSkeletonLine(height: 12)
                    }
                    .frame(height: 120, alignment: .top)
                }
            } else if let errorMessage, allEvents.isEmpty {
                AIscendLabStatusCard(
                    title: "Timeline unavailable",
                    detail: errorMessage,
                    symbol: "exclamationmark.triangle.fill",
                    accent: .sky
                )
            } else if visibleEvents.isEmpty {
                AIscendLabStatusCard(
                    title: "No evidence in this period",
                    detail: "Complete an analysis or a meaningful action to begin this view.",
                    symbol: "point.3.connected.trianglepath.dotted",
                    accent: .sky
                )
            } else {
                sinceJoiningSummary
                LazyVStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(visibleEvents) { event in eventCard(event) }
                }
                if hasMore {
                    Button("Load more history") { Task { await loadMore() } }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        .disabled(isLoading)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("KEEP THIS MOVING")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Button(action: {
                    AnalyticsManager.logRaw("timeline_to_next_action", parameters: ["period": period.rawValue])
                    onNextMove()
                }) {
                    AIscendButtonLabel(title: "Today's Next Move", leadingSymbol: "arrow.up.right.circle.fill", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
        .task(id: userID) { await reload() }
        .onChange(of: period) { _, value in
            AnalyticsManager.logRaw("growth_timeline_viewed", parameters: ["period": value.rawValue])
        }
    }

    private var visibleEvents: [GrowthProgressEvent] {
        GrowthTimelineService().page(
            from: allEvents,
            period: period,
            limit: max(allEvents.count, 1)
        ).events
    }

    private var periodPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GrowthTimelinePeriod.allCases) { value in
                    Button(periodTitle(value)) { period = value }
                        .buttonStyle(.borderedProminent)
                        .tint(period == value ? AIscendTheme.Colors.accentPrimary : Color.white.opacity(0.08))
                        .accessibilityValue(period == value ? "Selected" : "Not selected")
                }
            }
        }
    }

    private var sinceJoiningSummary: some View {
        let scans = allEvents.filter { $0.type.rawValue.localizedCaseInsensitiveContains("scan") }.count
        let improvements = allEvents.filter { $0.previousValue != nil && $0.currentValue != nil && $0.previousValue != $0.currentValue }.count
        return HStack(spacing: 0) {
            summaryValue("\(allEvents.count)", "events")
            summaryValue("\(scans)", "scans")
            summaryValue("\(improvements)", "measured changes")
        }
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
        .accessibilityElement(children: .combine)
    }

    private func summaryValue(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 21, weight: .bold, design: .rounded)).monospacedDigit()
            Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func eventCard(_ event: GrowthProgressEvent) -> some View {
        Button {
            AnalyticsManager.logRaw("progress_metric_viewed", parameters: ["event_type": event.type.rawValue])
        } label: {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: event.mediaStoragePaths.isEmpty ? "chart.line.uptrend.xyaxis" : "photo.fill")
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 30, height: 30)
                    .background(AIscendTheme.Colors.accentPrimary.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(event.summary)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                    Text(event.occurredAt.formatted(date: .abbreviated, time: .omitted))
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                Spacer(minLength: 8)
                if let previous = event.previousValue, let current = event.currentValue {
                    Text("\(previous.formatted(.number.precision(.fractionLength(1)))) → \(current.formatted(.number.precision(.fractionLength(1))))")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel(.muted)
        }
        .buttonStyle(.plain)
    }

    private func periodTitle(_ value: GrowthTimelinePeriod) -> String {
        switch value {
        case .dayOne: "Day 1"
        case .thirtyDays: "30 Days"
        case .ninetyDays: "90 Days"
        case .sixMonths: "6 Months"
        case .oneYear: "1 Year"
        case .allTime: "All Time"
        }
    }

    @MainActor
    private func reload() async {
        allEvents = []
        cursor = nil
        hasMore = false
        errorMessage = nil
        AnalyticsManager.logRaw("growth_timeline_viewed", parameters: ["period": period.rawValue])
        await loadMore()
    }

    @MainActor
    private func loadMore() async {
        guard !isLoading || allEvents.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await repository.loadPage(userID: userID, cursor: cursor, limit: 40)
            let existingIDs = Set(allEvents.map(\.id))
            allEvents.append(contentsOf: page.events.filter { !existingIDs.contains($0.id) })
            cursor = page.nextCursor
            hasMore = page.hasMore
            errorMessage = nil
        } catch {
            errorMessage = "Your saved progress could not be loaded right now."
        }
    }
}
