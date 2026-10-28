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

actor SkinScanLocalStore {
    static let shared = SkinScanLocalStore()

    private struct Archive: Codable {
        var schemaVersion = 1
        var scansByUser: [String: [SavedSkinScan]] = [:]
    }

    private static let maximumScansPerUser = 100
    private let fileManager: FileManager
    private let directory: URL
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileManager: FileManager = .default, directory: URL? = nil) {
        self.fileManager = fileManager
        let base = directory
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        self.directory = base.appendingPathComponent("SkinLabs", isDirectory: true)
        self.fileURL = self.directory.appendingPathComponent("skin-scan-history-v1.json")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func save(_ scan: SavedSkinScan) throws {
        try merge([scan], userUID: scan.userUID)
    }

    func merge(_ scans: [SavedSkinScan], userUID: String) throws {
        guard !userUID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SkinScanRepositoryError.notAuthenticated
        }
        var archive = try loadArchive()
        let authenticated = scans.map { $0.replacingUserUID(userUID) }
        archive.scansByUser[userUID] = Array(
            FirestoreSkinScanRepository.merged((archive.scansByUser[userUID] ?? []) + authenticated)
                .prefix(Self.maximumScansPerUser)
        )
        try write(archive)
    }

    func scan(id: String, userUID: String) throws -> SavedSkinScan? {
        try loadArchive().scansByUser[userUID]?.first { $0.scanID == id }
    }

    func history(userUID: String, limit: Int) throws -> [SavedSkinScan] {
        guard limit > 0 else { return [] }
        return Array((try loadArchive().scansByUser[userUID] ?? []).prefix(limit))
    }

    func delete(id: String, userUID: String) throws {
        var archive = try loadArchive()
        guard var scans = archive.scansByUser[userUID] else { return }
        scans.removeAll { $0.scanID == id }
        archive.scansByUser[userUID] = scans
        try write(archive)
    }

    private func loadArchive() throws -> Archive {
        guard fileManager.fileExists(atPath: fileURL.path) else { return Archive() }
        do {
            return try decoder.decode(Archive.self, from: Data(contentsOf: fileURL))
        } catch {
            throw SkinScanRepositoryError.unreadableDocument
        }
    }

    private func write(_ archive: Archive) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        var protectedDirectory = directory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? protectedDirectory.setResourceValues(resourceValues)
        let data = try encoder.encode(archive)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}

final class FirestoreSkinScanRepository: SkinScanRepositoryProtocol, @unchecked Sendable {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let legacyRepository: ScanResultsRepositoryProtocol
    private let localStore: SkinScanLocalStore
    private let legacyDeletionStore = SkinScanLegacyDeletionStore.shared

    #if canImport(FirebaseFirestore)
    private let firestore: Firestore
    #endif

    init(
        legacyRepository: ScanResultsRepositoryProtocol = ScanResultsRepository(),
        localStore: SkinScanLocalStore = .shared
    ) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
        self.legacyRepository = legacyRepository
        self.localStore = localStore

