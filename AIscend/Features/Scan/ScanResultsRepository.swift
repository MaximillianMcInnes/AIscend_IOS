//
//  ScanResultsRepository.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import Network

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum ScanPersistenceSchema {
    static let collectionName = "Scans"
    static let recordType = "scan"
    static let version = 2

    static func documentData(
        result: PersistedScanRecord,
        ownerUID: String,
        documentID: String,
        email: String?,
        scanType: String,
        jsonData: [String: Any],
        createdAt: Date,
        updatedAt: Date
    ) -> [String: Any] {
        var data: [String: Any] = [
            "schemaVersion": version,
            "recordType": recordType,
            "id": documentID,
            "scanId": documentID,
            "ownerUid": ownerUID,
            "uid": ownerUID,
            "userId": ownerUID,
            "Scantype": scanType,
            "scanType": scanType,
            "type": scanType,
            "accessLevel": result.accessLevel.rawValue,
            "source": result.meta.source?.trimmedNonEmpty ?? "scan-flow",
            "jsonData": jsonData,
            "createdAt": createdAt,
            "savedAt": createdAt,
            "updatedAt": updatedAt
        ]

        if let frontURL = result.meta.frontUrl?.trimmedNonEmpty {
            data["frontImageUrl"] = frontURL
            data["frontUrl"] = frontURL
        }

        if let sideURL = result.meta.sideUrl?.trimmedNonEmpty {
            data["sideImageUrl"] = sideURL
            data["sideUrl"] = sideURL
        }

        if let trimmedEmail = email?.trimmedNonEmpty {
            let normalizedEmail = trimmedEmail.lowercased()
            data["email"] = trimmedEmail
            data["emailLower"] = normalizedEmail
            data["email_lower"] = normalizedEmail
        }

        if let overall = result.overallScoreValue {
            data["overallScore"] = overall
        }

        if let potential = result.potentialScoreValue {
            data["potentialScore"] = potential
        }

        if let eyes = result.payload.result.scores.eyes ?? result.payload.scores.eyes {
            data["eyesScore"] = eyes
        }

        if let jaw = result.payload.result.scores.jaw ?? result.payload.scores.jaw {
            data["jawScore"] = jaw
        }

        if let side = result.payload.result.scores.sideProfile ?? result.payload.scores.side {
            data["sideScore"] = side
            data["sideProfileScore"] = side
        }

        if let skin = result.payload.result.scores.skin ?? result.payload.scores.skin {
            data["skinScore"] = skin
        }

        return data
    }
}

protocol ScanResultsRepositoryProtocol: Sendable {
    func loadLatestPersistedResult() async -> PersistedScanRecord?
    func loadPersistedArchive() async -> [PersistedScanRecord]
    func loadCachedPersistedArchive() async -> [PersistedScanRecord]
    func refreshPersistedArchive() async throws -> [PersistedScanRecord]
    /// Like `refreshPersistedArchive()` but never serves a recently synced copy (pull to refresh).
    func forceRefreshPersistedArchive() async throws -> [PersistedScanRecord]
    func storeLatestPersistedResult(_ result: PersistedScanRecord?) async
    func storePersistedResults(_ results: [PersistedScanRecord]) async
    func autoSaveFreshResultIfNeeded(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser?
    ) async -> ScanAutoSaveResult
}

extension ScanResultsRepositoryProtocol {
    func loadCachedPersistedArchive() async -> [PersistedScanRecord] {
        await loadPersistedArchive()
    }

    func refreshPersistedArchive() async throws -> [PersistedScanRecord] {
        await loadPersistedArchive()
    }

    func forceRefreshPersistedArchive() async throws -> [PersistedScanRecord] {
        try await refreshPersistedArchive()
    }

    func storePersistedResults(_ results: [PersistedScanRecord]) async {
        for result in results {
            await storeLatestPersistedResult(result)
        }
    }
}

enum ScanResultsRefreshError: LocalizedError, Sendable {
    case authenticationRequired
    case networkUnavailable
    case firestoreUnavailable

    var errorDescription: String? {
        switch self {
        case .authenticationRequired:
            "Sign in to refresh saved scans."
        case .networkUnavailable:
            "Connect to the internet to refresh saved scans."
        case .firestoreUnavailable:
            "Cloud scan refresh is unavailable in this build."
        }
    }
}

