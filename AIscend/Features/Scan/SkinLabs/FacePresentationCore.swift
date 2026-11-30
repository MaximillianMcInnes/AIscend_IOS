//
//  FacePresentationCore.swift
//  AIscend
//

import CoreGraphics
import Foundation
import ImageIO

struct NormalizedFacePoint: Codable, Hashable, Sendable {
    let x: Double
    let y: Double

    var isValid: Bool {
        x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y)
    }

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

enum FaceExtractionMode: String, Codable, Hashable, Sendable {
    case faceCrop
    case personSegmentation
}

struct FacePresentationOptions: Codable, Hashable, Sendable {
    var targetAspectRatio: Double = 3.0 / 4.0
    var horizontalPadding: Double = 0.23
    var foreheadPadding: Double = 0.38
    var chinPadding: Double = 0.25
    var minimumFaceArea: Double = 0.055
    var minimumFaceConfidence: Double = 0.35
    var ambiguityScoreTolerance: Double = 0.07
    var minimumRegionReliability: Double = 0.5
    var maximumPixelDimension: Int = 2_048
    var enablesSegmentation = true
    var segmentationFeatherRadius: Double = 2.5

    static let skinLabs = FacePresentationOptions()
}

struct ProcessedFacePresentation: @unchecked Sendable {
    let displayImage: CGImage
    let croppedFaceImage: CGImage
    let segmentedImage: CGImage?
    let sourcePixelSize: CGSize
    let orientedPixelSize: CGSize
    let faceRectInOrientedPixels: CGRect
    let cropRectInOrientedPixels: CGRect
    let regionPoints: [FaceSkinRegion: NormalizedFacePoint]
    let regionReliabilities: [FaceSkinRegion: Double]
    let faceConfidence: Double
    let extractionMode: FaceExtractionMode
    let processingVersion: String
    /// Vision landmark outlines (brows, eyes, nose, lips, jaw), normalized to the crop like `regionPoints`.
    var landmarkContours: [[NormalizedFacePoint]] = []
}

protocol FacePresentationProcessing: Sendable {
    func process(
        image: CGImage,
        orientation: CGImagePropertyOrientation,
        options: FacePresentationOptions
    ) async throws -> ProcessedFacePresentation
}

protocol ProgressiveFacePresentationProcessing: FacePresentationProcessing {
    func processProgressively(
        image: CGImage,
        orientation: CGImagePropertyOrientation,
        options: FacePresentationOptions
    ) -> AsyncThrowingStream<ProcessedFacePresentation, Error>
}

enum FacePresentationError: LocalizedError, Equatable, Sendable {
    case unreadableImage
    case noFaceDetected
    case faceTooSmall
    case faceTooCloseToEdge
    case lowFaceConfidence
    case ambiguousFaces
    case cropFailed
    case segmentationUnavailable
    case invalidSegmentationMask
    case cacheCorrupted
    case cancelled

    var errorDescription: String? {
        switch self {
        case .unreadableImage: "The scan image could not be read."
        case .noFaceDetected: "No clear face was found in this scan."
        case .faceTooSmall: "Move closer so your face fills more of the frame."
        case .faceTooCloseToEdge: "Keep your full forehead and chin inside the frame."
        case .lowFaceConfidence: "The face was not clear enough for reliable mapping."
        case .ambiguousFaces: "More than one prominent face was found. Use a photo with one person."
        case .cropFailed: "The face crop could not be prepared."
        case .segmentationUnavailable, .invalidSegmentationMask:
            "Background isolation was unavailable, so the reliable face crop is shown instead."
        case .cacheCorrupted: "The saved face presentation was invalid and will be rebuilt."
        case .cancelled: "Face processing was cancelled."
        }
    }
}

struct FaceCandidate: Hashable, Sendable {
    let boundingBox: CGRect
    let confidence: Double
    let hasLandmarks: Bool
}

