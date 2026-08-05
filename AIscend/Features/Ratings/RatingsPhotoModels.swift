import Foundation

enum RatingsPhotoRejectionReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case noFaceDetected
    case multipleFacesDetected
    case faceTooSmall
    case faceTooClose
    case eyesNotVisible
    case imageBlurry
    case imageTooDark
    case imageOverexposed
    case faceTurnedTooFar
    case facePartiallyOutsideFrame
    case resolutionTooLow
    case duplicateImage
    case invalidImageData

    var id: String { rawValue }

    var title: String {
        switch self {
        case .noFaceDetected: "No face detected"
        case .multipleFacesDetected: "More than one face detected"
        case .faceTooSmall: "Face is too small"
        case .faceTooClose: "Face is too close"
        case .eyesNotVisible: "Both eyes must be visible"
        case .imageBlurry: "Image is blurry"
        case .imageTooDark: "Image is too dark"
        case .imageOverexposed: "Image is overexposed"
        case .faceTurnedTooFar: "Face is turned too far"
        case .facePartiallyOutsideFrame: "Face is partially outside the frame"
        case .resolutionTooLow: "Image resolution is too low"
        case .duplicateImage: "This photo is already active"
        case .invalidImageData: "Image data is invalid"
        }
    }

    var guidance: String {
        switch self {
        case .noFaceDetected: "Choose a clear portrait with your full face visible."
        case .multipleFacesDetected: "Use a photo containing only you."
        case .faceTooSmall: "Move closer or use a tighter portrait."
        case .faceTooClose: "Move slightly farther away and keep your full face in frame."
        case .eyesNotVisible: "Remove obstructions and look toward the camera."
        case .imageBlurry: "Hold the camera steady and use brighter, even light."
        case .imageTooDark: "Face a window or add soft light in front of you."
        case .imageOverexposed: "Move away from harsh direct light."
        case .faceTurnedTooFar: "Face the camera more directly."
        case .facePartiallyOutsideFrame: "Leave space around your forehead, chin, and cheeks."
        case .resolutionTooLow: "Choose a higher-resolution photo or take a new one."
        case .duplicateImage: "Choose a different photo before activating."
        case .invalidImageData: "Choose another JPEG, HEIC, or PNG image."
        }
    }
}

struct RatingsPhotoQualityMeasurements: Codable, Equatable, Sendable {
    let blurScore: Double
    let brightnessScore: Double
    let faceAreaRatio: Double
    let yaw: Double
    let roll: Double
    let pitch: Double?
    let imageWidth: Int
    let imageHeight: Int
}

struct RatingsPhotoValidationResult: Codable, Equatable, Sendable {
    let isValid: Bool
    let faceCount: Int
    let qualityScore: Double
    let rejectionReasons: [RatingsPhotoRejectionReason]
    let measurements: RatingsPhotoQualityMeasurements
}

enum RatingsPhotoValidationStatus: String, Codable, Sendable {
    case notChecked
    case checking
    case valid
    case rejected

    var title: String {
        switch self {
        case .notChecked: "Not checked"
        case .checking: "Checking photo"
        case .valid: "Passed local validation"
        case .rejected: "Needs a different photo"
        }
    }
}

enum RatingsPhotoSource: String, Codable, CaseIterable, Sendable {
    case camera
    case library
    case dailyPhoto
    case scanPhoto

    var apiValue: String {
        switch self {
        case .camera, .library: rawValue
        case .dailyPhoto: "daily_photo"
        case .scanPhoto: "scan_photo"
        }
    }

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case "camera": self = .camera
        case "library": self = .library
        case "dailyPhoto", "daily_photo": self = .dailyPhoto
        case "scanPhoto", "scan_photo": self = .scanPhoto
        default:
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Unknown Ratings photo source: \(value)")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(apiValue)
    }

    var title: String {
        switch self {
        case .camera: "Take Photo"
        case .library: "Choose From Library"
        case .dailyPhoto: "Choose Daily Photo"
        case .scanPhoto: "Choose Scan Photo"
        }
    }
}

struct RatingsPhotoProfile: Equatable, Sendable {
    let userId: String
    let activePhotoId: String?
    let activePhotoStoragePath: String?
    let activePhotoURL: URL?
    let activePhotoContentHash: String?
    let photoUpdatedAt: Date?
    let nextPhotoChangeAt: Date?
    let eligibleForRatings: Bool
    let validationStatus: RatingsPhotoValidationStatus
    let validationResult: RatingsPhotoValidationResult?
    let authoritativeServerTime: Date
    let fetchedAt: Date

