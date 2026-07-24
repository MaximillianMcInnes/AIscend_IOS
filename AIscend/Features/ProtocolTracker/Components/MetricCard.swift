//
//  MetricCard.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerMetricCard: View {
    let title: String
    let value: String
    let detail: String
    var accent: Color = ProtocolTrackerTheme.accentBlue

    var body: some View {
        ProtocolTrackerGlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    ProtocolTrackerStatusDot(color: accent, size: 8)
                    Text(title.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    Spacer()
                }

                Text(value)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    .lineLimit(2)
            }
        }
    }
}
