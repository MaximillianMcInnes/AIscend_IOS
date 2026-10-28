//
//  SkinAnalysisFlowService.swift
//  AIscend
//

import Foundation
import ImageIO

#if canImport(UIKit)
import UIKit
#endif

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

enum SkinAnalysisServiceProgress: Hashable, Sendable {
    case preparing
    case uploading
    case processing
}

protocol SkinAnalysisFlowServicing: Sendable {
    func start(
        imageData: Data,
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)?,
        onAccepted: (@Sendable (String) async -> Void)?
    ) async throws -> SavedSkinScan

    func resume(
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)?
    ) async throws -> SavedSkinScan?
}

private struct PendingSkinAnalysis: Codable, Sendable {
    let analysisID: String
    let userUID: String
    let localImagePath: String?
    let remoteImageURL: URL?
}

private actor PendingSkinAnalysisStore {
    static let shared = PendingSkinAnalysisStore()

    private let defaults = UserDefaults.standard
    private let key = "aiscend.skinAnalysis.pending.v1"

    func load(for userUID: String) -> PendingSkinAnalysis? {
        guard let data = defaults.data(forKey: key),
              let pending = try? JSONDecoder().decode(PendingSkinAnalysis.self, from: data),
              pending.userUID == userUID
        else { return nil }
        return pending
    }

    func save(_ pending: PendingSkinAnalysis) {
        guard let data = try? JSONEncoder().encode(pending) else { return }
        defaults.set(data, forKey: key)
    }

    func clear(analysisID: String) {
        guard let data = defaults.data(forKey: key),
              let pending = try? JSONDecoder().decode(PendingSkinAnalysis.self, from: data),
              pending.analysisID == analysisID
        else { return }
        defaults.removeObject(forKey: key)
    }
}