enum FaceCandidateSelector {
    static func primary(
        from candidates: [FaceCandidate],
        options: FacePresentationOptions
    ) throws -> FaceCandidate {
        guard !candidates.isEmpty else { throw FacePresentationError.noFaceDetected }

        let viable = candidates.filter {
            $0.boundingBox.width > 0 && $0.boundingBox.height > 0 && $0.confidence >= options.minimumFaceConfidence
        }
        guard !viable.isEmpty else { throw FacePresentationError.lowFaceConfidence }

        let largeEnough = viable.filter { area($0.boundingBox) >= options.minimumFaceArea }
        guard !largeEnough.isEmpty else { throw FacePresentationError.faceTooSmall }

        let ranked = largeEnough.map { ($0, score($0)) }.sorted { $0.1 > $1.1 }
        guard let best = ranked.first else { throw FacePresentationError.noFaceDetected }

        if edgePenalty(best.0.boundingBox) >= 0.34 {
            throw FacePresentationError.faceTooCloseToEdge
        }

        if ranked.count > 1 {
            let second = ranked[1]
            let similarSize = area(second.0.boundingBox) / max(area(best.0.boundingBox), 0.000_1) > 0.68
            if similarSize && best.1 - second.1 < options.ambiguityScoreTolerance {
                throw FacePresentationError.ambiguousFaces
            }
        }
        return best.0
    }

    static func score(_ candidate: FaceCandidate) -> Double {
        let box = candidate.boundingBox
        let center = CGPoint(x: box.midX, y: box.midY)
        let distance = min(1, hypot(center.x - 0.5, center.y - 0.5) / 0.707_106)
        let landmarkBonus = candidate.hasLandmarks ? 0.04 : 0
        return min(1, area(box) * 1.8) * 0.43
            + (1 - distance) * 0.29
            + candidate.confidence * 0.24
            + landmarkBonus
            - edgePenalty(box)
    }

    private static func area(_ rect: CGRect) -> Double {
        max(0, rect.width) * max(0, rect.height)
    }

    private static func edgePenalty(_ rect: CGRect) -> Double {
        let inset = [rect.minX, rect.minY, 1 - rect.maxX, 1 - rect.maxY].min() ?? -1
        if inset < 0 { return 0.55 }
        if inset < 0.015 { return 0.36 }
        if inset < 0.04 { return 0.16 }
        return 0
    }
}

enum FaceCoordinateConverter {
    /// Vision coordinates use a lower-left origin after applying the supplied image orientation.
    static func visionRectToTopLeftPixels(_ rect: CGRect, orientedSize: CGSize) -> CGRect {
        CGRect(
            x: rect.minX * orientedSize.width,
            y: (1 - rect.maxY) * orientedSize.height,
            width: rect.width * orientedSize.width,
            height: rect.height * orientedSize.height
        )
    }

    static func visionLandmarkToTopLeftPixels(
        _ point: CGPoint,
        faceBoundingBox: CGRect,
        orientedSize: CGSize
    ) -> CGPoint {
        let globalX = faceBoundingBox.minX + point.x * faceBoundingBox.width
        let globalY = faceBoundingBox.minY + point.y * faceBoundingBox.height
        return CGPoint(x: globalX * orientedSize.width, y: (1 - globalY) * orientedSize.height)
    }

    static func cropLocalPoint(_ point: CGPoint, cropRect: CGRect) -> CGPoint {
        CGPoint(x: point.x - cropRect.minX, y: point.y - cropRect.minY)
    }

    static func normalizedCropPoint(_ point: CGPoint, cropRect: CGRect) -> NormalizedFacePoint? {
        guard cropRect.width > 0, cropRect.height > 0 else { return nil }
        let local = cropLocalPoint(point, cropRect: cropRect)
        let result = NormalizedFacePoint(x: local.x / cropRect.width, y: local.y / cropRect.height)
        return result.isValid ? result : nil
    }

    static func mirrored(_ point: NormalizedFacePoint) -> NormalizedFacePoint {
        NormalizedFacePoint(x: 1 - point.x, y: point.y)
    }

    static func displayedPoint(
        _ point: NormalizedFacePoint,
        imageSize: CGSize,
        containerSize: CGSize,
        mode: SkinImageLayoutMode,
        mirrored: Bool = false
    ) -> CGPoint? {
        let presented = mirrored ? self.mirrored(point) : point
        let anchor = SkinFaceRegionAnchor(region: .forehead, normalizedX: presented.x, normalizedY: presented.y, confidence: 1)
        return SkinNormalizedCoordinateMapper.point(for: anchor, imageSize: imageSize, containerSize: containerSize, mode: mode)
    }

