//
//  ChallengeManager.swift
//  AIscend
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class ChallengeManager: ObservableObject {
    @Published private(set) var challenge: Challenge = .currentMonth()
    @Published private(set) var participant: ChallengeParticipant?
    @Published private(set) var leaderboard: [ChallengeParticipant] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isJoined = false
    @Published var lastEarnedEvent: ChallengeEvent?
    @Published var errorMessage: String?

    private var userID: String?
    private var email: String?
    private var displayName: String = "AIscend Climber"
    private var photoURL: String?
    private var isPremium = false
    private var processedEventIDs: Set<String> = []
    private var baselineRoutineCount: Int?
    private var baselineReferralCount: Int?
    private var baselinePremiumReferralCount: Int?
    private var baselineScanCount: Int?
    private var baselinePhotoCount: Int?

    #if canImport(FirebaseFirestore)
    private let firestore: Firestore
    #endif

    init() {
        #if canImport(FirebaseFirestore)
        self.firestore = Firestore.firestore()
        #endif
    }

    func configure(
        userID: String?,
        email: String?,
        displayName: String?,
        photoURL: URL?,
        isPremium: Bool
    ) async {
        self.userID = sanitizedUserID(userID)
        self.email = email?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "AIscend Climber"
        self.photoURL = photoURL?.absoluteString
        self.isPremium = isPremium

        await loadCurrentChallenge()
        await loadParticipant()
        await loadLeaderboard()
        AnalyticsManager.log(.premiumChallengeViewed, parameters: [
            "challenge_id": challenge.id,
            "user_entitlement": isPremium ? UserEntitlement.premium.rawValue : UserEntitlement.free.rawValue
        ])
    }

    func seedBaselines(
        routinesCompleted: Int,
        referralCount: Int,
        premiumReferralCount: Int,
        scansCompleted: Int,
        progressPhotosUploaded: Int
    ) {
        baselineRoutineCount = routinesCompleted
        baselineReferralCount = referralCount
        baselinePremiumReferralCount = premiumReferralCount
        baselineScanCount = scansCompleted
        baselinePhotoCount = progressPhotosUploaded
    }

    private func challengeEligibility(for participant: ChallengeParticipant) -> PremiumChallengeEligibility {
        PremiumChallengeEligibility(
            hasPremium: isPremium && participant.isPremium,
            referralCount: participant.referralCount,
            totalXP: participant.xpPoints,
            streakCount: max(participant.currentStreak, participant.longestStreak),
            activeDays: RetentionAnalyticsManager.shared.activeDays.count,
            hasSuspiciousActivityFlag: participant.verificationStatus.lowercased() == "suspicious"
        )
    }

    func loadCurrentChallenge() async {
        isLoading = true
        defer { isLoading = false }

        #if canImport(FirebaseFirestore)
        do {
            let snapshot = try await getDocument(firestore.collection("challenges").document("current_month"))
            if let loaded = Challenge(snapshot: snapshot) {
                challenge = loaded
            } else {
                challenge = .currentMonth()
            }
        } catch {
            challenge = .currentMonth()
            errorMessage = "Challenge rules could not refresh. Showing the current local challenge."
        }
        #else
        challenge = .currentMonth()
        #endif
    }

    func joinChallenge() async {
        guard let uid = userID else {
            errorMessage = "Sign in to join the challenge."
            return
        }

        guard isPremium else {
            errorMessage = "Premium is required to enter the AIscend $100 Challenge."
            AIScendPaywallAnalytics.track("challenge_locked_viewed")
            AnalyticsManager.logPremiumFeatureAttempted(placement: .premiumChallenge, source: "challenge_join")
            return
        }

        var joinedParticipant = participant ?? ChallengeParticipant.empty(
            uid: uid,
            email: email,
            displayName: displayName,
            photoURL: photoURL,
            isPremium: isPremium
        )

        joinedParticipant.isPremium = isPremium
        joinedParticipant.email = email
        joinedParticipant.displayName = displayName
        joinedParticipant.photoURL = photoURL
        joinedParticipant.joinedAt = joinedParticipant.joinedAt ?? .now
        joinedParticipant.updatedAt = .now
        joinedParticipant.eligibleForReward = challengeEligibility(for: joinedParticipant).isEligible

        participant = joinedParticipant
        isJoined = true
        AIscendHaptics.success()
        AIScendPaywallAnalytics.track("challenge_joined")
        AnalyticsManager.log(.premiumChallengeJoined, parameters: [
            "challenge_id": challenge.id,
            "eligible_for_reward": joinedParticipant.eligibleForReward,
            "referral_count": joinedParticipant.referralCount,
            "total_xp": joinedParticipant.xpPoints,
            "current_streak": joinedParticipant.currentStreak,
            "active_days": RetentionAnalyticsManager.shared.activeDays.count
        ])

        #if canImport(FirebaseFirestore)
        do {
            try await setData(
                joinedParticipant.firestorePayload(includeServerTimestamps: true),
                on: participantReference(uid: uid),
                merge: true
            )
            await loadLeaderboard()
        } catch {
            errorMessage = "Challenge join will retry when Firestore is available."
        }
        #endif
    }

    func loadParticipant() async {
        guard let uid = userID else {
            participant = nil
            isJoined = false
            return
        }

        #if canImport(FirebaseFirestore)
        do {
            let snapshot = try await getDocument(participantReference(uid: uid))
            if let loaded = ChallengeParticipant(snapshot: snapshot) {
                participant = loaded
                isJoined = loaded.joinedAt != nil || loaded.isPremium
            } else {
                participant = ChallengeParticipant.empty(
                    uid: uid,
                    email: email,
                    displayName: displayName,
                    photoURL: photoURL,
                    isPremium: isPremium
                )
                isJoined = false
            }
        } catch {
            participant = ChallengeParticipant.empty(
                uid: uid,
                email: email,
                displayName: displayName,
                photoURL: photoURL,
                isPremium: isPremium
            )
            isJoined = false
        }
        #else
        participant = ChallengeParticipant.empty(uid: uid, email: email, displayName: displayName, photoURL: photoURL, isPremium: isPremium)
        isJoined = false
        #endif
    }

    func loadLeaderboard(limit: Int = 25) async {
        #if canImport(FirebaseFirestore)
        do {
            let snapshot = try await getDocuments(
                participantsCollection()
                    .order(by: "totalPoints", descending: true)
                    .limit(to: limit)
            )

            var loaded = snapshot.documents.compactMap(ChallengeParticipant.init(snapshot:))
            loaded = loaded.enumerated().map { index, participant in
                var ranked = participant
                ranked.rank = participant.rank ?? index + 1
                return ranked
            }
            leaderboard = loaded
            syncParticipantRankFromLeaderboard()
        } catch {
            errorMessage = "Leaderboard could not refresh."
        }
        #endif
    }

    func syncXPPoints(_ totalXP: Int) async {
        guard isPremium, var participant else { return }

        let previous = participant.xpPoints
        participant.xpPoints = max(totalXP, previous)
        participant.totalPoints = participant.calculatedTotalPoints
        participant.updatedAt = .now
        self.participant = participant

        guard participant.xpPoints != previous else { return }
        await persistParticipant(participant)
    }

    func recordRoutineProgress(completedCount: Int, totalCount: Int, streakDays: Int, longestStreak: Int) async {
        guard isPremium, isJoined else {
            baselineRoutineCount = completedCount
            return
        }

        syncStreakState(currentStreak: streakDays, longestStreak: longestStreak)

        let previous = baselineRoutineCount ?? completedCount
        baselineRoutineCount = completedCount

        guard completedCount > previous else {
            return
        }

        let dateKey = DailyCheckInStore.ymd(for: .now)
        for index in (previous + 1)...completedCount {
            await award(
                .routineCompleted,
                dedupeKey: "\(dateKey)_routine_\(index)",
                metadata: ["routineCompletedCount": "\(index)"]
            )
        }

        if completedCount >= max(totalCount, 1) {
            await award(.fullDayCompleted, dedupeKey: dateKey, metadata: ["totalRoutineCount": "\(totalCount)"])
        }

        await recordStreakMilestones(currentStreak: streakDays, longestStreak: longestStreak)
    }

    func recordReferralProgress(referralCount: Int, premiumReferralCount: Int) async {
        guard isPremium, isJoined else {
            baselineReferralCount = referralCount
            baselinePremiumReferralCount = premiumReferralCount
            return
        }

        let previousReferralCount = baselineReferralCount ?? referralCount
        let previousPremiumReferralCount = baselinePremiumReferralCount ?? premiumReferralCount
        baselineReferralCount = referralCount
        baselinePremiumReferralCount = premiumReferralCount

        if referralCount > previousReferralCount {
            for index in (previousReferralCount + 1)...referralCount {
                await award(
                    .referralSignup,
                    dedupeKey: "referral_\(index)",
                    metadata: ["referralIndex": "\(index)"]
                )
            }
        }

        if premiumReferralCount > previousPremiumReferralCount {
            for index in (previousPremiumReferralCount + 1)...premiumReferralCount {
                await award(
                    .referralPremium,
                    dedupeKey: "premium_referral_\(index)",
                    metadata: ["premiumReferralIndex": "\(index)"]
                )
            }
        }
    }

    func awardReferralSignup(referredUID: String) async {
        let key = referredUID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key != userID else { return }
        await award(.referralSignup, dedupeKey: key, metadata: ["referredUID": key])
    }

    func awardReferralPremium(referredUID: String) async {
        let key = referredUID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key != userID else { return }
        await award(.referralPremium, dedupeKey: key, metadata: ["referredUID": key])
    }

    func recordWeeklyScanCompleted(scanID: String? = nil, now: Date = .now) async {
        guard isPremium, isJoined else { return }
        let weekKey = XPSystem.weekStartKey(for: now)
        await award(
            .weeklyScanCompleted,
            dedupeKey: weekKey,
            metadata: ["scanID": scanID ?? "", "weekKey": weekKey]
        )
    }

    func recordProgressPhotoUploaded(now: Date = .now) async {
        guard isPremium, isJoined else { return }
        let dateKey = DailyCheckInStore.ymd(for: now)
        await award(.progressPhotoUploaded, dedupeKey: dateKey, metadata: ["dateKey": dateKey])
    }

    func recordStreakFreezeUsed(dateKey: String) async {
        guard isPremium, isJoined else { return }
        await award(.streakFreezeUsed, dedupeKey: dateKey, metadata: ["dateKey": dateKey])
    }

    func recordSocialShareIntent(platform: String) {
        AIScendPaywallAnalytics.track(
            "challenge_invite_tapped",
            params: ["platform": platform, "challenge_id": challenge.id]
        )
    }

    private func recordStreakMilestones(currentStreak: Int, longestStreak: Int) async {
        let best = max(currentStreak, longestStreak)
        for milestone in [3, 7, 14, 30] where best >= milestone {
            let eventType: ChallengeEventType
            switch milestone {
            case 3:
                eventType = .streak3
            case 7:
                eventType = .streak7
            case 14:
                eventType = .streak14
            default:
                eventType = .streak30
            }

            await award(eventType, dedupeKey: "streak_\(milestone)", metadata: ["milestone": "\(milestone)"])
        }
    }

    private func award(
        _ eventType: ChallengeEventType,
        dedupeKey: String,
        metadata: [String: String] = [:]
    ) async {
        guard let uid = userID, isPremium, challenge.isActive else { return }
        if !isJoined {
            await joinChallenge()
        }

        let eventID = deterministicEventID(uid: uid, challengeId: challenge.id, eventType: eventType, dedupeKey: dedupeKey)
        guard !processedEventIDs.contains(eventID) else { return }
        processedEventIDs.insert(eventID)

        #if canImport(FirebaseFirestore)
        do {
            let existing = try await getDocument(eventReference(eventID))
            if existing.exists {
                return
            }
        } catch {
            // A missing document is represented as an empty snapshot, so only transport errors land here.
        }
        #endif

        let event = ChallengeEvent(
            id: eventID,
            uid: uid,
            eventType: eventType,
            points: eventType.points,
            challengeId: challenge.id,
            metadata: metadata,
            createdAt: .now
        )

        apply(event)
        lastEarnedEvent = eventType.points > 0 ? event : nil
        AIscendHaptics.success()
        AIScendPaywallAnalytics.track(
            "challenge_points_earned",
            params: [
                "challenge_id": challenge.id,
                "event_type": eventType.rawValue,
                "points": event.points
            ]
        )
        AnalyticsManager.log(.premiumChallengeProgressUpdated, parameters: [
            "challenge_id": challenge.id,
            "event_type": eventType.rawValue,
            "points": event.points,
            "total_points": participant?.totalPoints ?? 0
        ])

        if let participant, participant.eligibleForReward {
            AnalyticsManager.log(.premiumChallengeRewardUnlocked, parameters: [
                "challenge_id": challenge.id,
                "total_points": participant.totalPoints
            ])
        }

        #if canImport(FirebaseFirestore)
        do {
            try await setData(event.firestorePayload, on: eventReference(eventID), merge: false)
            if let participant {
                try await setData(
                    participant.firestorePayload(includeServerTimestamps: true),
                    on: participantReference(uid: uid),
                    merge: true
                )
            }
            await loadLeaderboard()
        } catch {
            errorMessage = "Challenge points are shown locally and will sync when verification is available."
        }
        #endif
    }

    private func apply(_ event: ChallengeEvent) {
        guard var participant else { return }

        switch event.eventType.pointBucket {
        case .xp:
            participant.xpPoints += event.points
        case .referral:
            participant.referralPoints += event.points
            if event.eventType == .referralPremium {
                participant.premiumReferralCount += 1
            } else {
                participant.referralCount += 1
            }
        case .streak:
            participant.streakPoints += event.points
        case .routine:
            participant.routinePoints += event.points
            if event.eventType == .routineCompleted {
                participant.routinesCompleted += 1
            }
        case .scan:
            participant.scanPoints += event.points
            if event.eventType == .weeklyScanCompleted {
                participant.scansCompleted += 1
            } else if event.eventType == .progressPhotoUploaded {
                participant.progressPhotosUploaded += 1
            }
        }

        participant.isPremium = isPremium
        participant.currentStreak = max(participant.currentStreak, intMetadata("currentStreak", in: event.metadata) ?? participant.currentStreak)
        participant.longestStreak = max(participant.longestStreak, participant.currentStreak)
        participant.totalPoints = participant.calculatedTotalPoints
        participant.updatedAt = .now
        self.participant = participant
    }

    private func persistParticipant(_ participant: ChallengeParticipant) async {
        guard let uid = userID else { return }

        #if canImport(FirebaseFirestore)
        do {
            try await setData(
                participant.firestorePayload(includeServerTimestamps: true),
                on: participantReference(uid: uid),
                merge: true
            )
            await loadLeaderboard()
        } catch {
            errorMessage = "Challenge profile could not sync."
        }
        #endif
    }

    private func syncParticipantRankFromLeaderboard() {
        guard var participant else { return }
        if let index = leaderboard.firstIndex(where: { $0.uid == participant.uid }) {
            participant.rank = index + 1
            self.participant = participant
        }
    }

    private func syncStreakState(currentStreak: Int, longestStreak: Int) {
        guard var participant else { return }
        participant.currentStreak = max(currentStreak, participant.currentStreak)
        participant.longestStreak = max(longestStreak, participant.longestStreak, participant.currentStreak)
        participant.updatedAt = .now
        self.participant = participant
    }

    private func deterministicEventID(
        uid: String,
        challengeId: String,
        eventType: ChallengeEventType,
        dedupeKey: String
    ) -> String {
        "\(uid)_\(challengeId)_\(eventType.rawValue)_\(dedupeKey)"
            .replacingOccurrences(of: "[^A-Za-z0-9_\\-]", with: "_", options: .regularExpression)
    }

    private func sanitizedUserID(_ value: String?) -> String? {
        value?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private func intMetadata(_ key: String, in metadata: [String: String]) -> Int? {
        metadata[key].flatMap(Int.init)
    }

    #if canImport(FirebaseFirestore)
    private func participantsCollection() -> CollectionReference {
        firestore
            .collection("challenges")
            .document(challenge.id)
            .collection("participants")
    }

    private func participantReference(uid: String) -> DocumentReference {
        participantsCollection().document(uid)
    }

    private func eventReference(_ eventID: String) -> DocumentReference {
        firestore.collection("challengeEvents").document(eventID)
    }

    private func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ChallengeManagerError.firestoreUnavailable)
                }
            }
        }
    }

    private func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ChallengeManagerError.firestoreUnavailable)
                }
            }
        }
    }

    private func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
    #endif
}

