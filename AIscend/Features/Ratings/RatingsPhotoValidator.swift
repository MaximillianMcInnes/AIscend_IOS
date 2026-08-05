import CoreImage
import CryptoKit
import Foundation
import UIKit
import Vision

enum RatingsPhotoValidator {
    private static let minimumDimension = 720
    private static let minimumFaceAreaRatio = 0.10
    private static let maximumFaceAreaRatio = 0.68
    private static let minimumBlurScore = 0.16
    private static let minimumBrightness = 0.16
    private static let maximumBrightness = 0.88
    private static let maximumYaw = 0.48
    private static let maximumRoll = 0.38
    private static let maximumPitch = 0.44

    static func validate(
        _ preparedImage: RatingsPreparedImage,
        activeContentHash: String? = nil
    ) throws -> RatingsPhotoValidationResult {
        guard let cgImage = preparedImage.image.cgImage,
              cgImage.width > 0,
              cgImage.height > 0,
              !preparedImage.jpegData.isEmpty else {
            throw RatingsPhotoManagerError.sourceUnavailable("This image could not be decoded.")
        }

        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
        try handler.perform([request])
        let faces = request.results ?? []

        let brightness = areaAverageScore(
            for: CIImage(cgImage: cgImage),
            context: CIContext(options: [.cacheIntermediates: false])
        )
        let blur = edgeDetailScore(
            for: CIImage(cgImage: cgImage),
            context: CIContext(options: [.cacheIntermediates: false])
        )

        let primaryFace = faces.first
        let areaRatio = primaryFace.map { Double($0.boundingBox.width * $0.boundingBox.height) } ?? 0
        let yaw = primaryFace?.yaw?.doubleValue ?? 0
        let roll = primaryFace?.roll?.doubleValue ?? 0
        let pitch = primaryFace?.pitch?.doubleValue
        let measurements = RatingsPhotoQualityMeasurements(
            blurScore: blur,
            brightnessScore: brightness,
            faceAreaRatio: areaRatio,
            yaw: yaw,
            roll: roll,
            pitch: pitch,
            imageWidth: cgImage.width,
            imageHeight: cgImage.height
        )

        var reasons: [RatingsPhotoRejectionReason] = []
        if faces.isEmpty {
            reasons.append(.noFaceDetected)
        } else if faces.count > 1 {
            reasons.append(.multipleFacesDetected)
        }

        if min(cgImage.width, cgImage.height) < minimumDimension {
            reasons.append(.resolutionTooLow)
        }
        if activeContentHash == contentHash(for: preparedImage.jpegData) {
            reasons.append(.duplicateImage)
        }
        if brightness < minimumBrightness {
            reasons.append(.imageTooDark)
        } else if brightness > maximumBrightness {
            reasons.append(.imageOverexposed)
        }
        if blur < minimumBlurScore {
            reasons.append(.imageBlurry)
        }

        if let face = primaryFace, faces.count == 1 {
            if areaRatio < minimumFaceAreaRatio {
                reasons.append(.faceTooSmall)
            } else if areaRatio > maximumFaceAreaRatio {
                reasons.append(.faceTooClose)
            }

            if abs(yaw) > maximumYaw
                || abs(roll) > maximumRoll
                || abs(pitch ?? 0) > maximumPitch {
                reasons.append(.faceTurnedTooFar)
            }

            let landmarks = face.landmarks
            let leftEyeVisible = (landmarks?.leftEye?.pointCount ?? 0) >= 4
            let rightEyeVisible = (landmarks?.rightEye?.pointCount ?? 0) >= 4
            if !leftEyeVisible || !rightEyeVisible {
                reasons.append(.eyesNotVisible)
            }

            if isFaceCropped(face) || lacksCentralLandmarks(landmarks) {
                reasons.append(.facePartiallyOutsideFrame)
            }
        }

        reasons = Array(Set(reasons)).sorted { $0.rawValue < $1.rawValue }
        let faceScore = normalizedScore(areaRatio, ideal: 0.32, tolerance: 0.32)
        let exposureScore = normalizedScore(brightness, ideal: 0.52, tolerance: 0.46)
        let angleScore = max(
            0,
            1 - ((abs(yaw) / maximumYaw + abs(roll) / maximumRoll + abs(pitch ?? 0) / maximumPitch) / 3)
        )
        let resolutionScore = min(1, Double(min(cgImage.width, cgImage.height)) / 1_200)
        let quality = max(
            0,
            min(1, blur * 0.30 + exposureScore * 0.22 + faceScore * 0.22 + angleScore * 0.16 + resolutionScore * 0.10)
        )

        return RatingsPhotoValidationResult(
            isValid: reasons.isEmpty,
            faceCount: faces.count,
            qualityScore: quality,
            rejectionReasons: reasons,
            measurements: measurements
        )
    }

    static func contentHash(for data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func isFaceCropped(_ face: VNFaceObservation) -> Bool {
        let box = face.boundingBox
        let margin = 0.018
        return Double(box.minX) <= margin
            || Double(box.maxX) >= 1 - margin
            || Double(box.minY) <= margin
            || Double(box.maxY) >= 1 - margin
    }

    private static func lacksCentralLandmarks(_ landmarks: VNFaceLandmarks2D?) -> Bool {
        guard let landmarks else { return true }
        return (landmarks.nose?.pointCount ?? 0) < 3
            || (landmarks.outerLips?.pointCount ?? 0) < 4
    }

    private static func areaAverageScore(for image: CIImage, context: CIContext) -> Double {
        guard let filter = CIFilter(name: "CIAreaAverage") else { return 0 }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: image.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return 0 }
        let rgba = renderPixel(output, context: context)
        return (0.2126 * rgba.0 + 0.7152 * rgba.1 + 0.0722 * rgba.2) / 255
    }

    private static func edgeDetailScore(for image: CIImage, context: CIContext) -> Double {
        guard let edges = CIFilter(name: "CIEdges"),
              let average = CIFilter(name: "CIAreaAverage") else { return 0 }
        edges.setValue(image, forKey: kCIInputImageKey)
        edges.setValue(1.2, forKey: kCIInputIntensityKey)
        guard let edgeImage = edges.outputImage else { return 0 }
        average.setValue(edgeImage, forKey: kCIInputImageKey)
        average.setValue(CIVector(cgRect: edgeImage.extent), forKey: kCIInputExtentKey)
        guard let output = average.outputImage else { return 0 }
        let rgba = renderPixel(output, context: context)
        let luminance = (0.2126 * rgba.0 + 0.7152 * rgba.1 + 0.0722 * rgba.2) / 255
        return min(1, luminance * 4.2)
    }

    private static func renderPixel(_ image: CIImage, context: CIContext) -> (Double, Double, Double, Double) {
        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(
            image,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return (Double(bitmap[0]), Double(bitmap[1]), Double(bitmap[2]), Double(bitmap[3]))
    }

    private static func normalizedScore(_ value: Double, ideal: Double, tolerance: Double) -> Double {
        max(0, min(1, 1 - abs(value - ideal) / tolerance))
    }
}
