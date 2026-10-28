//
//  FacePresentationCache.swift
//  AIscend
//

import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct FacePresentationCacheKey: Codable, Hashable, Sendable {
    let scanID: String
    let sourceIdentifier: String
    let orientationRawValue: UInt32
    let processingVersion: String
    let segmentationEnabled: Bool

    var digest: String {
        let data = Data("\(scanID)|\(sourceIdentifier)|\(orientationRawValue)|\(processingVersion)|\(segmentationEnabled)".utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

actor FacePresentationCache {
    static let shared = FacePresentationCache()

    private struct Metadata: Codable {
        let key: FacePresentationCacheKey
        let sourceWidth: Double
        let sourceHeight: Double
        let orientedWidth: Double
        let orientedHeight: Double
        let faceRect: CodableRect
        let cropRect: CodableRect
        let points: [String: NormalizedFacePoint]
        let reliabilities: [String: Double]
        let confidence: Double
        let extractionMode: FaceExtractionMode
        let processingVersion: String
        let hasSegmentedImage: Bool
    }

    private struct CodableRect: Codable {
        let x: Double
        let y: Double
        let width: Double
        let height: Double

        init(_ rect: CGRect) {
            x = rect.minX; y = rect.minY; width = rect.width; height = rect.height
        }

        var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    }

    private var memory: [FacePresentationCacheKey: ProcessedFacePresentation] = [:]
    private var accessOrder: [FacePresentationCacheKey] = []
    private let memoryLimit = 12
    private let fileManager: FileManager
    private let directory: URL

    init(fileManager: FileManager = .default, directory: URL? = nil) {
        self.fileManager = fileManager
        let base = directory ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        self.directory = base
            .appendingPathComponent("AIscendFacePresentation", isDirectory: true)
            .appendingPathComponent(VisionFacePresentationProcessor.processingVersion, isDirectory: true)
    }

    func value(for key: FacePresentationCacheKey) -> ProcessedFacePresentation? {
        if let value = memory[key] {
            touch(key)
            return value
        }
        do {
            let value = try readFromDisk(key: key)
            insertMemory(value, for: key)
            return value
        } catch {
            try? removeFiles(for: key)
            return nil
        }
    }

    func insert(_ value: ProcessedFacePresentation, for key: FacePresentationCacheKey) {
        removeStaleEntries(for: key)
        insertMemory(value, for: key)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try writeToDisk(value, key: key)
        } catch {
            try? removeFiles(for: key)
        }
    }

    func invalidate(scanID: String) {
        memory = memory.filter { $0.key.scanID != scanID }
        accessOrder.removeAll { $0.scanID == scanID }
        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for metadataURL in files where metadataURL.pathExtension == "json" {
            guard let data = try? Data(contentsOf: metadataURL),
                  let metadata = try? JSONDecoder().decode(Metadata.self, from: data),
                  metadata.key.scanID == scanID
            else { continue }
            try? removeFiles(for: metadata.key)
        }
    }

    func removeAll() {
        memory.removeAll()
        accessOrder.removeAll()
        try? fileManager.removeItem(at: directory)
    }

    private func insertMemory(_ value: ProcessedFacePresentation, for key: FacePresentationCacheKey) {
        memory[key] = value
        touch(key)
        while accessOrder.count > memoryLimit, let oldest = accessOrder.first {
            accessOrder.removeFirst()
            memory.removeValue(forKey: oldest)
        }
    }

    private func removeStaleEntries(for key: FacePresentationCacheKey) {
        let staleMemoryKeys = memory.keys.filter {
            $0.scanID == key.scanID
                && ($0.sourceIdentifier != key.sourceIdentifier || $0.orientationRawValue != key.orientationRawValue)
        }
        staleMemoryKeys.forEach { memory.removeValue(forKey: $0) }
        accessOrder.removeAll { staleMemoryKeys.contains($0) }

        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for metadataURL in files where metadataURL.pathExtension == "json" {
            guard let data = try? Data(contentsOf: metadataURL),
                  let metadata = try? JSONDecoder().decode(Metadata.self, from: data),
                  metadata.key.scanID == key.scanID,
                  (metadata.key.sourceIdentifier != key.sourceIdentifier
                    || metadata.key.orientationRawValue != key.orientationRawValue)
            else { continue }
            try? removeFiles(for: metadata.key)
        }
    }

    private func touch(_ key: FacePresentationCacheKey) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private func readFromDisk(key: FacePresentationCacheKey) throws -> ProcessedFacePresentation {
        let metadata = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: url(key, suffix: "json")))
        guard metadata.key == key,
              metadata.processingVersion == VisionFacePresentationProcessor.processingVersion,
              let crop = Self.readImage(url(key, suffix: "crop.png"))
        else { throw FacePresentationError.cacheCorrupted }
        let segmented = metadata.hasSegmentedImage ? Self.readImage(url(key, suffix: "segmented.png")) : nil
        if metadata.hasSegmentedImage && segmented == nil { throw FacePresentationError.cacheCorrupted }
        let display = segmented ?? crop
        let points = Dictionary(uniqueKeysWithValues: metadata.points.map { (FaceSkinRegion(backendKey: $0.key), $0.value) })
        let reliability = Dictionary(uniqueKeysWithValues: metadata.reliabilities.map { (FaceSkinRegion(backendKey: $0.key), $0.value) })
        return ProcessedFacePresentation(
            displayImage: display,
            croppedFaceImage: crop,
            segmentedImage: segmented,
            sourcePixelSize: CGSize(width: metadata.sourceWidth, height: metadata.sourceHeight),
            orientedPixelSize: CGSize(width: metadata.orientedWidth, height: metadata.orientedHeight),
            faceRectInOrientedPixels: metadata.faceRect.cgRect,
            cropRectInOrientedPixels: metadata.cropRect.cgRect,
            regionPoints: points,
            regionReliabilities: reliability,
            faceConfidence: metadata.confidence,
            extractionMode: metadata.extractionMode,
            processingVersion: metadata.processingVersion
        )
    }

    private func writeToDisk(_ value: ProcessedFacePresentation, key: FacePresentationCacheKey) throws {
        let metadata = Metadata(
            key: key,
            sourceWidth: value.sourcePixelSize.width,
            sourceHeight: value.sourcePixelSize.height,
            orientedWidth: value.orientedPixelSize.width,
            orientedHeight: value.orientedPixelSize.height,
            faceRect: CodableRect(value.faceRectInOrientedPixels),
            cropRect: CodableRect(value.cropRectInOrientedPixels),
            points: Dictionary(uniqueKeysWithValues: value.regionPoints.map { ($0.key.backendKey, $0.value) }),
            reliabilities: Dictionary(uniqueKeysWithValues: value.regionReliabilities.map { ($0.key.backendKey, $0.value) }),
            confidence: value.faceConfidence,
            extractionMode: value.extractionMode,
            processingVersion: value.processingVersion,
            hasSegmentedImage: value.segmentedImage != nil
        )
        try Self.imageData(value.croppedFaceImage).write(to: url(key, suffix: "crop.png"), options: .atomic)
        if let segmented = value.segmentedImage {
            try Self.imageData(segmented).write(to: url(key, suffix: "segmented.png"), options: .atomic)
        }
        try JSONEncoder().encode(metadata).write(to: url(key, suffix: "json"), options: .atomic)
    }

    private func removeFiles(for key: FacePresentationCacheKey) throws {
        for suffix in ["json", "crop.png", "segmented.png"] {
            let file = url(key, suffix: suffix)
            if fileManager.fileExists(atPath: file.path) { try fileManager.removeItem(at: file) }
        }
    }

    private func url(_ key: FacePresentationCacheKey, suffix: String) -> URL {
        directory.appendingPathComponent("\(key.digest).\(suffix)")
    }

    private static func imageData(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw FacePresentationError.cacheCorrupted
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FacePresentationError.cacheCorrupted }
        return data as Data
    }

    private static func readImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}

