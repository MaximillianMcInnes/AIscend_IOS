//
//  CompoundTrackingDashboardView.swift
//  AIscend
//

import SwiftUI

struct CompoundTrackingDashboardView: View {
    let snapshot: CompoundTrackingDashboardSnapshot

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    headerSection
                    if let readiness = snapshot.readiness {
                        readinessSection(readiness)
                    }
                    activeProtocolsSection
                    if let nextDose = snapshot.nextDose {
                        nextDoseSection(nextDose)
                    }
                    if let metric = snapshot.bodyMetric {
                        bodyMetricSection(metric)
                    }
                    weeklyComplianceSection
                    if let insight = snapshot.aiInsight {
                        aiInsightSection(insight)
                    }
                    if !snapshot.alerts.isEmpty {
                        alertsSection
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, 100)
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.greetingLine)
                .font(.title2.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(snapshot.contextLine)
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
    }

    private func readinessSection(_ readiness: CompoundReadinessScore) -> some View {
        compoundCard(title: "Readiness") {
            HStack(alignment: .firstTextBaseline) {
                Text("\(readiness.score)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                Text("/ 100")
                    .font(.title3)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Spacer()
                Text(readiness.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
        }
    }

    private var activeProtocolsSection: some View {
        compoundCard(title: "Active Protocols") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(snapshot.activeProtocols, id: \.protocolID) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(.headline)
                        Text(item.doseLine)
                            .font(.subheadline)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        HStack {
                            Text(item.progressLine)
                            Spacer()
                            Text("\(item.compliancePercent)%")
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        }
                        .font(.caption.weight(.medium))
                    }
                    if item.protocolID != snapshot.activeProtocols.last?.protocolID {
                        Divider().opacity(0.35)
                    }
                }
            }
        }
    }

    private func nextDoseSection(_ action: CompoundNextDoseAction) -> some View {
        compoundCard(title: "Next Action") {
            VStack(alignment: .leading, spacing: 6) {
                Text(action.protocolName)
                    .font(.headline)
                Text(action.scheduledAt, format: .dateTime.weekday(.wide).hour().minute())
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Text("\(action.doseLine) \(action.route.rawValue)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
        }
    }

    private func bodyMetricSection(_ metric: CompoundBodyMetricSnapshot) -> some View {
        compoundCard(title: metric.kind.title) {
            VStack(alignment: .leading, spacing: 4) {
                Text(metric.value)
                    .font(.title.weight(.semibold))
                Text(metric.deltaLine)
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
        }
    }

    private var weeklyComplianceSection: some View {
        compoundCard(title: "This Week") {
            HStack(spacing: 12) {
                ForEach(snapshot.weeklyCompliance) { day in
                    VStack(spacing: 6) {
                        Text(day.weekdaySymbol)
                            .font(.caption2.weight(.bold))
                        complianceGlyph(for: day.status)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func aiInsightSection(_ insight: CompoundAIInsight) -> some View {
        compoundCard(title: "AI Insight") {
            VStack(alignment: .leading, spacing: 8) {
                Text(insight.headline)
                    .font(.subheadline.weight(.semibold))
                ForEach(insight.bullets, id: \.self) { bullet in
                    Label(bullet, systemImage: "circle.fill")
                        .font(.caption)
                        .labelStyle(.titleAndIcon)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
        }
    }

    private var alertsSection: some View {
        compoundCard(title: "Alerts") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(snapshot.alerts) { alert in
                    Text("• \(alert.message)")
                        .font(.subheadline)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private func compoundCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
            content()
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.08))
        )
    }

    @ViewBuilder
    private func complianceGlyph(for status: CompoundComplianceDayStatus) -> some View {
        switch status {
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .partial:
            Image(systemName: "circle.lefthalf.filled")
                .foregroundStyle(.yellow)
        case .missed:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red.opacity(0.8))
        case .pending:
            Image(systemName: "circle")
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        case .future:
            Text("—")
                .font(.caption)
                .foregroundStyle(AIscendTheme.Colors.textSecondary.opacity(0.5))
        }
    }
}

#Preview {
    CompoundTrackingRootView()
}
