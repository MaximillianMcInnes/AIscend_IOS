//
//  ScanAnalysisService.swift
//  AIscend
//

import CryptoKit
import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

protocol ScanAnalysisServiceProtocol: Sendable {
    func analyze(
        frontImageData: Data,
        sideImageData: Data,
        email: String?,
        userID: String?,
        isPremium: Bool,
        hasFaceDataConsent: Bool,
        onPhaseChange: (@Sendable (ScanAnalysisRequestPhase) async -> Void)?
    ) async throws -> PersistedScanRecord

    /// Starts the scan server ahead of the request; safe to call more than once.
    func warmUp() async
}

extension ScanAnalysisServiceProtocol {
    func warmUp() async {}
}

enum ScanAnalysisRequestPhase: String, Sendable, Equatable {
    case idle
    case preparing
    case uploading
    case analysing
    case complete
    case error
}

actor ScanAnalysisService: ScanAnalysisServiceProtocol {
    private let apiClient: FaceScanAPIClient

    init(
        configuration: AIscendChatConfiguration = .live,
        session: URLSession? = nil
    ) {
        self.apiClient = FaceScanAPIClient(configuration: configuration, session: session)
    }

    func warmUp() async {
        await apiClient.warmUp()
    }

    func analyze(
        frontImageData: Data,
        sideImageData: Data,
        email: String?,
        userID: String?,
        isPremium: Bool,
        hasFaceDataConsent: Bool,
        onPhaseChange: (@Sendable (ScanAnalysisRequestPhase) async -> Void)? = nil
    ) async throws -> PersistedScanRecord {
        guard hasFaceDataConsent else {
            throw ScanAnalysisError.faceDataConsentRequired
        }

        let authContext = try await firebaseAuthContext(fallbackEmail: email)
        let fingerprint = Self.fingerprint(front: frontImageData, side: sideImageData)

        // Retrying with the same photos: pick up the job the server is already running
        // rather than uploading again and tripping the server's per-user cooldown.
        await onPhaseChange?(.analysing)
        if let resumed = try await apiClient.resumePendingScan(
            imageFingerprint: fingerprint,
            email: authContext.email,
            idToken: authContext.idToken
        ) {
            return resumed
        }

        await onPhaseChange?(.uploading)
        let uploadedImages = try await uploadScanImages(
            frontImageData: frontImageData,
            sideImageData: sideImageData,
            userID: userID ?? authContext.userID
        )
        try Task.checkCancellation()

        await onPhaseChange?(.analysing)
        return try await apiClient.analyze(
            frontImagePath: uploadedImages.frontPath,
            sideImagePath: uploadedImages.sidePath,
            frontImageURL: uploadedImages.frontURL,
            sideImageURL: uploadedImages.sideURL,
            email: authContext.email,
            idToken: authContext.idToken,
            imageFingerprint: fingerprint
        )
    }
}

private extension ScanAnalysisService {
    static let maximumPreparedUploadByteCount = 5_000_000

    struct FirebaseAuthContext {
        let idToken: String
        let email: String
        let userID: String?
    }

    struct UploadedScanImages {
        let frontPath: String
        let sidePath: String
        let frontURL: String
        let sideURL: String
    }

    struct UploadedScanImage {
        let path: String
        let url: String
    }

