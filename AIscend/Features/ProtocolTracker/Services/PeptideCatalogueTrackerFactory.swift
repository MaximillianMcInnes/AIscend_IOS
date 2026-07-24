//
//  PeptideCatalogueTrackerFactory.swift
//  AIscend
//

import Foundation
import Combine

enum PeptideCatalogueTrackerFactory {
    static func makePlan(
        userID: String,
        catalogueVersion: String,
        configurations: [CatalogueTrackerConfiguration],
        itemsByID: [String: PeptideCatalogueItem],
        stack: PeptideStackTemplate? = nil,
        now: Date = .now
    ) -> CatalogueProtocolCreationPlan {
        let groupID = stack.map { "catalogue-group-\($0.id)-\(UUID().uuidString)" }
        let trackers = configurations.compactMap { configuration -> AIScendProtocol? in
            guard let item = itemsByID[configuration.catalogueItemId] else { return nil }
            return AIScendProtocol(
                id: UUID().uuidString,
                userId: userID,
                peptideId: item.id,
                name: configuration.displayName,
                category: protocolCategory(for: item),
                doseAmount: configuration.amount ?? 0,
                doseUnit: configuration.unit,
                route: configuration.route?.rawValue ?? "unspecified",
                frequencyType: configuration.frequencyType,
                frequency: configuration.frequencyType == .asNeeded ? "Tracking only" : configuration.frequencyType.title,
                frequencyDays: configuration.frequencyDays,
                startDate: configuration.startDate,
                endDate: configuration.endDate,
                halfLifeHours: nil,
                status: .active,
                notes: configuration.notes,
                createdAt: now,
                updatedAt: now,
                catalogueItemId: item.id,
                sourceTemplateId: stack?.id,
                catalogueVersion: catalogueVersion,
                protocolGroupId: groupID,
                catalogueGoal: stack?.goal.rawValue ?? item.commonGoals.first?.rawValue,
                reminderHour: configuration.reminderHour,
                reminderMinute: configuration.reminderMinute
            )
        }

        let trackersByCatalogueID = Dictionary(uniqueKeysWithValues: trackers.compactMap { tracker in
            tracker.catalogueItemId.map { ($0, tracker) }
        })
        let inventoryItems = configurations.compactMap { configuration -> InventoryItem? in
            guard configuration.inventory.hasValues,
                  let tracker = trackersByCatalogueID[configuration.catalogueItemId] else { return nil }
            let quantity = configuration.inventory.quantityOnHand ?? 0
            let doseSize = configuration.amount ?? 0
            return InventoryItem(
                id: UUID().uuidString,
                userId: userID,
                peptideId: configuration.catalogueItemId,
                linkedProtocolId: tracker.id,
                name: configuration.displayName,
                category: inventoryCategory(for: tracker.category),
                form: "other",
                totalAmount: quantity,
                remainingAmount: quantity,
                unit: configuration.inventory.unit,
                doseSize: doseSize,
                remainingDoses: doseSize > 0 ? max(Int(quantity / doseSize), 0) : 0,
                vialCount: configuration.inventory.containerCount ?? 0,
                source: "Catalogue tracker",
                lowStockThreshold: configuration.inventory.lowInventoryThreshold ?? 0,
                createdAt: now
            )
        }

        let group = stack.flatMap { stack -> CatalogueProtocolGroup? in
            guard let groupID else { return nil }
            return CatalogueProtocolGroup(
                id: groupID,
                userId: userID,
                name: stack.name,
                sourceTemplateId: stack.id,
                catalogueVersion: catalogueVersion,
                goal: stack.goal,
                createdAt: now,
                startDate: configurations.map(\.startDate).min() ?? now,
                compoundTrackerIds: trackers.map(\.id),
                notes: nil,
                isActive: true
            )
        }
        return CatalogueProtocolCreationPlan(group: group, trackers: trackers, inventoryItems: inventoryItems)
    }

