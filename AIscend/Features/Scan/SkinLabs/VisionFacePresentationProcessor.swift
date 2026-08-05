//
//  VisionFacePresentationProcessor.swift
//  AIscend
//

import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import ImageIO
import Vision

final class VisionFacePresentationProcessor: ProgressiveFacePresentationProcessing, @unchecked Sendable {
    static let processingVersion = "skin-face-presentation-v1"
    static let shared = VisionFacePresentationProcessor()

    private let context: CIContext

    init(context: CIContext = CIContext(options: [.cacheIntermediates: true])) {
        self.context = context
    }

    func process(
        image: CGImage,
        orientation: CGImagePropertyOrientation,
        options: FacePresentationOptions
    ) async throws -> ProcessedFacePresentation {
        var latest: ProcessedFacePresentation?
        for try await update in processProgressively(image: image, orientation: orientation, options: options) {
            latest = update
        }
        guard let latest else { throw FacePresentationError.cropFailed }
        return latest
    }

    func processProgressively(
        image: CGImage,
        orientation: CGImagePropertyOrientation,
        options: FacePresentationOptions
    ) -> AsyncThrowingStream<ProcessedFacePresentation, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) { [context] in
                do {
                    try Task.checkCancellation()
                    let prepared = try Self.prepare(
                        image: image,
                        orientation: orientation,
                        options: options,
                        context: context
                    )
                    continuation.yield(prepared.cropPresentation)

                    guard options.enablesSegmentation else {
                        continuation.finish()
                        return
                    }

                    try Task.checkCancellation()
                    let attempted = Result {
                        try Self.segmentedPresentation(prepared: prepared, options: options, context: context)
                    }
                    let resolved = FaceSegmentationFallback.resolved(
                        crop: prepared.cropPresentation,
                        segmentation: attempted
                    )
                    if resolved.extractionMode == .personSegmentation {
                        continuation.yield(resolved)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: FacePresentationError.cancelled)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private struct Prepared: @unchecked Sendable {
        let orientedImage: CGImage
        let croppedImage: CGImage
        let sourceSize: CGSize
        let orientedSize: CGSize
        let faceRect: CGRect
        let cropRect: CGRect
        let regions: DerivedFaceRegions
        let confidence: Double

        var cropPresentation: ProcessedFacePresentation {
            ProcessedFacePresentation(
                displayImage: croppedImage,
                croppedFaceImage: croppedImage,
                segmentedImage: nil,
                sourcePixelSize: sourceSize,
                orientedPixelSize: orientedSize,
                faceRectInOrientedPixels: faceRect,
                cropRectInOrientedPixels: cropRect,
                regionPoints: regions.points,
                regionReliabilities: regions.reliabilities,
                faceConfidence: confidence,
                extractionMode: .faceCrop,
                processingVersion: VisionFacePresentationProcessor.processingVersion
            )
        }
    }

    private static func prepare(
        image: CGImage,
        orientation: CGImagePropertyOrientation,
        options: FacePresentationOptions,
        context: CIContext
    ) throws -> Prepared {
        let sourceSize = CGSize(width: image.width, height: image.height)
        guard sourceSize.width > 0, sourceSize.height > 0 else { throw FacePresentationError.unreadableImage }
        let orientedSize = FaceCoordinateConverter.orientedPixelSize(for: sourceSize, orientation: orientation)

        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
        try handler.perform([request])
        let observations = request.results ?? []
        let selected = try FaceCandidateSelector.primary(
            from: observations.map {
                FaceCandidate(
                    boundingBox: $0.boundingBox,
                    confidence: Double($0.confidence),
                    hasLandmarks: $0.landmarks != nil
                )
            },
            options: options
        )
        guard let observation = observations.first(where: {
            $0.boundingBox == selected.boundingBox && Double($0.confidence) == selected.confidence
        }) else { throw FacePresentationError.noFaceDetected }

        let orientedImage = try renderUpright(image, orientation: orientation, context: context)
        let faceRect = FaceCoordinateConverter.visionRectToTopLeftPixels(observation.boundingBox, orientedSize: orientedSize)
        let cropRect = try FaceCropGeometry.cropRect(around: faceRect, imageSize: orientedSize, options: options)
        guard let cropped = orientedImage.cropping(to: cropRect) else { throw FacePresentationError.cropFailed }
        let landmarks = landmarkMap(observation: observation, orientedSize: orientedSize)
        let regions = FaceRegionDeriver.derive(
            faceRect: faceRect,
            cropRect: cropRect,
            landmarks: landmarks,
            minimumReliability: options.minimumRegionReliability
        )
        return Prepared(
            orientedImage: orientedImage,
            croppedImage: cropped,
            sourceSize: sourceSize,
            orientedSize: orientedSize,
            faceRect: faceRect,
            cropRect: cropRect,
            regions: regions,
            confidence: selected.confidence
        )
    }

    private static func renderUpright(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation,
        context: CIContext
    ) throws -> CGImage {
        let oriented = CIImage(cgImage: image).oriented(forExifOrientation: Int32(orientation.rawValue))
        let translated = oriented.transformed(by: CGAffineTransform(translationX: -oriented.extent.minX, y: -oriented.extent.minY))
        guard let rendered = context.createCGImage(translated, from: translated.extent.integral) else {
            throw FacePresentationError.unreadableImage
        }
        return rendered
    }

    private static func landmarkMap(observation: VNFaceObservation, orientedSize: CGSize) -> FaceLandmarkMap {
        guard let landmarks = observation.landmarks else { return FaceLandmarkMap(points: [:]) }
        let pairs: [(FaceLandmarkKind, VNFaceLandmarkRegion2D?)] = [
            (.faceContour, landmarks.faceContour),
            (.leftEye, landmarks.leftEye),
            (.rightEye, landmarks.rightEye),
            (.leftEyebrow, landmarks.leftEyebrow),
            (.rightEyebrow, landmarks.rightEyebrow),
            (.nose, landmarks.nose),
            (.noseCrest, landmarks.noseCrest),
            (.medianLine, landmarks.medianLine),
            (.outerLips, landmarks.outerLips),
            (.innerLips, landmarks.innerLips),
            (.leftPupil, landmarks.leftPupil),
            (.rightPupil, landmarks.rightPupil)
        ]
        var mapped: [FaceLandmarkKind: [CGPoint]] = [:]
        for (kind, region) in pairs {
            guard let region else { continue }
            mapped[kind] = (0..<region.pointCount).map { index in
                FaceCoordinateConverter.visionLandmarkToTopLeftPixels(
                    region.normalizedPoints[index],
                    faceBoundingBox: observation.boundingBox,
                    orientedSize: orientedSize
                )
            }
        }
        return FaceLandmarkMap(points: mapped)
    }

    private static func segmentedPresentation(
        prepared: Prepared,
        options: FacePresentationOptions,
        context: CIContext
    ) throws -> ProcessedFacePresentation {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        let handler = VNImageRequestHandler(cgImage: prepared.orientedImage, orientation: .up, options: [:])
        try handler.perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else {
            throw FacePresentationError.segmentationUnavailable
        }

        let foreground = CIImage(cgImage: prepared.orientedImage)
        var mask = CIImage(cvPixelBuffer: buffer)
        let scale = CGAffineTransform(
            scaleX: foreground.extent.width / mask.extent.width,
            y: foreground.extent.height / mask.extent.height
        )
        mask = mask.transformed(by: scale).cropped(to: foreground.extent)
        if options.segmentationFeatherRadius > 0 {
            mask = mask.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: options.segmentationFeatherRadius])
                .cropped(to: foreground.extent)
        }
        let ciFaceRect = coreImageRect(fromTopLeft: prepared.faceRect, imageHeight: foreground.extent.height)
        guard maskCoverage(mask, in: ciFaceRect, context: context) >= 0.48 else {
            throw FacePresentationError.invalidSegmentationMask
        }

        let background = CIImage(color: CIColor(red: 0.055, green: 0.063, blue: 0.075, alpha: 1))
            .cropped(to: foreground.extent)
        let composite = foreground.applyingFilter(
            "CIBlendWithMask",
            parameters: [kCIInputBackgroundImageKey: background, kCIInputMaskImageKey: mask]
        )
        let ciCropRect = coreImageRect(fromTopLeft: prepared.cropRect, imageHeight: foreground.extent.height)
        guard let crop = context.createCGImage(composite, from: ciCropRect),
              crop.width == prepared.croppedImage.width,
              crop.height == prepared.croppedImage.height
        else { throw FacePresentationError.invalidSegmentationMask }

        return ProcessedFacePresentation(
            displayImage: crop,
            croppedFaceImage: prepared.croppedImage,
            segmentedImage: crop,
            sourcePixelSize: prepared.sourceSize,
            orientedPixelSize: prepared.orientedSize,
            faceRectInOrientedPixels: prepared.faceRect,
            cropRectInOrientedPixels: prepared.cropRect,
            regionPoints: prepared.regions.points,
            regionReliabilities: prepared.regions.reliabilities,
            faceConfidence: prepared.confidence,
            extractionMode: .personSegmentation,
            processingVersion: processingVersion
        )
    }

    private static func maskCoverage(_ mask: CIImage, in faceRect: CGRect, context: CIContext) -> Double {
        let sampleRect = faceRect.intersection(mask.extent).integral
        guard !sampleRect.isNull,
              let average = CIFilter(
                name: "CIAreaAverage",
                parameters: [kCIInputImageKey: mask, kCIInputExtentKey: CIVector(cgRect: sampleRect)]
              )?.outputImage
        else { return 0 }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(
            average,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return Double(pixel[0]) / 255
    }

    private static func coreImageRect(fromTopLeft rect: CGRect, imageHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: imageHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}

enum FaceSegmentationFallback {
    static func resolved(
        crop: ProcessedFacePresentation,
        segmentation: Result<ProcessedFacePresentation, Error>
    ) -> ProcessedFacePresentation {
        (try? segmentation.get()) ?? crop
    }
}
