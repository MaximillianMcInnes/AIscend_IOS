//
//  ProtocolTrackerFirestoreSupport.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseCore)
import FirebaseCore
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum ProtocolTrackerFirestoreCollection: String {
    case protocols
    case doseLogs = "logs"
    case inventoryItems = "inventory"
    case reminders
    case settings
    case metrics
    case bloodTests
    case bloodworkResults = "bloodwork_results"
    case documents
    case journalEntries = "journal_entries"
    case activeLevelSnapshots = "active_level_snapshots"
    case levelModels
    case peptides
}

enum ProtocolTrackerFirestoreCodec {
    static func normalizedUserID(_ userID: String?) -> String? {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    static func string(_ key: String, in data: [String: Any], default defaultValue: String = "") -> String {
        data[key] as? String ?? defaultValue
    }

    static func double(_ key: String, in data: [String: Any], default defaultValue: Double = 0) -> Double {
        if let value = data[key] as? Double { return value }
        if let value = data[key] as? Int { return Double(value) }
        if let value = data[key] as? NSNumber { return value.doubleValue }
        if let value = data[key] as? String, let parsed = Double(value) { return parsed }
        return defaultValue
    }

    static func int(_ key: String, in data: [String: Any], default defaultValue: Int = 0) -> Int {
        if let value = data[key] as? Int { return value }
        if let value = data[key] as? NSNumber { return value.intValue }
        if let value = data[key] as? String, let parsed = Int(value) { return parsed }
        return defaultValue
    }

    static func optionalDouble(_ key: String, in data: [String: Any]) -> Double? {
        guard data[key] != nil else { return nil }
        return double(key, in: data)
    }

    static func stringArray(_ key: String, in data: [String: Any]) -> [String] {
        data[key] as? [String] ?? []
    }

    static func intArray(_ key: String, in data: [String: Any]) -> [Int] {
        if let values = data[key] as? [Int] {
            return values
        }

        if let values = data[key] as? [NSNumber] {
            return values.map(\.intValue)
        }

        return []
    }

    static func dictionaryArray(_ key: String, in data: [String: Any]) -> [[String: Any]] {
        data[key] as? [[String: Any]] ?? []
    }

    static func date(_ key: String, in data: [String: Any], default defaultValue: Date = .now) -> Date {
        if let value = data[key] as? Date { return value }
        if let value = data[key] as? TimeInterval { return Date(timeIntervalSince1970: value) }
        if let value = data[key] as? String {
            return ISO8601DateFormatter().date(from: value) ?? defaultValue
        }

        #if canImport(FirebaseFirestore)
        if let value = data[key] as? Timestamp {
            return value.dateValue()
        }
        #endif

        return defaultValue
    }

    static func optionalDate(_ key: String, in data: [String: Any]) -> Date? {
        guard data[key] != nil else { return nil }
        return date(key, in: data)
    }

    static func url(_ key: String, in data: [String: Any]) -> URL? {
        guard let raw = data[key] as? String else { return nil }
        return URL(string: raw)
    }

    #if canImport(FirebaseFirestore)
    static var canUseFirestore: Bool {
        #if canImport(FirebaseCore)
        return FirebaseApp.app() != nil
        #else
        return true
        #endif
    }

    static func collection(userID: String, _ collection: ProtocolTrackerFirestoreCollection) -> CollectionReference {
        Firestore.firestore()
            .collection("users")
            .document(userID)
            .collection(collection.rawValue)
    }

    static func publicCollection(_ collection: ProtocolTrackerFirestoreCollection) -> CollectionReference {
        Firestore.firestore()
            .collection(collection.rawValue)
    }

    static var serverTimestamp: Any {
        FieldValue.serverTimestamp()
    }

    static func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ProtocolTrackerFirestoreError.emptySnapshot)
                }
            }
        }
    }

    static func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ProtocolTrackerFirestoreError.emptySnapshot)
                }
            }
        }
    }

    static func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool = true) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    static func updateData(_ data: [String: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.updateData(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    static func deleteDocument(_ reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
    #endif
}

enum ProtocolTrackerFirestoreError: Error {
    case emptySnapshot
}