    static func fingerprint(front: Data, side: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: front)
        hasher.update(data: side)
        return hasher.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    func uploadScanImages(frontImageData: Data, sideImageData: Data, userID: String?) async throws -> UploadedScanImages {
        #if canImport(FirebaseStorage)
        let frontEncoding = try validatePreparedImage(frontImageData, slot: .front)
        let sideEncoding = try validatePreparedImage(sideImageData, slot: .side)

        guard let safeUserID = userID?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else {
            throw ScanAnalysisError.notAuthenticated
        }

        let root = Storage.storage().reference().child("users/\(safeUserID)/uploads")
        async let frontImage = uploadImageRetryingOnce(
            frontImageData,
            to: root.child("front_\(UUID().uuidString).\(frontEncoding.fileExtension)"),
            userID: safeUserID,
            slot: .front,
            encoding: frontEncoding
        )
        async let sideImage = uploadImageRetryingOnce(
            sideImageData,
            to: root.child("side_\(UUID().uuidString).\(sideEncoding.fileExtension)"),
            userID: safeUserID,
            slot: .side,
            encoding: sideEncoding
        )

        let uploadedFrontImage = try await frontImage
        let uploadedSideImage = try await sideImage

        return UploadedScanImages(
            frontPath: uploadedFrontImage.path,
            sidePath: uploadedSideImage.path,
            frontURL: uploadedFrontImage.url,
            sideURL: uploadedSideImage.url
        )
        #else
        throw ScanAnalysisError.upload("Scan photo upload is not configured in this build. Add Firebase Storage before running backend face scans.")
        #endif
    }

    #if canImport(FirebaseStorage)
    /// A dropped connection mid-upload is the most common upload failure and almost always
    /// succeeds a moment later, so try once more before surfacing an error.
    func uploadImageRetryingOnce(
        _ data: Data,
        to reference: StorageReference,
        userID: String,
        slot: ScanPhotoSlot,
        encoding: ScanPhotoUploadEncoding
    ) async throws -> UploadedScanImage {
        do {
            return try await uploadImage(data, to: reference, userID: userID, slot: slot, encoding: encoding)
        } catch let error as ScanAnalysisError {
            // Auth blocks and corrupted photos won't fix themselves; everything else might.
            guard case .photoUploadFailed(_, let message, let supportCode) = error,
                  !message.contains("blocked"), !message.contains("unreadable")
            else { throw error }
            FaceScanTrace.log("upload", "stage=upload retry slot=\(slot.rawValue) code=\(supportCode)")
            try await Task.sleep(nanoseconds: 1_500_000_000)
            return try await uploadImage(data, to: reference, userID: userID, slot: slot, encoding: encoding)
        }
    }

