//
//  ScanPhotoLayout.swift
//  AIscend
//

import CoreGraphics
import Foundation

#if canImport(UIKit)
import UIKit
#endif

enum ScanPhotoLayout {
    static let portraitAspectRatio: CGFloat = 3.0 / 4.0

    static func displayAspectRatio(for image: UIImage?) -> CGFloat {
        guard let image else {
            return portraitAspectRatio
        }

        return displayAspectRatio(width: image.size.width, height: image.size.height)
    }

    static func displayAspectRatio(width: CGFloat, height: CGFloat) -> CGFloat {
        guard width > 0, height > 0 else {
            return portraitAspectRatio
        }

        return min(max(width / height, 0.58), 1.28)
    }
}

enum ScanCaptureGuide: Equatable {
    case front
    case side

    var title: String {
        switch self {
        case .front:
            "Front selfie"
        case .side:
            "Side profile"
        }
    }

    var instruction: String {
        switch self {
        case .front:
            "Center your face in the outline with even lighting."
        case .side:
            "Turn 90 degrees and line up your forehead, nose, lips, and chin."
        }
    }

    var overlayArtworkName: String {
        switch self {
        case .front:
            "Front"
        case .side:
            "side"
        }
    }

    #if canImport(UIKit)
    var overlayArtworkImage: UIImage? {
        ScanGuideOverlayArtworkLoader.image(named: overlayArtworkName)
    }
    #endif
}

#if canImport(UIKit)
private enum ScanGuideOverlayArtworkLoader {
    static func image(named name: String) -> UIImage? {
        if let namedImage = UIImage(named: name) ??
            UIImage(named: "Svgs/\(name)") ??
            UIImage(named: "Resources/Svgs/\(name)") {
            return namedImage
        }

        let candidateDirectories: [String?] = [
            "Resources/Svgs",
            "Svgs",
            nil
        ]

        for directory in candidateDirectories {
            guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: directory),
                  let image = UIImage(contentsOfFile: url.path)
            else {
                continue
            }

            return image
        }

        return nil
    }
}
#endif

struct ScanPhotoSource {
    let localURL: URL?
    let remoteURL: URL?

    var hasImageSource: Bool {
        localURL != nil || remoteURL != nil
    }

    init(rawValue: String?) {
        let trimmedValue = Self.trimmed(rawValue)
        localURL = Self.resolveLocalURL(from: trimmedValue)
        remoteURL = Self.resolveRemoteURL(from: trimmedValue)
    }

    private static func trimmed(_ rawValue: String?) -> String? {
        let value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private static func resolveLocalURL(from rawValue: String?) -> URL? {
        guard let rawValue else {
            return nil
        }

        return candidateLocalURLs(for: rawValue)
            .first(where: { FileManager.default.fileExists(atPath: $0.path) })
    }

    private static func candidateLocalURLs(for rawValue: String) -> [URL] {
        var candidates: [URL] = []

        if rawValue.hasPrefix("/") {
            candidates.append(URL(fileURLWithPath: rawValue))
        }

        if let directURL = URL(string: rawValue), directURL.isFileURL {
            candidates.append(directURL)
        }

        if let decodedValue = rawValue.removingPercentEncoding {
            if decodedValue.hasPrefix("/") {
                candidates.append(URL(fileURLWithPath: decodedValue))
            }

            if let decodedURL = URL(string: decodedValue), decodedURL.isFileURL {
                candidates.append(decodedURL)
            }
        }

        if !rawValue.contains("://"), !rawValue.hasPrefix("/") {
            let directories = [
                FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
                FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
                FileManager.default.temporaryDirectory
            ].compactMap { $0 }

            for directory in directories {
                candidates.append(directory.appendingPathComponent(rawValue))
                candidates.append(directory.appendingPathComponent("ScanCaptures", isDirectory: true).appendingPathComponent(rawValue))
            }
        }

        return candidates
    }

    private static func resolveRemoteURL(from rawValue: String?) -> URL? {
        guard let rawValue else {
            return nil
        }

        let candidates = [
            rawValue,
            rawValue.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
            rawValue.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed)
        ]

        for candidate in candidates.compactMap({ $0 }) {
            guard let url = URL(string: candidate),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https"
            else {
                continue
            }

            return url
        }

        return nil
    }
}

