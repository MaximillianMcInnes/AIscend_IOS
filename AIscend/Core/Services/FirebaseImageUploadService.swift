//
//  FirebaseImageUploadService.swift
//  AIscend
//

import Foundation

#if canImport(UIKit)
import UIKit
#endif

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

struct FirebaseImageUploadContext: Sendable {
    let idToken: String
    let userID: String
    let email: String?
}

protocol FirebaseImageUploadServiceProtocol: Sendable {
    func authContext(fallbackEmail: String?) async throws -> FirebaseImageUploadContext
    func uploadJPEGImage(_ data: Data, userID: String, folder: String, kind: String) async throws -> String
    func uploadPreauthJPEGImage(_ data: Data, deviceID: String, folder: String, kind: String) async throws -> String
}

actor FirebaseImageUploadService: FirebaseImageUploadServiceProtocol {
    private static let maximumPreparedUploadByteCount = 5_000_000

    func authContext(fallbackEmail: String? = nil) async throws -> FirebaseImageUploadContext {
        #if canImport(FirebaseAuth)
        guard let user = Auth.auth().currentUser else {
            throw FirebaseImageUploadError.notAuthenticated
        }

        let idToken = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            user.getIDTokenForcingRefresh(true) { token, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let token, !token.isEmpty {
                    continuation.resume(returning: token)
                } else {
                    continuation.resume(throwing: FirebaseImageUploadError.notAuthenticated)
                }
            }
        }

        let email = user.email?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? fallbackEmail?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty

        return FirebaseImageUploadContext(idToken: idToken, userID: user.uid, email: email)
        #else
        throw FirebaseImageUploadError.notAuthenticated
        #endif
    }

    func uploadJPEGImage(_ data: Data, userID: String, folder: String, kind: String) async throws -> String {
        #if canImport(FirebaseStorage)
        try validatePreparedImage(data, label: kind)

        let safeUserID = try Self.storageSafePathComponent(userID)
        let safeFolder = try Self.storageSafePathComponent(folder)
        let safeKind = try Self.storageSafePathComponent(kind)
        let storagePath = "users/\(safeUserID)/\(safeFolder)/\(safeKind)_\(UUID().uuidString).jpg"
        let reference = Storage.storage()
            .reference()
            .child(storagePath)

        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.cacheControl = "private, max-age=3600"
        metadata.customMetadata = [
            "uid": safeUserID,
            "kind": safeKind,
            "originalName": "\(safeKind).jpg"
        ]

        do {
            Self.logUpload(
                "stage=put_started path=\(storagePath) bytes=\(data.count) content_type=image/jpeg"
            )
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                reference.putData(data, metadata: metadata) { _, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            }
            Self.logUpload("stage=put_completed path=\(storagePath) bytes=\(data.count)")

            let url = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                reference.downloadURL { url, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let url {
                        continuation.resume(returning: url)
                    } else {
                        continuation.resume(throwing: FirebaseImageUploadError.upload("AIscend could not create a download URL for your photo. Please try again."))
                    }
                }
            }

            Self.logUpload(
                "stage=download_url_completed path=\(storagePath) url=\(Self.redactedDownloadURL(url))"
            )
            return url.absoluteString
        } catch let error as FirebaseImageUploadError {
            Self.logUploadError(error, stage: "upload_failed", path: storagePath, bytes: data.count)
            throw error
        } catch {
            Self.logUploadError(error, stage: "upload_failed", path: storagePath, bytes: data.count)
            if Self.isConnectivityError(error) {
                throw FirebaseImageUploadError.offline
            }
            throw FirebaseImageUploadError.upload("AIscend could not upload your photo. Check your connection and try again.")
        }
        #else
        throw FirebaseImageUploadError.upload("Image upload is not configured in this build. Add Firebase Storage before running Best Version scans.")
        #endif
    }

    func uploadPreauthJPEGImage(_ data: Data, deviceID: String, folder: String, kind: String) async throws -> String {
        #if canImport(FirebaseStorage)
        try validatePreparedImage(data, label: kind)

        let safeDeviceID = try Self.storageSafePathComponent(deviceID)
        let safeFolder = try Self.storageSafePathComponent(folder)
        let safeKind = try Self.storageSafePathComponent(kind)
        let storagePath = "preauth/\(safeDeviceID)/\(safeFolder)/\(safeKind).jpg"

        if let cachedURL = PreauthImageUploadStore.cachedPreview(deviceID: safeDeviceID)?.imageURL.trimmedNonEmpty {
            return cachedURL
        }

        #if canImport(FirebaseFirestore)
        let remotePreviewImageURL = try await PreauthImageUploadStore.remotePreviewImageURL(deviceID: safeDeviceID)
        if let remoteURL = remotePreviewImageURL?.trimmedNonEmpty {
            return remoteURL
        }
        #endif

        let reference = Storage.storage()
            .reference()
            .child(storagePath)

        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.cacheControl = "private, max-age=3600"
        metadata.customMetadata = [
            "device_id": safeDeviceID,
            "kind": safeKind,
            "authType": "preauth",
            "originalName": "\(safeKind).jpg"
        ]

        do {
            do {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    reference.putData(data, metadata: metadata) { _, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume()
                        }
                    }
                }
            } catch {
                #if canImport(FirebaseFirestore)
                let existingURL = try await downloadURL(for: reference)
                try await PreauthImageUploadStore.createUploadRecord(
                    deviceID: safeDeviceID,
                    imageURL: existingURL.absoluteString,
                    storagePath: storagePath,
                    folder: safeFolder,
                    kind: safeKind
                )
                PreauthImageUploadStore.cacheUploadedPreview(
                    deviceID: safeDeviceID,
                    imageURL: existingURL.absoluteString,
                    storagePath: storagePath
                )
                return existingURL.absoluteString
                #else
                throw error
                #endif
            }

            let url = try await downloadURL(for: reference)

            #if canImport(FirebaseFirestore)
            try await PreauthImageUploadStore.createUploadRecord(
                deviceID: safeDeviceID,
                imageURL: url.absoluteString,
                storagePath: storagePath,
                folder: safeFolder,
                kind: safeKind
            )
            #endif

            PreauthImageUploadStore.cacheUploadedPreview(
                deviceID: safeDeviceID,
                imageURL: url.absoluteString,
                storagePath: storagePath
            )

            return url.absoluteString
        } catch let error as FirebaseImageUploadError {
            throw error
        } catch {
            if Self.isConnectivityError(error) {
                throw FirebaseImageUploadError.offline
            }
            throw FirebaseImageUploadError.upload("Connection issue. Please check your internet and try again.")
        }
        #else
        throw FirebaseImageUploadError.upload("Image upload is not configured in this build.")
        #endif
    }
}

