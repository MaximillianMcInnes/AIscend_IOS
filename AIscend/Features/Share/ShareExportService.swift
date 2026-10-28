//
//  ShareExportService.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Photos
import SwiftUI
import UIKit

enum AIScendShareExportError: LocalizedError {
    case renderFailed
    case photoAccessDenied
    case encodingFailed
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .renderFailed:
            "AIscend couldn't render this share card yet."
        case .photoAccessDenied:
            "Photo access is needed to save the card to your library."
        case .encodingFailed:
            "The share image could not be prepared."
        case .saveFailed(let message):
            message
        }
    }
}

@MainActor
final class ShareExportService {
    func renderImage(
        payload: AIScendSharePayload,
        template: AIScendShareTemplate,
        privacyMode: AIScendSharePrivacyMode,
        aspectRatio: AIScendShareAspectRatio = .feed
    ) throws -> UIImage {
        let canvasSize = aspectRatio.canvasSize
        let content = AIScendShareCardView(
            payload: payload,
            template: template,
            privacyMode: privacyMode,
            aspectRatio: aspectRatio
        )
        .frame(width: canvasSize.width, height: canvasSize.height)
        .preferredColorScheme(.dark)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 3

        guard let image = renderer.uiImage else {
            throw AIScendShareExportError.renderFailed
        }

        return image
    }

    func shareItems(
        payload: AIScendSharePayload,
        template: AIScendShareTemplate,
        privacyMode: AIScendSharePrivacyMode,
        aspectRatio: AIScendShareAspectRatio = .feed
    ) throws -> [Any] {
        let image = try renderImage(
            payload: payload,
            template: template,
            privacyMode: privacyMode,
            aspectRatio: aspectRatio
        )

        return [AIscendShareLinks.caption(payload.shareCaption), image]
    }

    func saveToPhotos(_ image: UIImage) async throws {
        guard let pngData = image.pngData() else {
            throw AIScendShareExportError.encodingFailed
        }

        let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        switch authorization {
        case .authorized, .limited:
            break
        default:
            throw AIScendShareExportError.photoAccessDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                let creationRequest = PHAssetCreationRequest.forAsset()
                creationRequest.addResource(with: .photo, data: pngData, options: nil)
            }, completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: AIScendShareExportError.saveFailed(error.localizedDescription))
                    return
                }

                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: AIScendShareExportError.saveFailed("AIscend could not save the image to Photos."))
                }
            })
        }
    }
}
