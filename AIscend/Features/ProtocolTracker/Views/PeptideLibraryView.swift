//
//  PeptideLibraryView.swift
//  AIscend
//

import SwiftUI

enum MedicalNoticeContext: Sendable { case catalogue, compound, stack, activation, research }

struct MedicalInformationNotice: View {
    let context: MedicalNoticeContext
    /// Compact notices start as a one-line chip and expand to the full text on tap.
    var isCompact = false

    @State private var isExpanded = false

    var body: some View {
        if isCompact && !isExpanded {
            Button {
                withAnimation(ProtocolTrackerMotion.spring) { isExpanded = true }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                    Text("Educational tracking only")
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .black))
                }
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.warning)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.warning.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Medical information. Educational tracking only. Tap to read more.")
        } else {
            fullNotice
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                .onTapGesture {
                    guard isCompact else { return }
                    withAnimation(ProtocolTrackerMotion.spring) { isExpanded = false }
                }
        }
    }

    private var fullNotice: some View {
        ProtocolTrackerSafetyCard(
            title: context == .research ? "Research compound" : "Medical information",
            bodyText: "This catalogue is for tracking and educational organisation only. It does not provide medical advice, prescribing, dosing, diagnosis, or confirmation that a compound is safe or legal for you. Some entries are investigational, research-only, unapproved, or approved only for specific indications. Discuss medicines and experimental compounds with a qualified clinician."
        )
        .accessibilityElement(children: .combine)
    }
}

private enum CatalogueSegment: String, CaseIterable, Identifiable {
    case compounds, stacks
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct PeptideLibraryView: View {
    @ObservedObject var service: ProtocolTrackerService
    @StateObject private var viewModel = PeptideLibraryViewModel()
    @State private var segment: CatalogueSegment = .compounds
    @State private var showingFilters = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                    .staggeredAppear(index: 0)
                MedicalInformationNotice(context: .catalogue, isCompact: true)
                    .staggeredAppear(index: 1)
                searchAndFilters
                    .staggeredAppear(index: 2)
                recentStrip
                content
                    .staggeredAppear(index: 3)
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .task { await viewModel.load() }
        .sheet(isPresented: $showingFilters) { CatalogueFilterSheet(viewModel: viewModel) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PRELOADED CATALOGUE")
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
            Text("Explore tracker templates")
                .font(.system(size: 28, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Text("Browse educational profiles, then enter every schedule and tracking value yourself. Every profile lists its sources.")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
        }
    }

    private var searchAndFilters: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(ProtocolTrackerTheme.textMuted)
                TextField("Search BPC, GLP-1, sleep, skin…", text: $viewModel.searchText)
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .submitLabel(.search)
                    .onSubmit(viewModel.recordSearch)
                Button { showingFilters = true } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                }
                .accessibilityLabel("Catalogue filters")
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 16).fill(ProtocolTrackerTheme.card))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ProtocolTrackerTheme.border, lineWidth: 1))

            Picker("Catalogue type", selection: $segment) {
                ForEach(CatalogueSegment.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            ProtocolTrackerPillFilter(options: PeptideGoalGroup.allCases, selection: $viewModel.selectedGoalGroup, title: \.title)
        }
    }

    @ViewBuilder private var recentStrip: some View {
        let recent = viewModel.recentIDs.compactMap { viewModel.itemLookup[$0] }
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("Recently viewed")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(recent) { item in
                            NavigationLink {
                                PeptideCatalogueItemView(service: service, item: item, document: viewModel.document)
                                    .onAppear { viewModel.recordViewed(id: item.id) }
                            } label: {
                                Text(item.name)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                    .padding(.horizontal, 12).frame(height: 36)
                                    .background(Capsule().fill(Color.white.opacity(0.06)))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProtocolTrackerSkeletonRows(count: 4)
        case .error:
            ProtocolTrackerEmptyStateCard(title: "Catalogue unavailable", message: viewModel.errorMessage ?? "The bundled catalogue could not be decoded.", symbol: "exclamationmark.triangle.fill")
        case .empty:
            ProtocolTrackerEmptyStateCard(title: "Catalogue empty", message: "No bundled entries were found.", symbol: "books.vertical")
        case .ready:
            if segment == .compounds { compoundList } else { stackList }
        }
    }

    private var compoundList: some View {
        LazyVStack(spacing: 12) {
            ForEach(viewModel.compounds) { item in
                NavigationLink {
                    PeptideCatalogueItemView(service: service, item: item, document: viewModel.document)
                        .onAppear { viewModel.recordViewed(id: item.id); PeptideCatalogueLogger.event("peptide_catalogue_item_opened", id: item.id) }
                } label: { CatalogueCompoundCard(item: item, isActive: service.protocols.contains { $0.catalogueItemId == item.id && $0.status == .active }) }
                    .buttonStyle(.plain)
            }
        }
    }

    private var stackList: some View {
        LazyVStack(spacing: 12) {
            ForEach(viewModel.stacks) { stack in
                NavigationLink {
                    PeptideStackDetailView(service: service, stack: stack, document: viewModel.document)
                        .onAppear { PeptideCatalogueLogger.event("peptide_stack_opened", id: stack.id) }
                } label: { CatalogueStackCard(stack: stack, isActive: service.catalogueProtocolGroups.contains { $0.sourceTemplateId == stack.id && $0.isActive }) }
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct CatalogueCompoundCard: View {
    let item: PeptideCatalogueItem
    let isActive: Bool
    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(.system(size: 18, weight: .black)).foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(item.commonGoals.first?.title ?? item.category.title).font(.system(size: 11, weight: .bold)).foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    if isActive { Label("Active", systemImage: "checkmark.circle.fill").font(.system(size: 10, weight: .black)).foregroundStyle(ProtocolTrackerTheme.accentGreen) }
                }
                HStack(spacing: 7) {
                    CatalogueBadge(item.evidenceLevel.title, tint: evidenceTint(item.evidenceLevel))
                    CatalogueBadge(item.regulatoryStatus.title, tint: statusTint(item.regulatoryStatus))
                    if !item.isPeptide { CatalogueBadge("Non-peptide", tint: ProtocolTrackerTheme.warning) }
                }
                Text(item.summary).font(.system(size: 13, weight: .semibold)).foregroundStyle(ProtocolTrackerTheme.textSecondary).lineLimit(3)
                PeptideSourcesBadge(count: PeptideSourceLibrary.sources(forCatalogueID: item.id, name: item.name).count)
            }
        }
    }
}