struct PreauthBestVersionPreview: Codable, Equatable, Sendable {
    var deviceID: String
    var imageURL: String
    var storagePath: String
    var originalImageURL: String?
    var generatedImageURL: String?
    var scanID: String?
    var sessionID: String?
    var uploadedAt: Date
    var generatedAt: Date?

    var userDocumentPayload: [String: Any] {
        var payload: [String: Any] = [
            "deviceID": deviceID,
            "imageURL": imageURL,
            "storagePath": storagePath,
            "source": "entry_onboarding_best_version",
            "authType": "preauth"
        ]

        if let originalImageURL = originalImageURL?.trimmedNonEmpty {
            payload["originalImageURL"] = originalImageURL
        }

        if let generatedImageURL = generatedImageURL?.trimmedNonEmpty {
            payload["generatedImageURL"] = generatedImageURL
        }

        if let scanID = scanID?.trimmedNonEmpty {
            payload["scanID"] = scanID
        }

        if let sessionID = sessionID?.trimmedNonEmpty {
            payload["sessionID"] = sessionID
        }

        #if canImport(FirebaseFirestore)
        payload["uploadedAt"] = Timestamp(date: uploadedAt)
        if let generatedAt {
            payload["generatedAt"] = Timestamp(date: generatedAt)
        }
        #else
        payload["uploadedAt"] = ISO8601DateFormatter().string(from: uploadedAt)
        if let generatedAt {
            payload["generatedAt"] = ISO8601DateFormatter().string(from: generatedAt)
        }
        #endif

        return payload
    }
}