private enum ChallengeManagerError: LocalizedError {
    case firestoreUnavailable

    var errorDescription: String? {
        "Challenge sync is unavailable in this build."
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

private extension ChallengeParticipant {
    var calculatedTotalPoints: Int {
        xpPoints + referralPoints + streakPoints + routinePoints + scanPoints
    }

    func firestorePayload(includeServerTimestamps: Bool) -> [String: Any] {
        var payload: [String: Any] = [
            "uid": uid,
            "email": email ?? "",
            "displayName": displayName,
            "photoURL": photoURL ?? "",
            "isPremium": isPremium,
            "totalPoints": calculatedTotalPoints,
            "xpPoints": xpPoints,
            "referralPoints": referralPoints,
            "streakPoints": streakPoints,
            "routinePoints": routinePoints,
            "scanPoints": scanPoints,
            "currentStreak": currentStreak,
            "longestStreak": longestStreak,
            "referralCount": referralCount,
            "premiumReferralCount": premiumReferralCount,
            "routinesCompleted": routinesCompleted,
            "scansCompleted": scansCompleted,
            "progressPhotosUploaded": progressPhotosUploaded,
            "rank": rank ?? NSNull(),
            "eligibleForReward": eligibleForReward,
            "verificationStatus": verificationStatus
        ]

        #if canImport(FirebaseFirestore)
        if includeServerTimestamps {
            if joinedAt == nil {
                payload["joinedAt"] = FieldValue.serverTimestamp()
            }
            payload["updatedAt"] = FieldValue.serverTimestamp()
        } else {
            payload["joinedAt"] = joinedAt.map(Timestamp.init(date:)) as Any
            payload["updatedAt"] = updatedAt.map(Timestamp.init(date:)) as Any
        }
        #else
        payload["joinedAt"] = joinedAt?.timeIntervalSince1970
        payload["updatedAt"] = updatedAt?.timeIntervalSince1970
        #endif

        return payload
    }

    #if canImport(FirebaseFirestore)
    init?(snapshot: DocumentSnapshot) {
        guard snapshot.exists else { return nil }
        let data = snapshot.data() ?? [:]
        self.init(
            uid: stringValue("uid", data: data) ?? snapshot.documentID,
            email: stringValue("email", data: data),
            displayName: stringValue("displayName", data: data) ?? "AIscend Climber",
            photoURL: stringValue("photoURL", data: data),
            isPremium: boolValue("isPremium", data: data) ?? false,
            totalPoints: intValue("totalPoints", data: data) ?? 0,
            xpPoints: intValue("xpPoints", data: data) ?? 0,
            referralPoints: intValue("referralPoints", data: data) ?? 0,
            streakPoints: intValue("streakPoints", data: data) ?? 0,
            routinePoints: intValue("routinePoints", data: data) ?? 0,
            scanPoints: intValue("scanPoints", data: data) ?? 0,
            currentStreak: intValue("currentStreak", data: data) ?? 0,
            longestStreak: intValue("longestStreak", data: data) ?? 0,
            referralCount: intValue("referralCount", data: data) ?? 0,
            premiumReferralCount: intValue("premiumReferralCount", data: data) ?? 0,
            routinesCompleted: intValue("routinesCompleted", data: data) ?? 0,
            scansCompleted: intValue("scansCompleted", data: data) ?? 0,
            progressPhotosUploaded: intValue("progressPhotosUploaded", data: data) ?? 0,
            rank: intValue("rank", data: data),
            joinedAt: dateValue("joinedAt", data: data),
            updatedAt: dateValue("updatedAt", data: data),
            eligibleForReward: boolValue("eligibleForReward", data: data) ?? false,
            verificationStatus: stringValue("verificationStatus", data: data) ?? "pending"
        )
    }
    #endif
}

private extension Challenge {
    #if canImport(FirebaseFirestore)
    init?(snapshot: DocumentSnapshot) {
        guard snapshot.exists else { return nil }
        let data = snapshot.data() ?? [:]
        self.init(
            id: snapshot.documentID,
            title: stringValue("title", data: data) ?? "AIscend $100 Challenge",
            startsAt: dateValue("startsAt", data: data) ?? Challenge.currentMonth().startsAt,
            endsAt: dateValue("endsAt", data: data) ?? Challenge.currentMonth().endsAt,
            rewardAmount: intValue("rewardAmount", data: data) ?? 100,
            isActive: boolValue("isActive", data: data) ?? true,
            rules: stringArrayValue("rules", data: data).isEmpty ? ChallengeRules.defaultRules : stringArrayValue("rules", data: data),
            createdAt: dateValue("createdAt", data: data),
            updatedAt: dateValue("updatedAt", data: data)
        )
    }
    #endif
}

private extension ChallengeEvent {
    var firestorePayload: [String: Any] {
        var payload: [String: Any] = [
            "uid": uid,
            "eventType": eventType.rawValue,
            "points": points,
            "challengeId": challengeId,
            "metadata": metadata
        ]

        #if canImport(FirebaseFirestore)
        payload["createdAt"] = FieldValue.serverTimestamp()
        #else
        payload["createdAt"] = createdAt.timeIntervalSince1970
        #endif

        return payload
    }
}

private func stringValue(_ key: String, data: [String: Any]) -> String? {
    (data[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
}

private func stringArrayValue(_ key: String, data: [String: Any]) -> [String] {
    if let values = data[key] as? [String] {
        return values
    }

    if let values = data[key] as? [Any] {
        return values.compactMap { $0 as? String }
    }

    return []
}

private func intValue(_ key: String, data: [String: Any]) -> Int? {
    if let value = data[key] as? Int { return value }
    if let value = data[key] as? NSNumber { return value.intValue }
    if let value = data[key] as? String { return Int(value) }
    return nil
}

private func boolValue(_ key: String, data: [String: Any]) -> Bool? {
    if let value = data[key] as? Bool { return value }
    if let value = data[key] as? NSNumber { return value.boolValue }
    if let value = data[key] as? String {
        switch value.lowercased() {
        case "true", "1", "yes":
            return true
        case "false", "0", "no":
            return false
        default:
            return nil
        }
    }
    return nil
}

private func dateValue(_ key: String, data: [String: Any]) -> Date? {
    guard let raw = data[key] else { return nil }

    #if canImport(FirebaseFirestore)
    if let timestamp = raw as? Timestamp {
        return timestamp.dateValue()
    }
    #endif

    if let date = raw as? Date { return date }
    if let number = raw as? NSNumber { return Date(timeIntervalSince1970: number.doubleValue) }
    if let string = raw as? String {
        if let interval = TimeInterval(string) {
            return Date(timeIntervalSince1970: interval)
        }
        return ISO8601DateFormatter().date(from: string)
    }
    return nil
}