    func uploadImage(
        _ data: Data,
        to reference: StorageReference,
        userID: String,
        slot: ScanPhotoSlot,
        encoding: ScanPhotoUploadEncoding
    ) async throws -> UploadedScanImage {
        #if DEBUG
        print("AIscend scan upload started:", slot.rawValue, data.count, "bytes")
        #endif

        let metadata = StorageMetadata()
        metadata.contentType = encoding.contentType
        metadata.cacheControl = "private, max-age=0, no-store"
        metadata.customMetadata = [
            "uid": userID,
            "kind": slot.rawValue,
            "originalName": "\(slot.rawValue).\(encoding.fileExtension)"
        ]

        do {
            try Task.checkCancellation()
            let uploadTaskBox = ScanStorageUploadTaskBox()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    let uploadTask = reference.putData(data, metadata: metadata) { _, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume()
                        }
                    }
                    uploadTaskBox.set(uploadTask)
                }
            } onCancel: {
                uploadTaskBox.cancel()
            }

            let downloadURL = try await downloadURL(for: reference)

            #if DEBUG
            print("AIscend scan upload completed:", slot.rawValue, reference.fullPath, downloadURL.host ?? "no-url-host")
            #endif
            return UploadedScanImage(path: reference.fullPath, url: downloadURL.absoluteString)
        } catch {
            #if DEBUG
            print("AIscend scan upload failed:", slot.rawValue, error.localizedDescription)
            #endif
            if Task.isCancelled {
                throw CancellationError()
            }
            throw Self.photoUploadError(for: slot, underlyingError: error)
        }
    }

    func downloadURL(for reference: StorageReference) async throws -> URL {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            reference.downloadURL { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: ScanAnalysisError.uploadURLNotResolved("scan"))
                }
            }
        }
    }

    #endif

    func validatePreparedImage(_ data: Data, slot: ScanPhotoSlot) throws -> ScanPhotoUploadEncoding {
        guard !data.isEmpty else {
            throw ScanAnalysisError.photoRejected([
                ScanPhotoIssue(slot: slot, message: "Your \(slot.photoName) was empty after processing. Re-select or retake it.")
            ])
        }

        guard data.count <= Self.maximumPreparedUploadByteCount else {
            throw ScanAnalysisError.photoRejected([
                ScanPhotoIssue(slot: slot, message: "Your \(slot.photoName) is still too large after local conversion. Choose another image or retake it in AIscend.")
            ])
        }

        if ScanPhotoUploadEncoding.png.matches(data) {
            return .png
        }
        if ScanPhotoUploadEncoding.jpeg.matches(data) {
            // Existing drafts from app versions before local PNG conversion
            // remain retryable instead of forcing the user to retake them.
            return .jpeg
        }

        throw ScanAnalysisError.photoRejected([
            ScanPhotoIssue(slot: slot, message: "Your \(slot.photoName) could not be read as PNG or JPEG. Re-select or retake that photo.")
        ])
    }

    static func photoUploadError(for slot: ScanPhotoSlot, underlyingError: Error) -> ScanAnalysisError {
        let nsError = underlyingError as NSError
        let responseCode = responseCode(in: nsError)
        let storageCode = storageCode(in: nsError) ?? nsError.code
        let numericCode = responseCode ?? abs(storageCode)
        let supportCode = "SCAN_UPLOAD_\(slot.rawValue.uppercased())_\(numericCode)"
        let name = slot.photoName
        let message: String

        if isConnectivityError(underlyingError) || storageCode == -13030 {
            message = "Your \(name) did not finish uploading because the connection dropped. Reconnect, then try the same photo again."
        } else if [-13020, -13021].contains(storageCode)
                    || responseCode.map({ [401, 403].contains($0) }) == true {
            message = "Your \(name) upload was blocked for this account. Sign in again, then retry the same photo."
        } else if storageCode == -13031 {
            message = "Your \(name) became unreadable during upload. Re-select or retake that photo, then try again."
        } else {
            message = "Your \(name) did not finish uploading. Try the same photo again."
        }

        return .photoUploadFailed(slot: slot, message: message, supportCode: supportCode)
    }

    static func responseCode(in error: NSError) -> Int? {
        if let value = error.userInfo["ResponseErrorCode"] as? Int {
            return value
        }
        if let value = error.userInfo["ResponseErrorCode"] as? String, let code = Int(value) {
            return code
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return responseCode(in: underlying)
        }
        return nil
    }

    static func storageCode(in error: NSError) -> Int? {
        if (-13_099 ... -13_000).contains(error.code) {
            return error.code
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return storageCode(in: underlying)
        }
        return nil
    }

    static func isConnectivityError(_ error: Error) -> Bool {
        let nsError = error as NSError
        let networkCodes: Set<Int> = [
            URLError.notConnectedToInternet.rawValue,
            URLError.networkConnectionLost.rawValue,
            URLError.cannotConnectToHost.rawValue,
            URLError.timedOut.rawValue
        ]
        if nsError.domain == NSURLErrorDomain, networkCodes.contains(nsError.code) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isConnectivityError(underlying)
        }
        return false
    }

    func firebaseAuthContext(fallbackEmail: String?) async throws -> FirebaseAuthContext {
        #if canImport(FirebaseAuth)
        guard let user = Auth.auth().currentUser else {
            throw ScanAnalysisError.notAuthenticated
        }

        let email = user.email?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? fallbackEmail?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty

        guard let email else {
            throw ScanAnalysisError.missingEmail
        }

        let idToken = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            user.getIDTokenForcingRefresh(true) { token, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let token, !token.isEmpty {
                    continuation.resume(returning: token)
                } else {
                    continuation.resume(throwing: ScanAnalysisError.notAuthenticated)
                }
            }
        }

        return FirebaseAuthContext(idToken: idToken, email: email, userID: user.uid)
        #else
        throw ScanAnalysisError.notAuthenticated
        #endif
    }
}