enum PreauthImageUploadStore {
    private static let cachedPreviewKey = "aiscend.bestVersion.preauthPreview.v1"
    private static let fallbackDeviceIDKey = "aiscend.bestVersion.deviceID.v1"
    private static let activeUploadAttemptIDKey = "aiscend.bestVersion.activeUploadAttemptID.v1"

    static func currentDeviceID(defaults: UserDefaults = .standard) -> String {
        #if canImport(UIKit)
        if let vendorID = UIDevice.current.identifierForVendor?.uuidString.trimmedNonEmpty {
            return vendorID
        }
        #endif

        if let existing = defaults.string(forKey: fallbackDeviceIDKey)?.trimmedNonEmpty {
            return existing
        }

        let created = UUID().uuidString
        defaults.set(created, forKey: fallbackDeviceIDKey)
        return created
    }

    static func activeUploadAttemptID(defaults: UserDefaults = .standard) -> String {
        if let existing = defaults.string(forKey: activeUploadAttemptIDKey)?.trimmedNonEmpty {
            return existing
        }

        return beginNewUploadAttempt(defaults: defaults)
    }

    @discardableResult
    static func beginNewUploadAttempt(defaults: UserDefaults = .standard) -> String {
        let attemptID = "\(currentDeviceID(defaults: defaults))-\(UUID().uuidString)"
        defaults.set(attemptID, forKey: activeUploadAttemptIDKey)
        defaults.removeObject(forKey: cachedPreviewKey)
        return attemptID
    }

    static func cachedPreview(deviceID: String? = nil, defaults: UserDefaults = .standard) -> PreauthBestVersionPreview? {
        guard let data = defaults.data(forKey: cachedPreviewKey),
              let preview = try? JSONDecoder().decode(PreauthBestVersionPreview.self, from: data)
        else {
            return nil
        }

        guard let deviceID = deviceID?.trimmedNonEmpty else {
            return preview
        }

        return preview.deviceID == deviceID ? preview : nil
    }

    static func cacheUploadedPreview(
        deviceID: String,
        imageURL: String,
        storagePath: String,
        defaults: UserDefaults = .standard
    ) {
        let preview = PreauthBestVersionPreview(
            deviceID: deviceID,
            imageURL: imageURL,
            storagePath: storagePath,
            uploadedAt: .now
        )
        cache(preview, defaults: defaults)
    }

    static func cacheGeneratedPreview(
        response: BestVersionScanResponse,
        deviceID: String,
        imageURL: String,
        defaults: UserDefaults = .standard
    ) {
        let existing = cachedPreview(deviceID: deviceID, defaults: defaults)
        var preview = existing ?? PreauthBestVersionPreview(
            deviceID: deviceID,
            imageURL: imageURL,
            storagePath: "preauth/\(deviceID)/best-version/face.jpg",
            uploadedAt: .now
        )
        preview.imageURL = imageURL
        preview.originalImageURL = response.originalImageURL
        preview.generatedImageURL = response.generatedImageURL
        preview.scanID = response.scanID
        preview.sessionID = response.sessionID
        preview.generatedAt = .now
        cache(preview, defaults: defaults)
    }

    private static func cache(_ preview: PreauthBestVersionPreview, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(preview) else {
            return
        }

        defaults.set(data, forKey: cachedPreviewKey)
    }

    #if canImport(FirebaseFirestore)
    static func remotePreviewImageURL(deviceID: String) async throws -> String? {
        guard let data = try await remotePreviewData(deviceID: deviceID) else {
            return nil
        }

        return data["imageURL"] as? String
    }

