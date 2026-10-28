//
//  RatioBattleArchiveRepository.swift
//  AIscend
//

import CryptoKit
import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

protocol RatioBattleArchiveRepositoryProtocol: Sendable {
    /// Battles already stored on this device. Must not touch the network.
    func loadCached(scopeID: String) async -> [ArchivedRatioBattleRecord]
    func load(scopeID: String) async throws -> [ArchivedRatioBattleRecord]
    func save(_ records: [ArchivedRatioBattleRecord], scopeID: String) async throws
}

extension RatioBattleArchiveRepositoryProtocol {
    func loadCached(scopeID: String) async -> [ArchivedRatioBattleRecord] { [] }
}

enum MogBattlePersistenceSchema {
    static let collectionName = "MogBattles"
    static let recordType = "mog-battle"
    static let version = 1

    static func documentData(
        for record: ArchivedRatioBattleRecord,
        ownerUID: String,
        updatedAt: Date
    ) throws -> [String: Any] {
        let encodedResult = try JSONEncoder().encode(record.result)
        guard let resultObject = try JSONSerialization.jsonObject(with: encodedResult) as? [String: Any] else {
            throw MogBattlePersistenceError.invalidResult
        }

        return [
            "schemaVersion": version,
            "recordType": recordType,
            "id": record.id,
            "battleId": record.id,
            "ownerUid": ownerUID,
            "uid": ownerUID,
            "userId": ownerUID,
            "createdAt": record.createdAt,
            "updatedAt": updatedAt,
            "personAName": record.personAName,
            "personBName": record.personBName,
            "result": resultObject,
            "winner": record.result.summary.overallWinner.rawValue
        ]
    }

    static func record(
        from object: [String: Any],
        documentID: String
    ) -> ArchivedRatioBattleRecord? {
        let resultCandidates = [
            object["result"],
            object["ratioBattleResult"],
            object["ratio_battle_result"],
            object["battleResult"]
        ]

        let decoder = JSONDecoder()
        let result = resultCandidates.lazy.compactMap { candidate -> RatioBattleResult? in
            guard let candidate else { return nil }
            if let string = candidate as? String,
               let data = string.data(using: .utf8) {
                return try? decoder.decode(RatioBattleResult.self, from: data)
            }
            guard JSONSerialization.isValidJSONObject(candidate),
                  let data = try? JSONSerialization.data(withJSONObject: candidate) else {
                return nil
            }
            return try? decoder.decode(RatioBattleResult.self, from: data)
        }.first

        guard let result else {
            return nil
        }

        let id = stringValue(for: ["id", "battleId", "battleID"], in: object) ?? documentID
        let personAName = stringValue(
            for: ["personAName", "person1Name", "challengerAName"],
            in: object
        ) ?? "Person A"
        let personBName = stringValue(
            for: ["personBName", "person2Name", "challengerBName"],
            in: object
        ) ?? "Person B"

        return ArchivedRatioBattleRecord(
            id: id,
            createdAt: dateValue(
                for: ["createdAt", "savedAt", "updatedAt"],
                in: object
            ) ?? .distantPast,
            personAName: personAName,
            personBName: personBName,
            result: result,
            personAPhotoData: nil,
            personBPhotoData: nil
        )
    }

    private static func stringValue(
        for keys: [String],
        in object: [String: Any]
    ) -> String? {
        keys.lazy.compactMap { key in
            guard let string = object[key] as? String else { return nil }
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }.first
    }

    private static func dateValue(
        for keys: [String],
        in object: [String: Any]
    ) -> Date? {
        for key in keys {
            if let date = object[key] as? Date {
                return date
            }
            if let interval = object[key] as? TimeInterval {
                return Date(timeIntervalSince1970: interval)
            }
            if let string = object[key] as? String,
               let date = ISO8601DateFormatter().date(from: string) {
                return date
            }
        }
        return nil
    }
}

private enum MogBattlePersistenceError: Error {
    case invalidResult
    case missingSnapshot
}

