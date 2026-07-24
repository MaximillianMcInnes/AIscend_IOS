//
//  BloodworkModels.swift
//  AIscend
//

import Foundation

enum BloodworkStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case normal
    case high
    case flaggedForReview

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flaggedForReview:
            "Flagged for review"
        default:
            rawValue.capitalized
        }
    }
}

enum BloodworkCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case hormones
    case lipids
    case liver
    case kidney
    case thyroid
    case bloodCount
    case glucoseInsulin
    case inflammation
    case vitaminsMinerals
    case performanceRecovery
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hormones:
            "Hormones"
        case .lipids:
            "Lipids"
        case .liver:
            "Liver"
        case .kidney:
            "Kidney"
        case .thyroid:
            "Thyroid"
        case .bloodCount:
            "Blood Count"
        case .glucoseInsulin:
            "Glucose / Insulin"
        case .inflammation:
            "Inflammation"
        case .vitaminsMinerals:
            "Vitamins / Minerals"
        case .performanceRecovery:
            "Performance / Recovery"
        case .other:
            "Other"
        }
    }

    init(legacyRawValue: String) {
        switch legacyRawValue {
        case "glucose", "metabolic":
            self = .glucoseInsulin
        default:
            self = BloodworkCategory(rawValue: legacyRawValue) ?? .other
        }
    }
}

enum BloodTestFastingStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case fasted
    case notFasted = "not_fasted"
    case unknown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fasted:
            "Fasted"
        case .notFasted:
            "Not fasted"
        case .unknown:
            "Unknown"
        }
    }
}

enum BloodTestSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case manual
    case pdfUpload = "pdf_upload"
    case imageUpload = "image_upload"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .manual:
            "Manual"
        case .pdfUpload:
            "PDF upload"
        case .imageUpload:
            "Image upload"
        }
    }
}

enum BloodTestStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal
    case attention
    case criticalUnknown = "critical_unknown"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal:
            "In range"
        case .attention:
            "Attention"
        case .criticalUnknown:
            "Manual critical flag"
        }
    }
}

enum BloodMarkerFlag: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case normal
    case high
    case unknown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .low:
            "Low"
        case .normal:
            "In range"
        case .high:
            "High"
        case .unknown:
            "Needs range"
        }
    }
}

enum BloodMarkerTrend: String, Codable, CaseIterable, Identifiable, Sendable {
    case up
    case down
    case stable
    case new

    var id: String { rawValue }

    var title: String {
        switch self {
        case .up:
            "Up"
        case .down:
            "Down"
        case .stable:
            "Stable"
        case .new:
            "New"
        }
    }
}

struct BloodMarker: Codable, Equatable, Identifiable, Hashable, Sendable {
    var markerId: String
    var name: String
    var category: BloodworkCategory
    var value: Double
    var unit: String
    var referenceMin: Double?
    var referenceMax: Double?
    var referenceText: String
    var optimalMin: Double?
    var optimalMax: Double?
    var flag: BloodMarkerFlag
    var previousValue: Double?
    var trend: BloodMarkerTrend
    var percentChange: Double?
    var notes: String

    var id: String { markerId }

    var valueLabel: String {
        "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
    }

    var referenceLabel: String {
        if let referenceMin, let referenceMax {
            return "\(referenceMin.formatted(.number.precision(.fractionLength(0...2))))-\(referenceMax.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
        }

        let trimmed = referenceText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Reference range not entered" : trimmed
    }
}

struct BloodTest: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var testName: String
    var labName: String
    var testDate: Date
    var createdAt: Date
    var updatedAt: Date
    var fastingStatus: BloodTestFastingStatus
    var notes: String
    var source: BloodTestSource
    var status: BloodTestStatus
    var markers: [BloodMarker]

    var outOfRangeCount: Int {
        markers.filter { $0.flag == .low || $0.flag == .high }.count
    }

    var groupedMarkers: [BloodworkCategory: [BloodMarker]] {
        Dictionary(grouping: markers, by: \.category)
    }
}

struct BloodMarkerDefinition: Codable, Equatable, Identifiable, Hashable, Sendable {
    var markerId: String
    var name: String
    var aliases: [String]
    var category: BloodworkCategory
    var commonUnits: [String]
    var description: String
    var educationalInfo: String
    var warningText: String
    var sortOrder: Int

    var id: String { markerId }
}

struct BloodworkUploadMetadata: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var fileName: String
    var source: BloodTestSource
    var createdAt: Date
    var note: String
}

enum ProtocolDocumentType: String, Codable, CaseIterable, Identifiable, Sendable {
    case bloodwork
    case scan
    case progressPhoto
    case medicalDoc
    case inBodyScan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .progressPhoto:
            "Progress Photo"
        case .medicalDoc:
            "Medical Document"
        case .inBodyScan:
            "InBody Scan"
        default:
            rawValue.capitalized
        }
    }
}

struct BloodworkResult: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var testDate: Date
    var markerName: String
    var value: Double
    var unit: String
    var rangeLow: Double?
    var rangeHigh: Double?
    var status: BloodworkStatus
    var category: BloodworkCategory
    var documentId: String?

    var valueLabel: String {
        "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
    }

    var rangeLabel: String {
        guard let rangeLow, let rangeHigh else {
            return "Reference range unavailable"
        }

        return "\(rangeLow.formatted(.number.precision(.fractionLength(0...1))))-\(rangeHigh.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
    }

    var asBloodMarker: BloodMarker {
        let flag: BloodMarkerFlag
        switch status {
        case .low:
            flag = .low
        case .high:
            flag = .high
        case .normal:
            flag = .normal
        case .flaggedForReview:
            flag = .unknown
        }

        return BloodMarker(
            markerId: markerName.lowercased().replacingOccurrences(of: " ", with: "-"),
            name: markerName,
            category: category,
            value: value,
            unit: unit,
            referenceMin: rangeLow,
            referenceMax: rangeHigh,
            referenceText: "",
            optimalMin: nil,
            optimalMax: nil,
            flag: flag,
            previousValue: nil,
            trend: .new,
            percentChange: nil,
            notes: ""
        )
    }
}

struct ProtocolTrackerDocument: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var type: ProtocolDocumentType
    var fileUrl: URL
    var title: String
    var uploadedAt: Date
    var tags: [String]
}
