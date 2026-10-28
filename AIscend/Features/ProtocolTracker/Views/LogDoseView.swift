//
//  LogDoseView.swift
//  AIscend
//

import SwiftUI

struct LogDoseView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService
    let protocolItem: AIScendProtocol

    @State private var status: DoseLogStatus = .completed
    @State private var amountText: String
    @State private var unit: String
    @State private var route: String
    @State private var inventoryItemId = ""
    @State private var takenAt = Date.now
    @State private var injectionSite = ""
    @State private var notes = ""
    @State private var sideEffects = ""

    init(service: ProtocolTrackerService, protocolItem: AIScendProtocol) {
        self.service = service
        self.protocolItem = protocolItem
        _amountText = State(initialValue: protocolItem.doseAmount.formatted(.number.precision(.fractionLength(0...2))))
        _unit = State(initialValue: protocolItem.doseUnit)
        _route = State(initialValue: protocolItem.route == "unspecified" ? "" : protocolItem.route)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(protocolItem.name) {
                    Picker("Status", selection: $status) {
                        ForEach(DoseLogStatus.allCases) { status in
                            Text(status.title).tag(status)
                        }
                    }
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                    TextField("Unit", text: $unit)
                    TextField("Route", text: $route)
                    DatePicker("Taken at", selection: $takenAt)
                    TextField("Injection site (optional)", text: $injectionSite)
                }

                if !matchingInventoryItems.isEmpty {
                    Section("Inventory") {
                        Picker("Link stock", selection: $inventoryItemId) {
                            Text("No inventory item").tag("")
                            ForEach(matchingInventoryItems) { item in
                                Text("\(item.name) - \(item.remainingDoses) doses left").tag(item.id)
                            }
                        }
                    }
                }

                Section("Notes") {
                    TextField("Notes", text: $notes, axis: .vertical)
                    TextField("Side effects, comma separated", text: $sideEffects)
                }

                Section {
                    Text("This log is for neutral tracking only. AIscend does not recommend, prescribe, or validate compound use.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .navigationTitle("Log dose")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                        dismiss()
                    }
                }
            }
        }
    }

    private var matchingInventoryItems: [InventoryItem] {
        service.inventoryItems.filter { item in
            if let linkedProtocolId = item.linkedProtocolId, linkedProtocolId == protocolItem.id {
                return true
            }
            if let itemPeptideId = item.peptideId, let peptideId = protocolItem.peptideId, itemPeptideId == peptideId {
                return true
            }
            return item.name.localizedCaseInsensitiveContains(protocolItem.name)
                || protocolItem.name.localizedCaseInsensitiveContains(item.name)
        }
    }

    private func save() {
        let amount = Double(amountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? protocolItem.doseAmount
        let cleanUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRoute = route.trimmingCharacters(in: .whitespacesAndNewlines)

        service.logDose(
            DoseLog(
                id: UUID().uuidString,
                userId: service.userId,
                protocolId: protocolItem.id,
                peptideId: protocolItem.peptideId,
                type: "dose",
                doseAmount: amount,
                doseUnit: cleanUnit.isEmpty ? protocolItem.doseUnit : cleanUnit,
                route: cleanRoute.isEmpty ? protocolItem.route : cleanRoute,
                takenAt: status == .completed ? takenAt : nil,
                scheduledFor: takenAt,
                status: status,
                inventoryItemId: inventoryItemId.isEmpty ? nil : inventoryItemId,
                injectionSite: injectionSite.isEmpty ? nil : injectionSite,
                notes: notes,
                sideEffects: sideEffects
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty },
                createdAt: .now
            )
        )
    }
}
