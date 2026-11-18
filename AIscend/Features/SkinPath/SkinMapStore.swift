//
//  SkinMapStore.swift
//  AIscend
//
//  Breakout maps and their photos, kept on this phone in a folder per account.
//  "Delete account" removes the whole folder (ScanLocalAccountDataStore.clear).
//
//  shortcut: local only, so a reinstall forgets the maps and grants a new free map;
//  back the index up to the account (AccountBackup) if that starts to matter.
//

import Foundation
import UIKit

@MainActor
final class SkinMapStore: ObservableObject {
    static let shared = SkinMapStore()

    @Published private(set) var records: [SkinMapRecord] = []
    private var folder: URL?

    nonisolated static var rootFolder: URL {
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("SkinMaps", isDirectory: true)
    }

    /// Newest first.
    var latest: SkinMapRecord? { records.first }

    nonisolated static func folder(for userID: String?) -> URL {
        let name = (userID?.isEmpty == false ? userID! : "signed-out")
            .replacingOccurrences(of: "/", with: "_")
        return rootFolder.appendingPathComponent(name, isDirectory: true)
    }

    func configure(userID: String?) {
        let folder = Self.folder(for: userID)
        guard folder != self.folder else { return }
        self.folder = folder
        records = (try? Data(contentsOf: folder.appendingPathComponent("index.json")))
            .flatMap { try? JSONDecoder().decode([SkinMapRecord].self, from: $0) }?
            .sorted { $0.createdAt > $1.createdAt } ?? []
    }

    @discardableResult
    func add(photo: UIImage, area: SkinArea, spots: [BreakoutSpot], createdAt: Date = Date()) throws -> SkinMapRecord {
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = UUID()
        let fileName = "\(id.uuidString).jpg"
        // Re-encoding drops the photo's metadata (location included).
        guard let data = photo.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: folder.appendingPathComponent(fileName), options: [.atomic, .completeFileProtection])
        let record = SkinMapRecord(id: id, createdAt: createdAt, area: area, spots: spots, photoFileName: fileName)
        let updated = ([record] + records).sorted { $0.createdAt > $1.createdAt }
        do {
            try JSONEncoder().encode(updated).write(to: folder.appendingPathComponent("index.json"), options: [.atomic, .completeFileProtection])
        } catch {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(fileName))
            throw error
        }
        records = updated
        return record
    }

    func photo(for record: SkinMapRecord) -> UIImage? {
        folder.flatMap { UIImage(contentsOfFile: $0.appendingPathComponent(record.photoFileName).path) }
    }

    /// One account's maps and photos on this phone.
    nonisolated static func clearStoredData(userID: String?) {
        let folder = folder(for: userID)
        try? FileManager.default.removeItem(at: folder)
        Task { @MainActor in
            guard shared.folder == folder else { return }
            shared.records = []
            shared.folder = nil
        }
    }
}
