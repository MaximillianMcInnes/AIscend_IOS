//
//  RatioBattleResultStore.swift
//  AIscend
//

import Foundation

@MainActor
final class RatioBattleResultStore: ObservableObject {
    static let shared = RatioBattleResultStore()

    @Published private(set) var records: [ArchivedRatioBattleRecord] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let repository: RatioBattleArchiveRepositoryProtocol
    private var scopeID: String?

    init(repository: RatioBattleArchiveRepositoryProtocol = RatioBattleArchiveRepository()) {
        self.repository = repository
    }

    func applyAuthenticatedUserID(_ userID: String?) async {
        guard let resolved = userID?.trimmingCharacters(in: .whitespacesAndNewlines), !resolved.isEmpty else {
            scopeID = nil
            records = []
            errorMessage = nil
            return
        }
        guard scopeID != resolved else { return }

        scopeID = resolved
        records = []
        errorMessage = nil
        isLoading = true
        defer { if scopeID == resolved { isLoading = false } }
        // Show what is already on this device straight away; the cloud merge below can take
        // several seconds on a slow connection and used to hold the whole archive hostage.
        let cached = await repository.loadCached(scopeID: resolved)
        guard scopeID == resolved else { return }
        records = cached
        let cachedIDs = Set(cached.map(\.id))
        do {
            let loaded = try await repository.load(scopeID: resolved)
            guard scopeID == resolved else { return }
            // Keep any battle finished while the sync was in flight.
            let loadedIDs = Set(loaded.map(\.id))
            let addedMeanwhile = records.filter { !cachedIDs.contains($0.id) && !loadedIDs.contains($0.id) }
            records = PreviousBattlesSortMode.newest.sorted(loaded + addedMeanwhile)
        } catch {
            guard scopeID == resolved, records.isEmpty else { return }
            errorMessage = "Saved battles could not be loaded on this device."
        }
    }

    @discardableResult
    func cacheCompletedBattle(
        id: String,
        result: RatioBattleResult,
        personAName: String = "Person A",
        personBName: String = "Person B",
        personAPhotoData: Data?,
        personBPhotoData: Data?,
        createdAt: Date = Date()
    ) async -> ArchivedRatioBattleRecord {
        let record = ArchivedRatioBattleRecord(
            id: id,
            createdAt: createdAt,
            personAName: personAName,
            personBName: personBName,
            result: result,
            personAPhotoData: personAPhotoData,
            personBPhotoData: personBPhotoData
        )
        records.removeAll { $0.id == id }
        records.insert(record, at: 0)
        await persistCurrentRecords()
        return record
    }

    func record(id: String) -> ArchivedRatioBattleRecord? {
        records.first { $0.id == id }
    }

    func remove(id: String) async {
        records.removeAll { $0.id == id }
        await persistCurrentRecords()
    }

    private func persistCurrentRecords() async {
        guard let scopeID else {
            errorMessage = "Sign in is required to save battle history."
            return
        }
        do {
            try await repository.save(records, scopeID: scopeID)
            errorMessage = nil
        } catch {
            errorMessage = "This battle is cached for the current session but could not be saved on this device."
        }
    }
}