actor SkinAnalysisFlowService: SkinAnalysisFlowServicing {
    private static let maximumImageByteCount = 10_000_000

    private let apiClient: SkinAnalysisAPIClient
    private let pendingStore: PendingSkinAnalysisStore
    private let repository: SkinScanRepositoryProtocol
    private let weeklyLimitPolicy: SkinAnalysisWeeklyLimitPolicy

    init(
        apiClient: SkinAnalysisAPIClient = SkinAnalysisAPIClient(),
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        weeklyLimitPolicy: SkinAnalysisWeeklyLimitPolicy = .appDefault
    ) {
        self.apiClient = apiClient
        self.pendingStore = .shared
        self.repository = repository
        self.weeklyLimitPolicy = weeklyLimitPolicy
    }

    func start(
        imageData: Data,
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)? = nil,
        onAccepted: (@Sendable (String) async -> Void)? = nil
    ) async throws -> SavedSkinScan {
        guard await MainActor.run(body: { PremiumAccessManager.shared.isPremium }) else {
            throw SkinAnalysisAPIError.analysisFailed(code: "PREMIUM_REQUIRED", message: "Skin Labs analysis requires Premium. You can build a free generic skincare routine instead.")
        }
        var stage = "image_validation"
        SkinAnalysisDiagnostics.info("flow_started", "image_bytes=\(imageData.count)")
        do {
            try Self.validate(imageData)
            await onProgress?(.preparing)

            stage = "face_validation"
            try await Self.validateFace(in: imageData)

            stage = "authentication"
            let auth = try await authenticationContext()

            stage = "weekly_limit"
            try await enforceWeeklyLimit()

            stage = "local_copy"
            let localImageURL = try Self.storeLocalCopy(imageData)

            stage = "firebase_upload"
            await onProgress?(.uploading)
            let uploadedImage = try await upload(imageData, userUID: auth.userUID)
            try Task.checkCancellation()

            stage = "api_create"
            let accepted = try await apiClient.createAnalysis(
                imagePath: uploadedImage.storagePath,
                idToken: auth.idToken
            )
            let pending = PendingSkinAnalysis(
                analysisID: accepted.analysisID,
                userUID: auth.userUID,
                localImagePath: localImageURL?.path,
                remoteImageURL: uploadedImage.downloadURL
            )
            await pendingStore.save(pending)
            SkinAnalysisDiagnostics.info("pending_saved", "analysis_id=\(accepted.analysisID)")
            await onAccepted?(accepted.analysisID)
            await onProgress?(.processing)

            stage = "api_poll"
            do {
                let completed: SkinAnalysisStatusResponse
                if accepted.status == .completed {
                    completed = try await apiClient.status(analysisID: accepted.analysisID, idToken: auth.idToken)
                } else {
                    completed = try await apiClient.waitForCompletion(analysisID: accepted.analysisID, idToken: auth.idToken)
                }
                stage = "response_mapping"
                let scan = try completed.savedScan(
                    userUID: auth.userUID,
                    originalImageURL: uploadedImage.downloadURL
                )
                await persistCompletedScanIfPossible(scan)
                await pendingStore.clear(analysisID: accepted.analysisID)
                await MainActor.run {
                    AnalysisToActionAnalytics.log(
                        "analysis_completed",
                        recommendation: nil,
                        extra: [
                            "analysis_id": scan.scanID,
                            "metric_count": scan.metrics.count,
                            "completion_path": "new_submission"
                        ]
                    )
                }
                SkinAnalysisDiagnostics.info("flow_completed", "analysis_id=\(accepted.analysisID) metrics=\(scan.metrics.count)")
                return scan
            } catch {
                if Self.shouldClearPending(after: error) {
                    await pendingStore.clear(analysisID: accepted.analysisID)
                    SkinAnalysisDiagnostics.info("pending_cleared", "analysis_id=\(accepted.analysisID) reason=new_submission_required")
                }
                throw error
            }
        } catch {
            SkinAnalysisDiagnostics.error("flow_failed", error: error, details: "stage=\(stage)")
            throw error
        }
    }

    func resume(
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)? = nil
    ) async throws -> SavedSkinScan? {
        var stage = "authentication"
        var pendingAnalysis: PendingSkinAnalysis?
        SkinAnalysisDiagnostics.info("resume_started")
        do {
            let auth = try await authenticationContext()
            guard let pending = await pendingStore.load(for: auth.userUID) else {
                SkinAnalysisDiagnostics.info("resume_no_pending_analysis")
                return nil
            }
            pendingAnalysis = pending
            SkinAnalysisDiagnostics.info("resume_pending_found", "analysis_id=\(pending.analysisID)")
            await onProgress?(.processing)

            stage = "api_status"
            let initial = try await apiClient.status(analysisID: pending.analysisID, idToken: auth.idToken)
            let completed: SkinAnalysisStatusResponse
            switch initial.status {
            case .completed:
                completed = initial
            case .failed:
                throw SkinAnalysisAPIError.analysisFailed(
                    code: initial.error?.code,
                    message: initial.error?.message ?? "Skin analysis could not be completed."
                )
            case .processing:
                stage = "api_poll"
                completed = try await apiClient.waitForCompletion(
                    analysisID: pending.analysisID,
                    idToken: auth.idToken
                )
            }

            stage = "response_mapping"
            let localURL = pending.localImagePath.map(URL.init(fileURLWithPath:))
            let scan = try completed.savedScan(
                userUID: auth.userUID,
                originalImageURL: pending.remoteImageURL ?? localURL
            )
            await persistCompletedScanIfPossible(scan)
            await pendingStore.clear(analysisID: pending.analysisID)
            await MainActor.run {
                AnalysisToActionAnalytics.log(
                    "analysis_completed",
                    recommendation: nil,
                    extra: [
                        "analysis_id": scan.scanID,
                        "metric_count": scan.metrics.count,
                        "completion_path": "resumed_submission"
                    ]
                )
            }
            SkinAnalysisDiagnostics.info("resume_completed", "analysis_id=\(pending.analysisID) metrics=\(scan.metrics.count)")
            return scan
        } catch {
            if let pendingAnalysis, Self.shouldClearPending(after: error) {
                await pendingStore.clear(analysisID: pendingAnalysis.analysisID)
                SkinAnalysisDiagnostics.info(
                    "pending_cleared",
                    "analysis_id=\(pendingAnalysis.analysisID) reason=new_submission_required"
                )
            }
            SkinAnalysisDiagnostics.error("resume_failed", error: error, details: "stage=\(stage)")
            throw error
        }
    }
}

