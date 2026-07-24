//
//  FaceVerificationService.swift
//  AIscend
//

import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

#if canImport(UIKit)
import UIKit
#endif

#if canImport(UIKit)
struct FaceValidationResult: Equatable {
    let isValid: Bool
    let faceCount: Int
    let errorMessage: String?
    let primaryFaceBoundingBox: CGRect?
    let allFaceBoundingBoxes: [CGRect]

    static func valid(faceCount: Int, primaryFaceBoundingBox: CGRect?, allFaceBoundingBoxes: [CGRect]) -> FaceValidationResult {
        FaceValidationResult(
            isValid: true,
            faceCount: faceCount,
            errorMessage: nil,
            primaryFaceBoundingBox: primaryFaceBoundingBox,
            allFaceBoundingBoxes: allFaceBoundingBoxes
        )
    }

    static func invalid(faceCount: Int, message: String, primaryFaceBoundingBox: CGRect?, allFaceBoundingBoxes: [CGRect]) -> FaceValidationResult {
        FaceValidationResult(
            isValid: false,
            faceCount: faceCount,
            errorMessage: message,
            primaryFaceBoundingBox: primaryFaceBoundingBox,
            allFaceBoundingBoxes: allFaceBoundingBoxes
        )
    }
}

enum FaceVerificationUserMessage {
    static let noFaceDetected = "No face detected. Please use a clear front-facing photo."
    static let multipleFacesDetected = "Multiple faces detected. Please use a photo with only one person."
    static let faceTooSmall = "Face too small. Move closer and try again."
    static let faceOutOfFrame = "Face is partly out of frame. Centre your face and try again."
    static let unreadableImage = "We couldn't read that photo. Please try another clear image."
}

struct FaceVerificationConfiguration: Equatable {
    var minimumFaceWidthRatio: CGFloat = 0.18
    var minimumFaceHeightRatio: CGFloat = 0.18
    var minimumEdgeMarginRatio: CGFloat = 0.018
    var minimumConfidence: VNConfidence = 0.15

    static let standard = FaceVerificationConfiguration()
}

struct FaceVerificationService {
    private let configuration: FaceVerificationConfiguration

    init(configuration: FaceVerificationConfiguration = .standard) {
        self.configuration = configuration
    }

    func validateExactlyOneFace(in image: UIImage) async throws -> FaceValidationResult {
        try await Self.validateExactlyOneFace(in: image, configuration: configuration)
    }

    static func validateExactlyOneFace(
        in image: UIImage,
        configuration: FaceVerificationConfiguration = .standard
    ) async throws -> FaceValidationResult {
        try await Task.detached(priority: .userInitiated) {
            try validateExactlyOneFaceSync(in: image, configuration: configuration)
        }.value
    }

    static func detectFaces(in image: UIImage) async throws -> [VNFaceObservation] {
        try await Task.detached(priority: .userInitiated) {
            try detectFacesSync(in: image)
        }.value
    }

    static func detectFacesWithLandmarks(in image: UIImage) async throws -> [VNFaceObservation] {
        try await Task.detached(priority: .userInitiated) {
            try detectFacesWithLandmarksSync(in: image)
        }.value
    }

    static func getLargestFace(_ faces: [VNFaceObservation]) -> VNFaceObservation? {
        faces.max { lhs, rhs in
            area(of: lhs.boundingBox) < area(of: rhs.boundingBox)
        }
    }

    static func getLargestFaceBoundingBox(_ boxes: [CGRect]) -> CGRect? {
        boxes.max { lhs, rhs in
            area(of: lhs) < area(of: rhs)
        }
    }

    static func imageRect(fromNormalizedBoundingBox boundingBox: CGRect, imageSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return .zero
        }