        #if canImport(FirebaseFirestore)
        self.firestore = Firestore.firestore()
        #endif
    }

    func saveScan(_ scan: SavedSkinScan) async throws {
        guard Self.isValidDocumentID(scan.scanID) else { throw SkinScanRepositoryError.invalidScanID }
        let uid = localUserID(for: scan)
        guard !uid.isEmpty else { throw SkinScanRepositoryError.notAuthenticated }
        let authenticatedScan = scan.replacingUserUID(uid)

        // Local persistence is the durable baseline. Cloud sync is best effort so a
        // completed analysis remains available after relaunch or a network failure.
        try await localStore.save(authenticatedScan)
        await legacyDeletionStore.restore(scanID: authenticatedScan.scanID, uid: uid)

        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard Auth.auth().currentUser?.uid == uid else { return }
        do {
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
        } catch {
            #if DEBUG
            print("Skin Labs cloud sync deferred:", error.localizedDescription)
            #endif
        }
        #endif
    }

    func fetchScan(id: String) async throws -> SavedSkinScan? {
        guard Self.isValidDocumentID(id) else { throw SkinScanRepositoryError.invalidScanID }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        if let local = try await localStore.scan(id: id, userUID: uid) { return local }
        do {
            let snapshot = try await getDocument(scansCollection(uid: uid).document(id))
            if snapshot.exists {
                let scan = try decodedScan(documentID: snapshot.documentID, data: snapshot.data() ?? [:], authenticatedUID: uid)
                try await localStore.save(scan)
                return scan
            }
        } catch {
            if let legacy = try await legacyHistory(uid: uid, limit: 100).first(where: { $0.scanID == id }) {
                try? await localStore.save(legacy)
                return legacy
            }
            throw error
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
        let local = try await localStore.history(userUID: uid, limit: 100).first { $0.createdAt < date }
        let legacy = try await legacyHistory(uid: uid, limit: 100).first { $0.createdAt < date }
        do {
            let query = scansCollection(uid: uid)
                .whereField("createdAt", isLessThan: date)
                .order(by: "createdAt", descending: true)
                .limit(to: 1)
            let remote = try await getDocuments(query).documents.compactMap {
                try? decodedScan(documentID: $0.documentID, data: $0.data(), authenticatedUID: uid)
            }.first
            if let remote { try? await localStore.save(remote) }
            return [remote, local, legacy].compactMap { $0 }.max { $0.createdAt < $1.createdAt }
        } catch {
            if let cached = [local, legacy].compactMap({ $0 }).max(by: { $0.createdAt < $1.createdAt }) {
                return cached
            }
            throw error
        }
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }

    func fetchScanHistory(limit: Int) async throws -> [SavedSkinScan] {
        guard limit > 0 else { return [] }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let uid = try authenticatedUserID()
        let local = try await localStore.history(userUID: uid, limit: limit)
        let legacy = (try? await legacyHistory(uid: uid, limit: limit)) ?? []
        do {
            let snapshot = try await getDocuments(
                scansCollection(uid: uid)
                    .order(by: "createdAt", descending: true)
                    .limit(to: limit)
            )
            let remote = snapshot.documents.compactMap {
                try? decodedScan(documentID: $0.documentID, data: $0.data(), authenticatedUID: uid)
            }
            try? await localStore.merge(remote + legacy, userUID: uid)
            return Array(Self.merged(remote + local + legacy).prefix(limit))
        } catch {
            let cached = Array(Self.merged(local + legacy).prefix(limit))
            if !cached.isEmpty { return cached }
            throw error
        }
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
            Task {
                let local = (try? await self.localStore.history(userUID: uid, limit: max(limit, 1))) ?? []
                let legacy = (try? await self.legacyHistory(uid: uid, limit: max(limit, 1))) ?? []
                continuation.yield(Array(Self.merged(local + legacy).prefix(max(limit, 1))))
            }
            let registration = scansCollection(uid: uid)
                .order(by: "createdAt", descending: true)
                .limit(to: max(limit, 1))
                .addSnapshotListener { [weak self] snapshot, error in
                    if let error {
                        #if DEBUG
                        print("Skin Labs live cloud sync unavailable:", error.localizedDescription)
                        #endif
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
                        let local = (try? await self.localStore.history(userUID: uid, limit: max(limit, 1))) ?? []
                        try? await self.localStore.merge(scans + legacy, userUID: uid)
                        continuation.yield(Array(Self.merged(scans + local + legacy).prefix(max(limit, 1))))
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
        try await localStore.delete(id: id, userUID: uid)
        await legacyDeletionStore.markDeleted(scanID: id, uid: uid)
        do {
            try await delete(scansCollection(uid: uid).document(id))
        } catch {
            #if DEBUG
            print("Skin Labs cloud deletion deferred:", error.localizedDescription)
            #endif
        }
        #else
        throw SkinScanRepositoryError.firebaseUnavailable
        #endif
    }
}

private extension FirestoreSkinScanRepository {
    func localUserID(for scan: SavedSkinScan) -> String {
        #if canImport(FirebaseAuth)
        let candidate = Auth.auth().currentUser?.uid ?? scan.userUID
        #else
        let candidate = scan.userUID
        #endif
        return candidate.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isValidDocumentID(_ id: String) -> Bool {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.contains("/")
    }

    static func merged(_ scans: [SavedSkinScan]) -> [SavedSkinScan] {
        var byID: [String: SavedSkinScan] = [:]
        for scan in scans {
            if let existing = byID[scan.scanID] {
                byID[scan.scanID] = mergedScan(existing, scan)
            } else {
                byID[scan.scanID] = scan
            }
        }
        return byID.values.sorted { $0.createdAt > $1.createdAt }
    }

    static func mergedScan(_ lhs: SavedSkinScan, _ rhs: SavedSkinScan) -> SavedSkinScan {
        let primary: SavedSkinScan
        let fallback: SavedSkinScan
        if lhs.createdAt != rhs.createdAt {
            (primary, fallback) = lhs.createdAt > rhs.createdAt ? (lhs, rhs) : (rhs, lhs)
        } else if lhs.metrics.count != rhs.metrics.count {
            (primary, fallback) = lhs.metrics.count > rhs.metrics.count ? (lhs, rhs) : (rhs, lhs)
        } else {
            (primary, fallback) = (rhs, lhs)
        }

        return SavedSkinScan(
            scanID: primary.scanID,
            userUID: primary.userUID,
            createdAt: max(primary.createdAt, fallback.createdAt),
            originalImageURL: preferredImageURL(primary.originalImageURL, fallback.originalImageURL),
            improvedImageURL: preferredImageURL(primary.improvedImageURL, fallback.improvedImageURL),
            metrics: primary.metrics.isEmpty ? fallback.metrics : primary.metrics,
            skinType: primary.skinType ?? fallback.skinType,
            estimatedSkinAge: primary.estimatedSkinAge ?? fallback.estimatedSkinAge,
            faceRegionResults: primary.faceRegionResults.isEmpty ? fallback.faceRegionResults : primary.faceRegionResults,
            warnings: primary.warnings.isEmpty ? fallback.warnings : primary.warnings,
            modelVersions: primary.modelVersions.isEmpty ? fallback.modelVersions : primary.modelVersions,
            processingVersion: primary.processingVersion ?? fallback.processingVersion,
            processingTimeMilliseconds: primary.processingTimeMilliseconds ?? fallback.processingTimeMilliseconds,
            appVersion: primary.appVersion ?? fallback.appVersion,
            source: primary.source ?? fallback.source,
            captureType: primary.captureType ?? fallback.captureType
        )
    }

    static func preferredImageURL(_ first: URL?, _ second: URL?) -> URL? {
        [first, second]
            .compactMap { $0 }
            .max { imageURLPriority($0) < imageURLPriority($1) }
    }

    static func imageURLPriority(_ url: URL) -> Int {
        if url.isFileURL {
            return FileManager.default.fileExists(atPath: url.path) ? 4 : 0
        }
        if ["https", "http"].contains(url.scheme?.lowercased()) {
            return 3
        }
        return url.scheme == nil ? 1 : 2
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
