//
//  ValidateMogBattleImages.swift
//  AIscend
//

import UIKit

enum MogBattleImageValidationError: LocalizedError, Equatable {
    case noImageUploaded(String)
    case unavailable
    case unsupportedFormat
    case faceDetection(MogBattleFaceDetectionError)

    var errorDescription: String? {
        switch self {
        case .noImageUploaded(let title):
            "Add \(title) before starting."
        case .unavailable:
            "That image could not be loaded."
        case .unsupportedFormat:
            "Choose a standard photo format."
        case .faceDetection(let error):
            error.localizedDescription
        }
    }

    static func message(for error: Error) -> String {
        if let localizedError = error as? LocalizedError,
           let message = localizedError.errorDescription,
           !message.isEmpty {
            return message
        }

        return "That image could not be processed."
    }
}

struct MogBattleImageSelection {
    let image: UIImage
    let imageData: Data
    let faceCount: Int
    let isFrontFacing: Bool
    let fileName: String
    let mimeType: String
}

struct MogBattleImageValidator {
    private let faceDetector: MogBattleFaceDetector

    init(faceDetector: MogBattleFaceDetector = MogBattleFaceDetector()) {
        self.faceDetector = faceDetector
    }

    func selection(from data: Data, fileName: String) async throws -> MogBattleImageSelection {
        MogBattleDiagnostics.info("stage=image_prepare_started file=\(fileName) input_bytes=\(data.count)")

        let prepared = try await Task.detached(priority: .userInitiated) {
            guard let sourceImage = UIImage(data: data),
                  let prepared = sourceImage.aiscendPreparedMogBattleImage() else {
                throw MogBattleImageValidationError.unsupportedFormat
            }

            return prepared
        }.value

        MogBattleDiagnostics.info(
            "stage=image_prepare_completed file=\(fileName) width=\(Int(prepared.image.size.width)) height=\(Int(prepared.image.size.height)) output_bytes=\(prepared.data.count)"
        )

        do {
            let detection = try await faceDetector.detectFace(in: prepared.image)
            MogBattleDiagnostics.info(
                "stage=face_check_passed file=\(fileName) face_count=\(detection.faceCount)"
            )
            return MogBattleImageSelection(
                image: prepared.image,
                imageData: prepared.data,
                faceCount: detection.faceCount,
                isFrontFacing: detection.isFrontFacing,
                fileName: fileName,
                mimeType: "image/jpeg"
            )
        } catch let error as MogBattleFaceDetectionError {
            MogBattleDiagnostics.error("face_check_failed file=\(fileName)", error: error)
            throw MogBattleImageValidationError.faceDetection(error)
        } catch {
            MogBattleDiagnostics.error("face_check_failed file=\(fileName)", error: error)
            throw error
        }
    }
}

enum MogBattleImagePairValidator {
    static func validate(person1: MogBattleImageSelection?, person2: MogBattleImageSelection?) throws -> (MogBattleImageSelection, MogBattleImageSelection) {
        guard let person1 else {
            throw MogBattleImageValidationError.noImageUploaded("Person 1")
        }

        guard let person2 else {
            throw MogBattleImageValidationError.noImageUploaded("Person 2")
        }

        guard person1.faceCount == 1, person1.isFrontFacing else {
            throw MogBattleImageValidationError.faceDetection(.notFrontFacing)
        }

        guard person2.faceCount == 1, person2.isFrontFacing else {
            throw MogBattleImageValidationError.faceDetection(.notFrontFacing)
        }

        return (person1, person2)
    }
}

private extension UIImage {
    func aiscendPreparedMogBattleImage(
        maxPixelDimension: CGFloat = 1_600,
        compressionQuality: CGFloat = 0.86
    ) -> (image: UIImage, data: Data)? {
        let sourceSize = size
        guard sourceSize.width > 0, sourceSize.height > 0 else {
            return nil
        }

        let largestSide = max(sourceSize.width, sourceSize.height)
        let scale = min(1, maxPixelDimension / largestSide)
        let targetSize = CGSize(
            width: max(1, sourceSize.width * scale),
            height: max(1, sourceSize.height * scale)
        )

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let normalized = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: targetSize))
            draw(in: CGRect(origin: .zero, size: targetSize))
        }

        guard let data = normalized.jpegData(compressionQuality: compressionQuality) else {
            return nil
        }

        return (normalized, data)
    }
}
