import Foundation

enum FeatureRequestCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case feature
    case improvement
    case bug

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feature: "Feature"
        case .improvement: "Improvement"
        case .bug: "Bug"
        }
    }

    var symbol: String {
        switch self {
        case .feature: "sparkles"
        case .improvement: "arrow.up.right.circle.fill"
        case .bug: "ladybug.fill"
        }
    }
}

enum FeatureRequestStatus: String, CaseIterable, Codable, Identifiable, Sendable {
    case underReview
    case planned
    case inProgress
    case shipped
    case declined
    case removed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .underReview: "Under review"
        case .planned: "Planned"
        case .inProgress: "In progress"
        case .shipped: "Shipped"
        case .declined: "Declined"
        case .removed: "Removed"
        }
    }

    /// Statuses a submitter ever sees on the public board.
    static var visibleCases: [FeatureRequestStatus] {
        [.underReview, .planned, .inProgress, .shipped, .declined]
    }
}

enum FeatureBoardSort: String, CaseIterable, Identifiable, Sendable {
    case top
    case new

    var id: String { rawValue }

    var title: String {
        switch self {
        case .top: "Top"
        case .new: "New"
        }
    }
}

enum FeatureReportReason: String, CaseIterable, Codable, Identifiable, Sendable {
    case spam
    case abusive
    case duplicate
    case offTopic
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spam: "Spam"
        case .abusive: "Abusive or offensive"
        case .duplicate: "Duplicate request"
        case .offTopic: "Not related to the app"
        case .other: "Something else"
        }
    }
}

struct FeatureRequest: Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var description: String
    var category: FeatureRequestCategory
    var status: FeatureRequestStatus
    var voteCount: Int
    var reportCount: Int
    var authorDisplayName: String
    var isOwnRequest: Bool
    var viewerHasVoted: Bool
    var moderationNote: String?
    var createdAt: Date?
    var updatedAt: Date?
}

extension FeatureRequest: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, title, description, category, status
        case voteCount, reportCount, authorDisplayName
        case isOwnRequest, viewerHasVoted, moderationNote
        case createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decode(String.self, forKey: .description)
        category = try container.decodeIfPresent(FeatureRequestCategory.self, forKey: .category) ?? .feature
        status = try container.decodeIfPresent(FeatureRequestStatus.self, forKey: .status) ?? .underReview
        voteCount = try container.decodeIfPresent(Int.self, forKey: .voteCount) ?? 0
        reportCount = try container.decodeIfPresent(Int.self, forKey: .reportCount) ?? 0
        authorDisplayName = try container.decodeIfPresent(String.self, forKey: .authorDisplayName) ?? "AIscend user"
        isOwnRequest = try container.decodeIfPresent(Bool.self, forKey: .isOwnRequest) ?? false
        viewerHasVoted = try container.decodeIfPresent(Bool.self, forKey: .viewerHasVoted) ?? false
        moderationNote = try container.decodeIfPresent(String.self, forKey: .moderationNote)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}

struct FeatureBoardMeResponse: Decodable, Sendable {
    let isAdmin: Bool
}

enum FeatureBoardError: LocalizedError, Equatable {
    case notAuthenticated
    case configuration
    case notFound
    case validation(String)
    case rateLimited
    case alreadyReported
    case network
    case server(status: Int, code: String?)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: "Sign in again to use the feature board."
        case .configuration: "The feature board is not configured in this build."
        case .notFound: "That request is no longer available."
        case .validation(let message): message
        case .rateLimited: "You're doing that a bit too often. Try again later."
        case .alreadyReported: "You already reported this request."
        case .network: "The feature board is unavailable right now. Check your connection and try again."
        case .server(let status, _):
            if status == 401 { "Your session expired. Sign in again to continue." }
            else { "The feature board couldn't complete that request. Please try again." }
        }
    }
}
