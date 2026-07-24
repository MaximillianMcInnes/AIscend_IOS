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

protocol ScanResultsRepositoryProtocol: Sendable {
    func loadLatestPersistedResult() async -> PersistedScanRecord?
    func loadPersistedArchive() async -> [PersistedScanRecord]
    func storeLatestPersistedResult(_ result: PersistedScanRecord?) async
    func autoSaveFreshResultIfNeeded(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser?
    ) async -> ScanAutoSaveResult
}

actor ScanResultsRepository: ScanResultsRepositoryProtocol {
    private static let localArchiveKey = "aiscend.scanResults.localArchive.v1"
    private static let localLatestKey = "aiscend.scanResults.localLatest.v1"
    private static let maxLocalArchiveCount = 48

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
        let archive = await loadPersistedArchive()
        return LatestCompletedScanSelector.latest(in: archive)
    }

    func loadPersistedArchive() async -> [PersistedScanRecord] {
        let localArchive = loadLocalArchive()

        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard let userID = Auth.auth().currentUser?.uid else {
            return localArchive
        }

        guard await allowsRemoteFetch() else {
            return localArchive
        }

        do {
            let snapshot = try await getDocuments(
                firestore
                    .collection("Scans")
                    .whereField("ownerUid", isEqualTo: userID)
            )

            let remoteArchive = snapshot.documents
                .compactMap(ScanArchiveRecordBuilder.item(from:))
                .map(\.record)
                .filter(\.isDisplayable)
                .sorted { lhs, rhs in
                    (lhs.savedAt ?? .distantPast) > (rhs.savedAt ?? .distantPast)
                }
            let mergedArchive = mergedRecords(localArchive + remoteArchive)
            saveLocalArchive(mergedArchive)
            return mergedArchive
        } catch {
            #if DEBUG
            print("AIScend scan archive load failed:", error.localizedDescription)
            #endif
            return localArchive
        }
        #else
        return localArchive
        #endif
    }

    func storeLatestPersistedResult(_ result: PersistedScanRecord?) async {
        guard var result else {
            defaults.removeObject(forKey: Self.localLatestKey)
            return
        }

        if result.savedAt == nil {
            result.savedAt = .now
        }

        saveLatest(result)
        saveLocalArchive(mergedRecords([result] + loadLocalArchive()))
    }

    func autoSaveFreshResultIfNeeded(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser?
    ) async -> ScanAutoSaveResult {
        guard result.isFreshScanCandidate else {
            return ScanAutoSaveResult(result: result, state: .skipped)
        }

        await storeLatestPersistedResult(result)

        let frontURL = result.meta.frontUrl?.trimmedNonEmpty
        let sideURL = result.meta.sideUrl?.trimmedNonEmpty
        let scanType = result.meta.type?.trimmedNonEmpty

        guard
            let frontURL,
            let sideURL,
            let scanType,
            result.isDisplayable
        else {
            return ScanAutoSaveResult(
                result: result,
                state: .failed("Scan sync skipped because the result payload was incomplete.")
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

        if let backendScanID = result.meta.scanId?.trimmedNonEmpty {
            do {
                try await ScanGeneratedGlowupRoutineRepository().saveGeneratedRoutine(
                    from: result,
                    userId: sessionUser.id
                )
                try? await ScanGeneratedRoutineTaskRepository().overwriteGeneratedTasks(
                    for: result,
                    userId: sessionUser.id
                )
                return ScanAutoSaveResult(result: result, state: .saved(backendScanID))
            } catch {
                return ScanAutoSaveResult(
                    result: result,
                    state: .failed("Scan saved, but the Glow-Up routine could not finish saving right now.")
                )
            }
        }

        #if canImport(FirebaseFirestore)
        do {
            let savedResult = try await saveScan(
                result,
                sessionUser: sessionUser,
                frontURL: frontURL,
                sideURL: sideURL,
                scanType: scanType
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

        if let data = defaults.data(forKey: Self.localArchiveKey),
           let archive = try? decoder.decode([PersistedScanRecord].self, from: data)
        {
            records.append(contentsOf: archive)
        }

        if let data = defaults.data(forKey: Self.localLatestKey),
           let latest = try? decoder.decode(PersistedScanRecord.self, from: data)
        {
            records.append(latest)
        }

        return mergedRecords(records)
    }

    func saveLatest(_ record: PersistedScanRecord) {
        guard let data = try? encoder.encode(record) else {
            return
        }

        defaults.set(data, forKey: Self.localLatestKey)
    }

    func saveLocalArchive(_ records: [PersistedScanRecord]) {
        let archive = Array(mergedRecords(records).prefix(Self.maxLocalArchiveCount))

        guard let data = try? encoder.encode(archive) else {
            return
        }

        defaults.set(data, forKey: Self.localArchiveKey)

        if let latest = archive.first {
            saveLatest(latest)
        }
    }

    func mergedRecords(_ records: [PersistedScanRecord]) -> [PersistedScanRecord] {
        var merged: [PersistedScanRecord] = []

        for record in records where record.isDisplayable {
            if let existingIndex = merged.firstIndex(where: { recordsMatch($0, record) }) {
                merged[existingIndex] = mergedRecord(merged[existingIndex], with: record)
            } else {
                merged.append(record)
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
                continuation.resume(
                    returning: path.status == .satisfied
                    && (
                        path.usesInterfaceType(.wifi)
                        || path.usesInterfaceType(.wiredEthernet)
                    )
                )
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
    func saveScan(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser,
        frontURL: String,
        sideURL: String,
        scanType: String
    ) async throws -> PersistedScanRecord {
        let reference = firestore.collection("Scans").document()
        let createdAt = result.savedAt ?? .now
        let email = result.meta.email?.trimmedNonEmpty
            ?? sessionUser.email?.trimmedNonEmpty

        var data: [String: Any] = [
            "id": reference.documentID,
            "ownerUid": sessionUser.id,
            "Scantype": scanType,
            "frontImageUrl": frontURL,
            "sideImageUrl": sideURL,
            "accessLevel": result.accessLevel.rawValue,
            "source": result.meta.source ?? "scan-flow",
            "overallScore": result.overallScore,
            "jsonData": try firestoreJSONMap(for: result.payload),
            "createdAt": Timestamp(date: createdAt),
            "updatedAt": Timestamp(date: .now)
        ]

        if let email {
            data["email"] = email
            data["email_lower"] = email.lowercased()
            data["emailLower"] = email.lowercased()
        }

        if let potential = result.payload.scores.potential {
            data["potentialScore"] = potential
        }

        if let eyes = result.payload.scores.eyes {
            data["eyesScore"] = eyes
        }

        if let jaw = result.payload.scores.jaw {
            data["jawScore"] = jaw
        }

        if let side = result.payload.scores.side {
            data["sideScore"] = side
            data["sideProfileScore"] = side
        }

        if let skin = result.payload.scores.skin {
            data["skinScore"] = skin
        }

        try await setData(data, on: reference)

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

    func setData(_ data: [String: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    func getDocuments(_ query: Query) async throws -> QuerySnapshot {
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
}
#endif

private extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
