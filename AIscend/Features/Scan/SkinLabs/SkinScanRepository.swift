//
//  SkinScanRepository.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum SkinScanPersistenceSchema {
    static let usersCollection = "Users"
    static let scansSubcollection = "skinScans"
    static let schemaVersion = 1
}

protocol SkinScanRepositoryProtocol: Sendable {
    func saveScan(_ scan: SavedSkinScan) async throws
    func fetchScan(id: String) async throws -> SavedSkinScan?
    func fetchLatestScan() async throws -> SavedSkinScan?
    func fetchPreviousScan(before date: Date) async throws -> SavedSkinScan?
    func fetchScanHistory(limit: Int) async throws -> [SavedSkinScan]
    func observeScanHistory(limit: Int) -> AsyncThrowingStream<[SavedSkinScan], Error>
    func deleteScan(id: String) async throws
}

enum SkinScanRepositoryError: LocalizedError, Equatable, Sendable {
    case notAuthenticated
    case invalidScanID
    case firebaseUnavailable
    case unreadableDocument

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: "Sign in to sync Skin Labs scans."
        case .invalidScanID: "This skin scan has an invalid identifier."
        case .firebaseUnavailable: "Skin Labs cloud storage is not configured in this build."
        case .unreadableDocument: "A saved skin scan could not be read."
        }
    }
}

final class FirestoreSkinScanRepository: SkinScanRepositoryProtocol, @unchecked Sendable {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let legacyRepository: ScanResultsRepositoryProtocol
    private let legacyDeletionStore = SkinScanLegacyDeletionStore.shared

    #if canImport(FirebaseFirestore)
    private let firestore: Firestore
    #endif

    init(legacyRepository: ScanResultsRepositoryProtocol = ScanResultsRepository()) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
        self.legacyRepository = legacyRepository