actor ScanResultsRepository: ScanResultsRepositoryProtocol {
    private static let legacyLocalArchiveKey = "aiscend.scanResults.localArchive.v1"
    private static let legacyLocalLatestKey = "aiscend.scanResults.localLatest.v1"
    private static let localArchiveKeyPrefix = "aiscend.scanResults.localArchive.v2"
    private static let localLatestKeyPrefix = "aiscend.scanResults.localLatest.v2"
    private static let maxLocalArchiveCount = 48
    /// Scans taken on this device land in the local archive straight away, so the remote
    /// pull only finds scans from other devices. Re-downloading every scan whenever a
    /// screen opened more than 45s after the last pull was the app's heaviest repeat read.
    /// Pull-to-refresh on Previous Scans still forces a fresh pull.
    private static let remoteRefreshReuseWindow: TimeInterval = 10 * 60

    private let defaults: UserDefaults
    private let allowsRemoteFetch: @Sendable () async -> Bool
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var inFlightFingerprints: Set<String> = []

    #if canImport(FirebaseFirestore)
    private let firestore: Firestore
    #endif

    init(
        defaults: UserDefaults = .standard,
        allowsRemoteFetch: @escaping @Sendable () async -> Bool = {
            await AIscendNetworkRefreshPolicy.allowsRemoteFetch()
        }
    ) {
        self.defaults = defaults
        self.allowsRemoteFetch = allowsRemoteFetch

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        #if canImport(FirebaseFirestore)
        self.firestore = Firestore.firestore()
        #endif
    }

    func loadLatestPersistedResult() async -> PersistedScanRecord? {
        let archive = loadLocalArchive()
        return LatestCompletedScanSelector.latest(in: archive)
    }

    func loadPersistedArchive() async -> [PersistedScanRecord] {
        let localArchive = loadLocalArchive()

        do {
            return try await refreshPersistedArchive()
        } catch {
            #if DEBUG
            print("AIscend scan archive load failed:", error.localizedDescription)
            #endif
            return localArchive
        }
    }

    func loadCachedPersistedArchive() async -> [PersistedScanRecord] {
        loadLocalArchive()
    }

    func refreshPersistedArchive() async throws -> [PersistedScanRecord] {
        try await refreshPersistedArchive(maxAge: Self.remoteRefreshReuseWindow)
    }

    func forceRefreshPersistedArchive() async throws -> [PersistedScanRecord] {
        try await refreshPersistedArchive(maxAge: 0)
    }

    /// Several screens (Scan header, Previous Scans, Home, Profile) refresh the archive as they
    /// appear, often at the same moment. Share one in-flight sync between them and reuse a sync
    /// that finished moments ago instead of re-running every Firestore query on each tab switch.
    private func refreshPersistedArchive(maxAge: TimeInterval) async throws -> [PersistedScanRecord] {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard let userID = Auth.auth().currentUser?.uid else {
            throw ScanResultsRefreshError.authenticationRequired
        }

        let synced = try await ScanArchiveRefreshGate.shared.run(key: userID, maxAge: maxAge) {
            try await self.performRemoteRefresh(userID: userID)
        }
        // A reused sync has already been merged into the local archive, which also holds any
        // scan saved since then.
        return synced ?? loadLocalArchive()
        #else
        throw ScanResultsRefreshError.firestoreUnavailable
        #endif
    }

    #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
    private func performRemoteRefresh(userID: String) async throws -> [PersistedScanRecord] {
        let localArchive = loadLocalArchive()

        guard await allowsRemoteFetch() else {
            throw ScanResultsRefreshError.networkUnavailable
        }

        let documents = try await remoteScanDocuments(
            userID: userID,
            email: Auth.auth().currentUser?.email
        )
        let remoteArchive = documents
            .compactMap(ScanArchiveRecordBuilder.item(from:))
            .map(\.record)
            .filter(\.isDisplayable)
            .sorted { lhs, rhs in
                (lhs.savedAt ?? .distantPast) > (rhs.savedAt ?? .distantPast)
            }
        guard !Task.isCancelled else { throw CancellationError() }
        let mergedArchive = mergedRecords(localArchive + remoteArchive)
        saveLocalArchive(mergedArchive)

        // Uploading device-only scans is one write per scan; it used to run before the archive
        // was returned, so every open waited on it. Do it after the list is already showing.
        let email = Auth.auth().currentUser?.email
        Task {
            let uploaded = await self.uploadLocalOnlyScans(
                localArchive: localArchive,
                remoteArchive: remoteArchive,
                userID: userID,
                email: email
            )
            await self.storePersistedResults(uploaded)
        }
        return mergedArchive
    }
    #endif

    func storeLatestPersistedResult(_ result: PersistedScanRecord?) async {
        guard var result else {
            defaults.removeObject(forKey: localLatestStorageKey)
            return
        }

        if result.savedAt == nil {
            result.savedAt = .now
        }

        saveLatest(result)
        saveLocalArchive(mergedRecords([result] + loadLocalArchive()))
    }

    func storePersistedResults(_ results: [PersistedScanRecord]) async {
        guard !results.isEmpty else { return }
        let mergedArchive = mergedRecords(results + loadLocalArchive())
        saveLocalArchive(mergedArchive)
        if let latest = LatestCompletedScanSelector.latest(in: mergedArchive) {
            saveLatest(latest)
        }
    }

    func autoSaveFreshResultIfNeeded(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser?
    ) async -> ScanAutoSaveResult {
        guard result.isFreshScanCandidate else {
            return ScanAutoSaveResult(result: result, state: .skipped)
        }

        await storeLatestPersistedResult(result)

        guard result.isDisplayable else {
            return ScanAutoSaveResult(
                result: result,
                state: .failed("Scan sync skipped because the result did not contain a usable analysis.")
            )
        }

        guard let sessionUser else {
            return ScanAutoSaveResult(
                result: result,
                state: .failed("Sign in to save scans to your archive.")
            )
        }

        guard await allowsRemoteFetch() else {
            return ScanAutoSaveResult(result: result, state: .localOnly)
        }

        let fingerprint = result.saveFingerprint
        guard !inFlightFingerprints.contains(fingerprint) else {
            return ScanAutoSaveResult(result: result, state: .skipped)
        }

        inFlightFingerprints.insert(fingerprint)
        defer {
            inFlightFingerprints.remove(fingerprint)
        }

        #if canImport(FirebaseFirestore)
        do {
            let savedResult = try await saveScan(
                result,
                sessionUser: sessionUser
            )
            await storeLatestPersistedResult(savedResult)

            do {
                try await ScanGeneratedGlowupRoutineRepository().saveGeneratedRoutine(
                    from: savedResult,
                    userId: sessionUser.id
                )
            } catch {
                return ScanAutoSaveResult(
                    result: savedResult,
                    state: .failed("Scan saved, but the Glow-Up routine could not finish saving right now.")
                )
            }

            try? await ScanGeneratedRoutineTaskRepository().overwriteGeneratedTasks(
                for: savedResult,
                userId: sessionUser.id
            )
            return ScanAutoSaveResult(result: savedResult, state: .saved(savedResult.meta.scanId ?? ""))
        } catch {
            return ScanAutoSaveResult(
                result: result,
                state: .failed("Archive sync could not finish right now.")
            )
        }
        #else
        return ScanAutoSaveResult(
            result: result,
            state: .failed("Scan archive sync is not configured in this build.")
        )
        #endif
    }
}

