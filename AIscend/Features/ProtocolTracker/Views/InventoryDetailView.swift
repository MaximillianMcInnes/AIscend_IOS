//
//  InventoryDetailView.swift
//  AIscend
//

import SwiftUI

struct InventoryDetailView: View {
    @ObservedObject var service: ProtocolTrackerService
    let item: InventoryItem

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text(item.name)
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                ProtocolTrackerInventoryCard(item: item)

                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        detailRow("Total", "\(item.totalAmount.formatted(.number.precision(.fractionLength(0...1)))) \(item.unit)")
                        detailRow("Remaining", "\(item.remainingAmount.formatted(.number.precision(.fractionLength(0...1)))) \(item.unit)")
                        detailRow("Dose size", "\(item.doseSize.formatted(.number.precision(.fractionLength(0...2)))) \(item.unit)")
                        detailRow("Remaining doses", "\(item.remainingDoses)")
                        detailRow(item.formKind == .liquid ? "Bottle count" : "Vial count", "\(item.vialCount)")
                        detailRow("Source", item.source)
                        if item.formKind == .powder {
                            detailRow("Reconstitution volume", item.reconstitutionVolumeML.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) mL" } ?? "Not set")
                            if !item.diluent.isEmpty {
                                detailRow("Diluent", item.diluent)
                            }
                            if let concentration = item.concentrationMGPerML {
                                detailRow("Concentration", "\(concentration.formatted(.number.precision(.fractionLength(0...2)))) mg/mL")
                            }
                        }
                        detailRow("Expiry", item.expiryDate?.formatted(.dateTime.month(.abbreviated).day().year()) ?? "Not set")
                        detailRow("Reorder reminder", item.reorderReminderDate?.formatted(.dateTime.month(.abbreviated).day().year()) ?? "Not set")
                        detailRow("Projected run-out", projectedRunOutLabel)
                        detailRow("Usage velocity", usageVelocityLabel)
                        detailRow("Reorder recommendation", reorderLabel)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var projectedRunOutLabel: String {
        service.inventoryRunOutDate(for: item)?.formatted(.dateTime.month(.abbreviated).day().year())
            ?? "Requires linked protocol or dose history"
    }

    private var reorderLabel: String {
        service.inventoryReorderDate(for: item)?.formatted(.dateTime.month(.abbreviated).day().year())
            ?? "Available after run-out can be projected"
    }

    private var usageVelocityLabel: String {
        service.inventoryUsageVelocity(for: item).map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) doses/week" }
            ?? "Insufficient dose history"
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}
