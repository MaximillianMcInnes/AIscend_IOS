//
//  LockedFeatureCard.swift
//  AIscend
//

import SwiftUI

struct ProtocolLockedFeatureCard: View {
    let feature: ProtocolPremiumFeature
    let detail: String

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(ProtocolTrackerTheme.accentBlue.opacity(0.16))
                            .frame(width: 40, height: 40)
                        Image(systemName: "lock.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(feature.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(detail)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Button {
                } label: {
                    Text("Upgrade to unlock")
                        .font(.system(size: 14, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.82)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
