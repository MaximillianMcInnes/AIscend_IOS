import Foundation

enum RatingSubmissionStatus: String, Codable, CaseIterable, Sendable {
    case pendingUpload = "pending_upload"
    case processing
    case pendingModeration = "pending_moderation"
    case active
    case paused
    case rejected
    case removed
    case deleted

    var title: String {
        switch self {
        case .pendingUpload: "Waiting for upload"
        case .processing: "Processing"
        case .pendingModeration: "Under review"
        case .active: "Active"
        case .paused: "Paused"
        case .rejected: "Not approved"
        case .removed: "Removed"
        case .deleted: "Deleted"
        }
    }
}

enum RatingsVisibilityMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case `public`
    case limited
    case privateResultsOnly = "private_results_only"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .public: "Public"
        case .limited: "Limited"
        case .privateResultsOnly: "Private results"
        }
    }
    var detail: String {
        switch self {
        case .public: "Eligible for public leaderboards and discovery."
        case .limited: "Shown in comparisons with reduced public details."
        case .privateResultsOnly: "Receive private results without public discovery."
        }
    }
}

enum RatingConfidenceTier: String, Codable, CaseIterable, Identifiable, Sendable {
    case unrated
    case provisional
    case developing
    case established

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var explanation: String {
        switch self {
        case .unrated: "No completed comparisons yet."
        case .provisional: "Your rating is based on fewer than 10 comparisons and may move considerably."
        case .developing: "Your rating has more comparison data but is still stabilising."
        case .established: "Your rating is supported by enough comparisons to appear in eligible leaderboards."
        }
    }
}

enum VoteIntegrityStatus: String, Codable, Sendable {
    case accepted, downweighted, quarantined, rejected
}

enum RatingsAccountStanding: String, Codable, Sendable {
    case good, limited
    case votingSuspended = "voting_suspended"
    case submissionSuspended = "submission_suspended"
    case banned

    var preventsVoting: Bool { self == .votingSuspended || self == .banned }
}

enum VoteSkipReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case cannotDecide = "cannot_decide"
    case imageProblem = "image_problem"
    case knownPerson = "known_person"
    case inappropriate
    case other

    var id: String { rawValue }
}

enum RatingReportCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case notUploader = "not_the_uploader"
    case underage = "underage_person"
    case stolen = "stolen_photograph"
    case explicit = "explicit_content"
    case harassment
    case manipulated = "manipulated_image"
    case impersonation
    case other

    var id: String { rawValue }
    var title: String {
        switch self {
        case .notUploader: "This is not the uploader"
        case .underage: "Underage person"
        case .stolen: "Stolen image"
        case .explicit: "Explicit content"
        case .harassment: "Harassment"
        case .manipulated: "Manipulated image"
        case .impersonation: "Impersonation"
        case .other: "Other"
        }
    }
}

enum RatingsLeaderboardType: String, CaseIterable, Identifiable, Sendable {
    case global
    case new = "new_this_week"
    case rising
    case mostCompared = "most_compared"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .global: "Global"
        case .new: "New"
        case .rising: "Rising"
        case .mostCompared: "Most compared"
        }
    }
}

enum RatingsLeagueTier: String, Codable, CaseIterable, Identifiable, Sendable {
    case bronze
    case silver
    case gold
    case platinum
    case diamond
    case elite

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct RatingsLeagueDefinition: Codable, Equatable, Identifiable, Sendable {
    let tier: RatingsLeagueTier
    let title: String
    let minimumElo: Double
    let maximumElo: Double?
    let promotionThreshold: Double?
    let demotionThreshold: Double?
    let version: String

    var id: RatingsLeagueTier { tier }
}

struct RatingsLeagueProgress: Codable, Equatable, Sendable {
    let tier: RatingsLeagueTier
    let title: String
    let rating: Double
    let minimumElo: Double
    let promotionThreshold: Double?
    let demotionThreshold: Double?
    let progressToNextLeague: Double
    let nextTier: RatingsLeagueTier?
    let previousTier: RatingsLeagueTier?
    let version: String

    var clampedProgress: Double {
        min(max(progressToNextLeague, 0), 1)
    }
}

enum RatingsLeaderboardScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case global
    case league
    case friends
    case gender

    var id: String { rawValue }
}

enum RatingsFeatureContract {
    static let schemaVersion = 2
    static let initialRating = 1_500.0
    static let provisionalComparisonCount = 10
    static let leaderboardComparisonCount = 30

