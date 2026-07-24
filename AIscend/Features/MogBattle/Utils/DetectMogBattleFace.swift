//
//  DetectMogBattleFace.swift
//  AIscend
//

import UIKit

struct MogBattleFaceDetectionResult: Equatable {
    let faceCount: Int
    let isFrontFacing: Bool
}

enum MogBattleFaceDetectionError: LocalizedError, Equatable {
    case noFaceDetected
    case multipleFacesDetected
    case unreadableImage
    case faceTooSmall
    case faceOutOfFrame
    case notFrontFacing
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .noFaceDetected:
            "No face detected. Choose a clear photo with a visible face."
        case .multipleFacesDetected:
            "Multiple faces detected. Use a photo with only one person."
        case .unreadableImage:
            "We couldn't read that photo. Try another clear image."
        case .faceTooSmall:
            "Face too small. Choose a closer, clearer photo."
        case .faceOutOfFrame:
            "Face is partly out of frame. Use a centered photo."
        case .notFrontFacing:
            "Face is turned or tilted. Use a straight-on photo with both eyes visible."
        case .unknown(let message):
            message
        }
    }
}

struct MogBattleFaceDetector {
    func detectFace(in image: UIImage) async throws -> MogBattleFaceDetectionResult {
        let result: FaceValidationResult
        do {
            result = try await FaceVerificationService.validateExactlyOneFace(in: image)
        } catch {
            throw MogBattleFaceDetectionError.unreadableImage
        }

        guard result.isValid else {
            throw Self.validationError(from: result)
        }

        return MogBattleFaceDetectionResult(
            faceCount: result.faceCount,
            isFrontFacing: true
        )
    }

    private static func validationError(from result: FaceValidationResult) -> MogBattleFaceDetectionError {
        switch result.errorMessage {
        case FaceVerificationUserMessage.noFaceDetected:
            return .noFaceDetected
        case FaceVerificationUserMessage.multipleFacesDetected:
            return .multipleFacesDetected
        case FaceVerificationUserMessage.faceTooSmall:
            return .faceTooSmall
        case FaceVerificationUserMessage.faceOutOfFrame:
            return .faceOutOfFrame
        case FaceVerificationUserMessage.unreadableImage:
            return .unreadableImage
        case .some(let message):
            return .unknown(message)
        case .none:
            return result.faceCount > 1 ? .multipleFacesDetected : .noFaceDetected
        }
    }
}