    static func resolveCompoundIDs(for stack: PeptideStackTemplate, selections: [String: String]) -> [String]? {
        var ids = stack.compoundIds
        for selector in stack.requiredSelections {
            guard let selected = selections[selector.id], selector.allowedCompoundIds.contains(selected) else { return nil }
            ids.append(selected)
        }
        return ids
    }

    private static func protocolCategory(for item: PeptideCatalogueItem) -> ProtocolCategory {
        if ["semaglutide", "tirzepatide", "retatrutide", "cagrilintide"].contains(item.id) { return .glp1 }
        if !item.isPeptide {
            return item.regulatoryStatus == .generalLifestyleIntervention ? .other : .supplement
        }
        switch item.category {
        case .cosmetic: return .skincare
        case .tissueRepair, .antiInflammatory: return .recovery
        default: return .peptide
        }
    }

    private static func inventoryCategory(for category: ProtocolCategory) -> InventoryCategory {
        InventoryCategory(rawValue: category.rawValue) ?? .other
    }
}

@MainActor
final class PeptideLibraryViewModel: ObservableObject {
    enum State: Equatable { case idle, loading, ready, empty, error }

    @Published private(set) var document: PeptideCatalogueDocument?
    @Published var searchText = ""
    @Published var selectedGoalGroup: PeptideGoalGroup = .all
    @Published var selectedCategories: Set<PeptideCategory> = []
    @Published var selectedEvidenceLevels: Set<EvidenceLevel> = []
    @Published var selectedStatuses: Set<CompoundRegulatoryStatus> = []
    @Published private(set) var state: State = .idle
    @Published private(set) var errorMessage: String?
    @Published private(set) var recentIDs: [String]

    private let repository: PeptideCatalogueRepositoryProtocol

    init(repository: PeptideCatalogueRepositoryProtocol = BundledPeptideCatalogueRepository()) {
        self.repository = repository
        recentIDs = UserDefaults.standard.stringArray(forKey: "aiscend.peptideCatalogue.recent.v1") ?? []
    }

    var compounds: [PeptideCatalogueItem] {
        PeptideCatalogueSearch.compounds(
            document?.compounds ?? [], query: searchText, goalGroup: selectedGoalGroup,
            categories: selectedCategories, evidenceLevels: selectedEvidenceLevels, statuses: selectedStatuses
        )
    }

    var stacks: [PeptideStackTemplate] {
        let lookup = itemLookup
        return PeptideCatalogueSearch.stacks(document?.stacks ?? [], query: searchText, goalGroup: selectedGoalGroup)
            .filter { stack in
                let referenced = (stack.compoundIds + stack.requiredSelections.flatMap(\.allowedCompoundIds)).compactMap { lookup[$0] }
                return (selectedEvidenceLevels.isEmpty || selectedEvidenceLevels.contains(stack.evidenceLevel))
                    && (selectedCategories.isEmpty || referenced.contains { selectedCategories.contains($0.category) })
                    && (selectedStatuses.isEmpty || referenced.contains { selectedStatuses.contains($0.regulatoryStatus) })
            }
    }

    var itemLookup: [String: PeptideCatalogueItem] {
        Dictionary(uniqueKeysWithValues: (document?.compounds ?? []).map { ($0.id, $0) })
    }

    func load() async {
        guard document == nil else { return }
        state = .loading
        do {
            let loaded = try await repository.loadDocument()
            document = loaded
            state = loaded.compounds.isEmpty ? .empty : .ready
        } catch {
            errorMessage = error.localizedDescription
            state = .error
        }
    }

    func recordSearch() {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        PeptideCatalogueLogger.event("peptide_catalogue_search")
    }

    func recordViewed(id: String) {
        recentIDs.removeAll { $0 == id }
        recentIDs.insert(id, at: 0)
        recentIDs = Array(recentIDs.prefix(8))
        UserDefaults.standard.set(recentIDs, forKey: "aiscend.peptideCatalogue.recent.v1")
    }
}