/// Process-wide cache of decoded local archives, keyed by storage key and the exact bytes.
final class ScanArchiveDecodeCache: @unchecked Sendable {
    static let shared = ScanArchiveDecodeCache()

    private let lock = NSLock()
    private var entries: [String: (data: Data, records: [PersistedScanRecord])] = [:]

    func records(for key: String, matching data: Data) -> [PersistedScanRecord]? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[key], entry.data == data else { return nil }
        return entry.records
    }

    func store(_ records: [PersistedScanRecord], data: Data, key: String) {
        lock.lock()
        entries[key] = (data, records)
        lock.unlock()
    }
}

enum LatestCompletedScanSelector {
    static func latest(in scans: [PersistedScanRecord]) -> PersistedScanRecord? {
        scans
            .filter(\.isDisplayable)
            .max { lhs, rhs in
                (lhs.savedAt ?? .distantPast) < (rhs.savedAt ?? .distantPast)
            }
    }
}

private extension ScanResultsRepository {
    func loadLocalArchive() -> [PersistedScanRecord] {
        var records: [PersistedScanRecord] = []

        if let data = defaults.data(forKey: localArchiveStorageKey) {
            records.append(contentsOf: cachedDecode(data, key: localArchiveStorageKey) {
                try decoder.decode([PersistedScanRecord].self, from: $0)
            })
        }

        if let data = defaults.data(forKey: localLatestStorageKey) {
            records.append(contentsOf: cachedDecode(data, key: localLatestStorageKey) {
                [try decoder.decode(PersistedScanRecord.self, from: $0)]
            })
        }

        records.append(contentsOf: adoptSignedOutRecordsIfNeeded())

        if records.isEmpty {
            records.append(contentsOf: legacyRecordsForCurrentAccount())
        }

        return mergedRecords(records)
    }