        #if canImport(FirebaseFirestore)
        self.firestore = Firestore.firestore()
        #endif
    }

    func saveScan(_ scan: SavedSkinScan) async throws {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        guard Self.isValidDocumentID(scan.scanID) else { throw SkinScanRepositoryError.invalidScanID }

        let authenticatedScan = scan.replacingUserUID(uid)
        var data = try encodedDictionary(for: authenticatedScan)
        data["schemaVersion"] = SkinScanPersistenceSchema.schemaVersion
        data["scanID"] = authenticatedScan.scanID
        data["userUID"] = uid
        data["ownerUid"] = uid
        data["createdAt"] = authenticatedScan.createdAt
        data["updatedAt"] = FieldValue.serverTimestamp()

        try await setData(
            data,
            on: scansCollection(uid: uid).document(authenticatedScan.scanID),
            merge: true
        )
        await legacyDeletionStore.restore(scanID: authenticatedScan.scanID, uid: uid)
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }

    func fetchScan(id: String) async throws -> SavedSkinScan? {
        guard Self.isValidDocumentID(id) else { throw SkinScanRepositoryError.invalidScanID }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        let snapshot = try await getDocument(scansCollection(uid: uid).document(id))
        if snapshot.exists {
            return try decodedScan(documentID: snapshot.documentID, data: snapshot.data() ?? [:], authenticatedUID: uid)
        }
        return try await legacyHistory(uid: uid, limit: 100).first { $0.scanID == id }
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }

    func fetchLatestScan() async throws -> SavedSkinScan? {
        try await fetchScanHistory(limit: 1).first
    }

    func fetchPreviousScan(before date: Date) async throws -> SavedSkinScan? {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        let query = scansCollection(uid: uid)
            .whereField("createdAt", isLessThan: date)
            .order(by: "createdAt", descending: true)
            .limit(to: 1)
        let remote = try await getDocuments(query).documents.compactMap {
            try? decodedScan(documentID: $0.documentID, data: $0.data(), authenticatedUID: uid)
        }.first
        let legacy = try await legacyHistory(uid: uid, limit: 100).first { $0.createdAt < date }
        return [remote, legacy].compactMap { $0 }.max { $0.createdAt < $1.createdAt }
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }

    func fetchScanHistory(limit: Int) async throws -> [SavedSkinScan] {
        guard limit > 0 else { return [] }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        let snapshot = try await getDocuments(
            scansCollection(uid: uid)
                .order(by: "createdAt", descending: true)
                .limit(to: limit)
        )
        let remote = snapshot.documents.compactMap {
            try? decodedScan(documentID: $0.documentID, data: $0.data(), authenticatedUID: uid)
        }
        let legacy = try await legacyHistory(uid: uid, limit: limit)
        return Array(Self.merged(remote + legacy).prefix(limit))
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }

    func observeScanHistory(limit: Int) -> AsyncThrowingStream<[SavedSkinScan], Error> {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard let uid = Auth.auth().currentUser?.uid else {
            return AsyncThrowingStream { $0.finish(throwing: SkinScanRepositoryError.notAuthenticated) }
        }

        return AsyncThrowingStream { continuation in
            let registration = scansCollection(uid: uid)
                .order(by: "createdAt", descending: true)
                .limit(to: max(limit, 1))
                .addSnapshotListener { [weak self] snapshot, error in
                    if let error {
                        continuation.finish(throwing: error)
                        return
                    }
                    guard let self, let snapshot else {
                        continuation.yield([])
                        return
                    }
                    let scans = snapshot.documents.compactMap {
                        try? self.decodedScan(documentID: $0.documentID, data: $0.data(), authenticatedUID: uid)
                    }
                    Task {
                        // Preserve readable pre-Skin-Labs scan records when the live
                        // Firestore listener emits, instead of replacing history with
                        // only documents from the new subcollection.
                        let legacy = (try? await self.legacyHistory(uid: uid, limit: max(limit, 1))) ?? []
                        continuation.yield(Array(Self.merged(scans + legacy).prefix(max(limit, 1))))
                    }
                }
            continuation.onTermination = { _ in registration.remove() }
        }
        #else
        return AsyncThrowingStream { $0.finish(throwing: SkinScanRepositoryError.firebaseUnavailable) }
        #endif
    }

    func deleteScan(id: String) async throws {
        guard Self.isValidDocumentID(id) else { throw SkinScanRepositoryError.invalidScanID }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        try await delete(scansCollection(uid: uid).document(id))
        await legacyDeletionStore.markDeleted(scanID: id, uid: uid)
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }
}

private extension FirestoreSkinScanRepository {
    static func isValidDocumentID(_ id: String) -> Bool {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.contains("/")
    }

    static func merged(_ scans: [SavedSkinScan]) -> [SavedSkinScan] {
        var byID: [String: SavedSkinScan] = [:]
        for scan in scans {
            if let existing = byID[scan.scanID] {
                byID[scan.scanID] = existing.createdAt >= scan.createdAt ? existing : scan
            } else {
                byID[scan.scanID] = scan
            }
        }
        return byID.values.sorted { $0.createdAt > $1.createdAt }
    }