#if canImport(FirebaseStorage)
private final class ScanStorageUploadTaskBox: @unchecked Sendable {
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

enum ScanPhotoSlot: String, Sendable, Equatable, CaseIterable {
    case front
    case side

    var photoName: String {
        switch self {
        case .front: "front photo"
        case .side: "side photo"
        }
    }

    var title: String {
        switch self {
        case .front: "Front photo"
        case .side: "Side photo"
        }
    }
}

/// One specific problem with one specific scan photo, so the UI can say exactly
/// which photo needs replacing and why.
struct ScanPhotoIssue: Equatable, Sendable {
    let slot: ScanPhotoSlot
    let message: String
}

/// The `error.code` values the face-scan backend sends in its
/// `{"success": false, "error": {"code", "message"}}` failure envelope, plus the
/// route's debug-style 500 (`{"error": "face_scan_failed", ...}`), which is
/// treated as `.unexpectedError` so its raw exception text never reaches the user.
enum ScanBackendErrorCode: String, Sendable, Equatable, CaseIterable {
    case badAuth = "BAD_AUTH"
    case missingAuth = "MISSING_AUTH"
    case invalidImage = "INVALID_IMAGE"
    case noFaceDetected = "NO_FACE_DETECTED"
    case multipleFacesDetected = "MULTIPLE_FACES_DETECTED"
    case landmarkExtractionFailed = "LANDMARK_EXTRACTION_FAILED"
    case invalidInput = "INVALID_INPUT"
    case missingInput = "MISSING_INPUT"
    case missingScanID = "MISSING_SCAN_ID"
    case validationError = "VALIDATION_ERROR"
    case storageFailure = "STORAGE_FAILURE"
    case modelFailure = "MODEL_FAILURE"
    case unexpectedError = "UNEXPECTED_ERROR"

    enum Group {
        /// The user has to retake or replace a photo.
        case photo
        /// The user has to sign in again.
        case session
        /// The app sent something the server would not accept; retrying the same photos may work.
        case request
        /// The photos never reached the scanner; retrying re-uploads them.
        case storage
        /// The scanner itself failed; the photos are fine.
        case server
    }

    var group: Group {
        switch self {
        case .invalidImage, .noFaceDetected, .multipleFacesDetected, .landmarkExtractionFailed: .photo
        case .badAuth, .missingAuth: .session
        case .invalidInput, .missingInput, .missingScanID, .validationError: .request
        case .storageFailure: .storage
        case .modelFailure, .unexpectedError: .server
        }
    }

    /// The `ScanPhotoIssueParser` reason used when the message names which photo failed.
    var photoReason: String? {
        switch self {
        case .noFaceDetected: "no_face"
        case .multipleFacesDetected: "multiple_faces"
        case .landmarkExtractionFailed: "landmarks"
        case .invalidImage: "unreadable"
        default: nil
        }
    }

    var title: String {
        switch self {
        case .noFaceDetected: "No face found"
        case .multipleFacesDetected: "More than one face"
        case .landmarkExtractionFailed: "Your features couldn't be mapped"
        case .invalidImage: "A photo couldn't be read"
        case .badAuth, .missingAuth: "Session expired"
        case .invalidInput, .missingInput, .missingScanID, .validationError: "The scan request was incomplete"
        case .storageFailure: "Your photos didn't reach the scanner"
        case .modelFailure: "The scoring model didn't respond"
        case .unexpectedError: "Scan server error"
        }
    }

