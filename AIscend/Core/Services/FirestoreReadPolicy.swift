//
//  FirestoreReadPolicy.swift
//  AIscend
//
//  Firestore keeps an on-device copy of every document the app has read or written.
//  Reading that copy is instant and costs no billed reads. Background syncs that ran
//  recently opt into it for every read they make, instead of re-downloading hundreds
//  of unchanged documents each time the app opens.
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum FirestoreReadPolicy {
    /// True inside `withValue` blocks whose data was synced from the server recently.
    @TaskLocal static var prefersCache = false
}

/// Remembers when a document path was last fetched from the server, so a second
/// screen asking for the same document moments later can take the cached copy.
enum FirestoreRecentReads {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var fetchedAt: [String: Date] = [:]

    static func markFetched(_ path: String, at date: Date = Date()) {
        lock.lock()
        fetchedAt[path] = date
        lock.unlock()
    }

    static func wasFetched(_ path: String, within interval: TimeInterval, now: Date = Date()) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let date = fetchedAt[path] else { return false }
        return now.timeIntervalSince(date) < interval
    }
}

#if canImport(FirebaseFirestore)
extension Query {
    /// Serves the query from the on-device cache when the caller allows it. An empty
    /// cache result still goes to the server, so a cold cache never hides real data.
    func aiscendGetDocuments() async throws -> QuerySnapshot {
        if FirestoreReadPolicy.prefersCache,
           let cached = try? await getDocuments(source: .cache),
           !cached.isEmpty {
            return cached
        }
        return try await getDocuments()
    }
}

extension DocumentReference {
    /// Serves the document from the on-device cache when the caller allows it; a
    /// missing cached copy falls back to the server.
    ///
    /// `reusingServerReadWithin` also takes the cached copy when this exact document was
    /// fetched from the server that recently (by any caller using these helpers).
    func aiscendGetDocument(reusingServerReadWithin reuseWindow: TimeInterval = 0) async throws -> DocumentSnapshot {
        let reusesRecentRead = reuseWindow > 0 && FirestoreRecentReads.wasFetched(path, within: reuseWindow)
        if FirestoreReadPolicy.prefersCache || reusesRecentRead,
           let cached = try? await getDocument(source: .cache),
           cached.exists {
            return cached
        }
        let snapshot = try await getDocument()
        if !snapshot.metadata.isFromCache {
            FirestoreRecentReads.markFetched(path)
        }
        return snapshot
    }
}
#endif