    /// A scan taken before signing in is cached under the signed-out namespace. Once an account
    /// is signed in, move it into that account's archive so it is shown and uploaded.
    func adoptSignedOutRecordsIfNeeded() -> [PersistedScanRecord] {
        let signedOutArchiveKey = "\(Self.localArchiveKeyPrefix).signed-out"
        let signedOutLatestKey = "\(Self.localLatestKeyPrefix).signed-out"
        guard localArchiveStorageKey != signedOutArchiveKey else { return [] }

        var adopted: [PersistedScanRecord] = []
        if let data = defaults.data(forKey: signedOutArchiveKey),
           let archive = try? decoder.decode([PersistedScanRecord].self, from: data)
        {
            adopted.append(contentsOf: archive)
        }
        if let data = defaults.data(forKey: signedOutLatestKey),
           let latest = try? decoder.decode(PersistedScanRecord.self, from: data)
        {
            adopted.append(latest)
        }
        guard !adopted.isEmpty else { return [] }

        let existing = (defaults.data(forKey: localArchiveStorageKey))
            .flatMap { try? decoder.decode([PersistedScanRecord].self, from: $0) } ?? []
        saveLocalArchive(mergedRecords(adopted + existing))
        defaults.removeObject(forKey: signedOutArchiveKey)
        defaults.removeObject(forKey: signedOutLatestKey)
        return adopted
    }

    func saveLatest(_ record: PersistedScanRecord) {
        guard let data = try? encoder.encode(record) else {
            return
        }

        defaults.set(data, forKey: localLatestStorageKey)
        ScanArchiveDecodeCache.shared.store([record], data: data, key: localLatestStorageKey)
    }

    /// Decoding a stored archive re-normalizes every scan payload, which is slow with dozens
    /// of scans. Every repository instance shares one cache keyed by the stored bytes, so a
    /// screen only pays for a decode when the archive actually changed.
    func cachedDecode(
        _ data: Data,
        key: String,
        decode: (Data) throws -> [PersistedScanRecord]
    ) -> [PersistedScanRecord] {
        if let cached = ScanArchiveDecodeCache.shared.records(for: key, matching: data) {
            return cached
        }
        guard let records = try? decode(data) else { return [] }
        ScanArchiveDecodeCache.shared.store(records, data: data, key: key)
        return records
    }

    func saveLocalArchive(_ records: [PersistedScanRecord]) {
        let archive = Array(mergedRecords(records).prefix(Self.maxLocalArchiveCount))

        guard let data = try? encoder.encode(archive) else {
            return
        }

        defaults.set(data, forKey: localArchiveStorageKey)
        ScanArchiveDecodeCache.shared.store(archive, data: data, key: localArchiveStorageKey)

        if let latest = archive.first {
            saveLatest(latest)
        }
    }