    var message: String {
        switch self {
        case .noFaceDetected:
            "AIscend couldn't find a face. Front photo: look straight at the camera with your whole face in frame. Side photo: turn fully sideways so your nose, lips and chin show in outline."
        case .multipleFacesDetected:
            "Only you can be in each photo. Retake anything that shows another person, a poster, or a mirror reflection."
        case .landmarkExtractionFailed:
            "Retake both photos sharp and evenly lit, facing a window. Pull hair off your forehead, remove glasses or hats, keep hands away, and use a neutral expression."
        case .invalidImage:
            "One photo is damaged or in a format the scanner can't open. Retake it in AIscend instead of using a screenshot or edited image."
        case .badAuth, .missingAuth:
            "Your sign-in expired. Sign in again, then rerun the scan. Your photos stay saved."
        case .invalidInput, .missingInput, .missingScanID, .validationError:
            "Your photos are saved. Try again; if this keeps happening, update AIscend to the latest version."
        case .storageFailure:
            "Your photos are saved on this phone. Try again on a stable connection and AIscend will upload them again."
        case .modelFailure:
            "Nothing is wrong with your photos. Wait a minute, then try the same photos again."
        case .unexpectedError:
            "Nothing is wrong with your photos. Wait a moment, then try the same photos again."
        }
    }

    /// Whether running the same photos again can succeed.
    var isRetryable: Bool {
        switch group {
        case .photo, .session: false
        case .request, .storage, .server: true
        }
    }

    /// Whether polling should keep going after seeing this code, since a poll
    /// endpoint hiccup is not proof the scan job itself failed.
    var isTransientDuringPolling: Bool {
        self == .unexpectedError
    }
}

/// Reads the backend failure envelope out of a response body.
enum ScanBackendFailure {
    struct Parsed: Equatable {
        let code: ScanBackendErrorCode
        let message: String?
    }

