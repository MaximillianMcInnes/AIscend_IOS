//
//  GlowUpTimelapse.swift
//  AIscend
//
//  Turns daily progress photos into a timelapse. Each photo is cropped so the face
//  sits in the same place at the same size (Vision face rectangles), which is what
//  makes a glow-up timelapse read as one face changing rather than a slideshow.
//  Frames play in the app directly; the MP4 is only rendered when the user shares
//  or saves it.
//

import AVFoundation
import UIKit
import Vision

enum GlowUpTimelapse {
    /// 4:5 portrait, the shape Instagram and TikTok both show without cropping.
    static let frameSize = CGSize(width: 720, height: 900)
    /// Long timelapses get evenly thinned to this many photos.
    static let maxFrames = 60

    struct Frame: Identifiable {
        let id: String
        let dayKey: String
        let image: UIImage
    }

    /// Loads and aligns the photos off the main thread, oldest first.
    static func makeFrames(from photos: [(dayKey: String, url: URL)]) async -> [Frame] {
        let picked = thinned(photos.sorted { $0.dayKey < $1.dayKey }, to: maxFrames)
        return await Task.detached(priority: .userInitiated) {
            picked.compactMap { photo -> Frame? in
                guard let source = UIImage(contentsOfFile: photo.url.path) else { return nil }
                return Frame(id: photo.dayKey, dayKey: photo.dayKey, image: aligned(source))
            }
        }.value
    }

    /// Writes the frames to an MP4 in the temporary folder: each photo holds briefly,
    /// the last one holds longer so the "after" lands.
    static func exportVideo(frames: [Frame]) async throws -> URL {
        let images = frames.map(\.image)
        return try await Task.detached(priority: .userInitiated) {
            try writeVideo(images: images)
        }.value
    }

    // MARK: - Alignment

    private static func thinned<T>(_ items: [T], to limit: Int) -> [T] {
        guard items.count > limit, limit > 1 else { return items }
        let step = Double(items.count - 1) / Double(limit - 1)
        return (0..<limit).map { items[Int((Double($0) * step).rounded())] }
    }

    /// Crops around the face so it fills the same share of every frame; falls back to a
    /// centred crop when no face is found.
    private static func aligned(_ image: UIImage) -> UIImage {
        let upright = normalized(image)
        guard let cgImage = upright.cgImage else { return upright }
        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
        let targetAspect = frameSize.width / frameSize.height

        var crop: CGRect
        if let face = largestFace(in: cgImage) {
            // Vision is normalised with a bottom-left origin.
            let faceRect = CGRect(
                x: face.minX * imageSize.width,
                y: (1 - face.maxY) * imageSize.height,
                width: face.width * imageSize.width,
                height: face.height * imageSize.height
            )
            // The face takes ~42% of the frame height, eyes a little above centre.
            let height = faceRect.height / 0.42
            let width = height * targetAspect
            crop = CGRect(
                x: faceRect.midX - width / 2,
                y: faceRect.midY - height * 0.46,
                width: width,
                height: height
            )
        } else {
            let height = min(imageSize.height, imageSize.width / targetAspect)
            let width = height * targetAspect
            crop = CGRect(x: (imageSize.width - width) / 2, y: (imageSize.height - height) / 2, width: width, height: height)
        }

        let renderer = UIGraphicsImageRenderer(size: frameSize, format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return format
        }())
        return renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: frameSize))
            // Draw the whole photo scaled so `crop` fills the frame; any part of the crop
            // outside the photo stays black instead of stretching.
            let scale = frameSize.height / crop.height
            let drawRect = CGRect(
                x: -crop.minX * scale,
                y: -crop.minY * scale,
                width: imageSize.width * scale,
                height: imageSize.height * scale
            )
            upright.draw(in: drawRect)
        }
    }

    private static func largestFace(in image: CGImage) -> CGRect? {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        return request.results?
            .max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }?
            .boundingBox
    }

    /// Bakes EXIF orientation into the pixels so Vision and cropping agree.
    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    // MARK: - Video

    private static let fps: Int32 = 30
    private static let framesPerPhoto = 12
    private static let finalHoldFrames = 45

    private static func writeVideo(images: [UIImage]) throws -> URL {
        guard !images.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("AIscend-glow-up-\(UUID().uuidString.prefix(8)).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(frameSize.width),
            AVVideoHeightKey: Int(frameSize.height)
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: Int(frameSize.width),
                kCVPixelBufferHeightKey as String: Int(frameSize.height)
            ]
        )
        guard writer.canAdd(input) else { throw CocoaError(.fileWriteUnknown) }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        var frameIndex: Int64 = 0
        for (index, image) in images.enumerated() {
            guard let buffer = pixelBuffer(from: image, pool: adaptor.pixelBufferPool) else { continue }
            let holds = index == images.count - 1 ? finalHoldFrames : framesPerPhoto
            for _ in 0..<holds {
                while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
                adaptor.append(buffer, withPresentationTime: CMTime(value: frameIndex, timescale: fps))
                frameIndex += 1
            }
        }

        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        return url
    }

    private static func pixelBuffer(from image: UIImage, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        } else {
            CVPixelBufferCreate(nil, Int(frameSize.width), Int(frameSize.height), kCVPixelFormatType_32ARGB, nil, &buffer)
        }
        guard let buffer, let cgImage = image.cgImage else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(frameSize.width),
            height: Int(frameSize.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(origin: .zero, size: frameSize))
        return buffer
    }
}