    static func remotePreview(deviceID: String) async throws -> PreauthBestVersionPreview? {
        guard let data = try await remotePreviewData(deviceID: deviceID),
              let imageURL = data["imageURL"] as? String,
              let storagePath = data["storagePath"] as? String
        else {
            return nil
        }

        let uploadedAt = (data["uploadedAt"] as? Timestamp)?.dateValue() ?? .now
        let generatedAt = (data["generatedAt"] as? Timestamp)?.dateValue()

        return PreauthBestVersionPreview(
            deviceID: data["deviceID"] as? String ?? deviceID,
            imageURL: imageURL,
            storagePath: storagePath,
            originalImageURL: data["originalImageURL"] as? String,
            generatedImageURL: data["generatedImageURL"] as? String,
            scanID: data["scanID"] as? String,
            sessionID: data["sessionID"] as? String,
            uploadedAt: uploadedAt,
            generatedAt: generatedAt
        )
    }

    static func createUploadRecord(
        deviceID: String,
        imageURL: String,
        storagePath: String,
        folder: String,
        kind: String
    ) async throws {
        let data: [String: Any] = [
            "deviceID": deviceID,
            "imageURL": imageURL,
            "storagePath": storagePath,
            "folder": folder,
            "kind": kind,
            "authType": "preauth",
            "source": "entry_onboarding_best_version",
            "status": "uploaded",
            "uploadedAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]

        try await setData(data, on: reference(deviceID: deviceID), merge: false)
    }

    static func markGenerated(
        response: BestVersionScanResponse,
        deviceID: String,
        imageURL: String
    ) async throws {
        cacheGeneratedPreview(response: response, deviceID: deviceID, imageURL: imageURL)

        let data: [String: Any] = [
            "status": "generated",
            "originalImageURL": response.originalImageURL,
            "generatedImageURL": response.generatedImageURL,
            "scanID": response.scanID,
            "sessionID": response.sessionID,
            "generatedAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]

        try await updateData(data, on: reference(deviceID: deviceID))
    }

    static func markMigrated(deviceID: String, userID: String) async throws {
        try await updateData(
            [
                "status": "migrated",
                "claimedByUid": userID,
                "migratedAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ],
            on: reference(deviceID: deviceID)
        )
    }

    private static func remotePreviewData(deviceID: String) async throws -> [String: Any]? {
        let snapshot = try await getDocument(reference(deviceID: deviceID))
        return snapshot.exists ? snapshot.data() : nil
    }

    private static func reference(deviceID: String) -> DocumentReference {
        Firestore.firestore().collection("PreauthImageUploads").document(deviceID)
    }

    private static func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendPreauthImageUploads", code: -1))
                }
            }
        }
    }

    private static func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private static func updateData(_ data: [String: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.updateData(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    #endif
}

enum AuthenticatedBestVersionPreviewStore {
    static func save(
        response: BestVersionScanResponse,
        sourceImageURL: String,
        context: FirebaseImageUploadContext
    ) async throws {
        UserDefaults.standard.set(response.generatedImageURL, forKey: "aiscend.bestVersion.previewURL.\(context.userID)")
        #if canImport(FirebaseFirestore)
        var preview: [String: Any] = [
            "imageURL": sourceImageURL,
            "originalImageURL": response.originalImageURL,
            "generatedImageURL": response.generatedImageURL,
            "scanID": response.scanID,
            "sessionID": response.sessionID,
            "source": "post_sign_in_best_version",
            "authType": "authenticated",
            "generatedAt": FieldValue.serverTimestamp()
        ]

        if let email = context.email?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty {
            preview["email"] = email
        }

        let data: [String: Any] = [
            "bestVersionPreview": preview,
            "bestVersionPreviewUpdatedAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        let reference = Firestore.firestore().collection("Users").document(context.userID)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        #endif
    }
}

private extension FirebaseImageUploadService {
    static func logUpload(_ message: String) {
        #if DEBUG
        print("[FirebaseImageUpload][INFO] \(message)")
        #endif
    }

    static func logUploadError(_ error: Error, stage: String, path: String, bytes: Int) {
        #if DEBUG
        let details = diagnosticDetails(for: error)
        print("[FirebaseImageUpload][ERROR] stage=\(stage) path=\(path) bytes=\(bytes) \(details)")
        #endif
    }

    static func diagnosticDetails(for error: Error) -> String {
        var components: [String] = []
        var currentError: NSError? = error as NSError
        var depth = 0

        while let current = currentError, depth < 4 {
            components.append(
                "error_\(depth)_domain=\(current.domain) error_\(depth)_code=\(current.code) error_\(depth)_message=\(singleLine(current.localizedDescription))"
            )

            if let responseDomain = current.userInfo["ResponseErrorDomain"] {
                components.append("response_domain=\(responseDomain)")
            }
            if let responseCode = current.userInfo["ResponseErrorCode"] {
                components.append("response_code=\(responseCode)")
            }
            if let responseBody = current.userInfo["ResponseBody"] as? String,
               !responseBody.isEmpty {
                components.append("response_body=\(singleLine(String(responseBody.prefix(4_000))))")
            }
            if let bucket = current.userInfo["bucket"] {
                components.append("bucket=\(bucket)")
            }
            if let object = current.userInfo["object"] {
                components.append("object=\(object)")
            }

            currentError = current.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }

        return components.joined(separator: " ")
    }

    static func redactedDownloadURL(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "<available>"
        }

        components.query = nil
        components.fragment = nil
        return components.string ?? "<available>"
    }

    static func singleLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }

    #if canImport(FirebaseStorage)
    func downloadURL(for reference: StorageReference) async throws -> URL {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            reference.downloadURL { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: FirebaseImageUploadError.upload("We couldn't read that image. Please upload it again."))
                }
            }
        }
    }
    #endif

    func validatePreparedImage(_ data: Data, label: String) throws {
        guard !data.isEmpty else {
            throw FirebaseImageUploadError.upload("The \(label) photo was empty after processing. Re-select the photo and try again.")
        }

        guard data.count <= Self.maximumPreparedUploadByteCount else {
            throw FirebaseImageUploadError.upload("The \(label) photo is still too large after processing. Choose a smaller image or retake it in the app.")
        }

        guard data.starts(with: [0xFF, 0xD8]) else {
            throw FirebaseImageUploadError.upload("The \(label) photo could not be converted to JPEG. Re-select the photo and try again.")
        }
    }

    static func storageSafePathComponent(_ rawValue: String) throws -> String {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let safe = value
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")

        guard let component = safe.nilIfEmpty else {
            throw FirebaseImageUploadError.notAuthenticated
        }

        return component
    }

    static func isConnectivityError(_ error: Error) -> Bool {
        let nsError = error as NSError
        let offlineCodes: Set<Int> = [
            URLError.notConnectedToInternet.rawValue,
            URLError.networkConnectionLost.rawValue,
            URLError.cannotFindHost.rawValue,
            URLError.cannotConnectToHost.rawValue,
            URLError.dnsLookupFailed.rawValue,
            URLError.timedOut.rawValue
        ]

        if nsError.domain == NSURLErrorDomain,
           offlineCodes.contains(nsError.code) {
            return true
        }

        if let underlyingError = nsError.userInfo[NSUnderlyingErrorKey] as? Error,
           isConnectivityError(underlyingError) {
            return true
        }

        let message = nsError.localizedDescription.lowercased()
        return message.contains("offline")
            || message.contains("not connected to the internet")
            || message.contains("no network route")
            || message.contains("network connection was lost")
    }
}

enum FirebaseImageUploadError: LocalizedError, Equatable {
    case notAuthenticated
    case offline
    case upload(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            "Sign in again before generating your Best Version preview."
        case .offline:
            "No internet connection. Reconnect, then try again."
        case .upload(let message):
            message
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }

    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