#if canImport(UIKit)
extension UIImage {
    static func aiscendPreparedScanImage(
        from data: Data,
        maxPixelDimension: CGFloat = 2_000,
        maxByteCount: Int = 3_500_000,
        compressionQuality: CGFloat = 0.86
    ) async -> (image: UIImage, data: Data)? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data) else {
                return nil
            }

            return image.aiscendPreparedScanImage(
                maxPixelDimension: maxPixelDimension,
                maxByteCount: maxByteCount,
                compressionQuality: compressionQuality
            )
        }.value
    }

    func aiscendPreparedScanImage(
        maxPixelDimension: CGFloat = 2_000,
        maxByteCount: Int = 3_500_000,
        compressionQuality: CGFloat = 0.86
    ) -> (image: UIImage, data: Data)? {
        // Performance: normalize/resize camera photos away from SwiftUI state updates.
        // Preserve the user's framing so heads and hair are not cropped before analysis.
        var currentMaxDimension = maxPixelDimension
        var bestImage = aiscendResizedForScanUpload(maxPixelDimension: currentMaxDimension)
        var bestData: Data?

        let qualitySteps: [CGFloat] = [
            compressionQuality,
            0.82,
            0.76,
            0.70,
            0.64,
            0.58
        ]

        for _ in 0..<3 {
            let candidateImage = aiscendResizedForScanUpload(maxPixelDimension: currentMaxDimension)
            bestImage = candidateImage

            for quality in qualitySteps {
                guard let data = candidateImage.jpegData(compressionQuality: quality) else {
                    continue
                }

                bestData = data

                if data.count <= maxByteCount {
                    #if DEBUG
                    print("AIScend scan image prepared: \(Int(candidateImage.size.width))x\(Int(candidateImage.size.height)), \(data.count) bytes, quality \(quality)")
                    #endif
                    return (candidateImage, data)
                }
            }

            currentMaxDimension = max(1_200, currentMaxDimension * 0.82)
        }

        guard let bestData else {
            return nil
        }

        #if DEBUG
        print("AIScend scan image prepared above target size: \(Int(bestImage.size.width))x\(Int(bestImage.size.height)), \(bestData.count) bytes")
        #endif
        return (bestImage, bestData)
    }

    func aiscendResizedForScanUpload(maxPixelDimension: CGFloat = 1_600) -> UIImage {
        let normalizedImage = aiscendNormalizedOrientation()

        guard maxPixelDimension > 0 else {
            return normalizedImage
        }

        let largestSide = max(normalizedImage.size.width, normalizedImage.size.height)
        guard largestSide > maxPixelDimension else {
            return normalizedImage
        }

        let scaleFactor = maxPixelDimension / largestSide
        let targetSize = CGSize(
            width: max(1, normalizedImage.size.width * scaleFactor),
            height: max(1, normalizedImage.size.height * scaleFactor)
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            normalizedImage.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    func aiscendCroppedToScanPortrait(
        aspectRatio: CGFloat = ScanPhotoLayout.portraitAspectRatio
    ) -> UIImage {
        let normalizedImage = aiscendNormalizedOrientation()

        guard aspectRatio > 0,
              let cgImage = normalizedImage.cgImage
        else {
            return normalizedImage
        }

        let pixelWidth = CGFloat(cgImage.width)
        let pixelHeight = CGFloat(cgImage.height)

        guard pixelWidth > 0, pixelHeight > 0 else {
            return normalizedImage
        }

        let currentAspectRatio = pixelWidth / pixelHeight
        guard abs(currentAspectRatio - aspectRatio) > 0.001 else {
            return normalizedImage
        }

        let cropRect: CGRect
        if currentAspectRatio > aspectRatio {
            let targetWidth = pixelHeight * aspectRatio
            cropRect = CGRect(
                x: (pixelWidth - targetWidth) / 2.0,
                y: 0,
                width: targetWidth,
                height: pixelHeight
            )
        } else {
            let targetHeight = pixelWidth / aspectRatio
            cropRect = CGRect(
                x: 0,
                y: (pixelHeight - targetHeight) / 2.0,
                width: pixelWidth,
                height: targetHeight
            )
        }

        let pixelBounds = CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
        let integralCropRect = cropRect.integral.intersection(pixelBounds)

        guard !integralCropRect.isNull,
              let croppedImage = cgImage.cropping(to: integralCropRect)
        else {
            return normalizedImage
        }

        return UIImage(cgImage: croppedImage, scale: normalizedImage.scale, orientation: .up)
    }

    private func aiscendNormalizedOrientation() -> UIImage {
        guard imageOrientation != .up else {
            return self
        }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = false

        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
#endif
