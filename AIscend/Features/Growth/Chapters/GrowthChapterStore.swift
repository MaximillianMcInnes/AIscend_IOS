//
//  GrowthChapterStore.swift
//  AIscend
//

import Foundation

private struct GrowthChapterState: Codable {
    var chaptersByUser: [String: [GrowthChapter]] = [:]
}

actor GrowthChapterStore {
    static let shared = GrowthChapterStore()

    private let fileURL: URL
    private var state: GrowthChapterState?

    init(directoryURL: URL? = nil) {
        let base = directoryURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("AIscend", isDirectory: true)
        fileURL = base.appendingPathComponent("growth-chapters-v1.json")
    }

    func chapters(userID: String) throws -> [GrowthChapter] {
        try load().chaptersByUser[userID, default: []].sorted { $0.startedAt < $1.startedAt }
    }

    func start(_ chapter: GrowthChapter, ending previous: GrowthChapter?) throws {
        guard chapter.userID == previous?.userID || previous == nil else { throw GrowthChapterStoreError.accountMismatch }
        var value = try load()
        var chapters = value.chaptersByUser[chapter.userID, default: []]
        if let previous, let index = chapters.firstIndex(where: { $0.id == previous.id }) { chapters[index] = previous }
        chapters.removeAll { $0.id == chapter.id }
        chapters.append(chapter)
        value.chaptersByUser[chapter.userID] = chapters
        try persist(value)
    }

    private func load() throws -> GrowthChapterState {
        if let state { return state }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let value = GrowthChapterState()
            state = value
            return value
        }
        let value = try JSONDecoder().decode(GrowthChapterState.self, from: Data(contentsOf: fileURL))
        state = value
        return value
    }

    private func persist(_ value: GrowthChapterState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: fileURL, options: [.atomic, .completeFileProtection])
        state = value
    }
}

enum GrowthChapterStoreError: Error, Equatable {
    case accountMismatch
}