    // Display-only. The backend timestamp and backend transaction always decide eligibility.
    static let photoCooldown: TimeInterval = 7 * 24 * 60 * 60
}

struct RatingSubmission: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let ownerUserId: String?
    let status: RatingSubmissionStatus
    let visibility: RatingsVisibilityMode
    let createdAt: Date?
    let activatedAt: Date?
    let displayImageURL: URL?
    let thumbnailURL: URL?
    let currentRating: Double
    let percentile: Double?
    let leaderboardPosition: Int?
    let completedComparisons: Int
    let wins: Int
    let losses: Int
    let confidenceTier: RatingConfidenceTier
    let leaderboardEligible: Bool
    let imageValidation: RatingImageValidation?
    let moderation: RatingModeration?

    enum CodingKeys: String, CodingKey {
        case id, ownerUserId, status, visibility, createdAt, activatedAt, displayImageURL, thumbnailURL
        case currentRating, percentile, leaderboardPosition, completedComparisons, wins, losses
        case confidenceTier, leaderboardEligible, imageValidation, moderation
        case submissionId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? c.decode(String.self, forKey: .submissionId)
        ownerUserId = try c.decodeIfPresent(String.self, forKey: .ownerUserId)
        status = try c.decodeIfPresent(RatingSubmissionStatus.self, forKey: .status) ?? .processing
        visibility = try c.decodeIfPresent(RatingsVisibilityMode.self, forKey: .visibility) ?? .public
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        activatedAt = try c.decodeIfPresent(Date.self, forKey: .activatedAt)
        displayImageURL = try c.decodeIfPresent(URL.self, forKey: .displayImageURL)
        thumbnailURL = try c.decodeIfPresent(URL.self, forKey: .thumbnailURL)
        currentRating = try c.decodeIfPresent(Double.self, forKey: .currentRating) ?? 1500
        percentile = try c.decodeIfPresent(Double.self, forKey: .percentile)
        leaderboardPosition = try c.decodeIfPresent(Int.self, forKey: .leaderboardPosition)
        completedComparisons = try c.decodeIfPresent(Int.self, forKey: .completedComparisons) ?? 0
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        confidenceTier = try c.decodeIfPresent(RatingConfidenceTier.self, forKey: .confidenceTier) ?? .unrated
        leaderboardEligible = try c.decodeIfPresent(Bool.self, forKey: .leaderboardEligible) ?? false
        imageValidation = try c.decodeIfPresent(RatingImageValidation.self, forKey: .imageValidation)
        moderation = try c.decodeIfPresent(RatingModeration.self, forKey: .moderation)
    }
}

struct RatingImageValidation: Codable, Equatable, Sendable {
    let passed: Bool
    let rejectionReason: String?
}

struct RatingModeration: Codable, Equatable, Sendable {
    let decision: String
    let reasonCodes: [String]?
}

struct RatingPublicProfile: Codable, Equatable, Sendable {
    let publicUserId: String?
    let displayName: String?
    let avatarURL: URL?
}

struct RatingCandidate: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let displayImageURL: URL
    let thumbnailURL: URL?
    let confidenceTier: RatingConfidenceTier
    let activeSince: Date?
    let ownerPublicProfile: RatingPublicProfile?
    var imageURL: URL { displayImageURL }
}

struct RatingComparison: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let submissionA: RatingCandidate
    let submissionB: RatingCandidate
    let issuedAt: Date
    let expiresAt: Date
    let nonce: String
    let algorithmVersion: String?

    enum CodingKeys: String, CodingKey {
        case comparisonId, id, submissionA, submissionB, issuedAt, expiresAt, nonce, algorithmVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .comparisonId) ?? c.decode(String.self, forKey: .id)
        submissionA = try c.decode(RatingCandidate.self, forKey: .submissionA)
        submissionB = try c.decode(RatingCandidate.self, forKey: .submissionB)
        issuedAt = try c.decodeIfPresent(Date.self, forKey: .issuedAt) ?? Date()
        expiresAt = try c.decode(Date.self, forKey: .expiresAt)
        nonce = try c.decode(String.self, forKey: .nonce)
        algorithmVersion = try c.decodeIfPresent(String.self, forKey: .algorithmVersion)
    }
}

struct RatingVoteResult: Codable, Equatable, Sendable {
    let nextComparisonAvailable: Bool
    let accepted: Bool
    let integrityStatus: VoteIntegrityStatus