struct FacePresentationSource: @unchecked Sendable {
    let image: CGImage
    let orientation: CGImagePropertyOrientation
    let identifier: String
}

enum FacePresentationSourceLoader {
    static func load(url: URL, maximumPixelDimension: Int) async throws -> FacePresentationSource {
        let data: Data
        if url.isFileURL {
            data = try await Task.detached(priority: .utility) {
                try Data(contentsOf: url, options: .mappedIfSafe)
            }.value
        } else {
            let (download, response) = try await URLSession.shared.data(from: url)
            if let response = response as? HTTPURLResponse, !(200...299).contains(response.statusCode) {
                throw FacePresentationError.unreadableImage
            }
            data = download
        }
        return try await Task.detached(priority: .utility) {
            try decode(data: data, identifier: url.absoluteString, maximumPixelDimension: maximumPixelDimension)
        }.value
    }

    static func decode(data: Data, identifier: String, maximumPixelDimension: Int) throws -> FacePresentationSource {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw FacePresentationError.unreadableImage
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let rawOrientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: rawOrientation) ?? .up
        let dimension = max(320, maximumPixelDimension)
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: false,
            kCGImageSourceThumbnailMaxPixelSize: dimension
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw FacePresentationError.unreadableImage
        }
        let contentHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return FacePresentationSource(image: image, orientation: orientation, identifier: "\(identifier)#\(contentHash)")
    }
}

