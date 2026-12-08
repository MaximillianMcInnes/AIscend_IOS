//
//  DailyPhotoStore.swift
//  AIscend
//
//  Created by Codex on 4/9/26.
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

enum DailyPhotoPromptTrigger {
    case firstOpen
    case engagement
}

enum DailyPhotoVisibilityState: String, Codable, CaseIterable, Sendable {
    case `private`
    case shared
}

enum DailyPhotoUploadState: String, Codable, Sendable {
    case localOnly
    case uploading
    case synced
    case failed
}

enum DailyPhotoSortOrder: String, CaseIterable, Identifiable, Sendable {
    case newestFirst
    case oldestFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newestFirst:
            "Newest"
        case .oldestFirst:
            "Oldest"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .newestFirst:
            "Newest first"
        case .oldestFirst:
            "Oldest first"
        }
    }
}

struct DailyPhotoEntry: Codable, Hashable, Identifiable, Sendable {
    var ymd: String
    var userId: String
    var photoUrl: String?
    var storagePath: String?
    var relativePath: String
    var createdAt: Date
    var notes: String
    var weight: Double?
    var mood: String?
    var routineCompleted: Bool
    var scanLinked: Bool
    var linkedScanScore: Double?
    var visibilityState: DailyPhotoVisibilityState
    var uploadState: DailyPhotoUploadState
    var failedUploadReason: String?

    var id: String { ymd }

    var date: Date? {
        DailyPhotoStore.date(from: ymd)
    }

    init(
        ymd: String,
        userId: String,
        photoUrl: String? = nil,
        storagePath: String? = nil,
        relativePath: String,
        createdAt: Date,
        notes: String = "",
        weight: Double? = nil,
        mood: String? = nil,
        routineCompleted: Bool = false,
        scanLinked: Bool = false,
        linkedScanScore: Double? = nil,
        visibilityState: DailyPhotoVisibilityState = .private,
        uploadState: DailyPhotoUploadState = .localOnly,
        failedUploadReason: String? = nil
    ) {
        self.ymd = ymd
        self.userId = userId
        self.photoUrl = photoUrl
        self.storagePath = storagePath
        self.relativePath = relativePath
        self.createdAt = createdAt
        self.notes = notes
        self.weight = weight
        self.mood = mood
        self.routineCompleted = routineCompleted
        self.scanLinked = scanLinked
        self.linkedScanScore = linkedScanScore
        self.visibilityState = visibilityState
        self.uploadState = uploadState
        self.failedUploadReason = failedUploadReason
    }

    private enum CodingKeys: String, CodingKey {
        case ymd
        case userId
        case photoUrl
        case storagePath
        case relativePath
        case createdAt
        case notes
        case weight
        case mood
        case routineCompleted
        case scanLinked
        case linkedScanScore
        case visibilityState
        case uploadState
        case failedUploadReason
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ymd = try container.decode(String.self, forKey: .ymd)
        userId = try container.decodeIfPresent(String.self, forKey: .userId) ?? ""
        photoUrl = try container.decodeIfPresent(String.self, forKey: .photoUrl)
        storagePath = try container.decodeIfPresent(String.self, forKey: .storagePath)
        relativePath = try container.decode(String.self, forKey: .relativePath)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        weight = try container.decodeIfPresent(Double.self, forKey: .weight)
        mood = try container.decodeIfPresent(String.self, forKey: .mood)
        routineCompleted = try container.decodeIfPresent(Bool.self, forKey: .routineCompleted) ?? false
        scanLinked = try container.decodeIfPresent(Bool.self, forKey: .scanLinked) ?? false
        linkedScanScore = try container.decodeIfPresent(Double.self, forKey: .linkedScanScore)
        visibilityState = try container.decodeIfPresent(DailyPhotoVisibilityState.self, forKey: .visibilityState) ?? .private
        uploadState = try container.decodeIfPresent(DailyPhotoUploadState.self, forKey: .uploadState) ?? .localOnly
        failedUploadReason = try container.decodeIfPresent(String.self, forKey: .failedUploadReason)
    }
}

struct DailyPhotoPromptRecord: Codable, Hashable, Sendable {
    let ymd: String
    var initialPromptShown: Bool
    var randomPromptOffsets: [Int]
    var deliveredPromptOffsets: [Int]
    var lastPromptAt: Date?

