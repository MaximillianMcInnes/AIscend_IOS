//
//  MetricsInsightsView.swift
//  AIscend
//

import SwiftUI

struct MetricsInsightsView: View {
    @ObservedObject var service: ProtocolTrackerService
    @State private var selectedType: MetricType = .weight

    private var displayedMetrics: [Metric] {
        let typed = service.metrics.filter { $0.type == selectedType }
        return typed.isEmpty ? service.metrics : typed
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header

                ProtocolTrackerPillFilter(
                    options: MetricType.allCases,
                    selection: $selectedType,
                    title: \.title
                )

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(service.metricsForCurrentHistoryWindow().prefix(4)) { metric in
                        ProtocolTrackerMetricCard(
                            title: metric.type.title,
                            value: metric.valueLabel,
                            detail: metric.loggedAt.formatted(.dateTime.month(.abbreviated).day()),
                            accent: metric.type == .sleep ? ProtocolTrackerTheme.accentGreen : ProtocolTrackerTheme.accentBlue
                        )
                    }
                    ProtocolTrackerMetricCard(title: "Skin score", value: "74/100", detail: "Face progress", accent: ProtocolTrackerTheme.accentGreen)
                    ProtocolTrackerMetricCard(title: "Gym performance", value: "+6%", detail: "Body progress", accent: ProtocolTrackerTheme.warning)
                }

                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("AI insight cards")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                        insightCard("Weight dropped 0.8 kg this week while hunger stayed low.")
                        insightCard("Energy dips appear 24h after dose day.")
                        insightCard("Skin inflammation improved after hydration increased.")
                    }
                }

                if !service.featureGate.canUse(.aiInsights) {
                    ProtocolLockedFeatureCard(
                        feature: .aiInsights,
                        detail: service.featureGate.lockedDetail(for: .aiInsights)
                    )
                }

                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Insight timeline")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                        ForEach(displayedMetrics) { metric in
                            HStack(spacing: 12) {
                                ProtocolTrackerStatusDot(color: ProtocolTrackerTheme.accentBlue)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(metric.type.title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                    Text("\(metric.valueLabel) - \(metric.notes)")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                                }
                                Spacer()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Visualise your results.")
                .font(.system(size: 38, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Text("Weight, waist, hunger, mood, energy, sleep, skin, water, electrolytes, gym performance, and face/body progress.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
        }
    }

    private func insightCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ProtocolTrackerStatusDot(color: ProtocolTrackerTheme.accentBlue)
            Text(text)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }
}
