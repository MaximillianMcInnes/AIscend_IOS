//
//  PeptideCatalogueRepository.swift
//  AIscend
//

import Foundation
import OSLog

enum PeptideCatalogueLogger {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.AIscend", category: "PeptideCatalogue")

    static func event(_ name: String, id: String? = nil, error: Error? = nil) {
        if let error {
            logger.error("\(name, privacy: .public) id=\(id ?? "none", privacy: .private(mask: .hash)) error=\(error.localizedDescription, privacy: .public)")
        } else {
            logger.debug("\(name, privacy: .public) id=\(id ?? "none", privacy: .private(mask: .hash))")
        }
    }
}

protocol PeptideCatalogueRepositoryProtocol: Sendable {
    func loadDocument() async throws -> PeptideCatalogueDocument
    func loadCatalogue() async throws -> [PeptideCatalogueItem]
    func loadStackTemplates() async throws -> [PeptideStackTemplate]
    func compound(id: String) async throws -> PeptideCatalogueItem?
    func stack(id: String) async throws -> PeptideStackTemplate?
}

struct BundledPeptideCatalogueRepository: PeptideCatalogueRepositoryProtocol, Sendable {
    private let dataProvider: @Sendable () throws -> Data
    private let remoteDataProvider: @Sendable () async throws -> Data?

    init(
        bundle: Bundle = .main,
        fileName: String = "peptide_catalogue_v1",
        remoteDataProvider: @escaping @Sendable () async throws -> Data? = { nil }
    ) {
        dataProvider = {
            let candidates = [
                bundle.url(forResource: fileName, withExtension: "json", subdirectory: "SeedData"),
                bundle.url(forResource: fileName, withExtension: "json", subdirectory: "Resources/SeedData"),
                bundle.url(forResource: fileName, withExtension: "json")
            ]
            guard let url = candidates.compactMap({ $0 }).first else {
                throw PeptideCatalogueError.resourceMissing
            }
            return try Data(contentsOf: url)
        }
        self.remoteDataProvider = remoteDataProvider
    }

    init(
        dataProvider: @escaping @Sendable () throws -> Data,
        remoteDataProvider: @escaping @Sendable () async throws -> Data? = { nil }
    ) {
        self.dataProvider = dataProvider
        self.remoteDataProvider = remoteDataProvider
    }

    func loadDocument() async throws -> PeptideCatalogueDocument {
        do {
            let bundled = try PeptideCatalogueDecoder.decode(dataProvider())
            let document: PeptideCatalogueDocument
            if let remoteData = try await remoteDataProvider() {
                document = try PeptideCatalogueMerge.merge(bundled: bundled, remote: PeptideCatalogueDecoder.decode(remoteData))
            } else {
                document = bundled
            }
            PeptideCatalogueLogger.event("peptide_catalogue_loaded", id: document.metadata.contentVersion)
            return document
        } catch {
            PeptideCatalogueLogger.event("peptide_catalogue_decode_failed", error: error)
            throw error
        }
    }

    func loadCatalogue() async throws -> [PeptideCatalogueItem] { try await loadDocument().compounds }
    func loadStackTemplates() async throws -> [PeptideStackTemplate] { try await loadDocument().stacks }
    func compound(id: String) async throws -> PeptideCatalogueItem? { try await loadCatalogue().first { $0.id == id } }
    func stack(id: String) async throws -> PeptideStackTemplate? { try await loadStackTemplates().first { $0.id == id } }
}

enum PeptideCatalogueMerge {
    static func merge(bundled: PeptideCatalogueDocument, remote: PeptideCatalogueDocument) throws -> PeptideCatalogueDocument {
        var compounds = Dictionary(uniqueKeysWithValues: bundled.compounds.map { ($0.id, $0) })
        remote.compounds.forEach { compounds[$0.id] = $0 }
        var stacks = Dictionary(uniqueKeysWithValues: bundled.stacks.map { ($0.id, $0) })
        remote.stacks.forEach { stacks[$0.id] = $0 }
        let merged = PeptideCatalogueDocument(
            metadata: remote.metadata,
            compounds: compounds.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
            stacks: stacks.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        )
        try PeptideCatalogueValidator.validate(merged)
        return merged
    }
}

enum PeptideCatalogueDecoder {
    static func decode(_ data: Data) throws -> PeptideCatalogueDocument {
        try PeptideCatalogueValidator.validateForbiddenFields(in: data)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let document = try decoder.decode(PeptideCatalogueDocument.self, from: data)
            try PeptideCatalogueValidator.validate(document)
            return document
        } catch let error as PeptideCatalogueError {
            throw error
        } catch {
            throw PeptideCatalogueError.malformedJSON(error.localizedDescription)
        }
    }
}

enum PeptideCatalogueError: LocalizedError, Equatable {
    case resourceMissing
    case malformedJSON(String)
    case duplicateID(String)
    case invalidCompoundReference(stackID: String, compoundID: String)
    case emptyGoals(String)
    case emptyStack(String)
    case missingResearchSafetyNote(String)
    case invalidNonPeptideStatus(String)
    case duplicateStackCombination(String)
    case forbiddenField(String)