actor RatioBattleArchiveRepository: RatioBattleArchiveRepositoryProtocol {
    private let directory: URL
    private let fileManager: FileManager
    private let remoteSyncEnabled: Bool

    #if canImport(FirebaseFirestore)
    private let firestore: Firestore?
    #endif

    init(
        directory: URL? = nil,
        fileManager: FileManager = .default,
        remoteSyncEnabled: Bool? = nil
    ) {
        self.fileManager = fileManager
        self.directory = directory ?? Self.defaultDirectory(fileManager: fileManager)
        self.remoteSyncEnabled = remoteSyncEnabled ?? (directory == nil)
        #if canImport(FirebaseFirestore)
        self.firestore = self.remoteSyncEnabled ? Firestore.firestore() : nil
        #endif
    }

    func loadCached(scopeID: String) async -> [ArchivedRatioBattleRecord] {
        (try? loadLocal(scopeID: scopeID)).map(PreviousBattlesSortMode.newest.sorted) ?? []
    }

    func load(scopeID: String) async throws -> [ArchivedRatioBattleRecord] {
        let localRecords = try loadLocal(scopeID: scopeID)

        #if canImport(FirebaseFirestore)
        guard remoteSyncEnabled, let firestore else {
            return localRecords
        }

        do {
            let remoteRecords = try await loadRemote(scopeID: scopeID, firestore: firestore)
            let merged = mergedRecords(localRecords + remoteRecords)
            try saveLocal(merged, scopeID: scopeID)
            return merged
        } catch {
            guard localRecords.isEmpty else {
                return localRecords
            }
            throw error
        }
        #else
        return localRecords
        #endif
    }

    func save(_ records: [ArchivedRatioBattleRecord], scopeID: String) async throws {
        try saveLocal(records, scopeID: scopeID)

        #if canImport(FirebaseFirestore)
        guard remoteSyncEnabled, let firestore else {
            return
        }
        try await saveRemote(records, scopeID: scopeID, firestore: firestore)
        #endif
    }

    private func loadLocal(scopeID: String) throws -> [ArchivedRatioBattleRecord] {
        let url = fileURL(scopeID: scopeID)
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        let decoder = PropertyListDecoder()
        return try decoder.decode([ArchivedRatioBattleRecord].self, from: data)
    }

    private func saveLocal(
        _ records: [ArchivedRatioBattleRecord],
        scopeID: String
    ) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(records)
        try data.write(to: fileURL(scopeID: scopeID), options: [.atomic, .completeFileProtection])
    }

    private func mergedRecords(
        _ records: [ArchivedRatioBattleRecord]
    ) -> [ArchivedRatioBattleRecord] {
        var recordsByID: [String: ArchivedRatioBattleRecord] = [:]
        for record in records {
            guard let existing = recordsByID[record.id] else {
                recordsByID[record.id] = record
                continue
            }

            let preferred = record.createdAt >= existing.createdAt ? record : existing
            let fallback = record.createdAt >= existing.createdAt ? existing : record
            recordsByID[record.id] = ArchivedRatioBattleRecord(
                id: preferred.id,
                createdAt: preferred.createdAt,
                personAName: preferred.personAName,
                personBName: preferred.personBName,
                result: preferred.result,
                personAPhotoData: preferred.personAPhotoData ?? fallback.personAPhotoData,
                personBPhotoData: preferred.personBPhotoData ?? fallback.personBPhotoData
            )
        }
        return PreviousBattlesSortMode.newest.sorted(Array(recordsByID.values))
    }

    private func fileURL(scopeID: String) -> URL {
        let digest = SHA256.hash(data: Data(scopeID.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("ratio-battles-\(digest).plist", isDirectory: false)
    }

    private static func defaultDirectory(fileManager: FileManager) -> URL {
        let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return root.appendingPathComponent("AIscend/RatioBattles", isDirectory: true)
    }
}

#if canImport(FirebaseFirestore)
private extension RatioBattleArchiveRepository {
    func loadRemote(
        scopeID: String,
        firestore: Firestore
    ) async throws -> [ArchivedRatioBattleRecord] {
        let collection = firestore.collection(MogBattlePersistenceSchema.collectionName)
        // Older builds wrote the owner under several field names. Query them all at once
        // rather than one after another, which cost five full round trips per load.
        let snapshots = try await withThrowingTaskGroup(of: (Bool, QuerySnapshot?).self) { group in
            group.addTask {
                (true, try await self.getDocuments(collection.whereField("ownerUid", isEqualTo: scopeID)))
            }
            for ownerField in ["uid", "userId", "userID", "ownerUID"] {
                group.addTask {
                    (false, try? await self.getDocuments(collection.whereField(ownerField, isEqualTo: scopeID)))
                }
            }
            var canonical: QuerySnapshot?
            var legacy: [QuerySnapshot] = []
            for try await (isCanonical, snapshot) in group {
                if isCanonical { canonical = snapshot } else if let snapshot { legacy.append(snapshot) }
            }
            return (canonical, legacy)
        }
        var documentsByID: [String: QueryDocumentSnapshot] = [:]
        for snapshot in snapshots.1 + [snapshots.0].compactMap({ $0 }) {
            snapshot.documents.forEach { documentsByID[$0.documentID] = $0 }
        }

        return documentsByID.values.compactMap { document in
            var object = document.data()
            for dateField in ["createdAt", "savedAt", "updatedAt"] {
                if let timestamp = object[dateField] as? Timestamp {
                    object[dateField] = timestamp.dateValue()
                }
            }
            return MogBattlePersistenceSchema.record(
                from: object,
                documentID: document.documentID
            )
        }
    }

    func saveRemote(
        _ records: [ArchivedRatioBattleRecord],
        scopeID: String,
        firestore: Firestore
    ) async throws {
        let collection = firestore.collection(MogBattlePersistenceSchema.collectionName)
        let existing = try await getDocuments(
            collection.whereField("ownerUid", isEqualTo: scopeID)
        )
        let retainedLogicalIDs = Set(records.map(\.id))
        let retainedDocumentIDs = Set(records.map { safeDocumentID(for: $0.id) })

        for record in records {
            let reference = collection.document(safeDocumentID(for: record.id))
            let data = try MogBattlePersistenceSchema.documentData(
                for: record,
                ownerUID: scopeID,
                updatedAt: .now
            )
            try await setData(data, on: reference, merge: true)
        }

        for document in existing.documents {
            let logicalID = document.data()["id"] as? String
                ?? document.data()["battleId"] as? String
                ?? document.documentID
            if !retainedLogicalIDs.contains(logicalID),
               !retainedDocumentIDs.contains(document.documentID) {
                try await delete(document.reference)
            }
        }
    }

    func safeDocumentID(for rawID: String) -> String {
        let trimmed = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else {
            return SHA256.hash(data: Data(rawID.utf8))
                .map { String(format: "%02x", $0) }
                .joined()
        }
        return trimmed
    }

    func setData(
        _ data: [String: Any],
        on reference: DocumentReference,
        merge: Bool
    ) async throws {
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

    nonisolated func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: MogBattlePersistenceError.missingSnapshot)
                }
            }
        }
    }

    func delete(_ reference: DocumentReference) async throws {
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
}
#endif