    static func parse(_ data: Data) -> Parsed? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let error = object["error"] as? [String: Any],
           let rawCode = (error["code"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
            let message = (error["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let code = ScanBackendErrorCode(rawValue: rawCode)
                ?? (object["success"] as? Bool == false ? .unexpectedError : nil)
            return code.map { Parsed(code: $0, message: message) }
        }

        // The face-scan route's debug-style 500. Its message is a raw exception and
        // must never be shown, so only the code survives.
        if (object["error"] as? String)?.lowercased() == "face_scan_failed" || object["exception_type"] != nil {
            return Parsed(code: .unexpectedError, message: nil)
        }

        return nil
    }

    /// Turns a parsed failure into the error the scan flow shows. Photo failures that
    /// name the front or side photo become per-photo issues so the right photo is flagged.
    static func error(for parsed: Parsed, statusCode: Int) -> ScanAnalysisError {
        if let reason = parsed.code.photoReason, let message = parsed.message {
            let slots = ScanPhotoIssueParser.slots(mentionedIn: message.lowercased())
            let issues = slots.compactMap { slot in
                ScanPhotoIssueParser.friendlyMessage(for: reason, slot: slot).map { ScanPhotoIssue(slot: slot, message: $0) }
            }
            if !issues.isEmpty {
                return .photoRejected(issues)
            }
        }
        return .server(code: parsed.code, statusCode: statusCode)
    }
}

enum ScanAnalysisError: LocalizedError, Equatable {
    case missingBaseURL
    case invalidEndpointURL(String)
    case notAuthenticated
    case missingEmail
    case faceDataConsentRequired
    case missingImageURL(String)
    case uploadURLNotResolved(String)
    case emptyResponse
    case decodingFailed(String)
    case invalidResponse
    case localFaceValidation(String)
    case photoRejected([ScanPhotoIssue])
    case photoUploadFailed(slot: ScanPhotoSlot, message: String, supportCode: String)
    case upload(String)
    case transport(String)
    case backend(statusCode: Int, message: String)
    case server(code: ScanBackendErrorCode, statusCode: Int)

    var errorDescription: String? {
        switch self {
        case .missingBaseURL:
            "Add `API_BASE_URL` to the app configuration before running a scan."
        case .invalidEndpointURL(let url):
            "The scan endpoint is invalid: \(url)"
        case .notAuthenticated:
            "Sign in before running a private scan."
        case .missingEmail:
            "Your signed-in account is missing an email address, so AIscend cannot start the scan."
        case .faceDataConsentRequired:
            "Review and accept the face data consent before uploading scan photos."
        case .missingImageURL(let label):
            "AIscend could not find the \(label) image upload path before starting the scan."
        case .uploadURLNotResolved(let label):
            "AIscend could not resolve the \(label) upload into a private Storage path."
        case .emptyResponse:
            "AIscend returned an empty scan response."
        case .decodingFailed(let raw):
            #if DEBUG
            raw.isEmpty
            ? "AIscend returned a scan response that could not be decoded."
            : "AIscend returned a scan response that could not be decoded.\n\nRaw response: \(raw)"
            #else
            "AIscend returned a scan response that could not be decoded."
            #endif
        case .invalidResponse:
            "AIscend returned an unreadable scan result. Please try again."
        case .localFaceValidation(let message):
            message
        case .photoRejected(let issues):
            issues.map(\.message).joined(separator: "\n")
        case .photoUploadFailed(_, let message, _):
            message
        case .upload(let message), .transport(let message):
            message
        case .server(let code, _):
            code.message
        case .backend(let statusCode, _):
            switch statusCode {
            case 400:
                "The selected photos could not be analyzed as provided."
            case 401:
                "Your secure scan session expired."
            case 403:
                "AIscend could not authorize this scan for the current account."
            default:
                "The analysis service could not complete this request."
            }
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .missingBaseURL, .invalidEndpointURL:
            return "Open the app configuration and set `API_BASE_URL` to your FastAPI host. The scan path should resolve to `/api/face_scan`."
        case .notAuthenticated, .missingEmail:
            return "Sign in again, then rerun the scan."
        case .faceDataConsentRequired:
            return "Return to the scan flow, review how AIscend processes front and side facial photos, and tap I Consent."
        case .missingImageURL, .uploadURLNotResolved:
            return "Try uploading the front and side photos again so AIscend can generate fresh private upload paths."
        case .emptyResponse, .decodingFailed, .invalidResponse:
            return "Try again. If this keeps happening, the backend response format may need checking."
        case .localFaceValidation, .photoRejected:
            return "Choose or retake the photo, then run the scan again."
        case .photoUploadFailed:
            return "Retry the same photo. If it is blocked again, sign in again or re-select that one photo."
        case .upload:
            return "Use a stable connection and make sure photo upload permissions are available."
        case .transport:
            return "Check your connection, then try running the scan again."
        case .server(let code, _):
            switch code.group {
            case .photo: return "Retake the photo, then run the scan again."
            case .session: return "Sign in again so AIscend can refresh your secure token."
            case .request, .storage, .server: return "Try the same photos again."
            }
        case .backend(let statusCode, _):
            switch statusCode {
            case 400:
                return "Use clear, well-lit front and side photos, then try again."
            case 401:
                return "Sign in again so AIscend can refresh your secure token."
            case 403:
                return "Make sure the account email matches the signed-in user and that your access is active."
            default:
                return "Try again in a moment. If it keeps failing, send this message to support."
            }
        }
    }

    var alertTitle: String {
        switch self {
        case .missingBaseURL, .invalidEndpointURL:
            return "Scan server missing"
        case .notAuthenticated, .missingEmail:
            return "Sign in required"
        case .faceDataConsentRequired:
            return "Consent required"
        case .missingImageURL, .uploadURLNotResolved:
            return "Photo upload path missing"
        case .emptyResponse, .decodingFailed, .invalidResponse:
            return "Result unreadable"
        case .localFaceValidation, .photoRejected:
            return "Choose another photo"
        case .photoUploadFailed(let slot, _, _):
            return "\(slot.title) upload failed"
        case .upload:
            return "Photo upload failed"
        case .transport:
            return "Connection problem"
        case .server(let code, _):
            return code.title
        case .backend(let statusCode, _):
            switch statusCode {
            case 400:
                return "Fix your photos"
            case 401:
                return "Session expired"
            case 403:
                return "Account mismatch"
            default:
                return "Scan failed"
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