    func mergedRecords(_ records: [PersistedScanRecord]) -> [PersistedScanRecord] {
        var merged: [PersistedScanRecord] = []
        // Index by scan ID and fingerprint so merging stays linear; a linear search with a
        // freshly built fingerprint per comparison was quadratic in the archive size.
        var indexByScanID: [String: Int] = [:]
        var indexByFingerprint: [String: Int] = [:]

        for record in records where record.isDisplayable {
            let scanID = record.meta.scanId?.trimmedNonEmpty
            let fingerprint = record.archiveFingerprint
            let existingIndex = scanID.flatMap { indexByScanID[$0] } ?? indexByFingerprint[fingerprint]

            if let existingIndex {
                let combined = mergedRecord(merged[existingIndex], with: record)
                merged[existingIndex] = combined
                if let combinedID = combined.meta.scanId?.trimmedNonEmpty {
                    indexByScanID[combinedID] = existingIndex
                }
                indexByFingerprint[combined.archiveFingerprint] = existingIndex
            } else {
                merged.append(record)
                let index = merged.count - 1
                if let scanID {
                    indexByScanID[scanID] = index
                }
                indexByFingerprint[fingerprint] = index
            }
        }

        return merged
            .sorted {
                ($0.savedAt ?? .distantPast) > ($1.savedAt ?? .distantPast)
            }
    }

    func recordsMatch(_ lhs: PersistedScanRecord, _ rhs: PersistedScanRecord) -> Bool {
        if let lhsScanID = lhs.meta.scanId?.trimmedNonEmpty,
           let rhsScanID = rhs.meta.scanId?.trimmedNonEmpty,
           lhsScanID == rhsScanID
        {
            return true
        }

        return lhs.archiveFingerprint == rhs.archiveFingerprint
    }

    func mergedRecord(
        _ existing: PersistedScanRecord,
        with incoming: PersistedScanRecord
    ) -> PersistedScanRecord {
        let existingDate = existing.savedAt ?? .distantPast
        let incomingDate = incoming.savedAt ?? .distantPast
        let primary = incomingDate >= existingDate ? incoming : existing
        let fallback = incomingDate >= existingDate ? existing : incoming
        var merged = primary

        if merged.meta.frontUrl?.trimmedNonEmpty == nil {
            merged.meta.frontUrl = fallback.meta.frontUrl
        }

        if merged.meta.sideUrl?.trimmedNonEmpty == nil {
            merged.meta.sideUrl = fallback.meta.sideUrl
        }

        if merged.meta.email?.trimmedNonEmpty == nil {
            merged.meta.email = fallback.meta.email
        }

        if merged.meta.type?.trimmedNonEmpty == nil {
            merged.meta.type = fallback.meta.type
        }

        if merged.meta.scanId?.trimmedNonEmpty == nil {
            merged.meta.scanId = fallback.meta.scanId
        }

        if merged.meta.source?.trimmedNonEmpty == nil {
            merged.meta.source = fallback.meta.source
        }

        if merged.savedAt == nil {
            merged.savedAt = fallback.savedAt
        }

        return merged
    }

    var localArchiveStorageKey: String {
        "\(Self.localArchiveKeyPrefix).\(cacheNamespace)"
    }

    var localLatestStorageKey: String {
        "\(Self.localLatestKeyPrefix).\(cacheNamespace)"
    }

    var cacheNamespace: String {
        #if canImport(FirebaseAuth)
        if let userID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines),
           !userID.isEmpty
        {
            return "user.\(userID)"
        }
        #endif

        return "signed-out"
    }

    func legacyRecordsForCurrentAccount() -> [PersistedScanRecord] {
        var legacy: [PersistedScanRecord] = []

        if let data = defaults.data(forKey: Self.legacyLocalArchiveKey),
           let archive = try? decoder.decode([PersistedScanRecord].self, from: data)
        {
            legacy.append(contentsOf: archive)
        }

        if let data = defaults.data(forKey: Self.legacyLocalLatestKey),
           let latest = try? decoder.decode(PersistedScanRecord.self, from: data)
        {
            legacy.append(latest)
        }

        #if canImport(FirebaseAuth)
        if Auth.auth().currentUser?.uid != nil {
            guard let email = Auth.auth().currentUser?.email?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased(),
                !email.isEmpty
            else {
                return []
            }

            legacy = legacy.filter {
                $0.meta.email?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased() == email
            }
        }
        #endif

        let migrated = mergedRecords(legacy)
        if !migrated.isEmpty {
            saveLocalArchive(migrated)
        }
        return migrated
    }
}