    func estimatedServerTime(at localDate: Date = .now) -> Date {
        authoritativeServerTime.addingTimeInterval(localDate.timeIntervalSince(fetchedAt))
    }

    func remainingCooldown(at localDate: Date = .now) -> TimeInterval {
        guard let nextPhotoChangeAt else { return 0 }
        return max(0, nextPhotoChangeAt.timeIntervalSince(estimatedServerTime(at: localDate)))
    }

    func canChangePhoto(at localDate: Date = .now) -> Bool {
        remainingCooldown(at: localDate) <= 0
    }
}

struct RatingsExistingPhotoChoice: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let localURL: URL?
    let remoteURL: URL?
    let storagePath: String?
}

struct RatingsPhotoActivation: Equatable, Sendable {
    let photoId: String
    let profile: RatingsPhotoProfile
}

enum RatingsPhotoManagerError: LocalizedError, Equatable {
    case notAuthenticated
    case firebaseUnavailable
    case cooldownActive(nextChangeAt: Date, remaining: TimeInterval)
    case invalidPhoto
    case sourceUnavailable(String)
    case uploadFailed
    case activationFailed
    case network

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            "Sign in again to manage your Ratings photo."
        case .firebaseUnavailable:
            "Ratings photo management is not available in this build."
        case .cooldownActive(let date, _):
            "Your current photo is locked until \(date.formatted(date: .abbreviated, time: .shortened))."
        case .invalidPhoto:
            "This photo did not pass the local quality checks."
        case .sourceUnavailable(let message):
            message
        case .uploadFailed:
            "The photo could not be uploaded. Check your connection and try again."
        case .activationFailed:
            "The photo uploaded, but could not be activated. Please try again."
        case .network:
            "Ratings could not reach Firebase. Check your connection and try again."
        }
    }

    var isRetryable: Bool {
        switch self {
        case .uploadFailed, .activationFailed, .network: true
        default: false
        }
    }
}

struct RatingsPhotoImprovementItem: Identifiable, Equatable, Sendable {
    enum Tone: Sendable {
        case good
        case improve
        case guidance
    }

    let id: String
    let title: String
    let detail: String
    let symbol: String
    let tone: Tone
}

enum RatingsServerPhotoStatus: String, Codable, Sendable {
    case pendingUpload = "pending_upload"
    case processing
    case pendingModeration = "pending_moderation"
    case active
    case rejected
    case retired
    case deleted
}

struct RatingsCompetitionPhoto: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let version: Int
    let status: RatingsServerPhotoStatus
    let source: RatingsPhotoSource
    let imageURL: URL
    let thumbnailURL: URL?
    let activatedAt: Date?
    let validation: RatingImageValidation?
}

struct RatingsPhotoSourceItem: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let source: RatingsPhotoSource
    let title: String
    let capturedAt: Date?
    let previewURL: URL
    let expiresAt: Date
    let sourceImageKind: String?
}

struct RatingsPhotoUploadSession: Decodable, Equatable, Sendable {
    let photoId: String
    let uploadRequired: Bool
    let uploadSessionId: String?
    let uploadURL: URL?
    let uploadMethod: String?
    let requiredHeaders: [String: String]
    let expiresAt: Date
}

struct RatingsPhotoInitiationRequest: Encodable, Equatable, Sendable {
    let source: RatingsPhotoSource
    let sourceRecordId: String?
    let sourceImageKind: String?
    let consentVersion: String
    let consentConfirmed: Bool
    let idempotencyKey: String
}

struct RatingsPhotoCompletionRequest: Encodable, Equatable, Sendable {
    let uploadSessionId: String?
    let idempotencyKey: String
}

enum RatingsPhotoImprovementDimension: String, Codable, CaseIterable, Identifiable, Sendable {
    case lighting
    case headAngle = "head_angle"
    case expression
    case framing
    case background
    case cameraDistance = "camera_distance"
    case blur
    case obstruction

    var id: String { rawValue }
}

struct RatingsPhotoImprovementGuidance: Codable, Equatable, Identifiable, Sendable {
    let dimension: RatingsPhotoImprovementDimension
    let passed: Bool
    let score: Double?
    let guidance: String

    var id: RatingsPhotoImprovementDimension { dimension }
}

struct RatingsPhotoImprovementAnalysis: Codable, Equatable, Sendable {
    let photoId: String
    let analysedAt: Date
    let analyzerVersion: String
    let presentationQualityScore: Double
    let items: [RatingsPhotoImprovementGuidance]
    let affectsElo: Bool
    let modifiesActivePhoto: Bool
}