private struct CatalogueStackCard: View {
    let stack: PeptideStackTemplate
    let isActive: Bool
    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stack.name).font(.system(size: 18, weight: .black)).foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(stack.goals.map(\.title).prefix(3).joined(separator: " · ")).font(.system(size: 11, weight: .bold)).foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    Text("\(stack.compoundIds.count + stack.requiredSelections.count) items").font(.system(size: 10, weight: .black)).foregroundStyle(ProtocolTrackerTheme.accentBlue)
                }
                HStack { CatalogueBadge(stack.evidenceLevel.title, tint: evidenceTint(stack.evidenceLevel)); if isActive { CatalogueBadge("Active", tint: ProtocolTrackerTheme.accentGreen) } }
                Text(stack.summary).font(.system(size: 13, weight: .semibold)).foregroundStyle(ProtocolTrackerTheme.textSecondary).lineLimit(3)
                PeptideSourcesBadge(count: PeptideSourceLibrary.sources(forCatalogueIDs: stack.compoundIds, names: [:]).count)
            }
        }
    }
}

struct PeptideCatalogueItemView: View {
    @ObservedObject var service: ProtocolTrackerService
    let item: PeptideCatalogueItem
    let document: PeptideCatalogueDocument?
    @State private var configuring = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                detailHeader(item.name, subtitle: item.alternateNames.joined(separator: " · "))
                MedicalInformationNotice(context: item.requiresAcknowledgement ? .research : .compound)
                detailCard("Classification") {
                    HStack { CatalogueBadge(item.evidenceLevel.title, tint: evidenceTint(item.evidenceLevel)); CatalogueBadge(item.regulatoryStatus.title, tint: statusTint(item.regulatoryStatus)); if !item.isPeptide { CatalogueBadge("Non-peptide", tint: ProtocolTrackerTheme.warning) } }
                    Text(item.category.title).detailText()
                    Text(item.commonGoals.map(\.title).joined(separator: " · ")).detailText()
                }
                detailCard("Overview") { Text(item.summary).detailText() }
                detailCard("Evidence") { Text(item.evidenceNote).detailText() }
                if let safety = item.safetyNote { detailCard("Safety") { Text(safety).detailText() } }
                PeptideSourcesCard(sources: PeptideSourceLibrary.sources(forCatalogueID: item.id, name: item.name) + PeptideSourceLibrary.general)
                detailCard("Tracked routes") { Text(item.supportedRoutes.map(\.title).joined(separator: " · ")).detailText() }
                addButton("Add to tracker") { configuring = true }
            }.padding(22).padding(.bottom, 70)
        }
        .background(ProtocolTrackerTheme.background.ignoresSafeArea())
        .navigationTitle("")
        .sheet(isPresented: $configuring) {
            CatalogueTrackerConfigurationView(service: service, items: [item], stack: nil, catalogueVersion: document?.metadata.contentVersion ?? "unknown")
        }
    }
}