/// Coalesces archive syncs across repository instances; see `refreshPersistedArchive(maxAge:)`.
private actor ScanArchiveRefreshGate {
    static let shared = ScanArchiveRefreshGate()

    private var inFlight: [String: Task<[PersistedScanRecord], Error>] = [:]
    private var lastSuccess: [String: Date] = [:]

    /// Returns nil when a sync for `key` finished within `maxAge` and nothing new was fetched.
    func run(
        key: String,
        maxAge: TimeInterval,
        operation: @escaping @Sendable () async throws -> [PersistedScanRecord]
    ) async throws -> [PersistedScanRecord]? {
        if let task = inFlight[key] {
            return try await task.value
        }
        if maxAge > 0, let last = lastSuccess[key], Date().timeIntervalSince(last) < maxAge {
            return nil
        }

        let task = Task { try await operation() }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        let records = try await task.value
        lastSuccess[key] = Date()
        return records
    }
}

enum AIscendNetworkRefreshPolicy {
    static func allowsRemoteFetch() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            let queue = DispatchQueue(label: "app.aiscend.network-refresh-policy")
            var didResume = false

            func resume(with path: NWPath) {
                guard !didResume else {
                    return
                }

                didResume = true
                // This used to require Wi-Fi. On mobile data that meant new scans were never
                // uploaded and saved scans were never downloaded, so a reinstall on cellular
                // showed an empty archive and cellular-only scans were lost with the app.
                continuation.resume(returning: path.status == .satisfied)
                monitor.cancel()
            }

            monitor.pathUpdateHandler = { path in
                queue.async {
                    resume(with: path)
                }
            }

            monitor.start(queue: queue)

            queue.asyncAfter(deadline: .now() + 0.35) {
                resume(with: monitor.currentPath)
            }
        }
    }
}

#if canImport(FirebaseFirestore)
private extension ScanResultsRepository {
    /// Scans saved while sync was unavailable (offline, or on mobile data under the old
    /// Wi-Fi-only policy) only exist on this device. Upload them so they survive a reinstall.
    func uploadLocalOnlyScans(
        localArchive: [PersistedScanRecord],
        remoteArchive: [PersistedScanRecord],
        userID: String,
        email: String?
    ) async -> [PersistedScanRecord] {
        let localOnly = localArchive.filter { local in
            !remoteArchive.contains { recordsMatch($0, local) }
        }
        guard !localOnly.isEmpty else { return [] }

        let owner = SessionUser(
            id: userID,
            displayName: "",
            email: email,
            providerLabels: [],
            photoURL: nil
        )
        var uploaded: [PersistedScanRecord] = []
        for record in localOnly.prefix(Self.maxLocalArchiveCount) {
            guard !Task.isCancelled else { break }
            let fingerprint = record.saveFingerprint
            guard !inFlightFingerprints.contains(fingerprint) else { continue }
            inFlightFingerprints.insert(fingerprint)
            defer { inFlightFingerprints.remove(fingerprint) }

            // A permission error here means the scan ID already belongs to another account;
            // leave that record local-only rather than failing the whole refresh.
            if let saved = try? await saveScan(record, sessionUser: owner) {
                uploaded.append(saved)
            }
        }
        return uploaded
    }

    func saveScan(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser
    ) async throws -> PersistedScanRecord {
        let requestedDocumentID = result.meta.scanId?.trimmedNonEmpty
        let reference: DocumentReference
        if let requestedDocumentID, !requestedDocumentID.contains("/") {
            reference = firestore
                .collection(ScanPersistenceSchema.collectionName)
                .document(requestedDocumentID)
        } else {
            reference = firestore.collection(ScanPersistenceSchema.collectionName).document()
        }

        let createdAt = result.savedAt ?? .now
        let email = result.meta.email?.trimmedNonEmpty
            ?? sessionUser.email?.trimmedNonEmpty
        let scanType = result.meta.type?.trimmedNonEmpty ?? result.accessLevel.rawValue
        let data = ScanPersistenceSchema.documentData(
            result: result,
            ownerUID: sessionUser.id,
            documentID: reference.documentID,
            email: email,
            scanType: scanType,
            jsonData: try firestoreJSONMap(for: result.payload),
            createdAt: createdAt,
            updatedAt: .now
        )

        try await setData(data, on: reference, merge: true)

        var saved = result
        saved.meta.scanId = reference.documentID
        saved.savedAt = createdAt
        return saved
    }