    var errorDescription: String? {
        switch self {
        case .resourceMissing: "The bundled peptide catalogue is missing."
        case .malformedJSON(let detail): "The peptide catalogue is malformed: \(detail)"
        case .duplicateID(let id): "Duplicate catalogue ID: \(id)"
        case .invalidCompoundReference(let stackID, let compoundID): "Stack \(stackID) references missing compound \(compoundID)."
        case .emptyGoals(let id): "Catalogue entry \(id) has no goals."
        case .emptyStack(let id): "Stack \(id) has no compounds or selectors."
        case .missingResearchSafetyNote(let id): "Research entry \(id) requires a safety note."
        case .invalidNonPeptideStatus(let id): "Non-peptide entry \(id) has an invalid status."
        case .duplicateStackCombination(let id): "Stack \(id) duplicates an existing compound combination."
        case .forbiddenField(let field): "Catalogue contains forbidden medical instruction field: \(field)."
        }
    }
}

enum PeptideCatalogueValidator {
    private static let forbiddenFields: Set<String> = [
        "recommendeddose", "defaultdose", "cyclelength", "reconstitutioninstructions",
        "injectionsite", "syringeunits", "titrationinstructions", "administrationinstructions"
    ]

    static func validate(_ document: PeptideCatalogueDocument) throws {
        var ids = Set<String>()
        for item in document.compounds {
            guard ids.insert(item.id).inserted else { throw PeptideCatalogueError.duplicateID(item.id) }
            guard !item.commonGoals.isEmpty else { throw PeptideCatalogueError.emptyGoals(item.id) }
            if item.regulatoryStatus.requiresAcknowledgement,
               item.safetyNote?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
                throw PeptideCatalogueError.missingResearchSafetyNote(item.id)
            }
            if !item.isPeptide,
               ![.nonPeptideMedication, .generalLifestyleIntervention, .researchOnly, .investigational].contains(item.regulatoryStatus) {
                throw PeptideCatalogueError.invalidNonPeptideStatus(item.id)
            }
        }

        let compoundIDs = Set(document.compounds.map(\.id))
        var stackIDs = Set<String>()
        var combinations = Set<String>()
        for stack in document.stacks {
            guard stackIDs.insert(stack.id).inserted, ids.insert(stack.id).inserted else { throw PeptideCatalogueError.duplicateID(stack.id) }
            guard !stack.goals.isEmpty else { throw PeptideCatalogueError.emptyGoals(stack.id) }
            guard !stack.compoundIds.isEmpty || !stack.requiredSelections.isEmpty else { throw PeptideCatalogueError.emptyStack(stack.id) }
            for id in stack.compoundIds where !compoundIDs.contains(id) {
                throw PeptideCatalogueError.invalidCompoundReference(stackID: stack.id, compoundID: id)
            }
            for selector in stack.requiredSelections {
                for id in selector.allowedCompoundIds where !compoundIDs.contains(id) {
                    throw PeptideCatalogueError.invalidCompoundReference(stackID: stack.id, compoundID: id)
                }
            }
            let signature = (stack.compoundIds.sorted() + stack.requiredSelections.map(\.id).sorted()).joined(separator: "|")
            guard combinations.insert(signature).inserted else { throw PeptideCatalogueError.duplicateStackCombination(stack.id) }
        }
    }

    static func validateForbiddenFields(in data: Data) throws {
        let object = try JSONSerialization.jsonObject(with: data)
        try inspect(object)
    }

    private static func inspect(_ value: Any) throws {
        if let dictionary = value as? [String: Any] {
            for (key, child) in dictionary {
                let normalized = key.lowercased().filter(\.isLetter)
                if forbiddenFields.contains(normalized) { throw PeptideCatalogueError.forbiddenField(key) }
                try inspect(child)
            }
        } else if let array = value as? [Any] {
            for child in array { try inspect(child) }
        }
    }
}

enum PeptideCatalogueSearch {
    static func compounds(
        _ items: [PeptideCatalogueItem],
        query: String,
        goalGroup: PeptideGoalGroup = .all,
        categories: Set<PeptideCategory> = [],
        evidenceLevels: Set<EvidenceLevel> = [],
        statuses: Set<CompoundRegulatoryStatus> = []
    ) -> [PeptideCatalogueItem] {
        let needle = normalized(query)
        return items.filter { item in
            let haystack = ([item.name, item.summary, item.category.title] + item.alternateNames + item.tags + item.commonGoals.map(\.title)).joined(separator: " ")
            return (needle.isEmpty || normalized(haystack).contains(needle))
                && (goalGroup == .all || item.commonGoals.contains { $0.group == goalGroup })
                && (categories.isEmpty || categories.contains(item.category))
                && (evidenceLevels.isEmpty || evidenceLevels.contains(item.evidenceLevel))
                && (statuses.isEmpty || statuses.contains(item.regulatoryStatus))
        }
    }

    static func stacks(_ stacks: [PeptideStackTemplate], query: String, goalGroup: PeptideGoalGroup = .all) -> [PeptideStackTemplate] {
        let needle = normalized(query)
        return stacks.filter { stack in
            let haystack = ([stack.name, stack.summary, stack.evidenceNote] + stack.goals.map(\.title)).joined(separator: " ")
            return (needle.isEmpty || normalized(haystack).contains(needle))
                && (goalGroup == .all || stack.goals.contains { $0.group == goalGroup })
        }
    }

    private static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