struct PeptideStackDetailView: View {
    @ObservedObject var service: ProtocolTrackerService
    let stack: PeptideStackTemplate
    let document: PeptideCatalogueDocument?
    @State private var selections: [String: String] = [:]
    @State private var configuring = false

    private var lookup: [String: PeptideCatalogueItem] { Dictionary(uniqueKeysWithValues: (document?.compounds ?? []).map { ($0.id, $0) }) }
    private var resolvedIDs: [String]? { PeptideCatalogueTrackerFactory.resolveCompoundIDs(for: stack, selections: selections) }
    private var resolvedItems: [PeptideCatalogueItem] { (resolvedIDs ?? stack.compoundIds).compactMap { lookup[$0] } }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                detailHeader(stack.name, subtitle: stack.goals.map(\.title).joined(separator: " · "))
                MedicalInformationNotice(context: .stack)
                detailCard("Template") { Text(stack.summary).detailText(); CatalogueBadge(stack.evidenceLevel.title, tint: evidenceTint(stack.evidenceLevel)) }
                detailCard("Evidence") { Text(stack.evidenceNote).detailText(); if let safety = stack.safetyNote { Text(safety).detailText() } }
                detailCard("Compounds tracked separately") {
                    ForEach(stack.compoundIds, id: \.self) { id in compoundRow(lookup[id]) }
                    ForEach(stack.requiredSelections) { selector in
                        Picker(selector.label, selection: Binding(get: { selections[selector.id] ?? "" }, set: { selections[selector.id] = $0 })) {
                            Text("Choose a tracked medicine").tag("")
                            ForEach(selector.allowedCompoundIds, id: \.self) { id in Text(lookup[id]?.name ?? id).tag(id) }
                        }.tint(ProtocolTrackerTheme.accentBlue)
                    }
                }
                PeptideSourcesCard(
                    sources: PeptideSourceLibrary.sources(
                        forCatalogueIDs: resolvedIDs ?? stack.compoundIds,
                        names: lookup.mapValues(\.name)
                    ) + PeptideSourceLibrary.general
                )
                addButton("Configure each tracker") { configuring = true }.disabled(resolvedIDs == nil)
            }.padding(22).padding(.bottom, 70)
        }
        .background(ProtocolTrackerTheme.background.ignoresSafeArea())
        .sheet(isPresented: $configuring) {
            CatalogueTrackerConfigurationView(service: service, items: resolvedItems, stack: stack, catalogueVersion: document?.metadata.contentVersion ?? "unknown")
        }
    }

    @ViewBuilder private func compoundRow(_ item: PeptideCatalogueItem?) -> some View {
        if let item { HStack { Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(ProtocolTrackerTheme.accentBlue); Text(item.name).detailText(); Spacer(); if !item.isPeptide { Text("Non-peptide").font(.caption2).foregroundStyle(ProtocolTrackerTheme.warning) } } }
    }
}

struct CatalogueTrackerConfigurationView: View {
    @ObservedObject var service: ProtocolTrackerService
    let items: [PeptideCatalogueItem]
    let stack: PeptideStackTemplate?
    let catalogueVersion: String
    @Environment(\.dismiss) private var dismiss
    @State private var configurations: [CatalogueTrackerConfiguration]
    @State private var acknowledged = false
    @State private var saving = false
    @State private var message: String?
    @State private var inventoryEnabled: Set<String> = []
    @State private var reminderEnabled: Set<String> = []

    init(service: ProtocolTrackerService, items: [PeptideCatalogueItem], stack: PeptideStackTemplate?, catalogueVersion: String) {
        self.service = service; self.items = items; self.stack = stack; self.catalogueVersion = catalogueVersion
        _configurations = State(initialValue: items.map(CatalogueTrackerConfiguration.init(item:)))
    }

    private var needsAcknowledgement: Bool { items.contains( where: \.requiresAcknowledgement) }