    static func orientedPixelSize(for size: CGSize, orientation: CGImagePropertyOrientation) -> CGSize {
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored:
            CGSize(width: size.height, height: size.width)
        default:
            size
        }
    }
}

enum FaceCropGeometry {
    static func cropRect(
        around faceRect: CGRect,
        imageSize: CGSize,
        options: FacePresentationOptions
    ) throws -> CGRect {
        guard faceRect.width > 0, faceRect.height > 0, imageSize.width > 0, imageSize.height > 0 else {
            throw FacePresentationError.cropFailed
        }

        var rect = CGRect(
            x: faceRect.minX - faceRect.width * options.horizontalPadding,
            y: faceRect.minY - faceRect.height * options.foreheadPadding,
            width: faceRect.width * (1 + options.horizontalPadding * 2),
            height: faceRect.height * (1 + options.foreheadPadding + options.chinPadding)
        )
        rect = expanded(rect, toAspectRatio: options.targetAspectRatio)
        rect = clampedPreservingSize(rect, inside: CGRect(origin: .zero, size: imageSize))

        guard rect.width >= faceRect.width * 0.96,
              rect.height >= faceRect.height * 1.08,
              rect.contains(CGPoint(x: faceRect.midX, y: faceRect.midY))
        else { throw FacePresentationError.faceTooCloseToEdge }
        return rect.integral
    }

