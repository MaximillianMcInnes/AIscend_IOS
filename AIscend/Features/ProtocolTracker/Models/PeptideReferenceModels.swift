//
//  PeptideReferenceModels.swift
//  AIscend
//

import Foundation

enum PeptideRegulatoryStatus: String, CaseIterable, Identifiable, Sendable {
    case approved
    case prescriptionOnly = "prescription-only"
    case researchOnly = "research-only"
    case unknown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .approved:
            "Approved"
        case .prescriptionOnly:
            "Prescription-only"
        case .researchOnly:
            "Research-only"
        case .unknown:
            "Unknown"
        }
    }
}

struct PeptideReference: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var categories: [String]
    var routes: [String]
    var tags: [String]
    var evidenceGrade: String?
    var regulatoryStatus: PeptideRegulatoryStatus
    var descriptionText: String
    var overview: String
    var effects: [String]
    var pharmacology: [String: String]
    var safety: [String]
    var dosingReference: [String]
    var references: [String]
    var halfLifeHours: Double?

    init(id: String, data: [String: Any]) {
        self.id = id
        name = Self.string("name", in: data, default: id)
        let effectsMap = data["effects"] as? [String: Any] ?? [:]
        let dosingMap = data["dosing"] as? [String: Any] ?? [:]
        let pharmacologyMap = data["pharmacology"] as? [String: Any] ?? [:]
        let referencesMap = data["references"] as? [String: Any] ?? [:]
        categories = Self.uniqueStrings(
            Self.stringArray("categories", in: data)
                + Self.stringArray("research_categories", in: data).map(Self.humanizedLabel)
                + Self.stringArray("researchCategories", in: data).map(Self.humanizedLabel)
                + Self.stringArray("subcategory", in: data).map(Self.humanizedLabel)
                + Self.stringArray("subcategories", in: data).map(Self.humanizedLabel)
                + Self.stringArray("peptide_type", in: data).map(Self.humanizedLabel)
        )
        routes = Self.uniqueStrings(
            Self.stringArray("routes", in: data)
                + Self.stringArray("routes", in: dosingMap)
        )
        tags = Self.uniqueStrings(
            Self.stringArray("tags", in: data)
                + Self.stringArray("aliases", in: data)
                + Self.stringArray("common_names", in: data)
        )
        evidenceGrade = Self.optionalString("evidence_grade", in: referencesMap)
            ?? Self.optionalString("evidenceGrade", in: referencesMap)
            ?? Self.optionalString("evidence_grade", in: data)
            ?? Self.optionalString("evidenceGrade", in: data)
        regulatoryStatus = Self.status(from: data)
        descriptionText = Self.firstString(
            [
                Self.optionalString("description", in: data),
                Self.optionalString("short_description", in: data),
                Self.optionalString("shortDescription", in: data)
            ],
            default: ""
        )
        overview = Self.firstString(
            [
                Self.optionalString("overview", in: data),
                Self.optionalString("summary", in: data),
                descriptionText.isEmpty ? nil : descriptionText,
                Self.optionalString("pharmacology_summary", in: pharmacologyMap),
                Self.stringArray("mechanism_of_action", in: pharmacologyMap).first
            ],
            default: ""
        )
        effects = Self.uniqueStrings(
            Self.stringArray("effects", in: data)
                + Self.stringArray("primary_effects", in: effectsMap).map(Self.humanizedLabel)
                + Self.stringArray("secondary_effects", in: effectsMap).map(Self.humanizedLabel)
                + Self.stringArray("research_applications", in: effectsMap).map(Self.humanizedLabel)
        )
        pharmacology = Self.stringMap("pharmacology", in: data)
        safety = Self.uniqueStrings(
            Self.stringArray("safety", in: data)
                + Self.stringArray("warnings", in: data["safety"] as? [String: Any] ?? [:])
                + Self.stringArray("common_side_effects", in: data["safety"] as? [String: Any] ?? [:])
                + Self.stringArray("serious_risks", in: data["safety"] as? [String: Any] ?? [:])
                + Self.stringArray("contraindications", in: data["safety"] as? [String: Any] ?? [:])
                + Self.stringArray("monitoring", in: data["safety"] as? [String: Any] ?? [:])
        )
        dosingReference = Self.uniqueStrings(
            Self.stringArray("dosing", in: data)
                + Self.stringArray("dosing_reference", in: data)
                + Self.stringArray("reference_dosing", in: data)
                + Self.stringArray("common_research_ranges", in: dosingMap)
                + Self.stringArray("cycle_length", in: dosingMap)
                + Self.stringArray("frequency", in: dosingMap)
                + Self.stringArray("reconstitution_notes", in: dosingMap)
                + Self.stringArray("timing_notes", in: dosingMap)
        )
        references = Self.referenceStrings(from: data["references"])
        halfLifeHours = Self.double("half_life_hours", in: data)
            ?? Self.double("halfLifeHours", in: data)
            ?? Self.double("half_life_hours", in: data["pharmacology"] as? [String: Any] ?? [:])
            ?? Self.double("halfLifeHours", in: data["pharmacology"] as? [String: Any] ?? [:])
    }

    private static func status(from data: [String: Any]) -> PeptideRegulatoryStatus {
        if let object = data["regulatory_status"] as? [String: Any] {
            if bool("research_only", in: object) { return .researchOnly }
            if bool("prescription_only", in: object) { return .prescriptionOnly }
            if bool("fda_approved", in: object) { return .approved }
        }

        let raw = optionalString("regulatory_status", in: data)
            ?? optionalString("regulatoryStatus", in: data)
            ?? optionalString("status", in: data)
            ?? ""
        let normalized = raw
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if normalized.contains("research") {
            return .researchOnly
        }

        if normalized.contains("prescription") || normalized.contains("rx") {
            return .prescriptionOnly
        }

        if normalized.contains("approved") {
            return .approved
        }

        return .unknown
    }

    private static func string(_ key: String, in data: [String: Any], default defaultValue: String = "") -> String {
        optionalString(key, in: data) ?? defaultValue
    }

    private static func optionalString(_ key: String, in data: [String: Any]) -> String? {
        if let value = data[key] as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        return nil
    }

    private static func stringArray(_ key: String, in data: [String: Any]) -> [String] {
        if let values = data[key] as? [String] {
            return cleanStrings(values)
        }

        if let values = data[key] as? [Any] {
            return cleanStrings(values.compactMap { value in
                if let string = value as? String { return string }
                if let number = value as? NSNumber { return number.stringValue }
                return nil
            })
        }

        if let value = optionalString(key, in: data) {
            return value
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        return []
    }

    private static func stringMap(_ key: String, in data: [String: Any]) -> [String: String] {
        guard let object = data[key] as? [String: Any] else {
            return [:]
        }

        return object.reduce(into: [String: String]()) { partialResult, element in
            if let string = element.value as? String {
                partialResult[element.key] = string
            } else if let number = element.value as? NSNumber {
                partialResult[element.key] = number.stringValue
            } else {
                let values = stringArray(element.key, in: object)
                if !values.isEmpty {
                    partialResult[element.key] = values.joined(separator: ", ")
                }
            }
        }
    }

    private static func double(_ key: String, in data: [String: Any]) -> Double? {
        if let value = data[key] as? Double { return value }
        if let value = data[key] as? NSNumber { return value.doubleValue }
        if let value = data[key] as? String { return Double(value) }
        return nil
    }

    private static func bool(_ key: String, in data: [String: Any]) -> Bool {
        if let value = data[key] as? Bool { return value }
        if let value = data[key] as? NSNumber { return value.boolValue }
        if let value = data[key] as? String {
            return ["true", "yes", "1"].contains(value.lowercased())
        }
        return false
    }

    private static func cleanStrings(_ values: [String]) -> [String] {
        values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func uniqueStrings(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return cleanStrings(values).filter { value in
            seen.insert(value.lowercased()).inserted
        }
    }

    private static func humanizedLabel(_ value: String) -> String {
        let protected = value.replacingOccurrences(of: "GLP-1", with: "GLPONE")
        let words = protected
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .map { word in
                let raw = String(word)
                if raw.uppercased() == raw, raw.count <= 6 {
                    return raw
                }
                return raw.prefix(1).uppercased() + raw.dropFirst().lowercased()
            }
            .joined(separator: " ")
        return words.replacingOccurrences(of: "GLPONE", with: "GLP-1")
    }

    private static func firstString(_ values: [String?], default defaultValue: String) -> String {
        values
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? defaultValue
    }

    private static func referenceStrings(from value: Any?) -> [String] {
        if let strings = value as? [String] {
            return uniqueStrings(strings)
        }

        guard let object = value as? [String: Any] else {
            return []
        }

        let sourceValues = object["sources"] as? [Any] ?? []
        let sources = sourceValues.compactMap { source -> String? in
            guard let source = source as? [String: Any] else { return nil }
            let title = optionalString("title", in: source)
            let url = optionalString("url", in: source)
            let year = intString("year", in: source)
            return firstString(
                [
                    title.map { title in
                        if let year {
                            return "\(title) (\(year))"
                        }
                        return title
                    },
                    url
                ],
                default: ""
            )
        }
        return uniqueStrings(sources + stringArray("sources", in: object))
    }

    private static func intString(_ key: String, in data: [String: Any]) -> String? {
        if let value = data[key] as? Int { return String(value) }
        if let value = data[key] as? NSNumber { return value.stringValue }
        return optionalString(key, in: data)
    }
}

struct WellbeingLog: Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var protocolId: String?
    var peptideId: String?
    var ratings: [String: Int]
    var sideEffects: [String]
    var notes: String
    var loggedAt: Date
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        userId: String,
        protocolId: String? = nil,
        peptideId: String? = nil,
        ratings: [String: Int],
        sideEffects: [String],
        notes: String,
        loggedAt: Date = .now,
        createdAt: Date = .now
    ) {
        self.id = id
        self.userId = userId
        self.protocolId = protocolId
        self.peptideId = peptideId
        self.ratings = ratings
        self.sideEffects = sideEffects
        self.notes = notes
        self.loggedAt = loggedAt
        self.createdAt = createdAt
    }

    init?(firestoreID: String, data: [String: Any]) {
        guard ProtocolTrackerFirestoreCodec.string("type", in: data) == "wellbeing" else {
            return nil
        }

        let rawRatings = data["ratings"] as? [String: Any] ?? [:]
        let ratings = rawRatings.reduce(into: [String: Int]()) { partialResult, element in
            if let number = element.value as? NSNumber {
                partialResult[element.key] = min(max(number.intValue, 1), 10)
            } else if let int = element.value as? Int {
                partialResult[element.key] = min(max(int, 1), 10)
            }
        }

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            protocolId: data["protocolId"] as? String,
            peptideId: data["peptideId"] as? String,
            ratings: ratings,
            sideEffects: ProtocolTrackerFirestoreCodec.stringArray("sideEffects", in: data),
            notes: ProtocolTrackerFirestoreCodec.string("notes", in: data),
            loggedAt: ProtocolTrackerFirestoreCodec.date("loggedAt", in: data),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "protocolId": protocolId as Any,
            "peptideId": peptideId as Any,
            "type": "wellbeing",
            "ratings": ratings,
            "sideEffects": sideEffects,
            "notes": notes,
            "loggedAt": loggedAt,
            "createdAt": createdAt
        ]
    }
}
