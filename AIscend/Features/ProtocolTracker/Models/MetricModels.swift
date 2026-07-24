//
//  MetricModels.swift
//  AIscend
//

import Foundation

enum MetricType: String, Codable, CaseIterable, Identifiable, Sendable {
    case weight
    case waist
    case hunger
    case appetite
    case nausea
    case mood
    case energy
    case focus
    case sleep
    case soreness
    case skinScore
    case water
    case electrolytes
    case gymPerformance
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .skinScore:
            "Skin Score"
        case .gymPerformance:
            "Gym Performance"
        default:
            rawValue.capitalized
        }
    }
}

struct Metric: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var type: MetricType
    var value: Double
    var unit: String
    var loggedAt: Date
    var protocolId: String?
    var notes: String

    var valueLabel: String {
        "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
    }
}
