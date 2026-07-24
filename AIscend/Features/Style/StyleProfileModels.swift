//
//  StyleProfileModels.swift
//  AIscend
//

import Foundation

struct UserPhenotype: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let scanId: String
    let createdAt: Date

    let faceShape: String?
    let skinTone: String?
    let undertone: String?
    let contrastLevel: String?
    let saturationLevel: String?
    let seasonalPalette: String?

    let eyeColor: String?
    let hairColor: String?
    let eyebrowColor: String?
    let facialHairColor: String?
    let apparentAge: Int?

    let jawDefinition: String?
    let cheekboneProminence: String?
    let facialProportions: String?

    var hasStyleSignals: Bool {
        [
            faceShape,
            skinTone,
            undertone,
            contrastLevel,
            saturationLevel,
            seasonalPalette,
            eyeColor,
            hairColor,
            eyebrowColor,
            jawDefinition,
            cheekboneProminence,
            facialProportions
        ].contains { $0?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
    }
}

enum RecommendationPriority: String, Codable, CaseIterable, Sendable {
    case high
    case medium
    case low

    var label: String { rawValue.capitalized }
}

struct StyleRecommendationItem: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let explanation: String
    let priority: RecommendationPriority
    let relevantAttribute: String?
}

struct StyleColorSwatch: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let hex: String
}

struct StyleRecommendations: Codable, Equatable, Sendable {
    let generatedAt: Date
    let scanId: String
    let summary: String
    let paletteSwatches: [StyleColorSwatch]
    let bestColors: [StyleRecommendationItem]
    let avoidColors: [StyleRecommendationItem]
    let clothing: [StyleRecommendationItem]
    let hairstyles: [StyleRecommendationItem]
    let facialHair: [StyleRecommendationItem]
    let accessories: [StyleRecommendationItem]
    let photography: [StyleRecommendationItem]

    func isStale(comparedWith latestScanId: String) -> Bool {
        scanId != latestScanId
    }
}

enum StyleProfileLoadingState: Equatable, Sendable {
    case idle
    case loading
    case showingCache
    case generating
    case ready
    case empty
    case error
}

enum ScanStyleProfileCompletion: Sendable {
    case succeeded
    case failed
    case cancelled
}