    static func make(for date: Date) -> DailyPhotoPromptRecord {
        let today = DailyPhotoStore.ymd(for: date)
        var offsets = Set<Int>()

        while offsets.count < 3 {
            offsets.insert(Int.random(in: 10 * 60..<(22 * 60)))
        }

        return DailyPhotoPromptRecord(
            ymd: today,
            initialPromptShown: false,
            randomPromptOffsets: offsets.sorted(),
            deliveredPromptOffsets: [],
            lastPromptAt: nil
        )
    }
}

@MainActor
final class DailyPhotoStore: ObservableObject {
    private enum Keys {
        static let entries = "dailyPhoto.entries"
        static let promptRecord = "dailyPhoto.promptRecord"
        static let backupChoice = "dailyPhoto.backupChoice"
    }

    @Published private(set) var entriesByDay: [String: DailyPhotoEntry] = [:]
    @Published private(set) var promptRecord: DailyPhotoPromptRecord
    @Published private(set) var isSyncing = false
    @Published private(set) var syncErrorMessage: String?
    /// The user's explicit backup choice; nil until they pick one.
    @Published private(set) var backupChoice: Bool?

    /// Photos upload to the account only when this is on. Off by default; accounts that
    /// already have backed-up photos keep backing up until the user turns it off.
    var backsUpPhotos: Bool {
        backupChoice ?? entriesByDay.values.contains { $0.photoUrl != nil }
    }

    func setBacksUpPhotos(_ isOn: Bool) {
        backupChoice = isOn
        defaults.set(isOn, forKey: namespacedKey(Keys.backupChoice))
        guard isOn else { return }
        Task {
            for entry in entriesByDay.values where entry.uploadState != .synced {
                await syncEntryForDay(entry.ymd)
            }
        }
    }

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var storageNamespace: String
    private var authenticatedUserID: String?
    private var syncingPhotos: Set<PhotoUploadKey> = []

    private struct PhotoUploadKey: Hashable {
        let namespace: String
        let day: String
    }

    init(
        defaults: UserDefaults = .standard,
        userID: String? = nil
    ) {
        self.defaults = defaults
        self.authenticatedUserID = Self.normalizedUserID(userID)
        self.storageNamespace = Self.namespace(for: userID)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        self.promptRecord = DailyPhotoPromptRecord.make(for: .now)
        restorePersistedState()
    }

    var hasPhotoToday: Bool {
        entry(for: .now) != nil
    }

    var todayEntry: DailyPhotoEntry? {
        entry(for: .now)
    }

    var captureCount: Int {
        entriesByDay.count
    }

    var randomPromptsRemainingToday: Int {
        max(0, 3 - promptRecord.deliveredPromptOffsets.count)
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let newNamespace = Self.namespace(for: userID)
        guard newNamespace != storageNamespace else {
            return
        }

        storageNamespace = newNamespace
        authenticatedUserID = Self.normalizedUserID(userID)
        restorePersistedState()
        Task {
            await loadRemoteEntries()
            await recoverFailedUploads()
        }
    }

    func entry(for date: Date) -> DailyPhotoEntry? {
        entriesByDay[Self.ymd(for: date)]
    }

    func recentEntries(limit: Int = 3) -> [DailyPhotoEntry] {
        sortedEntries()
            .prefix(limit)
            .map { $0 }
    }

    func sortedEntries(order: DailyPhotoSortOrder = .newestFirst) -> [DailyPhotoEntry] {
        entriesByDay.values.sorted { lhs, rhs in
            if lhs.ymd == rhs.ymd {
                switch order {
                case .newestFirst:
                    return lhs.createdAt > rhs.createdAt
                case .oldestFirst:
                    return lhs.createdAt < rhs.createdAt
                }
            }

            switch order {
            case .newestFirst:
                return lhs.ymd > rhs.ymd
            case .oldestFirst:
                return lhs.ymd < rhs.ymd
            }
        }
    }

    func currentStreakDays(now: Date = .now) -> Int {
        let calendar = Calendar.current
        var count = 0
        var cursor = calendar.startOfDay(for: now)

        while let entry = entriesByDay[Self.ymd(for: cursor)], !entry.relativePath.isEmpty {
            count += 1

            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                break
            }

            cursor = previous
        }