        return VNImageRectForNormalizedRect(
            boundingBox,
            Int(imageSize.width.rounded()),
            Int(imageSize.height.rounded())
        )
    }

    static func screenRect(
        fromNormalizedBoundingBox boundingBox: CGRect,
        imageSize: CGSize,
        in displayBounds: CGRect,
        contentMode: UIView.ContentMode = .scaleAspectFit
    ) -> CGRect {
        let imageRect = imageRect(fromNormalizedBoundingBox: boundingBox, imageSize: imageSize)
        return screenRect(fromImageRect: imageRect, imageSize: imageSize, in: displayBounds, contentMode: contentMode)
    }

    static func screenRect(
        fromImageRect imageRect: CGRect,
        imageSize: CGSize,
        in displayBounds: CGRect,
        contentMode: UIView.ContentMode = .scaleAspectFit
    ) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, displayBounds.width > 0, displayBounds.height > 0 else {
            return .zero
        }

        let scale: CGFloat
        switch contentMode {
        case .scaleAspectFill:
            scale = max(displayBounds.width / imageSize.width, displayBounds.height / imageSize.height)
        default:
            scale = min(displayBounds.width / imageSize.width, displayBounds.height / imageSize.height)
        }

        let renderedSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(
            x: displayBounds.minX + (displayBounds.width - renderedSize.width) / 2.0,
            y: displayBounds.minY + (displayBounds.height - renderedSize.height) / 2.0
        )

        return CGRect(
            x: origin.x + imageRect.minX * scale,
            y: origin.y + imageRect.minY * scale,
            width: imageRect.width * scale,
            height: imageRect.height * scale
        )
    }

    private static func validateExactlyOneFaceSync(
        in image: UIImage,
        configuration: FaceVerificationConfiguration
    ) throws -> FaceValidationResult {
        let faceCandidates: [DetectedFaceCandidate]
        do {
            faceCandidates = try detectFaceCandidatesSync(in: image)
        } catch {
            return .invalid(
                faceCount: 0,
                message: FaceVerificationUserMessage.unreadableImage,
                primaryFaceBoundingBox: nil,
                allFaceBoundingBoxes: []
            )
        }

        let allBoxes = faceCandidates.map(\.boundingBox)
        let primaryBox = getLargestFaceBoundingBox(allBoxes)

        guard faceCandidates.count > 0 else {
            return .invalid(
                faceCount: 0,
                message: FaceVerificationUserMessage.noFaceDetected,
                primaryFaceBoundingBox: nil,
                allFaceBoundingBoxes: []
            )
        }

        guard faceCandidates.count == 1, let faceCandidate = faceCandidates.first else {
            return .invalid(
                faceCount: faceCandidates.count,
                message: FaceVerificationUserMessage.multipleFacesDetected,
                primaryFaceBoundingBox: primaryBox,
                allFaceBoundingBoxes: allBoxes
            )
        }

        let boundingBox = faceCandidate.boundingBox
        let hasEnoughFaceSize = boundingBox.width >= configuration.minimumFaceWidthRatio
            && boundingBox.height >= configuration.minimumFaceHeightRatio

        guard hasEnoughFaceSize else {
            return .invalid(
                faceCount: faceCandidates.count,
                message: FaceVerificationUserMessage.faceTooSmall,
                primaryFaceBoundingBox: boundingBox,
                allFaceBoundingBoxes: allBoxes
            )
        }

        let margin = configuration.minimumEdgeMarginRatio
        let hasSafeEdgeMargin = boundingBox.minX > margin
            && boundingBox.minY > margin
            && boundingBox.maxX < 1.0 - margin
            && boundingBox.maxY < 1.0 - margin

        guard hasSafeEdgeMargin else {
            return .invalid(
                faceCount: faceCandidates.count,
                message: FaceVerificationUserMessage.faceOutOfFrame,
                primaryFaceBoundingBox: boundingBox,
                allFaceBoundingBoxes: allBoxes
            )
        }

        if let confidence = faceCandidate.confidence,
           confidence > 0,
           confidence < configuration.minimumConfidence {
            return .invalid(
                faceCount: faceCandidates.count,
                message: FaceVerificationUserMessage.noFaceDetected,
                primaryFaceBoundingBox: boundingBox,
                allFaceBoundingBoxes: allBoxes
            )
        }

        return .valid(
            faceCount: faceCandidates.count,
            primaryFaceBoundingBox: boundingBox,
            allFaceBoundingBoxes: allBoxes
        )
    }

    private static func detectFaceCandidatesSync(in image: UIImage) throws -> [DetectedFaceCandidate] {
        do {
            return try detectFacesSync(in: image).map {
                DetectedFaceCandidate(boundingBox: $0.boundingBox, confidence: $0.confidence)
            }
        } catch {
            return try detectFacesWithCoreImageSync(in: image)
        }
    }

    private static func detectFacesSync(in image: UIImage) throws -> [VNFaceObservation] {
        guard let cgImage = image.cgImage else {
            throw FaceVerificationError.unreadableImage
        }

        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            orientation: CGImagePropertyOrientation(image.imageOrientation),
            options: [:]
        )

        try handler.perform([request])
        return request.results ?? []
    }

    private static func detectFacesWithLandmarksSync(in image: UIImage) throws -> [VNFaceObservation] {
        guard let cgImage = image.cgImage else {
            throw FaceVerificationError.unreadableImage
        }

        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            orientation: CGImagePropertyOrientation(image.imageOrientation),
            options: [:]
        )

        try handler.perform([request])
        return request.results ?? []
    }

    private static func detectFacesWithCoreImageSync(in image: UIImage) throws -> [DetectedFaceCandidate] {
        guard let ciImage = CIImage(image: image) else {
            throw FaceVerificationError.unreadableImage
        }

        guard let detector = CIDetector(
            ofType: CIDetectorTypeFace,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ) else {
            throw FaceVerificationError.unreadableImage
        }

        let orientation = CGImagePropertyOrientation(image.imageOrientation).rawValue
        let features = detector.features(
            in: ciImage,
            options: [CIDetectorImageOrientation: orientation]
        )
        let extent = ciImage.extent.standardized

        guard extent.width > 0, extent.height > 0 else {
            throw FaceVerificationError.unreadableImage
        }

        return features.compactMap { feature in
            guard let faceFeature = feature as? CIFaceFeature else {
                return nil
            }

            let bounds = faceFeature.bounds.standardized
            guard bounds.width > 0, bounds.height > 0 else {
                return nil
            }

            let normalized = CGRect(
                x: (bounds.minX - extent.minX) / extent.width,
                y: (bounds.minY - extent.minY) / extent.height,
                width: bounds.width / extent.width,
                height: bounds.height / extent.height
            ).clampedToUnitRect()

            return DetectedFaceCandidate(boundingBox: normalized, confidence: nil)
        }
    }

    private static func area(of rect: CGRect) -> CGFloat {
        max(0, rect.width) * max(0, rect.height)
    }
}

private struct DetectedFaceCandidate {
    let boundingBox: CGRect
    let confidence: VNConfidence?
}

enum FaceVerificationError: LocalizedError, Equatable {
    case unreadableImage

    var errorDescription: String? {
        switch self {
        case .unreadableImage:
            FaceVerificationUserMessage.unreadableImage
        }
    }
}

private extension CGRect {
    func clampedToUnitRect() -> CGRect {
        let minX = max(0, min(1, self.minX))
        let minY = max(0, min(1, self.minY))
        let maxX = max(0, min(1, self.maxX))
        let maxY = max(0, min(1, self.maxY))

        return CGRect(
            x: min(minX, maxX),
            y: min(minY, maxY),
            width: abs(maxX - minX),
            height: abs(maxY - minY)
        )
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up:
            self = .up
        case .upMirrored:
            self = .upMirrored
        case .down:
            self = .down
        case .downMirrored:
            self = .downMirrored
        case .left:
            self = .left
        case .leftMirrored:
            self = .leftMirrored
        case .right:
            self = .right
        case .rightMirrored:
            self = .rightMirrored
        @unknown default:
            self = .up
        }
    }
}
#endif
