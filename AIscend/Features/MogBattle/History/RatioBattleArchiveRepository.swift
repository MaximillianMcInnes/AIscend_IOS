//
//  RatioBattleArchiveRepository.swift
//  AIscend
//

import CryptoKit
import Foundation

protocol RatioBattleArchiveRepositoryProtocol: Sendable {
    func load(scopeID: String) async throws -> [ArchivedRatioBattleRecord]
    func save(_ records: [ArchivedRatioBattleRecord], scopeID: String) async throws
}

actor RatioBattleArchiveRepository: RatioBattleArchiveRepositoryProtocol {
    private let directory: URL
    private let fileManager: FileManager

    init(
        directory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.directory = directory ?? Self.defaultDirectory(fileManager: fileManager)
    }

    func load(scopeID: String) async throws -> [ArchivedRatioBattleRecord] {
        let url = fileURL(scopeID: scopeID)
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        let decoder = PropertyListDecoder()
        return try decoder.decode([ArchivedRatioBattleRecord].self, from: data)
    }

    func save(_ records: [ArchivedRatioBattleRecord], scopeID: String) async throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(records)
        try data.write(to: fileURL(scopeID: scopeID), options: [.atomic, .completeFileProtection])
    }

    private func fileURL(scopeID: String) -> URL {
        let digest = SHA256.hash(data: Data(scopeID.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("ratio-battles-\(digest).plist", isDirectory: false)
    }

    private static func defaultDirectory(fileManager: FileManager) -> URL {
        let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return root.appendingPathComponent("AIscend/RatioBattles", isDirectory: true)
    }
}