private extension SkinAnalysisFlowService {
    struct AuthenticationContext: Sendable {
        let userUID: String
        let idToken: String
    }

    struct UploadedImage: Sendable {
        let storagePath: String
        let downloadURL: URL
    }

    static func validate(_ data: Data) throws {
        guard !data.isEmpty else { throw SkinAnalysisAPIError.unsupportedImage }
        guard data.count <= maximumImageByteCount else { throw SkinAnalysisAPIError.imageTooLarge }
        guard data.starts(with: [0xFF, 0xD8]) else { throw SkinAnalysisAPIError.unsupportedImage }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (128...4_096).contains(width),
              (128...4_096).contains(height),
              width * height <= 12_000_000
        else { throw SkinAnalysisAPIError.invalidImageDimensions }
        SkinAnalysisDiagnostics.info("image_validated", "bytes=\(data.count) width=\(width) height=\(height)")
    }

    static func shouldClearPending(after error: Error) -> Bool {
        (error as? SkinAnalysisAPIError)?.requiresNewSubmission == true
    }

    static func validateFace(in data: Data) async throws {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else {
            throw SkinAnalysisAPIError.unsupportedImage
        }
        do {
            let result = try await FaceVerificationService.validateExactlyOneFace(in: image)
            SkinAnalysisDiagnostics.info("face_validation_finished", "is_valid=\(result.isValid)")
            guard result.isValid else {
                throw SkinAnalysisAPIError.faceValidation(
                    message: result.errorMessage ?? FaceVerificationUserMessage.unreadableImage
                )
            }
        } catch let error as SkinAnalysisAPIError {
            throw error
        } catch let error as LocalizedError {
            SkinAnalysisDiagnostics.error("face_validation_failed", error: error)
            throw SkinAnalysisAPIError.faceValidation(
                message: error.errorDescription ?? FaceVerificationUserMessage.unreadableImage
            )
        } catch {
            SkinAnalysisDiagnostics.error("face_validation_failed", error: error)
            throw SkinAnalysisAPIError.faceValidation(message: FaceVerificationUserMessage.unreadableImage)
        }
        #else
        throw SkinAnalysisAPIError.unsupportedImage
        #endif
    }

    func enforceWeeklyLimit() async throws {
        do {
            let scans = try await repository.fetchScanHistory(limit: 20)
            let allowance = weeklyLimitPolicy.allowance(for: scans)
            SkinAnalysisDiagnostics.info(
                "weekly_limit_checked",
                "history_count=\(scans.count) used=\(allowance.used) maximum=\(allowance.maximum) "
                    + "remaining=\(allowance.remaining) can_start=\(allowance.canStartAnalysis)"
            )
            guard allowance.canStartAnalysis else {
                throw SkinAnalysisAPIError.weeklyLimitReached(resetsAt: allowance.resetsAt)
            }
        } catch let error as SkinAnalysisAPIError {
            throw error
        } catch let error as SkinScanRepositoryError where error == .notAuthenticated {
            SkinAnalysisDiagnostics.error("weekly_limit_failed", error: error)
            throw SkinAnalysisAPIError.notAuthenticated
        } catch {
            SkinAnalysisDiagnostics.error("weekly_limit_failed", error: error)
            throw SkinAnalysisAPIError.serviceUnavailable
        }
    }