    var body: some View {
        NavigationStack {
            Form {
                Section { MedicalInformationNotice(context: .activation) }.listRowBackground(Color.clear)
                ForEach($configurations) { $configuration in
                    Section(configuration.displayName) {
                        TextField("Amount (optional)", text: optionalNumber($configuration.amount)).keyboardType(.decimalPad)
                        Picker("Tracking unit", selection: $configuration.unit) { Text("Not set").tag(""); ForEach(TrackingUnit.allCases) { Text($0.title).tag($0.rawValue) } }
                        Picker("Route", selection: $configuration.route) { Text("Not set").tag(AdministrationRoute?.none); ForEach(AdministrationRoute.allCases) { Text($0.title).tag(Optional($0)) } }
                        Picker("Schedule", selection: $configuration.frequencyType) { ForEach(ProtocolFrequencyType.allCases) { Text($0 == .asNeeded ? "Tracking only / as needed" : $0.title).tag($0) } }
                        if configuration.frequencyType == .customDays { weekdayPicker($configuration.frequencyDays) }
                        DatePicker("Start date", selection: $configuration.startDate, displayedComponents: .date)
                        Toggle("Reminder", isOn: reminderBinding(configuration.id))
                        if reminderEnabled.contains(configuration.id) { DatePicker("Reminder time", selection: reminderDate($configuration), displayedComponents: .hourAndMinute) }
                        Toggle("Track inventory", isOn: inventoryBinding(configuration.id))
                        if inventoryEnabled.contains(configuration.id) {
                            TextField("Quantity on hand", text: optionalNumber($configuration.inventory.quantityOnHand)).keyboardType(.decimalPad)
                            TextField("Inventory unit", text: $configuration.inventory.unit)
                            TextField("Container count", text: optionalInt($configuration.inventory.containerCount)).keyboardType(.numberPad)
                            TextField("Low inventory threshold", text: optionalInt($configuration.inventory.lowInventoryThreshold)).keyboardType(.numberPad)
                        }
                        TextField("Notes (optional)", text: $configuration.notes, axis: .vertical)
                    }
                }
                if needsAcknowledgement {
                    Section("Required acknowledgement") {
                        Toggle("I understand that one or more compounds may be investigational, unapproved, or unsupported by reliable human evidence.", isOn: $acknowledged)
                    }
                }
                if let message { Section { Text(message).foregroundStyle(ProtocolTrackerTheme.warning) } }
                Section { Button { Task { await save() } } label: { HStack { Spacer(); if saving { SwiftUI.ProgressView() } else { Text(stack == nil ? "Create tracker" : "Create grouped protocol").fontWeight(.bold) }; Spacer() } }.disabled(saving || (needsAcknowledgement && !acknowledged)) }
            }
            .scrollContentBackground(.hidden).background(ProtocolTrackerTheme.background)
            .navigationTitle("Configure tracker")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { PeptideCatalogueLogger.event("protocol_creation_cancelled", id: stack?.id ?? items.first?.id); dismiss() } } }
        }
    }

    private func save() async {
        saving = true; defer { saving = false }
        if needsAcknowledgement { PeptideCatalogueLogger.event("research_compound_acknowledged", id: stack?.id ?? items.first?.id) }
        var confirmedConfigurations = configurations
        for index in confirmedConfigurations.indices {
            let id = confirmedConfigurations[index].id
            if !reminderEnabled.contains(id) {
                confirmedConfigurations[index].reminderHour = nil
                confirmedConfigurations[index].reminderMinute = nil
            }
            if !inventoryEnabled.contains(id) {
                confirmedConfigurations[index].inventory = .empty
            }
        }
        let plan = PeptideCatalogueTrackerFactory.makePlan(userID: service.userId, catalogueVersion: catalogueVersion, configurations: confirmedConfigurations, itemsByID: Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) }), stack: stack)
        if await service.createCataloguePlan(plan) { dismiss() } else { message = "Your current plan does not allow this many active trackers. Existing trackers were not changed." }
    }

    private func optionalNumber(_ binding: Binding<Double?>) -> Binding<String> { Binding(get: { binding.wrappedValue.map { String($0) } ?? "" }, set: { binding.wrappedValue = Double($0.replacingOccurrences(of: ",", with: ".")) }) }
    private func optionalInt(_ binding: Binding<Int?>) -> Binding<String> { Binding(get: { binding.wrappedValue.map(String.init) ?? "" }, set: { binding.wrappedValue = Int($0) }) }
    private func reminderBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { reminderEnabled.contains(id) }, set: { enabled in
            if enabled { reminderEnabled.insert(id) } else { reminderEnabled.remove(id) }
        })
    }

    private func inventoryBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { inventoryEnabled.contains(id) }, set: { enabled in
            if enabled { inventoryEnabled.insert(id) } else { inventoryEnabled.remove(id) }
        })
    }

    private func reminderDate(_ configuration: Binding<CatalogueTrackerConfiguration>) -> Binding<Date> {
        Binding(get: { Calendar.current.date(from: DateComponents(hour: configuration.wrappedValue.reminderHour ?? 9, minute: configuration.wrappedValue.reminderMinute ?? 0)) ?? .now }, set: { date in configuration.wrappedValue.reminderHour = Calendar.current.component(.hour, from: date); configuration.wrappedValue.reminderMinute = Calendar.current.component(.minute, from: date) })
    }

    private func weekdayPicker(_ days: Binding<[Int]>) -> some View {
        HStack { ForEach(1...7, id: \.self) { day in Button(DateFormatter().shortWeekdaySymbols[day - 1]) { if days.wrappedValue.contains(day) { days.wrappedValue.removeAll { $0 == day } } else { days.wrappedValue.append(day) } }.buttonStyle(.bordered).tint(days.wrappedValue.contains(day) ? ProtocolTrackerTheme.accentBlue : ProtocolTrackerTheme.textMuted) } }
    }
}