    static func expanded(_ rect: CGRect, toAspectRatio aspectRatio: Double) -> CGRect {
        guard rect.width > 0, rect.height > 0, aspectRatio > 0 else { return rect }
        let current = rect.width / rect.height
        if current < aspectRatio {
            let width = rect.height * aspectRatio
            return CGRect(x: rect.midX - width / 2, y: rect.minY, width: width, height: rect.height)
        }
        let height = rect.width / aspectRatio
        return CGRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height)
    }

    static func clampedPreservingSize(_ rect: CGRect, inside bounds: CGRect) -> CGRect {
        let width = min(rect.width, bounds.width)
        let height = min(rect.height, bounds.height)
        let x = min(max(rect.minX, bounds.minX), bounds.maxX - width)
        let y = min(max(rect.minY, bounds.minY), bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

enum FaceLandmarkKind: Hashable, Sendable {
    case faceContour, leftEye, rightEye, leftEyebrow, rightEyebrow, nose, noseCrest, medianLine
    case outerLips, innerLips, leftPupil, rightPupil

    var debugName: String {
        switch self {
        case .faceContour: "face_contour"
        case .leftEye: "left_eye"
        case .rightEye: "right_eye"
        case .leftEyebrow: "left_eyebrow"
        case .rightEyebrow: "right_eyebrow"
        case .nose: "nose"
        case .noseCrest: "nose_crest"
        case .medianLine: "median_line"
        case .outerLips: "outer_lips"
        case .innerLips: "inner_lips"
        case .leftPupil: "left_pupil"
        case .rightPupil: "right_pupil"
        }
    }
}

struct FaceLandmarkMap: Sendable {
    let points: [FaceLandmarkKind: [CGPoint]]

    subscript(_ kind: FaceLandmarkKind) -> [CGPoint] { points[kind] ?? [] }
}

struct DerivedFaceRegions: Sendable {
    let points: [FaceSkinRegion: NormalizedFacePoint]
    let reliabilities: [FaceSkinRegion: Double]
}

enum FaceRegionDeriver {
    static func derive(
        faceRect: CGRect,
        cropRect: CGRect,
        landmarks: FaceLandmarkMap,
        minimumReliability: Double
    ) -> DerivedFaceRegions {
        let leftEye = centroid(landmarks[.leftPupil]) ?? centroid(landmarks[.leftEye])
        let rightEye = centroid(landmarks[.rightPupil]) ?? centroid(landmarks[.rightEye])
        let leftBrow = centroid(landmarks[.leftEyebrow])
        let rightBrow = centroid(landmarks[.rightEyebrow])
        let directNose = centroid(landmarks[.nose])
        let crestNose = centroid(landmarks[.noseCrest])
        let medianNose = landmarks[.medianLine].min(by: {
            abs($0.y - (faceRect.minY + faceRect.height * 0.53)) < abs($1.y - (faceRect.minY + faceRect.height * 0.53))
        })
        let nose = directNose ?? crestNose ?? medianNose
            ?? CGPoint(x: faceRect.midX, y: faceRect.minY + faceRect.height * 0.48)
        let mouth = centroid(landmarks[.outerLips] + landmarks[.innerLips])
        let eyePoints = [leftEye, rightEye].compactMap { $0 }
        let eyeY = eyePoints.isEmpty
            ? faceRect.minY + faceRect.height * 0.38
            : eyePoints.map(\.y).reduce(0, +) / CGFloat(eyePoints.count)
        let browY = [leftBrow?.y, rightBrow?.y].compactMap { $0 }.min() ?? eyeY - faceRect.height * 0.08

        var source: [FaceSkinRegion: (CGPoint, Double)] = [:]
        source[.forehead] = (
            CGPoint(x: faceRect.midX, y: max(faceRect.minY + faceRect.height * 0.10, browY - faceRect.height * 0.18)),
            (leftBrow != nil || rightBrow != nil) ? 0.88 : 0.62
        )
        let noseReliability = directNose != nil ? 0.95 : (crestNose != nil ? 0.88 : (medianNose != nil ? 0.72 : 0.56))
        source[.nose] = (nose, noseReliability)

        let cheekY = min((mouth?.y ?? faceRect.minY + faceRect.height * 0.72) - faceRect.height * 0.08,
                         eyeY + faceRect.height * 0.22)
        // Vision's left/right landmarks are anatomical (the person's left appears on
        // the viewer's right in an unmirrored photo). Preserve that contract so the
        // dots match backend region names and result labels.
        source[.leftCheek] = (
            CGPoint(x: leftEye.map { ($0.x + faceRect.maxX) / 2 } ?? faceRect.minX + faceRect.width * 0.72, y: cheekY),
            leftEye == nil ? 0.56 : 0.84
        )
        source[.rightCheek] = (
            CGPoint(x: rightEye.map { ($0.x + faceRect.minX) / 2 } ?? faceRect.minX + faceRect.width * 0.28, y: cheekY),
            rightEye == nil ? 0.56 : 0.84
        )

        let interEyeDistance: CGFloat
        if let leftEye, let rightEye {
            interEyeDistance = hypot(leftEye.x - rightEye.x, leftEye.y - rightEye.y)
        } else {
            interEyeDistance = faceRect.width * 0.38
        }
        if let leftEye {
            source[.leftUnderEye] = (CGPoint(x: leftEye.x + interEyeDistance * 0.06, y: leftEye.y + interEyeDistance * 0.27), 0.91)
        }
        if let rightEye {
            source[.rightUnderEye] = (CGPoint(x: rightEye.x - interEyeDistance * 0.06, y: rightEye.y + interEyeDistance * 0.27), 0.91)
        }

        let chin: CGPoint
        let lowerContour = landmarks[.faceContour].filter { $0.y >= faceRect.minY + faceRect.height * 0.65 }
        if let contour = lowerContour.min(by: {
            let lhs = -$0.y + abs($0.x - faceRect.midX) * 0.35
            let rhs = -$1.y + abs($1.x - faceRect.midX) * 0.35
            return lhs < rhs
        }) {
            chin = CGPoint(x: (contour.x + faceRect.midX) / 2, y: contour.y - faceRect.height * 0.03)
            source[.chin] = (chin, 0.87)
        } else {
            chin = CGPoint(x: faceRect.midX, y: faceRect.maxY - faceRect.height * 0.08)
            source[.chin] = (chin, 0.56)
        }

        var normalized: [FaceSkinRegion: NormalizedFacePoint] = [:]
        var reliability: [FaceSkinRegion: Double] = [:]
        let safeFace = faceRect.insetBy(dx: faceRect.width * 0.035, dy: faceRect.height * 0.025)
        for (region, value) in source where value.1 >= minimumReliability {
            let safePoint = CGPoint(
                x: min(max(value.0.x, safeFace.minX), safeFace.maxX),
                y: min(max(value.0.y, safeFace.minY), safeFace.maxY)
            )
            guard let point = FaceCoordinateConverter.normalizedCropPoint(safePoint, cropRect: cropRect) else { continue }
            normalized[region] = point
            reliability[region] = value.1
        }
        return DerivedFaceRegions(points: normalized, reliabilities: reliability)
    }

    static func centroid(_ points: [CGPoint]) -> CGPoint? {
        guard !points.isEmpty else { return nil }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }
}