    private func persistCompletedScanIfPossible(_ scan: SavedSkinScan) async {
        do {
            try await repository.saveScan(scan)
            SkinAnalysisDiagnostics.info("scan_saved", "scan_id=\(scan.scanID) source=flow_service")
        } catch {
            // The completed report still opens so its result view can expose the retry control.
            SkinAnalysisDiagnostics.error(
                "scan_save_deferred",
                error: error,
                details: "scan_id=\(scan.scanID) source=flow_service"
            )
        }
    }

    func authenticationContext() async throws -> AuthenticationContext {
        #if canImport(FirebaseAuth)
        guard let user = Auth.auth().currentUser else {
            SkinAnalysisDiagnostics.warning("authentication_missing_user")
            throw SkinAnalysisAPIError.notAuthenticated
        }
        SkinAnalysisDiagnostics.info("authentication_user_found", "uid_suffix=\(user.uid.suffix(6))")
        let token = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            user.getIDTokenForcingRefresh(false) { token, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let token, !token.isEmpty {
                    continuation.resume(returning: token)
                } else {
                    continuation.resume(throwing: SkinAnalysisAPIError.notAuthenticated)
                }
            }
        }
        SkinAnalysisDiagnostics.info("authentication_token_ready", "token_length=\(token.count)")
        return AuthenticationContext(userUID: user.uid, idToken: token)
        #else
        throw SkinAnalysisAPIError.notAuthenticated
        #endif
    }

    func upload(_ data: Data, userUID: String) async throws -> UploadedImage {
        #if canImport(FirebaseStorage)
        let filename = "skin_\(UUID().uuidString.lowercased()).jpg"
        let reference = Storage.storage().reference().child("users/\(userUID)/uploads/\(filename)")
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.cacheControl = "private, max-age=0, no-store"
        metadata.customMetadata = ["uid": userUID, "kind": "skin-analysis"]
        let taskBox = SkinAnalysisStorageTaskBox()
        SkinAnalysisDiagnostics.info(
            "upload_started",
            "file=\(filename) bytes=\(data.count) content_type=image/jpeg"
        )

        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    let task = reference.putData(data, metadata: metadata) { _, error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume() }
                    }
                    taskBox.set(task)
                }
            } onCancel: {
                taskBox.cancel()
            }
            SkinAnalysisDiagnostics.info("upload_completed", "file=\(filename)")
            let downloadURL = try await downloadURL(for: reference)
            SkinAnalysisDiagnostics.info("upload_url_ready", "file=\(filename)")
            return UploadedImage(storagePath: reference.fullPath, downloadURL: downloadURL)
        } catch is CancellationError {
            SkinAnalysisDiagnostics.info("upload_cancelled", "file=\(filename)")
            throw CancellationError()
        } catch {
            SkinAnalysisDiagnostics.error("upload_failed", error: error, details: "file=\(filename)")
            throw SkinAnalysisAPIError.serviceUnavailable
        }
        #else
        throw SkinAnalysisAPIError.serviceUnavailable
        #endif
    }

    #if canImport(FirebaseStorage)
    func downloadURL(for reference: StorageReference) async throws -> URL {
        do {
            return try await withCheckedThrowingContinuation { continuation in
                reference.downloadURL { url, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let url {
                        continuation.resume(returning: url)
                    } else {
                        continuation.resume(throwing: SkinAnalysisAPIError.serviceUnavailable)
                    }
                }
            }
        } catch {
            SkinAnalysisDiagnostics.error("upload_url_failed", error: error, details: "path=\(reference.fullPath)")
            throw SkinAnalysisAPIError.serviceUnavailable
        }
    }
    #endif

    static func storeLocalCopy(_ data: Data) throws -> URL? {
        let manager = FileManager.default
        guard let support = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = support.appendingPathComponent("SkinAnalysis", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("skin_\(UUID().uuidString.lowercased()).jpg")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

#if canImport(FirebaseStorage)
private final class SkinAnalysisStorageTaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: StorageUploadTask?

    func set(_ task: StorageUploadTask) {
        lock.lock()
        self.task = task
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        let task = task
        lock.unlock()
        task?.cancel()
    }
}
#endif
