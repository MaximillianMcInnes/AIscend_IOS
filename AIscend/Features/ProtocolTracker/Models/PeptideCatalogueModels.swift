//
//  PeptideCatalogueModels.swift
//  AIscend
//

import Foundation

enum PeptideGoal: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case fatLoss, muscleGrowth, recovery, tendons, ligaments, muscleInjury, boneHealing
    case gutHealth, skin, hair, sleep, longevity, mitochondrialFunction, endurance
    case cardiovascular, cognition, anxiety, stress, immuneSupport, sexualHealth
    case pigmentation, inflammation, eyeHealth, liverHealth, postSurgery, jointHealth

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fatLoss: "Fat Loss"
        case .muscleGrowth: "Muscle Growth"
        case .muscleInjury: "Muscle Injury"
        case .boneHealing: "Bone Healing"
        case .gutHealth: "Gut Health"
        case .mitochondrialFunction: "Mitochondrial Function"
        case .immuneSupport: "Immune Support"
        case .sexualHealth: "Sexual Health"
        case .eyeHealth: "Eye Health"
        case .liverHealth: "Liver Health"
        case .postSurgery: "Post-Surgery"
        case .jointHealth: "Joint Health"
        default: rawValue.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression).capitalized
        }
    }

    var group: PeptideGoalGroup {
        switch self {
        case .fatLoss: .fatLoss
        case .muscleGrowth, .endurance: .performance
        case .recovery, .tendons, .ligaments, .muscleInjury, .boneHealing, .postSurgery, .jointHealth, .inflammation: .recovery
        case .gutHealth, .liverHealth: .gutHealth
        case .skin, .hair, .pigmentation: .skinHair
        case .sleep: .sleep
        case .longevity, .mitochondrialFunction, .cardiovascular: .longevity
        case .cognition, .anxiety, .stress: .cognition
        case .immuneSupport: .immune
        case .sexualHealth: .sexualHealth
        case .eyeHealth: .eyeHealth
        }
    }
}

enum PeptideGoalGroup: String, CaseIterable, Identifiable, Sendable {
    case all, fatLoss, performance, recovery, gutHealth, skinHair, sleep, longevity, cognition, immune, sexualHealth, eyeHealth
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: "All Goals"
        case .fatLoss: "Fat Loss"
        case .performance: "Muscle & Performance"
        case .recovery: "Recovery"
        case .gutHealth: "Gut Health"
        case .skinHair: "Skin & Hair"
        case .sexualHealth: "Sexual Health"
        case .eyeHealth: "Eye Health"
        default: rawValue.capitalized
        }
    }
}

enum EvidenceLevel: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case established, moderate, limited, preclinical, investigational, anecdotal, uncertain
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum CompoundRegulatoryStatus: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case approvedPrescription, approvedForSpecificIndication, investigational, researchOnly
    case approvedInSomeCountries, nonPeptideMedication, generalLifestyleIntervention
    var id: String { rawValue }
    var title: String {
        switch self {
        case .approvedPrescription: "Prescription"
        case .approvedForSpecificIndication: "Specific indication"
        case .investigational: "Investigational"
        case .researchOnly: "Research only"
        case .approvedInSomeCountries: "Country-dependent"
        case .nonPeptideMedication: "Non-peptide medicine"
        case .generalLifestyleIntervention: "Lifestyle"
        }
    }
    var requiresAcknowledgement: Bool { self == .investigational || self == .researchOnly }
}

enum PeptideCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case metabolic, growthHormoneAxis, tissueRepair, cosmetic, mitochondrial, neurological
    case immune, sexualHealth, pigmentation, ophthalmic, gastrointestinal, antiInflammatory, other
    var id: String { rawValue }
    var title: String {
        rawValue.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression).capitalized
    }
}

enum AdministrationRoute: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case oral, subcutaneous, intranasal, topical, intravenous, intramuscular, ophthalmic, lifestyle, other
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum TrackingUnit: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case mg, mcg, mL, units, tablet, capsule, spray, application, session, serving, other
    var id: String { rawValue }
    var title: String { rawValue == "mL" ? "mL" : rawValue }
}

struct PeptideCatalogueItem: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let alternateNames: [String]
    let category: PeptideCategory
    let regulatoryStatus: CompoundRegulatoryStatus
    let evidenceLevel: EvidenceLevel
    let commonGoals: [PeptideGoal]
    let summary: String
    let evidenceNote: String
    let safetyNote: String?
    let isPeptide: Bool
    let supportedRoutes: [AdministrationRoute]
    let defaultTrackingUnit: TrackingUnit?
    let tags: [String]

    var requiresAcknowledgement: Bool { regulatoryStatus.requiresAcknowledgement }
}

struct GenericCompoundSelection: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let allowedCompoundIds: [String]
}

struct PeptideStackTemplate: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let goals: [PeptideGoal]
    let compoundIds: [String]
    let requiredSelections: [GenericCompoundSelection]
    let summary: String
    let evidenceLevel: EvidenceLevel
    let evidenceNote: String
    let safetyNote: String?
    let requiresMedicalSupervision: Bool

    var goal: PeptideGoal { goals.first ?? .recovery }
}

struct PeptideCatalogueMetadata: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let contentVersion: String
    let updatedAt: Date
}

struct PeptideCatalogueDocument: Codable, Equatable, Sendable {
    let metadata: PeptideCatalogueMetadata
    let compounds: [PeptideCatalogueItem]
    let stacks: [PeptideStackTemplate]
}

struct CatalogueProtocolGroup: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var userId: String
    var name: String
    var sourceTemplateId: String?
    var catalogueVersion: String?
    var goal: PeptideGoal?
    var createdAt: Date
    var startDate: Date
    var compoundTrackerIds: [String]
    var notes: String?
    var isActive: Bool
}

struct CatalogueInventoryConfiguration: Equatable, Sendable {
    var quantityOnHand: Double?
    var unit: String
    var containerCount: Int?
    var quantityPerContainer: Double?
    var lowInventoryThreshold: Int?

    static let empty = CatalogueInventoryConfiguration(quantityOnHand: nil, unit: "", containerCount: nil, quantityPerContainer: nil, lowInventoryThreshold: nil)
    var hasValues: Bool { quantityOnHand != nil || containerCount != nil || quantityPerContainer != nil }
}

struct CatalogueTrackerConfiguration: Identifiable, Equatable, Sendable {
    let id: String
    let catalogueItemId: String
    var displayName: String
    var amount: Double?
    var unit: String
    var route: AdministrationRoute?
    var frequencyType: ProtocolFrequencyType
    var frequencyDays: [Int]
    var startDate: Date
    var endDate: Date?
    var reminderHour: Int?
    var reminderMinute: Int?
    var inventory: CatalogueInventoryConfiguration
    var notes: String

    init(item: PeptideCatalogueItem) {
        id = item.id
        catalogueItemId = item.id
        displayName = item.name
        amount = nil
        unit = ""
        route = nil
        frequencyType = .asNeeded
        frequencyDays = []
        startDate = .now
        endDate = nil
        reminderHour = nil
        reminderMinute = nil
        inventory = .empty
        notes = ""
    }
}

struct CatalogueProtocolCreationPlan: Equatable, Sendable {
    let group: CatalogueProtocolGroup?
    let trackers: [AIScendProtocol]
    let inventoryItems: [InventoryItem]
}
