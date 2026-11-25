//
//  SkinBreakoutDetector.swift
//  AIscend
//
//  Finds breakouts on a close-up skin photo, on the phone (the photo never leaves it).
//  A spot is a small patch that is clearly redder than the skin around it, or a small
//  dark dot (a blackhead-type clogged pore). The Skin Labs service only returns
//  region-level scores, so it cannot place spots; this gives the map its "where".
//
//  shortcut: colour-contrast blobs, not a trained model. Freckles, moles and shadows
//  can be miscounted; upgrade to a lesion-detection model when we have labelled photos.
//

import CoreGraphics
import UIKit

enum SkinBreakoutDetector {
    /// Working size of the photo's longer side.
    static let workingSide = 320
    static let maximumSpots = 60

    static func detect(in image: UIImage) -> [BreakoutSpot] {
        guard let pixels = RGBPixels(image: image, maxSide: workingSide) else { return [] }
        return detect(in: pixels)
    }

    static func detect(in pixels: RGBPixels) -> [BreakoutSpot] {
        let width = pixels.width, height = pixels.height, count = width * height
        guard count > 0 else { return [] }

        var redness = [Double](repeating: 0, count: count)
        var luma = [Double](repeating: 0, count: count)
        var isSkin = [Bool](repeating: false, count: count)
        for index in 0..<count {
            let (r, g, b) = pixels.rgb(at: index)
            redness[index] = r - (g + b) / 2
            luma[index] = 0.299 * r + 0.587 * g + 0.114 * b
            // Loose skin test across skin tones: skips hair, eyes, background and blown highlights.
            isSkin[index] = r > 0.12 && r >= g && r >= b * 0.9 && luma[index] < 0.97
        }
        guard isSkin.filter({ $0 }).count > count / 5 else { return [] }

        // Compare each pixel with its neighbourhood so lighting across the photo does not matter.
        let radius = max(4, min(width, height) / 24)
        let localRedness = boxBlur(redness, width: width, height: height, radius: radius)
        let localLuma = boxBlur(luma, width: width, height: height, radius: radius)
        let redDelta = (0..<count).map { redness[$0] - localRedness[$0] }
        let darkDelta = (0..<count).map { localLuma[$0] - luma[$0] }

        let redThreshold = max(0.045, 3.2 * mad(redDelta, where: isSkin))
        let darkThreshold = max(0.09, 3.5 * mad(darkDelta, where: isSkin))

        let redMask = (0..<count).map { isSkin[$0] && redDelta[$0] > redThreshold }
        let darkMask = (0..<count).map { isSkin[$0] && !redMask[$0] && darkDelta[$0] > darkThreshold }

        let minSide = Double(min(width, height))
        let maxArea = Int(Double(count) * 0.012)
        var spots: [(spot: BreakoutSpot, strength: Double)] = []

        for (mask, isDark, delta) in [(redMask, false, redDelta), (darkMask, true, darkDelta)] {
            for blob in components(of: mask, width: width, height: height) {
                guard blob.pixels.count >= 3, blob.pixels.count <= maxArea else { continue }
                // Hairs and pores along a crease are long and thin; spots are roughly round.
                let boxWidth = blob.maxX - blob.minX + 1, boxHeight = blob.maxY - blob.minY + 1
                let aspect = Double(max(boxWidth, boxHeight)) / Double(min(boxWidth, boxHeight))
                let fill = Double(blob.pixels.count) / Double(boxWidth * boxHeight)
                guard aspect <= 3, fill >= 0.3 else { continue }
                if isDark, blob.pixels.count > maxArea / 4 { continue }

                let sumX = blob.pixels.reduce(0) { $0 + $1 % width }
                let sumY = blob.pixels.reduce(0) { $0 + $1 / width }
                let n = Double(blob.pixels.count)
                let strength = blob.pixels.reduce(0) { $0 + delta[$1] }
                spots.append((
                    BreakoutSpot(
                        x: (Double(sumX) / n + 0.5) / Double(width),
                        y: (Double(sumY) / n + 0.5) / Double(height),
                        radius: (n / .pi).squareRoot() / minSide,
                        isDark: isDark
                    ),
                    strength
                ))
            }
        }

        return spots
            .sorted { $0.strength > $1.strength }
            .prefix(maximumSpots)
            .map(\.spot)
    }

    // MARK: Helpers

    private static func boxBlur(_ values: [Double], width: Int, height: Int, radius: Int) -> [Double] {
        // Summed-area table: each box mean is four lookups.
        let stride = width + 1
        var table = [Double](repeating: 0, count: stride * (height + 1))
        for y in 0..<height {
            var row = 0.0
            for x in 0..<width {
                row += values[y * width + x]
                table[(y + 1) * stride + x + 1] = table[y * stride + x + 1] + row
            }
        }
        var output = [Double](repeating: 0, count: values.count)
        for y in 0..<height {
            let y0 = max(0, y - radius), y1 = min(height, y + radius + 1)
            for x in 0..<width {
                let x0 = max(0, x - radius), x1 = min(width, x + radius + 1)
                let sum = table[y1 * stride + x1] - table[y0 * stride + x1] - table[y1 * stride + x0] + table[y0 * stride + x0]
                output[y * width + x] = sum / Double((y1 - y0) * (x1 - x0))
            }
        }
        return output
    }

    /// Median absolute deviation around the median, over skin pixels.
    private static func mad(_ values: [Double], where include: [Bool]) -> Double {
        let picked = values.indices.filter { include[$0] }.map { values[$0] }.sorted()
        guard !picked.isEmpty else { return 0 }
        let median = picked[picked.count / 2]
        let deviations = picked.map { abs($0 - median) }.sorted()
        return deviations[deviations.count / 2]
    }

    private struct Blob {
        var pixels: [Int] = []
        var minX = Int.max, maxX = 0, minY = Int.max, maxY = 0
    }

    private static func components(of mask: [Bool], width: Int, height: Int) -> [Blob] {
        var visited = [Bool](repeating: false, count: mask.count)
        var blobs: [Blob] = []
        for start in mask.indices where mask[start] && !visited[start] {
            var blob = Blob()
            var stack = [start]
            visited[start] = true
            while let index = stack.popLast() {
                blob.pixels.append(index)
                let x = index % width, y = index / width
                blob.minX = min(blob.minX, x); blob.maxX = max(blob.maxX, x)
                blob.minY = min(blob.minY, y); blob.maxY = max(blob.maxY, y)
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                where nx >= 0 && ny >= 0 && nx < width && ny < height {
                    let next = ny * width + nx
                    if mask[next] && !visited[next] {
                        visited[next] = true
                        stack.append(next)
                    }
                }
            }
            blobs.append(blob)
        }
        return blobs
    }
}

/// An upright, downscaled RGBA copy of a photo, values 0...1.
struct RGBPixels {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(width: Int, height: Int, bytes: [UInt8]) {
        self.width = width
        self.height = height
        self.bytes = bytes
    }

    init?(image: UIImage, maxSide: Int) {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, Double(maxSide) / Double(max(size.width, size.height)))
        let width = max(1, Int((size.width * scale).rounded()))
        let height = max(1, Int((size.height * scale).rounded()))
        // Drawing through UIGraphicsImageRenderer applies the photo's orientation.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let upright = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        guard let cgImage = upright.cgImage else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.init(width: width, height: height, bytes: bytes)
    }

    func rgb(at index: Int) -> (Double, Double, Double) {
        let offset = index * 4
        return (Double(bytes[offset]) / 255, Double(bytes[offset + 1]) / 255, Double(bytes[offset + 2]) / 255)
    }
}
