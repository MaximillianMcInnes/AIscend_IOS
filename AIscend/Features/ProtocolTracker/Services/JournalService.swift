//
//  JournalService.swift
//  AIscend
//

import Foundation

struct JournalService {
    func fetchJournalEntries(userID: String?) async -> [JournalEntry] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .journalEntries)
                    .order(by: "createdAt", descending: true)
            )
            let entries = snapshot.documents.compactMap { JournalEntry(firestoreID: $0.documentID, data: $0.data()) }
            return entries
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func createJournalEntry(_ entry: JournalEntry, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                entry.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .journalEntries).document(entry.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    func link(_ entry: JournalEntry, to protocolIDs: [String]) -> JournalEntry {
        var updated = entry
        updated.relatedProtocolIds = protocolIDs
        return updated
    }

    func filter(
        entries: [JournalEntry],
        tag: String? = nil,
        protocolID: String? = nil,
        dateRange: ClosedRange<Date>? = nil
    ) -> [JournalEntry] {
        entries.filter { entry in
            let tagMatches = tag.map { entry.tags.contains($0) } ?? true
            let protocolMatches = protocolID.map { entry.relatedProtocolIds.contains($0) } ?? true
            let dateMatches = dateRange.map { $0.contains(entry.createdAt) } ?? true
            return tagMatches && protocolMatches && dateMatches
        }
    }
}
