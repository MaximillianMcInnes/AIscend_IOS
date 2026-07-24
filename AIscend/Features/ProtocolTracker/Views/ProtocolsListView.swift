//
//  ProtocolsListView.swift
//  AIscend
//

import SwiftUI

struct ProtocolsListView: View {
    @ObservedObject var service: ProtocolTrackerService
    @State private var showingAddProtocol = false
    @State private var loggingProtocol: AIScendProtocol?

    private var displayProtocols: [AIScendProtocol] {
        service.protocols
            .filter { $0.status != .archived }
            .sorted { lhs, rhs in
                if lhs.status == rhs.status {
                    return lhs.createdAt > rhs.createdAt
                }
                return lhs.status == .active
            }
    }

    private var activeProtocols: [AIScendProtocol] {
        displayProtocols.filter { $0.status == .active }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                toolGrid
                statsGrid

                VStack(spacing: 12) {
                    ForEach(displayProtocols) { protocolItem in
                        NavigationLink {
                            ProtocolDetailView(service: service, protocolItem: protocolItem)
                        } label: {
                            activeStackCard(protocolItem)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .sheet(isPresented: $showingAddProtocol) {
            AddProtocolView(service: service)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $loggingProtocol) { protocolItem in
            LogDoseView(service: service, protocolItem: protocolItem)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your Protocols")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)

                Text("Protocol tracking")
                    .font(.system(size: 29, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            }

            Spacer()

            Button {
                showingAddProtocol = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 8)
    }

    private var toolGrid: some View {
        ProtocolTrackerGlassCard(padding: 12) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                NavigationLink {
                    PeptideLibraryView(service: service)
                } label: {
                    toolCell(title: "Library", detail: "Reference data", symbol: "books.vertical.fill")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    PeptideCalculatorView()
                } label: {
                    toolCell(title: "Calculator", detail: "Dose and sequence", symbol: "function")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    InventoryView(service: service)
                } label: {
                    toolCell(title: "Inventory", detail: "Track your supplies", symbol: "cube.box.fill")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    BloodworkDocumentsView(service: service)
                } label: {
                    toolCell(title: "Blood Work", detail: "Labs and trends", symbol: "drop.fill")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var statsGrid: some View {
        HStack(spacing: 12) {
            statCard(title: "Active", value: "\(activeProtocols.count)")
            statCard(title: "Total Logs", value: "\(service.doseLogs.filter { $0.type == "dose" }.count)")
        }
    }

    private func activeStackCard(_ protocolItem: AIScendProtocol) -> some View {
        let color = tint(for: protocolItem)

        return ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 10) {
                    ProtocolTrackerStatusDot(color: color, size: 7)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(protocolItem.name)
                            .font(.system(size: 17, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(protocolItem.doseLabel)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }

                    Spacer()

                    Text(protocolItem.status.title)
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.statusColor(for: protocolItem.status))

                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                }

                Divider().overlay(ProtocolTrackerTheme.border)

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Frequency")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textMuted)
                        Text(frequencyLine(for: protocolItem))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }

                    Spacer()

                    Text("Day \(protocolItem.currentDay)")
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)

                    Button {
                        loggingProtocol = protocolItem
                    } label: {
                        Text("Log")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(color)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func toolCell(title: String, detail: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 88)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }

    private func statCard(title: String, value: String) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                Text(value)
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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

    private func frequencyLine(for protocolItem: AIScendProtocol) -> String {
        protocolItem.frequencyLabel
    }
}