    func encodedDictionary(for scan: SavedSkinScan) throws -> [String: Any] {
        let data = try encoder.encode(scan)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SkinScanRepositoryError.unreadableDocument
        }
        return object
    }

    func legacyHistory(uid: String, limit: Int) async throws -> [SavedSkinScan] {
        let records = await legacyRepository.loadPersistedArchive()
        let deletedScanIDs = await legacyDeletionStore.deletedScanIDs(uid: uid)
        return records.compactMap {
            SkinAnalysisResponseMapper.savedScan(from: $0, authenticatedUserUID: uid)
        }
        .filter { !deletedScanIDs.contains($0.scanID) }
        .sorted { $0.createdAt > $1.createdAt }
        .prefix(limit)
        .map { $0 }
    }

    #if canImport(FirebaseAuth)
    func authenticatedUserID() throws -> String {
        guard let uid = Auth.auth().currentUser?.uid,
              !uid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw SkinScanRepositoryError.notAuthenticated }
        return uid
    }
    #endif

    #if canImport(FirebaseFirestore)
    func scansCollection(uid: String) -> CollectionReference {
        firestore
            .collection(SkinScanPersistenceSchema.usersCollection)
            .document(uid)
            .collection(SkinScanPersistenceSchema.scansSubcollection)
    }

    func decodedScan(documentID: String, data: [String: Any], authenticatedUID: String) throws -> SavedSkinScan {
        let jsonObject = Self.jsonCompatible(data)
        guard JSONSerialization.isValidJSONObject(jsonObject) else {
            throw SkinScanRepositoryError.unreadableDocument
        }
        let jsonData = try JSONSerialization.data(withJSONObject: jsonObject)
        if let scan = try? decoder.decode(SavedSkinScan.self, from: jsonData) {
            return scan.replacingUserUID(authenticatedUID)
        }

        if let response = try? decoder.decode(SkinAnalysisResponse.self, from: jsonData),
           let scan = SkinAnalysisResponseMapper.savedScan(
               from: response,
               authenticatedUserUID: authenticatedUID,
               fallbackScanID: documentID,
               fallbackDate: Self.date(from: data["createdAt"]),
               source: "firestore-history"
           ) {
            return scan
        }
        throw SkinScanRepositoryError.unreadableDocument
    }

    static func jsonCompatible(_ value: Any) -> Any {
        if let timestamp = value as? Timestamp {
            return ISO8601DateFormatter().string(from: timestamp.dateValue())
        }
        if let date = value as? Date {
            return ISO8601DateFormatter().string(from: date)
        }
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues(jsonCompatible)
        }
        if let array = value as? [Any] {
            return array.map(jsonCompatible)
        }
        if value is NSNull || value is String || value is NSNumber { return value }
        return String(describing: value)
    }

    static func date(from value: Any?) -> Date? {
        if let timestamp = value as? Timestamp { return timestamp.dateValue() }
        if let date = value as? Date { return date }
        if let string = value as? String { return ISO8601DateFormatter().date(from: string) }
        return nil
    }

    func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { continuation in
            reference.setData(data, merge: merge) { error in
                error.map { continuation.resume(throwing: $0) } ?? continuation.resume(returning: ())
            }
        }
    }

    func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument { snapshot, error in
                if let error { continuation.resume(throwing: error) }
                else if let snapshot { continuation.resume(returning: snapshot) }
                else { continuation.resume(throwing: SkinScanRepositoryError.unreadableDocument) }
            }
        }
    }

    func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error { continuation.resume(throwing: error) }
                else if let snapshot { continuation.resume(returning: snapshot) }
                else { continuation.resume(throwing: SkinScanRepositoryError.unreadableDocument) }
            }
        }
    }

    func delete(_ reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { continuation in
            reference.delete { error in
                error.map { continuation.resume(throwing: $0) } ?? continuation.resume(returning: ())
            }
        }
    }
    #endif
}

private actor SkinScanLegacyDeletionStore {
    static let shared = SkinScanLegacyDeletionStore()

    private let defaults = UserDefaults.standard
    private let keyPrefix = "aiscend.skinLabs.deletedLegacyScanIDs.v1."

    func deletedScanIDs(uid: String) -> Set<String> {
        Set(defaults.stringArray(forKey: keyPrefix + uid) ?? [])
    }

    func markDeleted(scanID: String, uid: String) {
        var values = deletedScanIDs(uid: uid)
        values.insert(scanID)
        defaults.set(Array(values).sorted(), forKey: keyPrefix + uid)
    }

    func restore(scanID: String, uid: String) {
        var values = deletedScanIDs(uid: uid)
        guard values.remove(scanID) != nil else { return }
        defaults.set(Array(values).sorted(), forKey: keyPrefix + uid)
    }
}
