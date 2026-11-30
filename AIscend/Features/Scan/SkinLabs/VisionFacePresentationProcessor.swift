//
//  VisionFacePresentationProcessor.swift
//  AIscend
//

import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import ImageIO
import CoreML
import Vision

final class VisionFacePresentationProcessor: ProgressiveFacePresentationProcessing, @unchecked Sendable {
    static let processingVersion = "skin-face-presentation-v3"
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
        let landmarkContours: [[NormalizedFacePoint]]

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
                processingVersion: VisionFacePresentationProcessor.processingVersion,
                landmarkContours: landmarkContours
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
        SkinAnalysisDiagnostics.landmark(
            "vision_request_started",
            "source=\(formatted(sourceSize)) oriented=\(formatted(orientedSize)) orientation=\(orientation.rawValue)"
        )

        let request = VNDetectFaceLandmarksRequest()
        #if targetEnvironment(simulator)
        // The simulator has no Neural Engine and Vision's face models fail there unless pinned to the CPU.
        if let cpu = MLComputeDevice.allComputeDevices.first(where: { if case .cpu = $0 { true } else { false } }),
           let stages = try? request.supportedComputeStageDevices.keys {
            for stage in stages { request.setComputeDevice(cpu, for: stage) }
        }
        #endif
        let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
        try handler.perform([request])
        let observations = request.results ?? []
        let candidateSummary = observations.enumerated().map { index, observation in
            "#\(index){box=\(formatted(observation.boundingBox)),confidence=\(fixed(Double(observation.confidence))),has_landmarks=\(observation.landmarks != nil)}"
        }.joined(separator: ",")
        SkinAnalysisDiagnostics.landmark(
            "vision_request_finished",
            "face_count=\(observations.count) candidates=\(candidateSummary)"
        )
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
        SkinAnalysisDiagnostics.landmark(
            "vision_face_selected",
            "box=\(formatted(observation.boundingBox)) confidence=\(fixed(selected.confidence)) has_landmarks=\(observation.landmarks != nil)"
        )