final class SkinFacePresentationPipeline: @unchecked Sendable {
    static let shared = SkinFacePresentationPipeline()

    private let processor: ProgressiveFacePresentationProcessing
    private let cache: FacePresentationCache

    init(
        processor: ProgressiveFacePresentationProcessing = VisionFacePresentationProcessor.shared,
        cache: FacePresentationCache = .shared
    ) {
        self.processor = processor
        self.cache = cache
    }

    func presentations(
        for scan: SavedSkinScan,
        options: FacePresentationOptions = .skinLabs
    ) -> AsyncThrowingStream<ProcessedFacePresentation, Error> {
        AsyncThrowingStream { continuation in
            guard let url = scan.originalImageURL else {
                SkinAnalysisDiagnostics.landmark("pipeline_source_missing", "scan_id=\(scan.scanID)")
                continuation.finish(throwing: FacePresentationError.unreadableImage)
                return
            }
            let task = Task {
                do {
                    SkinAnalysisDiagnostics.landmark(
                        "pipeline_started",
                        "scan_id=\(scan.scanID) source_scheme=\(url.scheme ?? "none")"
                    )
                    let source = try await FacePresentationSourceLoader.load(
                        url: url,
                        maximumPixelDimension: options.maximumPixelDimension
                    )
                    SkinAnalysisDiagnostics.landmark(
                        "pipeline_source_loaded",
                        "scan_id=\(scan.scanID) pixels=\(source.image.width)x\(source.image.height) orientation=\(source.orientation.rawValue)"
                    )
                    let key = FacePresentationCacheKey(
                        scanID: scan.scanID,
                        sourceIdentifier: source.identifier,
                        orientationRawValue: source.orientation.rawValue,
                        processingVersion: VisionFacePresentationProcessor.processingVersion,
                        segmentationEnabled: options.enablesSegmentation
                    )
                    if let cached = await cache.value(for: key) {
                        SkinAnalysisDiagnostics.landmark(
                            "pipeline_cache_hit",
                            "scan_id=\(scan.scanID) version=\(cached.processingVersion) anchors=\(cached.regionPoints.count)"
                        )
                        continuation.yield(cached)
                        continuation.finish()
                        return
                    }
                    SkinAnalysisDiagnostics.landmark(
                        "pipeline_cache_miss",
                        "scan_id=\(scan.scanID) version=\(VisionFacePresentationProcessor.processingVersion)"
                    )

                    var latest: ProcessedFacePresentation?
                    for try await presentation in processor.processProgressively(
                        image: source.image,
                        orientation: source.orientation,
                        options: options
                    ) {
                        latest = presentation
                        SkinAnalysisDiagnostics.landmark(
                            "pipeline_update",
                            "scan_id=\(scan.scanID) mode=\(presentation.extractionMode.rawValue) anchors=\(presentation.regionPoints.count)"
                        )
                        continuation.yield(presentation)
                    }
                    if let latest {
                        await cache.insert(latest, for: key)
                        SkinAnalysisDiagnostics.landmark(
                            "pipeline_cached",
                            "scan_id=\(scan.scanID) mode=\(latest.extractionMode.rawValue) anchors=\(latest.regionPoints.count)"
                        )
                    } else {
                        SkinAnalysisDiagnostics.landmark("pipeline_finished_without_presentation", "scan_id=\(scan.scanID)")
                    }
                    continuation.finish()
                } catch {
                    SkinAnalysisDiagnostics.error("landmark_pipeline_failed", error: error, details: "scan_id=\(scan.scanID)")
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func invalidate(scanID: String) async {
        await cache.invalidate(scanID: scanID)
    }
}
