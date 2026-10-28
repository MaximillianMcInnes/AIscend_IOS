//
//  AddProtocolView.swift
//  AIscend
//

import SwiftUI

struct AddProtocolView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService

    @State private var peptides: [PeptideReference] = []
    @State private var peptideSearchText = ""
    @State private var selectedPeptideID: String?
    @State private var isLoadingPeptides = false
    @State private var peptideLoadError: String?
    @State private var isCreating = false
    @State private var creationMessage: String?

    @State private var name = ""
    @State private var category: ProtocolCategory = .supplement
    @State private var doseAmount = 0.0
    @State private var doseUnit = ""
    @State private var route = ""
    @State private var frequencyType: ProtocolFrequencyType = .daily
    @State private var frequency = ""
    @State private var halfLifeHoursText = ""
    @State private var notes = ""

    private let firestoreService = PeptideProtocolFirestoreService()

    init(
        service: ProtocolTrackerService,
        initialSearchText: String = "",
        initialCategory: ProtocolCategory? = nil
    ) {
        self.service = service
        _peptideSearchText = State(initialValue: initialSearchText)
        _category = State(initialValue: initialCategory ?? .supplement)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !service.featureGate.canUse(.unlimitedProtocols) {
                    Section {
                        Text(service.featureGate.lockedDetail(for: .unlimitedProtocols))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Search peptide database") {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Search peptides, aliases, effects", text: $peptideSearchText)
                            .textInputAutocapitalization(.never)
                    }

                    if isLoadingPeptides {
                        HStack {
                            SwiftUI.ProgressView()
                            Text("Loading reference library")
                                .foregroundStyle(.secondary)
                        }
                    } else if let peptideLoadError {
                        Text(peptideLoadError)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else if filteredPeptides.isEmpty {
                        Text(peptides.isEmpty ? "No public peptide references found yet." : "No database matches.")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(filteredPeptides.prefix(6))) { peptide in
                            Button {
                                applyReference(peptide)
                            } label: {
                                peptideResultRow(peptide)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let selectedPeptide {
                    Section("Selected reference values") {
                        referenceSummary(selectedPeptide)
                    }

                    Section {
                        ForEach(referenceSources(for: selectedPeptide)) { source in
                            Link(destination: source.url) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(source.title)
                                        .font(.footnote.weight(.semibold))
                                        .multilineTextAlignment(.leading)
                                    Text(source.publisher)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Sources & citations")
                    } footer: {
                        Text("Reference information summarises the cited research and official labels. It is not medical advice.")
                    }
                }

                Section("Protocol") {
                    TextField("Name", text: $name)
                    Picker("Category", selection: $category) {
                        ForEach(ProtocolCategory.allCases) { category in
                            Text(category.title).tag(category)
                        }
                    }
                    Picker("Frequency", selection: $frequencyType) {
                        ForEach(ProtocolFrequencyType.allCases) { frequency in
                            Text(frequency.title).tag(frequency)
                        }
                    }
                    TextField("Frequency label", text: $frequency)
                }

                Section("Tracking") {
                    Stepper("Amount: \(doseAmount.formatted(.number.precision(.fractionLength(0...2))))", value: $doseAmount, in: 0...10_000, step: 0.25)
                    TextField("Unit", text: $doseUnit)
                    TextField("Route", text: $route)
                    TextField("Half-life hours (optional)", text: $halfLifeHoursText)
                        .keyboardType(.decimalPad)
                }

                Section("Description") {
                    TextField("Notes", text: $notes, axis: .vertical)
                }

                Section {
                    Text("This records a tracking protocol only. AIscend does not recommend dosages or diagnose conditions.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let creationMessage {
                    Section {
                        Text(creationMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .navigationTitle("Add protocol")
            .task {
                await loadPeptides()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isCreating ? "Adding" : "Add") {
                        Task { await addProtocol() }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private var selectedPeptide: PeptideReference? {
        guard let selectedPeptideID else { return nil }
        return peptides.first { $0.id == selectedPeptideID }
    }

    private var filteredPeptides: [PeptideReference] {
        let query = peptideSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            return peptides
        }

        return peptides.filter { peptide in
            ([peptide.name, peptide.overview, peptide.descriptionText] + peptide.categories + peptide.routes + peptide.tags + peptide.effects)
                .joined(separator: " ")
                .lowercased()
                .contains(query)
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && (doseAmount > 0 || selectedPeptide != nil)
        && !doseUnit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && service.featureGate.canUse(.unlimitedProtocols)
        && !isCreating
    }

    private func peptideResultRow(_ peptide: PeptideReference) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: selectedPeptideID == peptide.id ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(selectedPeptideID == peptide.id ? ProtocolTrackerTheme.accentBlue : .secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(peptide.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                Text(peptide.overview.isEmpty ? "Reference document" : peptide.overview)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if !peptide.routes.isEmpty {
                    Text(peptide.routes.joined(separator: ", "))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                }
            }
        }
        .padding(.vertical, 5)
    }

    private func referenceSummary(_ peptide: PeptideReference) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            valueRow("Route", route.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Unspecified" : route)
            valueRow("Unit", doseUnit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Add unit" : doseUnit)
            valueRow("Half-life", halfLifeHoursText.isEmpty ? "Unavailable" : "\(halfLifeHoursText) hours")
            valueRow("Status", peptide.regulatoryStatus.title)

            let description = peptide.descriptionText.isEmpty ? peptide.overview : peptide.descriptionText
            if !description.isEmpty {
                Text(description)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func referenceSources(for peptide: PeptideReference) -> [PeptideSource] {
        PeptideSourceLibrary.sources(
            forName: peptide.name,
            extra: PeptideSourceLibrary.sources(fromReferenceStrings: peptide.references)
        )
    }

    private func valueRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
        }
        .font(.footnote)
    }

    private func loadPeptides() async {
        guard peptides.isEmpty else { return }
        isLoadingPeptides = true
        peptideLoadError = nil
        defer { isLoadingPeptides = false }

        do {
            peptides = try await firestoreService.getPeptides()
        } catch {
            peptideLoadError = "AIscend could not load the public peptide database."
        }
    }

    private func applyReference(_ peptide: PeptideReference) {
        selectedPeptideID = peptide.id
        let profile = CompoundPharmacokineticDatabase.profile(matching: peptide.name)
        name = peptide.name
        category = category(for: peptide, profile: profile)
        route = peptide.routes.first ?? profile?.administrationRoute ?? route
        doseUnit = profile?.unit ?? doseUnit
        halfLifeHoursText = (peptide.halfLifeHours ?? profile?.halfLifeHours).map {
            $0.formatted(.number.precision(.fractionLength(0...2)))
        } ?? halfLifeHoursText
        frequencyType = .customDays
        notes = referenceNotes(for: peptide)
    }

    private func category(for peptide: PeptideReference, profile: CompoundPharmacokineticProfile?) -> ProtocolCategory {
        if let profile {
            return profile.category
        }

        let labels = peptide.categories.map { $0.lowercased() }
        if labels.contains(where: { $0.contains("glp") }) { return .glp1 }
        if labels.contains(where: { $0.contains("skin") }) { return .skincare }
        if labels.contains(where: { $0.contains("hormone") }) { return .hormone }
        if labels.contains(where: { $0.contains("recover") || $0.contains("injury") }) { return .recovery }
        if labels.contains(where: { $0.contains("supplement") }) { return .supplement }
        return .peptide
    }

    private func referenceNotes(for peptide: PeptideReference) -> String {
        let description = peptide.descriptionText.isEmpty ? peptide.overview : peptide.descriptionText
        let routeLine = peptide.routes.isEmpty ? nil : "Routes: \(peptide.routes.joined(separator: ", "))"
        let effectLine = peptide.effects.isEmpty ? nil : "Effects: \(peptide.effects.prefix(4).joined(separator: ", "))"
        return [description, routeLine, effectLine, "Educational reference only - not medical advice."]
            .compactMap { value in
                let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return trimmed.isEmpty ? nil : trimmed
            }
            .joined(separator: "\n\n")
    }

    private func addProtocol() async {
        isCreating = true
        defer { isCreating = false }

        let peptide = selectedPeptide
        let profile = peptide.map { CompoundPharmacokineticDatabase.profile(matching: $0.name) } ?? CompoundPharmacokineticDatabase.profile(matching: name)
        let halfLifeHours = Double(halfLifeHoursText) ?? peptide?.halfLifeHours ?? profile?.halfLifeHours
        let protocolItem = AIScendProtocol(
            id: UUID().uuidString,
            userId: service.userId,
            peptideId: peptide?.id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            doseAmount: doseAmount,
            doseUnit: doseUnit.trimmingCharacters(in: .whitespacesAndNewlines),
            route: route.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "unspecified" : route,
            frequencyType: frequencyType,
            frequency: frequency.trimmingCharacters(in: .whitespacesAndNewlines),
            frequencyDays: [1, 2, 3, 4, 5, 6, 7],
            startDate: .now,
            endDate: nil,
            halfLifeHours: halfLifeHours,
            onsetHours: profile?.onsetHours,
            peakHours: profile?.peakHours,
            steadyStateMultiplier: profile?.steadyStateMultiplier ?? 5,
            storageConditions: profile?.storageConditions ?? "",
            commonDosingUnits: profile?.commonDosingUnits ?? [],
            pharmacokineticSource: profile?.sourceNote ?? "",
            status: .active,
            notes: notes,
            createdAt: .now,
            updatedAt: .now
        )
        let didCreate = await service.createProtocol(protocolItem)
        if didCreate {
            dismiss()
        } else {
            creationMessage = service.featureGate.lockedDetail(for: .unlimitedProtocols)
        }
    }
}
