//
//  AIscendChatLocalStore.swift
//  AIscend
//
//  On-device copy of the user's chat threads. The chat opens from it instantly,
//  every message is written here before Firestore, and threads whose cloud save
//  failed are retried on the next load, so a conversation is never lost to a bad
//  connection, a killed app or leaving the tab mid-reply.
//

import Foundation

struct AIscendChatCachedThread: Codable, Equatable {
    var id: String
    var email: String
    var title: String
    var messages: [AIscendChatMessage]
    var updatedAt: Date
    var createdAt: Date
    var sources: [AIscendChatSource]
    /// True until Firestore has confirmed this version.
    var needsSync: Bool

    init(thread: AIscendChatThread, needsSync: Bool) {
        id = thread.id
        email = thread.email
        title = thread.title
        messages = thread.messages
        updatedAt = thread.updatedAt
        createdAt = thread.createdAt
        sources = thread.sources
        self.needsSync = needsSync
    }

    var thread: AIscendChatThread {
        AIscendChatThread(
            id: id,
            email: email,
            title: title,
            messages: messages,
            updatedAt: updatedAt,
            createdAt: createdAt,
            sources: sources
        )
    }
}

actor AIscendChatLocalStore {
    static let shared = AIscendChatLocalStore()

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var cache: [String: [AIscendChatCachedThread]] = [:]

    init() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func threads(for userID: String) -> [AIscendChatCachedThread] {
        if let cached = cache[userID] {
            return cached
        }
        guard let data = try? Data(contentsOf: fileURL(for: userID)),
              let decoded = try? decoder.decode([AIscendChatCachedThread].self, from: data) else {
            cache[userID] = []
            return []
        }
        cache[userID] = decoded
        return decoded
    }

    /// Inserts or replaces one thread. A synced write never downgrades a newer unsynced one.
    func upsert(_ thread: AIscendChatThread, needsSync: Bool, for userID: String) {
        var threads = threads(for: userID)
        let entry = AIscendChatCachedThread(thread: thread, needsSync: needsSync)
        if let index = threads.firstIndex(where: { $0.id == thread.id }) {
            let existing = threads[index]
            if !needsSync, existing.needsSync, existing.updatedAt > thread.updatedAt {
                return
            }
            threads[index] = entry
        } else {
            threads.append(entry)
        }
        write(threads, for: userID)
    }

    /// Merges a fresh Firestore listing with the local copy. Remote wins unless the local
    /// version is newer and still waiting to sync; those are returned for a retry.
    func merge(remote: [AIscendChatThread], for userID: String) -> (threads: [AIscendChatThread], pending: [AIscendChatThread]) {
        let local = threads(for: userID)
        var merged: [String: AIscendChatCachedThread] = [:]
        for thread in remote {
            merged[thread.id] = AIscendChatCachedThread(thread: thread, needsSync: false)
        }

        var pending: [AIscendChatThread] = []
        for entry in local where entry.needsSync {
            if let remoteEntry = merged[entry.id],
               remoteEntry.updatedAt >= entry.updatedAt,
               remoteEntry.messages.count >= entry.messages.count {
                continue
            }
            merged[entry.id] = entry
            pending.append(entry.thread)
        }

        let sorted = merged.values.sorted { $0.updatedAt > $1.updatedAt }
        write(sorted, for: userID)
        return (sorted.map(\.thread), pending)
    }

    /// Puts back an earlier version, e.g. after a question that never got an answer.
    func restore(_ thread: AIscendChatThread, for userID: String) {
        var threads = threads(for: userID)
        threads.removeAll { $0.id == thread.id }
        threads.append(AIscendChatCachedThread(thread: thread, needsSync: false))
        write(threads, for: userID)
    }

    func remove(threadID: String, for userID: String) {
        var threads = threads(for: userID)
        threads.removeAll { $0.id == threadID }
        write(threads, for: userID)
    }

    func clear(for userID: String) {
        cache[userID] = nil
        try? FileManager.default.removeItem(at: fileURL(for: userID))
    }

    private func write(_ threads: [AIscendChatCachedThread], for userID: String) {
        // Keep the newest 200 so the file stays small.
        let trimmed = Array(threads.sorted { $0.updatedAt > $1.updatedAt }.prefix(200))
        cache[userID] = trimmed
        guard let data = try? encoder.encode(trimmed) else { return }
        let url = fileURL(for: userID)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func fileURL(for userID: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let safeID = userID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "user"
        return base
            .appendingPathComponent("AIscendChat", isDirectory: true)
            .appendingPathComponent("\(safeID).json")
    }
}

enum AIscendChatThreadID {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")

    /// Same shape as a Firestore auto-ID, chosen before the first save so retries and
    /// the local copy all point at one document instead of creating duplicates.
    static func make() -> String {
        String((0..<20).map { _ in alphabet.randomElement()! })
    }
}