    enum CodingKeys: String, CodingKey { case nextComparisonAvailable, accepted, integrityStatus }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        integrityStatus = try c.decode(VoteIntegrityStatus.self, forKey: .integrityStatus)
        accepted = try c.decodeIfPresent(Bool.self, forKey: .accepted) ?? (integrityStatus != .rejected)
        nextComparisonAvailable = try c.decodeIfPresent(Bool.self, forKey: .nextComparisonAvailable) ?? true
    }
}

struct RatingsPrivacySettings: Codable, Equatable, Sendable {
    var showExactRating: Bool
    var showLeaderboardPosition: Bool
    var showVoteCount: Bool
    var showRatingHistory: Bool
    var allowProfileDiscovery: Bool

    static let standard = Self(showExactRating: true, showLeaderboardPosition: true, showVoteCount: true, showRatingHistory: true, allowProfileDiscovery: true)
}

struct UserRatingsProfile: Codable, Equatable, Sendable {
    let userId: String
    let ratingsEnabled: Bool
    let onboardingCompleted: Bool
    let activeSubmissionId: String?
    let totalVotesCast: Int
    let accountStanding: RatingsAccountStanding
    var privacySettings: RatingsPrivacySettings

    enum CodingKeys: String, CodingKey { case userId, ratingsEnabled, onboardingCompleted, activeSubmissionId, totalVotesCast, accountStanding, privacySettings }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decodeIfPresent(String.self, forKey: .userId) ?? ""
        ratingsEnabled = try c.decodeIfPresent(Bool.self, forKey: .ratingsEnabled) ?? true
        onboardingCompleted = try c.decodeIfPresent(Bool.self, forKey: .onboardingCompleted) ?? false
        activeSubmissionId = try c.decodeIfPresent(String.self, forKey: .activeSubmissionId)
        totalVotesCast = try c.decodeIfPresent(Int.self, forKey: .totalVotesCast) ?? 0
        accountStanding = try c.decodeIfPresent(RatingsAccountStanding.self, forKey: .accountStanding) ?? .good
        privacySettings = try c.decodeIfPresent(RatingsPrivacySettings.self, forKey: .privacySettings) ?? .standard
    }
}

struct RatingsOverview: Decodable, Equatable, Sendable {
    let schemaVersion: Int
    let serverTime: Date
    let userId: String
    let activeSubmissionId: String?
    let activePhoto: RatingsCompetitionPhoto?
    let currentRating: Double
    let confidenceTier: RatingConfidenceTier
    let league: RatingsLeagueProgress
    let globalRank: Int?
    let leagueRank: Int?
    let weeklyMovement: Int?
    let validComparisons: Int
    let canReplacePhoto: Bool
    let nextPhotoChangeAt: Date?
    let accountStanding: RatingsAccountStanding

    var authoritativePhotoChangeAllowed: Bool {
        canReplacePhoto
    }
}

struct SubmissionUploadSession: Codable, Equatable, Sendable {
    let submissionId: String
    let uploadStoragePath: String
    let requiredMetadata: [String: String]
}

struct RatingHistoryPoint: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let timestamp: Date
    let rating: Double
    let delta: Double?

    enum CodingKeys: String, CodingKey { case id, timestamp, recordedAt, occurredAt, rating, delta, ratingDelta, ratingAfter }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        timestamp = try c.decodeIfPresent(Date.self, forKey: .timestamp) ?? c.decodeIfPresent(Date.self, forKey: .recordedAt) ?? c.decode(Date.self, forKey: .occurredAt)
        rating = try c.decodeIfPresent(Double.self, forKey: .rating) ?? c.decode(Double.self, forKey: .ratingAfter)
        delta = try c.decodeIfPresent(Double.self, forKey: .delta) ?? c.decodeIfPresent(Double.self, forKey: .ratingDelta)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "\(timestamp.timeIntervalSince1970)-\(rating)"
    }
}

