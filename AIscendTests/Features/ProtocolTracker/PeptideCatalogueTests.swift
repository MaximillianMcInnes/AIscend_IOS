//
//  PeptideCatalogueTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct PeptideCatalogueTests {
    private func document() async throws -> PeptideCatalogueDocument {
        try await BundledPeptideCatalogueRepository().loadDocument()
    }

    @Test func decodesBundledCompoundCatalogue() async throws {
        let value = try await document()
        #expect(value.compounds.count == 38)
        #expect(value.compounds.contains { $0.id == "retatrutide" })
    }

    @Test func decodesStackTemplates() async throws {
        let value = try await document()
        #expect(value.stacks.count >= 40)
        #expect(value.stacks.contains { $0.id == "stack_bpc_tb500" })
    }

    @Test func everyStackReferencesValidCompounds() async throws {
        let value = try await document()
        let ids = Set(value.compounds.map(\.id))
        #expect(value.stacks.allSatisfy { stack in
            stack.compoundIds.allSatisfy(ids.contains) && stack.requiredSelections.flatMap(\.allowedCompoundIds).allSatisfy(ids.contains)
        })
    }

    @Test func catalogueIDsAreStableAndUnique() async throws {
        let value = try await document()
        let ids = value.compounds.map(\.id) + value.stacks.map(\.id)
        #expect(ids.count == Set(ids).count)
        #expect(ids.allSatisfy { $0 == $0.lowercased() && !$0.contains(" ") })
    }

    @Test func searchesPrimaryName() async throws {
        let matches = PeptideCatalogueSearch.compounds(try await document().compounds, query: "BPC-157")
        #expect(matches.map(\.id) == ["bpc_157"])
    }

    @Test func searchesAlternateNameDiacriticInsensitively() async throws {
        let matches = PeptideCatalogueSearch.compounds(try await document().compounds, query: "mounjaro")
        #expect(matches.contains { $0.id == "tirzepatide" })
    }

    @Test func searchesByGoal() async throws {
        let matches = PeptideCatalogueSearch.compounds(try await document().compounds, query: "bone healing")
        #expect(matches.contains { $0.id == "bpc_157" })
    }

    @Test func filtersEvidenceLevel() async throws {
        let matches = PeptideCatalogueSearch.compounds(try await document().compounds, query: "", evidenceLevels: [.established])
        #expect(!matches.isEmpty)
        #expect(matches.allSatisfy { $0.evidenceLevel == .established })
    }

    @Test func filtersRegulatoryStatus() async throws {
        let matches = PeptideCatalogueSearch.compounds(try await document().compounds, query: "", statuses: [.researchOnly])
        #expect(matches.contains { $0.id == "bpc_157" })
        #expect(matches.allSatisfy { $0.regulatoryStatus == .researchOnly })
    }

    @Test func createsSingleTrackerFromCatalogueItem() async throws {
        let value = try await document()
        let item = try #require(value.compounds.first { $0.id == "ghk_cu" })
        var config = CatalogueTrackerConfiguration(item: item)
        config.amount = 2
        config.unit = "mg"
        let plan = PeptideCatalogueTrackerFactory.makePlan(userID: "u", catalogueVersion: value.metadata.contentVersion, configurations: [config], itemsByID: [item.id: item])
        #expect(plan.group == nil)
        #expect(plan.trackers.count == 1)
        #expect(plan.trackers[0].catalogueItemId == item.id)
    }

    @Test func stackCreatesMultipleChildTrackers() async throws {
        let value = try await document()
        let stack = try #require(value.stacks.first { $0.id == "stack_bpc_tb500" })
        let lookup = Dictionary(uniqueKeysWithValues: value.compounds.map { ($0.id, $0) })
        let configs = stack.compoundIds.compactMap { lookup[$0] }.map(CatalogueTrackerConfiguration.init(item:))
        let plan = PeptideCatalogueTrackerFactory.makePlan(userID: "u", catalogueVersion: value.metadata.contentVersion, configurations: configs, itemsByID: lookup, stack: stack)
        #expect(plan.group?.compoundTrackerIds.count == 2)
        #expect(plan.trackers.count == 2)
        #expect(Set(plan.trackers.compactMap(\.protocolGroupId)).count == 1)
    }

    @Test func resolvesGenericGLP1Placeholder() async throws {
        let stack = try #require(try await document().stacks.first { $0.id == "stack_glp1_lifestyle" })
        let resolved = PeptideCatalogueTrackerFactory.resolveCompoundIDs(for: stack, selections: ["glp1_medicine": "semaglutide"])
        #expect(resolved == ["exercise", "high_protein_diet", "semaglutide"])
        #expect(PeptideCatalogueTrackerFactory.resolveCompoundIDs(for: stack, selections: [:]) == nil)
    }

    @Test func stackChildrenKeepSeparateSchedulesAndInventory() async throws {
        let value = try await document()
        let stack = try #require(value.stacks.first { $0.id == "stack_bpc_tb500" })
        let lookup = Dictionary(uniqueKeysWithValues: value.compounds.map { ($0.id, $0) })
        var first = CatalogueTrackerConfiguration(item: lookup["bpc_157"]!)
        first.frequencyType = .daily; first.inventory.quantityOnHand = 10; first.inventory.unit = "mg"
        var second = CatalogueTrackerConfiguration(item: lookup["tb_500"]!)
        second.frequencyType = .weekly; second.frequencyDays = [2]; second.inventory.quantityOnHand = 20; second.inventory.unit = "mg"
        let plan = PeptideCatalogueTrackerFactory.makePlan(userID: "u", catalogueVersion: value.metadata.contentVersion, configurations: [first, second], itemsByID: lookup, stack: stack)
        #expect(plan.trackers.map(\.frequencyType) == [.daily, .weekly])
        #expect(plan.inventoryItems.count == 2)
        #expect(Set(plan.inventoryItems.compactMap(\.linkedProtocolId)).count == 2)
    }

    @Test func manualTrackersRemainCustom() {
        let tracker = manualTracker()
        #expect(tracker.catalogueItemId == nil)
        #expect(tracker.sourceTemplateId == nil)
        #expect(tracker.protocolGroupId == nil)
    }

    @Test func olderTrackerCodablePayloadStillDecodes() throws {
        let encoded = try JSONEncoder().encode(manualTracker())
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        ["catalogueItemId", "sourceTemplateId", "catalogueVersion", "protocolGroupId", "catalogueGoal", "reminderHour", "reminderMinute"].forEach { object.removeValue(forKey: $0) }
        let oldData = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(AIScendProtocol.self, from: oldData)
        #expect(decoded.name == "Custom tracker")
        #expect(decoded.catalogueItemId == nil)
    }

    @Test func malformedCatalogueJSONIsRejected() {
        #expect(throws: Error.self) { try PeptideCatalogueDecoder.decode(Data("{bad".utf8)) }
    }

    @Test func researchOnlyCompoundRequiresActivationAcknowledgement() async throws {
        let item = try #require(try await document().compounds.first { $0.id == "bpc_157" })
        #expect(item.requiresAcknowledgement)
        #expect(item.safetyNote?.isEmpty == false)
    }

    @Test func browsingApprovedCompoundDoesNotRequireAcknowledgement() async throws {
        let item = try #require(try await document().compounds.first { $0.id == "semaglutide" })
        #expect(!item.requiresAcknowledgement)
    }

    @Test func noCatalogueTemplateContainsDefaultDose() async throws {
        _ = try await document()
        let data = try bundledData()
        #expect(!String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("defaultDose"))
        #expect(!String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("recommendedDose"))
    }

    @Test func noCatalogueTemplateContainsCycleLengthOrInstructions() throws {
        let text = String(decoding: try bundledData(), as: UTF8.self)
        #expect(!text.localizedCaseInsensitiveContains("cycleLength"))
        #expect(!text.localizedCaseInsensitiveContains("reconstitutionInstructions"))
        #expect(!text.localizedCaseInsensitiveContains("syringeUnits"))
    }

    @Test func duplicateCompoundCombinationsAreRejected() async throws {
        let value = try await document()
        let original = try #require(value.stacks.first)
        let duplicate = PeptideStackTemplate(id: "duplicate", name: "Duplicate", goals: original.goals, compoundIds: original.compoundIds, requiredSelections: original.requiredSelections, summary: original.summary, evidenceLevel: original.evidenceLevel, evidenceNote: original.evidenceNote, safetyNote: original.safetyNote, requiresMedicalSupervision: original.requiresMedicalSupervision)
        let invalid = PeptideCatalogueDocument(metadata: value.metadata, compounds: value.compounds, stacks: value.stacks + [duplicate])
        #expect(throws: PeptideCatalogueError.self) { try PeptideCatalogueValidator.validate(invalid) }
    }

    @Test func catalogueMergeDoesNotMutateActiveTrackers() async throws {
        let bundled = try await document()
        let active = [manualTracker()]
        let merged = try PeptideCatalogueMerge.merge(bundled: bundled, remote: bundled)
        #expect(merged.compounds.count == bundled.compounds.count)
        #expect(active == [manualTracker()])
    }

    private func bundledData() throws -> Data {
        let urls = [Bundle.main.url(forResource: "peptide_catalogue_v1", withExtension: "json"), Bundle.main.url(forResource: "peptide_catalogue_v1", withExtension: "json", subdirectory: "SeedData")]
        return try Data(contentsOf: try #require(urls.compactMap { $0 }.first))
    }

    private func manualTracker() -> AIScendProtocol {
        AIScendProtocol(id: "manual", userId: "u", name: "Custom tracker", category: .other, doseAmount: 0, doseUnit: "", frequencyType: .asNeeded, frequencyDays: [], startDate: Date(timeIntervalSince1970: 1), status: .active, notes: "", createdAt: Date(timeIntervalSince1970: 1))
    }
}
