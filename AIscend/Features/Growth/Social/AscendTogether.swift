//
//  AscendTogether.swift
//  AIscend
//

import Foundation

struct PartnerSharePermissions: Codable, Hashable, Sendable {
    var showUpToday = false
    var consistency = false
    var routineCompletion = false
    var selectedMilestoneIDs: Set<String> = []

    private enum CodingKeys: String, CodingKey {
        case showUpToday = "showedUpToday"
        case consistency
        case routineCompletion
        case selectedMilestoneIDs = "selectedMilestoneIds"
    }
}

enum AscendPartnershipStatus: String, Codable, Hashable, Sendable {
    case invited
    case accepted
    case declined
    case ended
}

struct AscendPartner: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let ownerUserID: String
    let partnerUserID: String
    var partnerDisplayName: String
    var status: AscendPartnershipStatus
    var permissions: PartnerSharePermissions
    var createdAt: Date
    var acceptedAt: Date?
}

struct PartnerPrivateState: Hashable, Sendable {
    let userID: String
    let showedUpToday: Bool
    let consistency: Double?
    let completedRoutineToday: Bool
    let milestones: [GrowthProgressEvent]
    let privateAnalysisResultsPresent: Bool
    let privatePhotoPaths: [String]
    let sensitiveScores: [String: Double]
}

struct PartnerMomentumPayload: Codable, Hashable, Sendable {
    let partnershipID: String
    let subjectUserID: String
    let showedUpToday: Bool?
    let consistency: Double?
    let completedRoutineToday: Bool?
    let milestones: [PartnerMilestone]
    let generatedAt: Date
}

struct PartnerMilestone: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let occurredAt: Date
}

struct SharedGrowthChallenge: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let participantUserIDs: [String]
    let title: String
    let targetMeaningfulDaysPerParticipant: Int
    let weekStartKey: String
    var progressByUserID: [String: Int]
    var completedAt: Date?

    var combinedProgress: Int { progressByUserID.values.reduce(0, +) }
    var combinedTarget: Int { max(targetMeaningfulDaysPerParticipant, 1) * participantUserIDs.count }
}

enum AscendTogetherError: Error, Equatable {
    case unauthorized
    case partnershipInactive
    case groupTooLarge
    case encouragementRateLimited
}

struct AscendTogetherEngine: Sendable {
    static let maximumParticipants = 4

    func sharePayload(
        partnership: AscendPartner,
        requestingUserID: String,
        state: PartnerPrivateState,
        now: Date
    ) throws -> PartnerMomentumPayload {
        guard partnership.ownerUserID == requestingUserID, state.userID == requestingUserID else {
            throw AscendTogetherError.unauthorized
        }
        guard partnership.status == .accepted else { throw AscendTogetherError.partnershipInactive }
        let permissions = partnership.permissions
        let milestones = state.milestones.compactMap { event -> PartnerMilestone? in
            guard permissions.selectedMilestoneIDs.contains(event.id),
                  event.mediaStoragePaths.isEmpty,
                  event.metadata["sensitive"] != "true"
            else { return nil }
            return PartnerMilestone(id: event.id, title: event.title, occurredAt: event.occurredAt)
        }
        return PartnerMomentumPayload(
            partnershipID: partnership.id,
            subjectUserID: state.userID,
            showedUpToday: permissions.showUpToday ? state.showedUpToday : nil,
            consistency: permissions.consistency ? state.consistency.map { min(max($0, 0), 1) } : nil,
            completedRoutineToday: permissions.routineCompletion ? state.completedRoutineToday : nil,
            milestones: milestones,
            generatedAt: now
        )
    }

    func makeChallenge(
        id: String,
        participantUserIDs: [String],
        title: String,
        target: Int,
        weekStartKey: String
    ) throws -> SharedGrowthChallenge {
        let users = Array(Set(participantUserIDs)).sorted()
        guard (2...Self.maximumParticipants).contains(users.count) else { throw AscendTogetherError.groupTooLarge }
        return SharedGrowthChallenge(
            id: id,
            participantUserIDs: users,
            title: title,
            targetMeaningfulDaysPerParticipant: min(max(target, 1), 7),
            weekStartKey: weekStartKey,
            progressByUserID: Dictionary(uniqueKeysWithValues: users.map { ($0, 0) }),
            completedAt: nil
        )
    }

    func canSendEncouragement(now: Date, priorSentAt: [Date], calendar: Calendar = .current) -> Bool {
        !priorSentAt.contains { calendar.isDate($0, inSameDayAs: now) }
    }
}
