//
//  SkinLabsFaceScanHandoff.swift
//  AIscend
//

import Foundation
import UIKit

/// Carries the front photo of the latest face scan into Skin Labs, so "Scan my
/// skin" after a face scan starts with that photo already in place.
///
/// The face scan uploads PNG, but the skin service only accepts JPEG, so the
/// photo is re-encoded once when the face scan finishes and kept on disk. That
/// way the handoff survives the scan screens closing, the post-scan upsell and
/// an app relaunch on the results screen.
@MainActor
enum SkinLabsFaceScanHandoff {
    private static var isHandoffRequested = false
    private static var fallbackFrontRawValue: String?
    private static var saveTask: Task<Void, Never>?

    /// Called when a face scan finishes. Replaces any earlier saved photo.
    static func saveFrontPhoto(_ data: Data) {
        saveTask?.cancel()
        saveTask = Task.detached(priority: .utility) {
            guard let prepared = await UIImage.aiscendPreparedScanImage(
                from: data,
                cropToPortrait: true,
                encoding: .jpeg
            ) else {
                return
            }
            guard !Task.isCancelled else { return }
            try? store(prepared.data)
        }
    }

    /// Called when the person taps "Scan my skin" from face scan results. The
    /// raw value is the record's `frontUrl`, used if no saved copy exists
    /// (e.g. a scan made before this handoff was added).
    static func requestHandoff(frontRawValue: String?) {
        isHandoffRequested = true
        fallbackFrontRawValue = frontRawValue
    }

    /// Returns the face scan photo once per handoff request, ready for the
    /// skin service. Nil when Skin Labs was opened from anywhere else.
    static func takeRequestedPhoto() async -> (image: UIImage, data: Data)? {
        guard isHandoffRequested else { return nil }
        isHandoffRequested = false
        let rawValue = fallbackFrontRawValue
        fallbackFrontRawValue = nil

        // Let a save that is still encoding finish before reading the file.
        await saveTask?.value

        if let data = try? Data(contentsOf: try fileURL()),
           let image = UIImage(data: data) {
            return (image, data)
        }

        guard let sourceData = await sourceData(forRawValue: rawValue),
              let prepared = await UIImage.aiscendPreparedScanImage(from: sourceData, cropToPortrait: true, encoding: .jpeg)
        else {
            SkinAnalysisDiagnostics.warning("face_scan_handoff_missing", "had_fallback=\(rawValue != nil)")
            return nil
        }

        try? store(prepared.data)
        return prepared
    }

    /// Removes the saved photo, e.g. on sign-out.
    static func clear() {
        saveTask?.cancel()
        isHandoffRequested = false
        fallbackFrontRawValue = nil
        if let url = try? fileURL() {
            try? FileManager.default.removeItem(at: url)
        }
    }

    nonisolated private static func store(_ data: Data) throws {
        try data.write(to: fileURL(), options: [.atomic, .completeFileProtection])
    }

    nonisolated private static func fileURL() throws -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = root.appendingPathComponent("SkinLabsHandoff", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("face-scan-front.jpg")
    }

    private static func sourceData(forRawValue rawValue: String?) async -> Data? {
        let source = ScanPhotoSource(rawValue: rawValue)
        if let localURL = source.localURL,
           let data = try? Data(contentsOf: localURL, options: [.mappedIfSafe]) {
            return data
        }
        guard let remoteURL = source.remoteURL,
              let download = try? await URLSession.shared.data(from: remoteURL)
        else {
            return nil
        }
        if let httpResponse = download.1 as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            return nil
        }
        return download.0
    }
}