        return count
    }

    func imageURL(for entry: DailyPhotoEntry) -> URL? {
        guard !entry.relativePath.isEmpty else { return nil }
        let url = photoStorageDirectory.appendingPathComponent(entry.relativePath, isDirectory: false)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func saveTodayPhoto(data: Data, fileExtension: String = "jpg", now: Date = .now) throws -> DailyPhotoEntry {
        normalizePromptRecordIfNeeded(for: now)

        let today = Self.ymd(for: now)
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: photoStorageDirectory,
            withIntermediateDirectories: true
        )

        let sanitizedNamespace = storageNamespace.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "-", options: .regularExpression)
        // Each revision gets its own image cache key, including same-day retakes.
        let filename = "daily-photo-\(sanitizedNamespace)-\(today)-\(UUID().uuidString).\(fileExtension)"
        let destinationURL = photoStorageDirectory.appendingPathComponent(filename, isDirectory: false)
        let previous = entriesByDay[today]

        try data.write(to: destinationURL, options: .atomic)

        var entry = previous ?? DailyPhotoEntry(
            ymd: today,
            userId: authenticatedUserID ?? storageNamespace,
            relativePath: filename,
            createdAt: now
        )
        entry.relativePath = filename
        entry.createdAt = now
        entry.uploadState = authenticatedUserID != nil && backsUpPhotos ? .uploading : .localOnly
        entry.failedUploadReason = nil

        entriesByDay[today] = entry
        persistEntries()
        if let previousURL = previous.flatMap(imageURL(for:)) {
            try? fileManager.removeItem(at: previousURL)
        }
        Task {
            await syncEntryForDay(today)
        }
        NotificationCenter.default.post(name: .aiscendDailyPhotoTaken, object: nil)
        WidgetBridge.shared.updatePhoto(streakDays: currentStreakDays(now: now), hasPhotoToday: true)
        return entry
    }

    func updateEntryMetadata(
        _ entry: DailyPhotoEntry,
        notes: String,
        mood: String?,
        weight: Double?,
        routineCompleted: Bool,
        scanLinked: Bool,
        linkedScanScore: Double?
    ) {
        guard var current = entriesByDay[entry.ymd] else {
            return
        }

        current.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        current.mood = mood?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        current.weight = weight
        current.routineCompleted = routineCompleted
        current.scanLinked = scanLinked
        current.linkedScanScore = linkedScanScore
        entriesByDay[entry.ymd] = current
        persistEntries()

        guard backsUpPhotos else { return }
        Task {
            await persistFirestoreDocument(for: current)
        }
    }

    func deleteEntry(_ entry: DailyPhotoEntry) {
        entriesByDay[entry.ymd] = nil
        persistEntries()

        let localURL = photoStorageDirectory.appendingPathComponent(entry.relativePath, isDirectory: false)
        try? FileManager.default.removeItem(at: localURL)

        Task {
            await deleteRemoteEntry(entry)
        }
    }

    func retryFailedUploads() {
        Task {
            await recoverFailedUploads()
        }
    }

    func shouldPresentPrompt(for trigger: DailyPhotoPromptTrigger, now: Date = .now) -> Bool {
        normalizePromptRecordIfNeeded(for: now)

        if hasPhotoToday {
            return false
        }

        switch trigger {
        case .firstOpen:
            guard !promptRecord.initialPromptShown else {
                return false
            }

            promptRecord.initialPromptShown = true
            promptRecord.lastPromptAt = now
            persistPromptRecord()
            return true

        case .engagement:
            // The app is usually resumed from the background on a new day rather
            // than relaunched, so `.firstOpen` never runs; the first engagement
            // of the day stands in for it instead of blocking every prompt.
            guard promptRecord.initialPromptShown else {
                promptRecord.initialPromptShown = true
                promptRecord.lastPromptAt = now
                persistPromptRecord()
                return true
            }

            guard now.timeIntervalSince(promptRecord.lastPromptAt ?? .distantPast) >= 20 * 60 else {
                return false
            }

            let minutesSinceStartOfDay = Self.minutesSinceStartOfDay(for: now)
            guard let nextOffset = promptRecord.randomPromptOffsets.first(where: {
                $0 <= minutesSinceStartOfDay && !promptRecord.deliveredPromptOffsets.contains($0)
            }) else {
                return false
            }

            promptRecord.deliveredPromptOffsets.append(nextOffset)
            promptRecord.lastPromptAt = now
            persistPromptRecord()
            return true
        }
    }

    private func restorePersistedState() {
        if let data = defaults.data(forKey: namespacedKey(Keys.entries)),
           let decoded = try? decoder.decode([String: DailyPhotoEntry].self, from: data)
        {
            entriesByDay = decoded
        } else {
            entriesByDay = [:]
        }

        if let data = defaults.data(forKey: namespacedKey(Keys.promptRecord)),
           let decoded = try? decoder.decode(DailyPhotoPromptRecord.self, from: data)
        {
            promptRecord = decoded
        } else {
            promptRecord = DailyPhotoPromptRecord.make(for: .now)
        }

        backupChoice = defaults.object(forKey: namespacedKey(Keys.backupChoice)) as? Bool
        normalizePromptRecordIfNeeded(for: .now)
    }

    private func normalizePromptRecordIfNeeded(for date: Date) {
        let today = Self.ymd(for: date)
        guard promptRecord.ymd != today else {
            return
        }

        promptRecord = DailyPhotoPromptRecord.make(for: date)
        persistPromptRecord()
    }

    private func persistEntries() {
        guard let data = try? encoder.encode(entriesByDay) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(Keys.entries))
    }

    private func persistPromptRecord() {
        guard let data = try? encoder.encode(promptRecord) else {
            return
        }

        defaults.set(data, forKey: namespacedKey(Keys.promptRecord))
    }

    private func namespacedKey(_ key: String) -> String {
        "\(storageNamespace).\(key)"
    }

    private static func namespace(for userID: String?) -> String {
        guard let userID, !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "guest"
        }

        return "user.\(userID)"
    }

    private static func normalizedUserID(_ userID: String?) -> String? {
        userID?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private var photoStorageDirectory: URL {
        defaultsDirectory
            .appendingPathComponent("AIscendDailyPhotos", isDirectory: true)
            .appendingPathComponent(storageNamespace, isDirectory: true)
    }

    private var defaultsDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    }

    nonisolated static func ymd(for date: Date) -> String {
        AIscendDayKey.string(for: date)
    }

    nonisolated static func date(from ymd: String) -> Date? {
        AIscendDayKey.date(from: ymd)
    }

    nonisolated static func minutesSinceStartOfDay(for date: Date) -> Int {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }
}