    func firestoreJSONMap(for payload: ScanPayload) throws -> [String: Any] {
        let persistenceRoot = payload.rootRaw.isEmpty ? payload.raw : payload.rootRaw
        if !persistenceRoot.isEmpty {
            return try persistenceRoot.reduce(into: [String: Any]()) { partialResult, element in
                partialResult[element.key] = try firestoreValue(for: element.value)
            }
        }

        let data = try encoder.encode(payload)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "AIscendScans", code: -2)
        }
        return object
    }

    func firestoreValue(for value: ScanJSONValue) throws -> Any {
        switch value {
        case .string(let string):
            return string
        case .number(let number):
            guard number.isFinite else {
                return NSNull()
            }

            if number.rounded(.towardZero) == number,
               number >= Double(Int64.min),
               number <= Double(Int64.max)
            {
                return Int64(number)
            }

            return number
        case .bool(let bool):
            return bool
        case .object(let object):
            return try object.reduce(into: [String: Any]()) { partialResult, element in
                partialResult[element.key] = try firestoreValue(for: element.value)
            }
        case .array(let array):
            return try array.map { try firestoreValue(for: $0) }
        case .null:
            return NSNull()
        }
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
                    continuation.resume(throwing: NSError(domain: "AIscendScans", code: -1))
                }
            }
        }
    }

    func remoteScanDocuments(
        userID: String,
        email: String?
    ) async throws -> [QueryDocumentSnapshot] {
        let collection = firestore.collection(ScanPersistenceSchema.collectionName)
        var queries: [(field: String, value: String)] = ["uid", "userId", "userID", "ownerUID"].map { ($0, userID) }
        if let email = email?.trimmedNonEmpty {
            queries += ["email", "emailLower", "email_lower"].map { ($0, $0 == "email" ? email : email.lowercased()) }
        }

        // Legacy owner fields only matter for scans saved by old app versions. Once they
        // have been fetched (and merged into the local archive) they cannot change, so
        // only re-check them daily; every other refresh is the single ownerUid query.
        let legacyCheckKey = "aiscend.scanArchive.legacyFieldsCheckedAt.\(userID)"
        let lastLegacyCheck = defaults.double(forKey: legacyCheckKey)
        if lastLegacyCheck > 0, Date().timeIntervalSince1970 - lastLegacyCheck < 24 * 60 * 60 {
            queries = []
        } else {
            defaults.set(Date().timeIntervalSince1970, forKey: legacyCheckKey)
        }

        // Older app versions stored the owner under different fields. These used to run one after
        // another (eight round trips before anything showed); run them side by side instead.
        return try await withThrowingTaskGroup(of: (String, QuerySnapshot?).self) { group in
            group.addTask {
                ("ownerUid", try await self.getDocuments(collection.whereField("ownerUid", isEqualTo: userID)))
            }
            for query in queries {
                group.addTask {
                    (query.field, try? await self.getDocuments(collection.whereField(query.field, isEqualTo: query.value)))
                }
            }

            var documentsByID: [String: QueryDocumentSnapshot] = [:]
            var emailMatches: [QueryDocumentSnapshot] = []
            for try await (field, snapshot) in group {
                guard let snapshot else { continue }
                if field.hasPrefix("email") {
                    emailMatches += snapshot.documents
                } else {
                    snapshot.documents.forEach { documentsByID[$0.documentID] = $0 }
                }
            }

            for document in emailMatches where documentsByID[document.documentID] == nil {
                let data = document.data()
                let existingOwner = data["ownerUid"] as? String
                    ?? data["uid"] as? String
                    ?? data["userId"] as? String
                if existingOwner == nil || existingOwner == userID {
                    documentsByID[document.documentID] = document
                }
            }

            return Array(documentsByID.values)
        }
    }
}
#endif

private extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