private struct CatalogueFilterSheet: View {
    @ObservedObject var viewModel: PeptideLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Evidence") { ForEach(EvidenceLevel.allCases) { level in Toggle(level.title, isOn: setBinding($viewModel.selectedEvidenceLevels, level)) } }
                Section("Regulatory status") { ForEach(CompoundRegulatoryStatus.allCases) { status in Toggle(status.title, isOn: setBinding($viewModel.selectedStatuses, status)) } }
                Section("Category") { ForEach(PeptideCategory.allCases) { category in Toggle(category.title, isOn: setBinding($viewModel.selectedCategories, category)) } }
                Button("Clear filters") { viewModel.selectedEvidenceLevels = []; viewModel.selectedStatuses = []; viewModel.selectedCategories = [] }
            }.navigationTitle("Filters").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private func setBinding<T: Hashable>(_ set: Binding<Set<T>>, _ value: T) -> Binding<Bool> { Binding(get: { set.wrappedValue.contains(value) }, set: { if $0 { set.wrappedValue.insert(value) } else { set.wrappedValue.remove(value) } }) }
}

private struct CatalogueBadge: View {
    let title: String; let tint: Color
    init(_ title: String, tint: Color) { self.title = title; self.tint = tint }
    var body: some View { Text(title).font(.system(size: 10, weight: .black)).foregroundStyle(tint).padding(.horizontal, 8).padding(.vertical, 5).background(Capsule().fill(tint.opacity(0.13))).overlay(Capsule().stroke(tint.opacity(0.25), lineWidth: 1)) }
}

private func evidenceTint(_ level: EvidenceLevel) -> Color { switch level { case .established: ProtocolTrackerTheme.accentGreen; case .moderate: ProtocolTrackerTheme.accentBlue; case .limited, .uncertain: ProtocolTrackerTheme.warning; default: ProtocolTrackerTheme.accentRed } }
private func statusTint(_ status: CompoundRegulatoryStatus) -> Color { switch status { case .approvedPrescription, .approvedForSpecificIndication: ProtocolTrackerTheme.accentGreen; case .approvedInSomeCountries, .nonPeptideMedication, .generalLifestyleIntervention: ProtocolTrackerTheme.accentBlue; default: ProtocolTrackerTheme.accentRed } }

private func detailHeader(_ title: String, subtitle: String) -> some View { VStack(alignment: .leading, spacing: 6) { Text(title).font(.system(size: 30, weight: .black)).foregroundStyle(ProtocolTrackerTheme.textPrimary); if !subtitle.isEmpty { Text(subtitle).font(.system(size: 13, weight: .bold)).foregroundStyle(ProtocolTrackerTheme.textSecondary) } } }
private func detailCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View { ProtocolTrackerGlassCard { VStack(alignment: .leading, spacing: 11) { Text(title.uppercased()).font(.system(size: 11, weight: .black)).foregroundStyle(ProtocolTrackerTheme.accentBlue); content() }.frame(maxWidth: .infinity, alignment: .leading) } }
private func addButton(_ title: String, action: @escaping () -> Void) -> some View { Button(action: action) { Label(title, systemImage: "plus.circle.fill").font(.system(size: 15, weight: .black)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52).background(RoundedRectangle(cornerRadius: 17).fill(ProtocolTrackerTheme.accentPurple)) }.buttonStyle(.plain) }
private extension Text { func detailText() -> some View { font(.system(size: 14, weight: .semibold)).foregroundStyle(ProtocolTrackerTheme.textSecondary).fixedSize(horizontal: false, vertical: true) } }
