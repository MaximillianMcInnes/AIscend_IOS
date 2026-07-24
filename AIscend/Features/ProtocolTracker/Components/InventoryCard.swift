//
//  InventoryCard.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerInventoryCard: View {
    let item: InventoryItem

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                vialVisual

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name)
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        ProtocolTrackerStatusDot(color: itemTint, size: 6)
                        Text(item.category.title)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 10) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)

                    Text(item.source)
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                        .lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    metricText("\(item.remainingAmount.formatted(.number.precision(.fractionLength(0...1)))) \(item.unit)", isWarning: false)
                    dividerDot
                    metricText("\(item.remainingDoses) doses", isWarning: item.isLowStock)
                    dividerDot
                    metricText(containerLabel, isWarning: false)
                    Spacer(minLength: 8)
                    Text("\((item.remainingRatio * 100).formatted(.number.precision(.fractionLength(0))))%")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(item.isLowStock ? ProtocolTrackerTheme.accentRed : ProtocolTrackerTheme.textPrimary)
                        .monospacedDigit()
                }

                ProtocolTrackerProgressBar(value: item.remainingRatio, tint: item.isLowStock ? ProtocolTrackerTheme.accentRed : itemTint)

                if item.isLowStock {
                    Label("Low stock", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentRed)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.accentRed.opacity(0.16)))
                        .padding(.top, 2)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ProtocolTrackerTheme.card.opacity(0.94))
                .overlay(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.055),
                            itemTint.opacity(0.04),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1)
        )
    }

    private var vialVisual: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(width: 31, height: 46)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )

            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(itemTint.opacity(0.84))
                .frame(width: 25, height: max(5, 38 * item.remainingRatio))
                .padding(.bottom, 3)

            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.white.opacity(0.14))
                .frame(width: 19, height: 5)
                .offset(y: -47)
        }
        .frame(width: 42, height: 54)
    }

    private var itemTint: Color {
        switch item.category {
        case .glp1:
            ProtocolTrackerTheme.accentGreen
        case .supplement:
            Color(hex: "5EEAD4")
        case .recovery:
            ProtocolTrackerTheme.warning
        case .hormone:
            ProtocolTrackerTheme.accentPurple
        default:
            Color(hex: "7467FF")
        }
    }

    private var containerLabel: String {
        let count = max(item.vialCount, 1)
        let noun = item.formKind == .liquid ? "bottle" : "vial"
        return "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    private var dividerDot: some View {
        Text("-")
            .font(.system(size: 11, weight: .black))
            .foregroundStyle(ProtocolTrackerTheme.textMuted)
    }

    private func metricText(_ text: String, isWarning: Bool) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .black, design: .rounded))
            .foregroundStyle(isWarning ? ProtocolTrackerTheme.accentRed : ProtocolTrackerTheme.textSecondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.82)
    }
}