private extension DailyPhotoStore {
    func loadRemoteEntries() async {
        guard authenticatedUserID != nil else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard let userID = authenticatedUserID else {
            return
        }

        // Photos taken here are saved locally and uploaded one by one, so this pull only
        // finds photos from other devices. It used to download every photo document on
        // every launch (one more each day). Now: a full pull the first time, then at most
        // twice a day just the most recent month.
        let syncKey = "aiscend.dailyPhotos.lastRemoteSync.\(userID)"
        let lastSync = UserDefaults.standard.double(forKey: syncKey)
        let now = Date().timeIntervalSince1970
        if lastSync > 0, now - lastSync < 12 * 60 * 60 {
            return
        }

        isSyncing = true
        defer {
            isSyncing = false
        }

        do {
            var query: Query = Firestore.firestore()
                .collection("Users")
                .document(userID)
                .collection("dailyPhotos")
                .order(by: "date", descending: true)
            if lastSync > 0 {
                query = query.limit(to: 31)
            }
            let snapshot = try await getDocuments(query)
            guard authenticatedUserID == userID else { return }
            UserDefaults.standard.set(now, forKey: syncKey)

            var mergedEntries = entriesByDay
            for document in snapshot.documents {
                guard let remoteEntry = dailyPhotoEntry(from: document.data(), documentID: document.documentID) else {
                    continue
                }

                let existing = mergedEntries[remoteEntry.ymd]
                mergedEntries[remoteEntry.ymd] = merge(local: existing, remote: remoteEntry)
            }

            entriesByDay = mergedEntries
            persistEntries()
            syncErrorMessage = nil

            for entry in mergedEntries.values where imageURL(for: entry) == nil && entry.photoUrl != nil {
                Task {
                    await warmLocalImageCache(for: entry)
                }
            }
        } catch {
            syncErrorMessage = "Daily photo sync will retry when the connection settles."
        }
        #endif
    }

    func recoverFailedUploads() async {
        for entry in entriesByDay.values where entry.uploadState == .failed || entry.uploadState == .uploading {
            await syncEntryForDay(entry.ymd)
        }
    }

