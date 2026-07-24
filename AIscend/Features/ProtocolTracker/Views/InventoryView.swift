//
//  InventoryView.swift
//  AIscend
//

import SwiftUI

struct InventoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService
    @State private var showingAddPeptide = false

    private var displayItems: [InventoryItem] {
        service.inventoryItems
    }

    private var lowStockItems: [InventoryItem] {
        displayItems.filter(\.isLowStock)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                topBar
                header

                if displayItems.isEmpty {
                    ProtocolTrackerEmptyStateCard(
                        title: "No inventory yet",
                        message: "Add powder or liquid peptide stock to track remaining amount, doses, and reconstitution.",
                        symbol: "cube.box.fill",
                        actionTitle: "Add peptide"
                    ) {
                        showingAddPeptide = true
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(displayItems) { item in
                            NavigationLink {
                                InventoryDetailView(service: service, item: item)
                            } label: {
                                ProtocolTrackerInventoryCard(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingAddPeptide) {
            AddPeptideInventoryView(service: service)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showingAddPeptide = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add peptide")
        }
        .padding(.bottom, 24)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("The Cabinet")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)

            Text("Inventory")
                .font(.system(size: 29, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)

            Text("\(displayItems.count) supplies - \(lowStockItems.count) running low")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
        }
        .padding(.bottom, 10)
    }
}

private struct AddPeptideInventoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService

    @State private var name = ""
    @State private var category: InventoryCategory = .peptide
    @State private var formKind: InventoryFormKind = .powder
    @State private var unit = "mg"
    @State private var totalAmount = 0.0
    @State private var remainingAmount = 0.0
    @State private var doseSize = 0.0
    @State private var vialCount = 1
    @State private var source = ""
    @State private var lowStockThreshold = 5
    @State private var reconstitutionVolumeML = 0.0
    @State private var diluent = ""
    @State private var hasExpiryDate = false
    @State private var expiryDate = Date.now

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    sectionCard("Peptide") {
                        labeledTextField("Name", text: $name)
                        labeledTextField("Source", text: $source)
                        categoryPicker
                    }

                    sectionCard("Form") {
                        Picker("Form", selection: $formKind) {
                            ForEach(InventoryFormKind.allCases) { form in
                                Text(form.title).tag(form)
                            }
                        }
                        .pickerStyle(.segmented)

                        unitPicker
                    }

                    sectionCard(formKind == .powder ? "Powder" : "Liquid") {
                        numberStepper("Total", value: $totalAmount, range: 0...100_000, step: amountStep, unit: unit)
                        numberStepper("Remaining", value: $remainingAmount, range: 0...100_000, step: amountStep, unit: unit)
                        numberStepper("Dose size", value: $doseSize, range: 0...100_000, step: amountStep, unit: unit)
                        intStepper("Containers", value: $vialCount, range: 1...200)
                        intStepper("Low stock", value: $lowStockThreshold, range: 0...500)
                    }

                    if formKind == .powder {
                        sectionCard("Reconstitution") {
                            numberStepper("Volume", value: $reconstitutionVolumeML, range: 0...100, step: 0.1, unit: "mL")
                            labeledTextField("Diluent", text: $diluent)

                            if let concentrationLabel {
                                detailLine("Concentration", concentrationLabel)
                            }
                        }
                    }

                    sectionCard("Expiry") {
                        Toggle("Set expiry date", isOn: $hasExpiryDate)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                        if hasExpiryDate {
                            DatePicker("Expiry", selection: $expiryDate, displayedComponents: .date)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 30)
            }
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .navigationTitle("Add Peptide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        addItem()
                    }
                    .disabled(!canAdd)
                }
            }
        }
        .onChange(of: formKind) { _, newValue in
            unit = newValue == .liquid ? "mL" : "mg"
        }
        .onChange(of: totalAmount) { _, newValue in
            if remainingAmount > newValue {
                remainingAmount = newValue
            }
        }
    }

    private var unitOptions: [String] {
        switch formKind {
        case .powder:
            ["mg", "mcg"]
        case .liquid:
            ["mL"]
        }
    }

    private var amountStep: Double {
        unit == "mcg" ? 25 : 0.5
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedSource: String {
        source.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDiluent: String {
        diluent.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canAdd: Bool {
        !trimmedName.isEmpty
            && !trimmedSource.isEmpty
            && totalAmount > 0
            && remainingAmount > 0
            && doseSize > 0
            && (formKind == .liquid || (reconstitutionVolumeML > 0 && !trimmedDiluent.isEmpty))
    }

    private var concentrationLabel: String? {
        guard unit == "mg", reconstitutionVolumeML > 0 else {
            return nil
        }
        let concentration = totalAmount / reconstitutionVolumeML
        return "\(concentration.formatted(.number.precision(.fractionLength(0...2)))) mg/mL"
    }

    private var categoryPicker: some View {
        Picker("Category", selection: $category) {
            ForEach(InventoryCategory.allCases) { category in
                Text(category.title).tag(category)
            }
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
    }

    private var unitPicker: some View {
        Picker("Unit", selection: $unit) {
            ForEach(unitOptions, id: \.self) { unit in
                Text(unit).tag(unit)
            }
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
    }

    private func sectionCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(title)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)

                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func labeledTextField(_ title: String, text: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            TextField("", text: text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.words)
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                )
        }
        .padding(.vertical, 2)
    }

    private func numberStepper(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        Stepper(value: value, in: range, step: step) {
            detailLine(title, "\(value.wrappedValue.formatted(.number.precision(.fractionLength(0...2)))) \(unit)")
        }
    }

    private func intStepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Stepper(value: value, in: range) {
            detailLine(title, "\(value.wrappedValue)")
        }
    }

    private func detailLine(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 14, weight: .black, design: .rounded))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .monospacedDigit()
        }
    }

    private func addItem() {
        guard canAdd else { return }
        let remaining = min(remainingAmount, totalAmount)
        let item = InventoryItem(
            id: UUID().uuidString,
            userId: service.userId,
            name: trimmedName,
            category: category,
            form: formKind.rawValue,
            totalAmount: totalAmount,
            remainingAmount: remaining,
            unit: unit,
            doseSize: doseSize,
            remainingDoses: max(Int(floor(remaining / doseSize)), 0),
            vialCount: vialCount,
            source: trimmedSource,
            reconstitutionVolumeML: formKind == .powder ? reconstitutionVolumeML : nil,
            diluent: formKind == .powder ? trimmedDiluent : "",
            expiryDate: hasExpiryDate ? expiryDate : nil,
            lowStockThreshold: lowStockThreshold,
            reorderReminderDate: nil,
            createdAt: .now,
            updatedAt: .now
        )
        Task {
            await service.addInventoryItem(item)
            dismiss()
        }
    }
}