struct RatingsLeaderboardEntry: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let position: Int
    let displayImageURL: URL?
    let thumbnailURL: URL?
    let currentRating: Double?
    let percentile: Double?
    let completedComparisons: Int?
    let confidenceTier: RatingConfidenceTier
    let movement: Int?
    let league: RatingsLeagueProgress?
    let ownerPublicProfile: RatingPublicProfile?

    enum CodingKeys: String, CodingKey {
        case id, submissionId, position, leaderboardPosition, displayImageURL, thumbnailURL
        case rating, currentRating, percentile, completedComparisons, confidenceTier
        case movement, weeklyMovement, league, ownerPublicProfile
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? c.decode(String.self, forKey: .submissionId)
        position = try c.decodeIfPresent(Int.self, forKey: .position) ?? c.decodeIfPresent(Int.self, forKey: .leaderboardPosition) ?? 0
        displayImageURL = try c.decodeIfPresent(URL.self, forKey: .displayImageURL)
        thumbnailURL = try c.decodeIfPresent(URL.self, forKey: .thumbnailURL)
        currentRating = try c.decodeIfPresent(Double.self, forKey: .currentRating) ?? c.decodeIfPresent(Double.self, forKey: .rating)
        percentile = try c.decodeIfPresent(Double.self, forKey: .percentile)
        completedComparisons = try c.decodeIfPresent(Int.self, forKey: .completedComparisons)
        confidenceTier = try c.decodeIfPresent(RatingConfidenceTier.self, forKey: .confidenceTier) ?? .unrated
        movement = try c.decodeIfPresent(Int.self, forKey: .weeklyMovement)
            ?? c.decodeIfPresent(Int.self, forKey: .movement)
        league = try c.decodeIfPresent(RatingsLeagueProgress.self, forKey: .league)
        ownerPublicProfile = try c.decodeIfPresent(RatingPublicProfile.self, forKey: .ownerPublicProfile)
    }
}

struct RatingsLeaderboardPage: Equatable, Sendable {
    let entries: [RatingsLeaderboardEntry]
    let nextCursor: String?
}

struct RatingsAcknowledgements: Equatable, Sendable {
    var isAdult = false
    var ownsPhoto = false
    var understandsSubjectivity = false
    var consentsToDisplay = false
    var isComplete: Bool { isAdult && ownsPhoto && understandsSubjectivity && consentsToDisplay }
}

enum RatingsUploadStage: Equatable, Sendable {
    case introduction, selecting, preview, crop, consent, preparing
    case uploading(Double), processing, pendingModeration, approved, manualReview
    case rejected(String), failed(String)
}

enum RatingsHistoryRange: String, CaseIterable, Identifiable, Sendable {
    case sevenDays = "7 days"
    case thirtyDays = "30 days"
    case all = "All time"
    var id: String { rawValue }
    func contains(_ date: Date, now: Date = Date()) -> Bool {
        switch self {
        case .sevenDays: date >= now.addingTimeInterval(-7 * 86_400)
        case .thirtyDays: date >= now.addingTimeInterval(-30 * 86_400)
        case .all: true
        }
    }
}

enum RatingsRejectionReason {
    static func message(for code: String) -> String {
        switch code.lowercased() {
        case "no_person_detected", "no_face_detected": "Choose a photo where your face is clearly visible."
        case "multiple_people_detected", "multiple_faces_detected": "Ratings submissions must contain only one person."
        case "face_too_small": "Use a closer portrait where your face occupies more of the frame."
        case "image_too_blurry", "too_blurry": "Choose a sharper photograph with better lighting."
        case "age_unconfirmed", "age_eligibility_unconfirmed": "This submission requires review before it can enter the ratings pool."
        case "duplicate_image", "duplicate": "This photo is already associated with another submission."
        case "underage", "age_ineligible": "This photo is not eligible for Ratings. Ratings is limited to adults."
        default: "This photo could not be approved. Choose another clear, recent portrait and try again."
        }
    }
}

enum RatingsError: LocalizedError, Equatable {
    case notAuthenticated, configuration, invalidImage(String), expiredComparison
    case accountRestricted(String), network, server(status: Int, code: String?)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: "Sign in again to continue with Ratings."
        case .configuration: "Ratings is not configured in this build."
        case .invalidImage(let message): message
        case .expiredComparison: "This comparison expired. Load a new pair to continue."
        case .accountRestricted(let message): message
        case .network: "Ratings is unavailable right now. Check your connection and try again."
        case .server(let status, let code):
            if status == 429 { "You’re doing that quickly. Wait a moment and try again." }
            else if status == 401 { "Your session expired. Sign in again to continue." }
            else if code == "voting_not_allowed" { "Voting is currently unavailable for this account. Contact support if you believe this is a mistake." }
            else if code == "submission_not_allowed" { "New submissions are currently unavailable for this account. Contact support if you believe this is a mistake." }
            else { "Ratings couldn’t complete that request. Please try again." }
        }
    }

    var isRetryable: Bool {
        switch self {
        case .network: true
        case .server(let status, _): status == 408 || status == 429 || status >= 500
        default: false
        }
    }
}