    func syncEntryForDay(_ ymd: String) async {
        let key = PhotoUploadKey(namespace: storageNamespace, day: ymd)
        guard syncingPhotos.insert(key).inserted else { return }
        defer { syncingPhotos.remove(key) }

        // A retake can arrive while the previous revision is uploading to the same remote path.
        while storageNamespace == key.namespace, backsUpPhotos, authenticatedUserID != nil,
              var entry = entriesByDay[ymd], imageURL(for: entry) != nil {
            entry.uploadState = .uploading
            entry.failedUploadReason = nil
            entriesByDay[ymd] = entry
            persistEntries()

            let result: Result<DailyPhotoEntry, Error>
            do {
                result = .success(try await uploadAndPersist(entry))
            } catch {
                result = .failure(error)
            }

            guard storageNamespace == key.namespace, var current = entriesByDay[ymd] else { return }
            guard current.relativePath == entry.relativePath else { continue }
            switch result {
            case .success(let synced):
                current.photoUrl = synced.photoUrl
                current.storagePath = synced.storagePath
                current.uploadState = synced.uploadState
                current.failedUploadReason = nil
            case .failure:
                current.uploadState = .failed
                current.failedUploadReason = "Upload paused. AIscend will retry."
            }
            entriesByDay[ymd] = current
            persistEntries()
            syncErrorMessage = current.failedUploadReason
            return
        }
    }

    func uploadAndPersist(_ entry: DailyPhotoEntry) async throws -> DailyPhotoEntry {
        #if canImport(FirebaseStorage) && canImport(FirebaseFirestore)
        guard let userID = authenticatedUserID else {
            return entry
        }

        guard let localURL = imageURL(for: entry) else {
            return entry
        }

        let data = try Data(contentsOf: localURL)
        let storagePath = "users/\(userID)/dailyPhotos/\(entry.ymd).jpg"
        let reference = Storage.storage().reference().child(storagePath)
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.cacheControl = "private, max-age=31536000"
        metadata.customMetadata = [
            "uid": userID,
            "userId": userID,
            "uploadDate": entry.ymd,
            "source": "daily-photo",
            "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        ]

        try await putData(data, metadata: metadata, on: reference)
        let url = try await downloadURL(for: reference)

        var synced = entry
        synced.userId = userID
        synced.photoUrl = url.absoluteString
        synced.storagePath = storagePath
        synced.uploadState = .synced
        synced.failedUploadReason = nil

        try await setData(firestorePayload(for: synced), on: firestoreReference(for: synced, userID: userID), merge: true)
        return synced
        #else
        return entry
        #endif
    }

    func persistFirestoreDocument(for entry: DailyPhotoEntry) async {
        #if canImport(FirebaseFirestore)
        guard let userID = authenticatedUserID else {
            return
        }

        do {
            try await setData(firestorePayload(for: entry), on: firestoreReference(for: entry, userID: userID), merge: true)
            syncErrorMessage = nil
        } catch {
            syncErrorMessage = "Metadata saved locally and will sync later."
        }
        #endif
    }

    func deleteRemoteEntry(_ entry: DailyPhotoEntry) async {
        #if canImport(FirebaseStorage) && canImport(FirebaseFirestore)
        guard let userID = authenticatedUserID else {
            return
        }

        try? await deleteDocument(firestoreReference(for: entry, userID: userID))

        if let storagePath = entry.storagePath?.nilIfEmpty {
            try? await deleteStorageObject(Storage.storage().reference().child(storagePath))
        }
        #endif
    }

    func warmLocalImageCache(for entry: DailyPhotoEntry) async {
        guard let photoUrl = entry.photoUrl,
              let remoteURL = URL(string: photoUrl) else {
            return
        }

        let namespace = storageNamespace
        do {
            let (data, _) = try await URLSession.shared.data(from: remoteURL)
            guard storageNamespace == namespace, var current = entriesByDay[entry.ymd],
                  current.relativePath == entry.relativePath, current.photoUrl == photoUrl,
                  imageURL(for: current) == nil else { return }
            try FileManager.default.createDirectory(
                at: photoStorageDirectory,
                withIntermediateDirectories: true
            )
            let localPath = entry.relativePath.isEmpty ? cachedFilename(for: entry) : entry.relativePath
            let localURL = photoStorageDirectory.appendingPathComponent(localPath, isDirectory: false)
            try data.write(to: localURL, options: .atomic)

            current.relativePath = localPath
            entriesByDay[entry.ymd] = current
            persistEntries()
        } catch {
            // The remote URL remains available; offline cache can retry on next launch.
        }
    }

    func merge(local: DailyPhotoEntry?, remote: DailyPhotoEntry) -> DailyPhotoEntry {
        guard var local else {
            var remoteWithPath = remote
            if remoteWithPath.relativePath.isEmpty {
                remoteWithPath.relativePath = cachedFilename(for: remoteWithPath)
            }
            return remoteWithPath
        }

        local.userId = remote.userId
        local.photoUrl = remote.photoUrl ?? local.photoUrl
        local.storagePath = remote.storagePath ?? local.storagePath
        local.notes = remote.notes.isEmpty ? local.notes : remote.notes
        local.weight = remote.weight ?? local.weight
        local.mood = remote.mood ?? local.mood
        local.routineCompleted = remote.routineCompleted || local.routineCompleted
        local.scanLinked = remote.scanLinked || local.scanLinked
        local.linkedScanScore = remote.linkedScanScore ?? local.linkedScanScore
        local.visibilityState = remote.visibilityState
        if local.uploadState != .failed, local.uploadState != .uploading {
            local.uploadState = remote.uploadState
        }
        return local
    }

    func cachedFilename(for entry: DailyPhotoEntry) -> String {
        let sanitizedNamespace = storageNamespace.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "-", options: .regularExpression)
        return "daily-photo-\(sanitizedNamespace)-\(entry.ymd).jpg"
    }

