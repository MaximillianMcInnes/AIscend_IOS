//
//  ProtocolModels.swift
//  AIscend
//

import Foundation

enum ProtocolCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case glp1
    case peptide
    case supplement
    case skincare
    case hormone
    case recovery
    case bodyMetric
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .glp1:
            "GLP-1"
        case .bodyMetric:
            "Body Metric"
        default:
            rawValue.capitalized
        }
    }
}

enum ProtocolFrequencyType: String, Codable, CaseIterable, Identifiable, Sendable {
    case daily
    case weekly
    case customDays
    case asNeeded

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily:
            "Daily"
        case .weekly:
            "Weekly"
        case .customDays:
            "Custom days"
        case .asNeeded:
            "As needed"
        }
    }
}

enum ProtocolStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case active
    case paused
    case completed
    case archived

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum DoseLogStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case completed
    case missed
    case skipped
    case upcoming

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct AIScendProtocol: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var peptideId: String? = nil
    var name: String
    var category: ProtocolCategory
    var doseAmount: Double
    var doseUnit: String
    var route: String = "unspecified"
    var frequencyType: ProtocolFrequencyType
    var frequency: String = ""
    var frequencyDays: [Int]
    var startDate: Date
    var endDate: Date?
    var halfLifeHours: Double?
    var onsetHours: Double? = nil
    var peakHours: Double? = nil
    var steadyStateMultiplier: Double = 5
    var storageConditions: String = ""
    var commonDosingUnits: [String] = []
    var pharmacokineticSource: String = ""
    var bioavailabilityOptional: Double? = nil
    var status: ProtocolStatus
    var notes: String
    var createdAt: Date
    var updatedAt: Date?
    var lastLoggedAt: Date?
    var totalLogs: Int = 0
    // Optional catalogue provenance keeps legacy/manual records fully compatible.
    var catalogueItemId: String? = nil
    var sourceTemplateId: String? = nil
    var catalogueVersion: String? = nil
    var protocolGroupId: String? = nil
    var catalogueGoal: String? = nil
    var reminderHour: Int? = nil
    var reminderMinute: Int? = nil

    var currentDay: Int {
        max((Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: startDate), to: Calendar.current.startOfDay(for: .now)).day ?? 0) + 1, 1)
    }

    var doseLabel: String {
        "\(doseAmount.formatted(.number.precision(.fractionLength(0...2)))) \(doseUnit)"
    }

    var frequencyLabel: String {
        switch frequencyType {
        case .daily, .weekly, .asNeeded:
            frequency.isEmpty ? frequencyType.title : frequency
        case .customDays:
            frequency.isEmpty ? "\(frequencyDays.count) days/week" : frequency
        }
    }
}

struct DoseLog: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var protocolId: String
    var peptideId: String? = nil
    var type: String = "dose"
    var doseAmount: Double
    var doseUnit: String
    var route: String = "unspecified"
    var takenAt: Date?
    var scheduledFor: Date
    var status: DoseLogStatus
    var inventoryItemId: String? = nil
    var injectionSite: String?
    var notes: String
    var sideEffects: [String]
    var createdAt: Date
}

struct ActiveLevelSnapshot: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var protocolId: String
    var estimatedAmount: Double
    var calculatedAt: Date
}

struct ActiveLevelDose: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var protocolId: String
    var compoundName: String
    var category: ProtocolCategory
    var doseAmount: Double
    var doseUnit: String
    var takenAt: Date
    var halfLifeHours: Double?
    var route: String
    var notes: String
}

struct LevelModelPoint: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var time: Date
    var estimatedActiveAmount: Double
    var relativeLevelPercent: Double

    init(id: String = UUID().uuidString, time: Date, estimatedActiveAmount: Double, relativeLevelPercent: Double) {
        self.id = id
        self.time = time
        self.estimatedActiveAmount = estimatedActiveAmount
        self.relativeLevelPercent = relativeLevelPercent
    }
}

struct LevelModel: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var compoundName: String
    var protocolId: String
    var generatedAt: Date
    var halfLifeHours: Double
    var doseUnit: String
    var points: [LevelModelPoint]
}

enum LevelModelConfidence: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case medium
    case high

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct BloodTestLevelContext: Identifiable, Equatable, Hashable, Sendable {
    var id: String { protocolId }
    var protocolId: String
    var compoundName: String
    var estimatedActiveAmount: Double?
    var relativeLevelPercent: Double?
    var doseUnit: String
    var lastDoseAt: Date?
    var hoursSinceLastDose: Double?
    var confidence: LevelModelConfidence
    var reason: String
}

struct CompoundPharmacokineticProfile: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var aliases: [String]
    var category: ProtocolCategory
    var halfLifeHours: Double?
    var onsetHours: Double?
    var peakHours: Double?
    var steadyStateMultiplier: Double
    var administrationRoute: String
    var unit: String
    var commonDosingUnits: [String]
    var storageConditions: String
    var sourceNote: String

    var hasHalfLifeData: Bool {
        halfLifeHours.map { $0 > 0 } ?? false
    }
}

struct ActiveLevelSummary: Equatable, Sendable {
    var protocolId: String
    var compoundName: String
    var unit: String
    var currentActiveAmount: Double?
    var peakAmount: Double?
    var troughAmount: Double?
    var averageAmount: Double?
    var percentageRemaining: Double?
    var estimatedClearanceDate: Date?
    var estimatedSteadyStateDate: Date?
    var steadyStateAchieved: Bool
    var accumulationFactor: Double?
    var nextDeclineDate: Date?
    var activeDays: Int
    var missedDoses: Int
    var adherenceScore: Double?
    var reason: String?
}