        let orientedImage = try renderUpright(image, orientation: orientation, context: context)
        let faceRect = FaceCoordinateConverter.visionRectToTopLeftPixels(observation.boundingBox, orientedSize: orientedSize)
        let cropRect = try FaceCropGeometry.cropRect(around: faceRect, imageSize: orientedSize, options: options)
        SkinAnalysisDiagnostics.landmark(
            "vision_geometry_ready",
            "face_pixels=\(formatted(faceRect)) crop_pixels=\(formatted(cropRect)) rendered=\(orientedImage.width)x\(orientedImage.height)"
        )
        guard let cropped = orientedImage.cropping(to: cropRect) else { throw FacePresentationError.cropFailed }
        let landmarks = landmarkMap(observation: observation, orientedSize: orientedSize)
        let regions = FaceRegionDeriver.derive(
            faceRect: faceRect,
            cropRect: cropRect,
            landmarks: landmarks,
            minimumReliability: options.minimumRegionReliability
        )
        SkinAnalysisDiagnostics.info(
            "landmarks_mapped",
            "vision_landmark_groups=\(landmarks.points.count) region_anchors=\(regions.points.count) "
                + "face_confidence=\(String(format: "%.3f", selected.confidence)) orientation=\(orientation.rawValue)"
        )
        SkinAnalysisDiagnostics.landmark(
            "region_anchors_derived",
            "minimum_reliability=\(fixed(options.minimumRegionReliability)) anchors=\(formatted(regions))"
        )
        return Prepared(
            orientedImage: orientedImage,
            croppedImage: cropped,
            sourceSize: sourceSize,
            orientedSize: orientedSize,
            faceRect: faceRect,
            cropRect: cropRect,
            regions: regions,
            confidence: selected.confidence,
            landmarkContours: [.faceContour, .leftEyebrow, .rightEyebrow, .leftEye, .rightEye, .noseCrest, .nose, .outerLips]
                .map { landmarks[$0].compactMap { FaceCoordinateConverter.normalizedCropPoint($0, cropRect: cropRect) } }
                .filter { $0.count > 1 }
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
        guard let landmarks = observation.landmarks else {
            SkinAnalysisDiagnostics.landmark("vision_landmarks_missing")
            return FaceLandmarkMap(points: [:])
        }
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
            guard let region else {
                SkinAnalysisDiagnostics.landmark("vision_landmark_group_missing", "group=\(kind.debugName)")
                continue
            }
            var normalized = (0..<region.pointCount).map { region.normalizedPoints[$0] }
            #if targetEnvironment(simulator)
            // CPU-only Vision in the simulator finds the right face box but squeezes the landmarks
            // into its middle. Stand in a real face's landmarks, scaled to that box. Devices use Vision's own.
            normalized = Self.simulatorLandmarkTemplate[kind] ?? normalized
            #endif
            let points = normalized.map { point in
                FaceCoordinateConverter.visionLandmarkToTopLeftPixels(
                    point,
                    faceBoundingBox: observation.boundingBox,
                    orientedSize: orientedSize
                )
            }
            mapped[kind] = points
            SkinAnalysisDiagnostics.landmark(
                "vision_landmark_group_mapped",
                "group=\(kind.debugName) raw_count=\(region.pointCount) pixel_bounds=\(formattedBoundingBox(points))"
            )
        }
        return FaceLandmarkMap(points: mapped)
    }

    #if targetEnvironment(simulator)
    /// Vision's landmarks for a front-facing test portrait on a Mac, normalized to the face box (origin bottom-left).
    private static let simulatorLandmarkTemplate: [FaceLandmarkKind: [CGPoint]] = [
        .faceContour: [CGPoint(x: 0.999, y: 0.737), CGPoint(x: 0.997, y: 0.603), CGPoint(x: 0.983, y: 0.469), CGPoint(x: 0.960, y: 0.335), CGPoint(x: 0.922, y: 0.205), CGPoint(x: 0.855, y: 0.087), CGPoint(x: 0.764, y: -0.013), CGPoint(x: 0.653, y: -0.088), CGPoint(x: 0.519, y: -0.113), CGPoint(x: 0.389, y: -0.085), CGPoint(x: 0.279, y: -0.008), CGPoint(x: 0.188, y: 0.092), CGPoint(x: 0.121, y: 0.210), CGPoint(x: 0.081, y: 0.339), CGPoint(x: 0.054, y: 0.470), CGPoint(x: 0.038, y: 0.603), CGPoint(x: 0.035, y: 0.735)],
        .leftEye: [CGPoint(x: 0.208, y: 0.713), CGPoint(x: 0.265, y: 0.742), CGPoint(x: 0.349, y: 0.735), CGPoint(x: 0.400, y: 0.697), CGPoint(x: 0.341, y: 0.687), CGPoint(x: 0.261, y: 0.685)],
        .rightEye: [CGPoint(x: 0.824, y: 0.723), CGPoint(x: 0.765, y: 0.753), CGPoint(x: 0.680, y: 0.743), CGPoint(x: 0.630, y: 0.701), CGPoint(x: 0.690, y: 0.694), CGPoint(x: 0.770, y: 0.693)],
        .leftEyebrow: [CGPoint(x: 0.112, y: 0.805), CGPoint(x: 0.276, y: 0.852), CGPoint(x: 0.443, y: 0.813), CGPoint(x: 0.436, y: 0.758), CGPoint(x: 0.277, y: 0.788), CGPoint(x: 0.117, y: 0.771)],
        .rightEyebrow: [CGPoint(x: 0.925, y: 0.821), CGPoint(x: 0.756, y: 0.861), CGPoint(x: 0.588, y: 0.819), CGPoint(x: 0.597, y: 0.762), CGPoint(x: 0.757, y: 0.798), CGPoint(x: 0.921, y: 0.787)],
        .nose: [CGPoint(x: 0.514, y: 0.635), CGPoint(x: 0.401, y: 0.502), CGPoint(x: 0.398, y: 0.391), CGPoint(x: 0.457, y: 0.387), CGPoint(x: 0.513, y: 0.373), CGPoint(x: 0.571, y: 0.388), CGPoint(x: 0.629, y: 0.391), CGPoint(x: 0.627, y: 0.502)],
        .noseCrest: [CGPoint(x: 0.515, y: 0.728), CGPoint(x: 0.514, y: 0.635), CGPoint(x: 0.514, y: 0.539), CGPoint(x: 0.514, y: 0.447), CGPoint(x: 0.423, y: 0.441), CGPoint(x: 0.605, y: 0.442)],
        .medianLine: [CGPoint(x: 0.515, y: 0.728), CGPoint(x: 0.514, y: 0.635), CGPoint(x: 0.514, y: 0.539), CGPoint(x: 0.514, y: 0.447), CGPoint(x: 0.513, y: 0.373), CGPoint(x: 0.510, y: 0.283), CGPoint(x: 0.510, y: 0.222), CGPoint(x: 0.511, y: 0.210), CGPoint(x: 0.512, y: 0.116), CGPoint(x: 0.519, y: -0.113)],
        .outerLips: [CGPoint(x: 0.374, y: 0.245), CGPoint(x: 0.416, y: 0.276), CGPoint(x: 0.462, y: 0.294), CGPoint(x: 0.510, y: 0.283), CGPoint(x: 0.558, y: 0.293), CGPoint(x: 0.606, y: 0.277), CGPoint(x: 0.652, y: 0.247), CGPoint(x: 0.688, y: 0.212), CGPoint(x: 0.641, y: 0.161), CGPoint(x: 0.579, y: 0.127), CGPoint(x: 0.512, y: 0.116), CGPoint(x: 0.447, y: 0.125), CGPoint(x: 0.387, y: 0.157), CGPoint(x: 0.342, y: 0.206)],
        .innerLips: [CGPoint(x: 0.442, y: 0.224), CGPoint(x: 0.510, y: 0.222), CGPoint(x: 0.582, y: 0.225), CGPoint(x: 0.581, y: 0.216), CGPoint(x: 0.511, y: 0.210), CGPoint(x: 0.445, y: 0.215)],
        .leftPupil: [CGPoint(x: 0.293, y: 0.722)],
        .rightPupil: [CGPoint(x: 0.732, y: 0.731)]
    ]
    #endif

    private static func fixed(_ value: Double) -> String {
        String(format: "%.4f", value)
    }

    private static func formatted(_ size: CGSize) -> String {
        "\(fixed(size.width))x\(fixed(size.height))"
    }

    private static func formatted(_ rect: CGRect) -> String {
        "(x:\(fixed(rect.minX)),y:\(fixed(rect.minY)),w:\(fixed(rect.width)),h:\(fixed(rect.height)))"
    }

    private static func formattedBoundingBox(_ points: [CGPoint]) -> String {
        guard let first = points.first else { return "empty" }
        let bounds = points.dropFirst().reduce(
            CGRect(x: first.x, y: first.y, width: 0, height: 0)
        ) { partial, point in
            partial.union(CGRect(x: point.x, y: point.y, width: 0, height: 0))
        }
        return formatted(bounds)
    }

    private static func formatted(_ regions: DerivedFaceRegions) -> String {
        regions.points.keys.sorted { $0.backendKey < $1.backendKey }.map { region in
            guard let point = regions.points[region] else { return "\(region.backendKey){missing}" }
            let reliability = regions.reliabilities[region] ?? 0
            return "\(region.backendKey){x=\(fixed(point.x)),y=\(fixed(point.y)),confidence=\(fixed(reliability))}"
        }.joined(separator: ",")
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
            processingVersion: processingVersion,
            landmarkContours: prepared.landmarkContours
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
