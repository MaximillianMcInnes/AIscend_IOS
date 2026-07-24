import Foundation
import UIKit

struct RatingsPreparedImage: Equatable, @unchecked Sendable {
    let image: UIImage
    let jpegData: Data
    let pixelSize: CGSize
}

enum RatingsImagePipeline {
    static let minimumDimension: CGFloat = 480
    static let maximumDimension: CGFloat = 6_000
    static let maximumUploadBytes = 8_000_000

    static func prepare(data: Data) throws -> RatingsPreparedImage {
        guard !data.isEmpty, data.count <= maximumUploadBytes else {
            throw RatingsError.invalidImage("Choose an image smaller than 8 MB.")
        }
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else {
            throw RatingsError.invalidImage("This image could not be read. Choose a JPEG, HEIC or PNG photograph.")
        }
        let scale = source.scale
        let pixelSize = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        guard min(pixelSize.width, pixelSize.height) >= minimumDimension else {
            throw RatingsError.invalidImage("Choose a photo that is at least 480 pixels on its shortest side.")
        }
        guard max(pixelSize.width, pixelSize.height) <= maximumDimension else {
            throw RatingsError.invalidImage("This image is too large. Choose a photo no larger than 6,000 pixels per side.")
        }
        let normalised = normaliseOrientation(source)
        guard let jpeg = normalised.jpegData(compressionQuality: 0.92), jpeg.count <= maximumUploadBytes else {
            throw RatingsError.invalidImage("This image could not be prepared below the 8 MB upload limit.")
        }
        return RatingsPreparedImage(image: normalised, jpegData: jpeg, pixelSize: pixelSize)
    }

    static func portraitCrop(image: UIImage, zoom: CGFloat, offset: CGSize) throws -> RatingsPreparedImage {
        guard let cgImage = image.cgImage else { throw RatingsError.invalidImage("This image could not be cropped.") }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        let aspect: CGFloat = 3 / 4
        let baseWidth = min(width, height * aspect)
        let baseHeight = baseWidth / aspect
        let safeZoom = max(1, min(4, zoom))
        let cropWidth = baseWidth / safeZoom
        let cropHeight = baseHeight / safeZoom
        let availableX = max(0, width - cropWidth)
        let availableY = max(0, height - cropHeight)
        let centreX = width / 2 - offset.width * availableX / 2
        let centreY = height / 2 - offset.height * availableY / 2
        let rect = CGRect(
            x: min(max(0, centreX - cropWidth / 2), width - cropWidth),
            y: min(max(0, centreY - cropHeight / 2), height - cropHeight),
            width: cropWidth,
            height: cropHeight
        ).integral
        guard let cropped = cgImage.cropping(to: rect) else { throw RatingsError.invalidImage("This image could not be cropped.") }
        let result = UIImage(cgImage: cropped, scale: 1, orientation: .up)
        guard let jpeg = result.jpegData(compressionQuality: 0.9) else { throw RatingsError.invalidImage("This image could not be prepared.") }
        return RatingsPreparedImage(image: result, jpegData: jpeg, pixelSize: result.size)
    }

    private static func normaliseOrientation(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}

actor RatingsEphemeralImageLoader {
    static let shared = RatingsEphemeralImageLoader()
    private var inMemory: [URL: (Data, Date)] = [:]
    private var activeTasks: [URL: Task<Data, Error>] = [:]
    private let ttl: TimeInterval = 5 * 60
    private let maximumItems = 8

    func data(for url: URL) async throws -> Data {
        if let cached = inMemory[url], cached.1 > Date() { return cached.0 }
        if let active = activeTasks[url] { return try await active.value }
        let task = Task<Data, Error> {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession(configuration: configuration).data(from: url)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else { throw RatingsError.network }
            return data
        }
        activeTasks[url] = task
        defer { activeTasks[url] = nil }
        let data = try await task.value
        if inMemory.count >= maximumItems, let oldest = inMemory.min(by: { $0.value.1 < $1.value.1 })?.key { inMemory[oldest] = nil }
        inMemory[url] = (data, Date().addingTimeInterval(ttl))
        return data
    }

    func prefetch(_ urls: [URL]) async {
        for url in urls.prefix(2) { _ = try? await data(for: url) }
    }

    func removeAll() {
        activeTasks.values.forEach { $0.cancel() }
        activeTasks.removeAll()
        inMemory.removeAll()
    }
}