    #if canImport(FirebaseFirestore)
    func firestoreReference(for entry: DailyPhotoEntry, userID: String) -> DocumentReference {
        Firestore.firestore()
            .collection("Users")
            .document(userID)
            .collection("dailyPhotos")
            .document(entry.ymd)
    }

    func firestorePayload(for entry: DailyPhotoEntry) -> [String: Any] {
        var payload: [String: Any] = [
            "userId": authenticatedUserID ?? entry.userId,
            "date": entry.ymd,
            "createdAt": Timestamp(date: entry.createdAt),
            "notes": entry.notes,
            "routineCompleted": entry.routineCompleted,
            "scanLinked": entry.scanLinked,
            "visibilityState": entry.visibilityState.rawValue,
            "source": "daily-photo-ios",
            "updatedAt": Timestamp(date: .now)
        ]

        if let photoUrl = entry.photoUrl?.nilIfEmpty {
            payload["photoUrl"] = photoUrl
        }
        if let storagePath = entry.storagePath?.nilIfEmpty {
            payload["storagePath"] = storagePath
        }
        if let mood = entry.mood?.nilIfEmpty {
            payload["mood"] = mood
        }
        if let weight = entry.weight {
            payload["weight"] = weight
        }
        if let linkedScanScore = entry.linkedScanScore {
            payload["linkedScanScore"] = linkedScanScore
        }

        return payload
    }

    func dailyPhotoEntry(from data: [String: Any], documentID: String) -> DailyPhotoEntry? {
        let date = (data["date"] as? String)?.nilIfEmpty ?? documentID
        let createdAt: Date
        if let timestamp = data["createdAt"] as? Timestamp {
            createdAt = timestamp.dateValue()
        } else {
            createdAt = Self.date(from: date) ?? .now
        }

        let stateRaw = data["visibilityState"] as? String ?? DailyPhotoVisibilityState.private.rawValue
        let visibility = DailyPhotoVisibilityState(rawValue: stateRaw) ?? .private
        let remotePath = data["storagePath"] as? String
        let entry = DailyPhotoEntry(
            ymd: date,
            userId: (data["userId"] as? String) ?? authenticatedUserID ?? "",
            photoUrl: data["photoUrl"] as? String,
            storagePath: remotePath,
            relativePath: cachedFilename(for: DailyPhotoEntry(ymd: date, userId: "", relativePath: "", createdAt: createdAt)),
            createdAt: createdAt,
            notes: data["notes"] as? String ?? "",
            weight: data["weight"] as? Double,
            mood: data["mood"] as? String,
            routineCompleted: data["routineCompleted"] as? Bool ?? false,
            scanLinked: data["scanLinked"] as? Bool ?? false,
            linkedScanScore: data["linkedScanScore"] as? Double,
            visibilityState: visibility,
            uploadState: .synced
        )
        return entry
    }

    func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendDailyPhotos", code: -1))
                }
            }
        }
    }

    func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func deleteDocument(_ reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    #endif

    #if canImport(FirebaseStorage)
    func putData(_ data: Data, metadata: StorageMetadata, on reference: StorageReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.putData(data, metadata: metadata) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func downloadURL(for reference: StorageReference) async throws -> URL {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            reference.downloadURL { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendDailyPhotos", code: -2))
                }
            }
        }
    }

    func deleteStorageObject(_ reference: StorageReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    #endif
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
