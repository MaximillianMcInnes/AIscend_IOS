//
//  EmptyStateView.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerEmptyStateView: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)

                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                Text(detail)
                    .font(.system(size: 14, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
