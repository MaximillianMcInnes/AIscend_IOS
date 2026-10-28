//
//  ProtocolCard.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerProtocolCard: View {
    let protocolItem: AIScendProtocol
    let activeAmount: Double?
    var lastLogged: Date? = nil
    var showsExpandedDetails = false

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    ProtocolTrackerStatusDot(color: ProtocolTrackerTheme.statusColor(for: protocolItem.status))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(protocolItem.name)
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                        Text("\(protocolItem.category.title) - \(protocolItem.frequencyLabel)")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }

                    Spacer(minLength: 8)

                    Text(signalStatus)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(signalColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule(style: .continuous).fill(signalColor.opacity(0.12)))
                }

                if showsExpandedDetails {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        protocolStat("Dose", protocolItem.doseLabel)
                        protocolStat("Start date", protocolItem.startDate.formatted(.dateTime.month(.abbreviated).day()))
                        protocolStat("Current day", "Day \(protocolItem.currentDay)")
                        protocolStat("Last logged", lastLogged?.formatted(.dateTime.month(.abbreviated).day()) ?? "Not logged")
                        protocolStat("Frequency", protocolItem.frequencyLabel)
                        protocolStat("Active est.", activeAmountLabel)
                    }
                } else {
                    HStack(spacing: 12) {
                        protocolStat("Dose", protocolItem.doseLabel)
                        protocolStat("Current day", "Day \(protocolItem.currentDay)")
                        protocolStat("Active est.", activeAmountLabel)
                    }
                }

                if showsExpandedDetails {
                    Text("Log")
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.88)))
                }
            }
        }
    }

    private var signalStatus: String {
        if protocolItem.halfLifeHours == nil {
            return "pk unavailable"
        }
        if activeAmount == nil {
            return "log data"
        }
        return protocolItem.status.title.lowercased()
    }

    private var signalColor: Color {
        switch signalStatus {
        case "steady":
            ProtocolTrackerTheme.accentGreen
        case "rising":
            ProtocolTrackerTheme.accentBlue
        case "low stock":
            ProtocolTrackerTheme.warning
        case "overdue":
            ProtocolTrackerTheme.accentRed
        case "pk unavailable", "log data":
            ProtocolTrackerTheme.warning
        default:
            ProtocolTrackerTheme.statusColor(for: protocolItem.status)
        }
    }

    private var activeAmountLabel: String {
        guard let activeAmount, let _ = protocolItem.halfLifeHours else {
            return "Not tracked"
        }

        return "\(activeAmount.formatted(.number.precision(.fractionLength(0...2)))) \(protocolItem.doseUnit)"
    }

    private func protocolStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(ProtocolTrackerTheme.textMuted)

            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ProtocolTrackerEntryCard: View {
    var body: some View {
        ProtocolTrackerGlassCard {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(ProtocolTrackerTheme.accentBlue.opacity(0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(ProtocolTrackerTheme.accentBlue.opacity(0.32), lineWidth: 1)
                        )

                    Image(systemName: "waveform.path.ecg.rectangle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("AIscend Peptide Tracking")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)

                        Text("Premium")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.12)))
                    }

                    Text("Track peptides, doses, inventory, active levels, and progress in one control centre.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: ProtocolTrackerTheme.radiusMedium, style: .continuous)
                .stroke(ProtocolTrackerTheme.accentBlue.opacity(0.34), lineWidth: 1)
        )
        .shadow(color: ProtocolTrackerTheme.accentBlue.opacity(0.24), radius: 22, x: 0, y: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Open AIscend Peptide Tracking")
    }
}
