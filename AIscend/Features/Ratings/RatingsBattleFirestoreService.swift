import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

protocol RatingsBattleServiceProtocol: Sendable {
    func authenticatedUserId() async throws -> String
    func loadNextPair(
        excludingRecentUserIds: Set<String>,
        excludingRecentPairKeys: Set<String>
    ) async throws -> RatingsBattlePair?
    func submitVote(_ vote: RatingsBattleVote) async throws -> RatingsVoteReceipt
}

actor RatingsBattleFirestoreService: RatingsBattleServiceProtocol {
    private static let candidatePageSize = 24
    private static let targetPoolSize = 12
    private static let pairHistoryLifetime: TimeInterval = 30 * 24 * 60 * 60
    private static let activeSessionId = "current"

    #if canImport(FirebaseFirestore)
    private var candidatePool: [RatingsBattleCandidate] = []
    private var pageCursors: [String: DocumentSnapshot] = [:]
    private var serverPairHistory: Set<String> = []
    private var pairHistoryLoadedAt: Date?
    #endif

    func authenticatedUserId() async throws -> String {
        #if canImport(FirebaseAuth)
        guard let userId = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty else {
            throw RatingsBattleError.notAuthenticated
        }
        return userId
        #else
        throw RatingsBattleError.firebaseUnavailable
        #endif
    }

    func loadNextPair(
        excludingRecentUserIds: Set<String>,
        excludingRecentPairKeys: Set<String>
    ) async throws -> RatingsBattlePair? {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let raterId = try await authenticatedUserId()
        let database = Firestore.firestore()
        let clock = try await synchronizeServerClock(userId: raterId, database: database)
        try throwIfBlocked(rateData: clock.rateData, now: clock.now)

        let raterSnapshot = try await getDocument(
            database.collection("ratingsProfiles").document(raterId),
            source: .server
        )
        let raterElo = RatingsBattleFirestoreCodec.int(raterSnapshot.data()?["elo"], default: 1000)
        try await refreshPairHistoryIfNeeded(userId: raterId, now: clock.now, database: database)

        candidatePool.removeAll {
            $0.id == raterId || excludingRecentUserIds.contains($0.id)
        }
        if candidatePool.count < Self.targetPoolSize {
            try await refillCandidatePool(
                raterId: raterId,
                raterElo: raterElo,
                excludingRecentUserIds: excludingRecentUserIds,
                database: database
            )
        }
        if candidatePool.count < 2, !excludingRecentUserIds.isEmpty {
            pageCursors.removeAll()
            try await refillCandidatePool(
                raterId: raterId,
                raterElo: raterElo,
                excludingRecentUserIds: [],
                database: database
            )
        }

        let uniqueCandidates = Array(
            Dictionary(grouping: candidatePool, by: \.id)
                .compactMap { $0.value.first }
                .prefix(Self.targetPoolSize)
        )
        guard uniqueCandidates.count >= 2 else { return nil }

        var possiblePairs: [(RatingsBattleCandidate, RatingsBattleCandidate, String, Double)] = []
        for firstIndex in uniqueCandidates.indices {
            for secondIndex in uniqueCandidates.indices where secondIndex > firstIndex {
                let first = uniqueCandidates[firstIndex]
                let second = uniqueCandidates[secondIndex]
                guard first.id != second.id else { continue }
                let key = RatingsEloService.normalizedPairKey(first.id, second.id)
                let eloDistance = Double(abs(first.elo - second.elo))
                let controlledRandomness = Double.random(in: 0...180)
                possiblePairs.append((first, second, key, eloDistance + controlledRandomness))
            }
        }

        let recentKeys = serverPairHistory.union(excludingRecentPairKeys)
        let preferred = possiblePairs.filter { !recentKeys.contains($0.2) }
        guard let selected = (preferred.isEmpty ? possiblePairs : preferred).min(by: { $0.3 < $1.3 }) else {
            return nil
        }

        candidatePool.removeAll { $0.id == selected.0.id || $0.id == selected.1.id }
        let randomized = Bool.random()
        let left = randomized ? selected.0 : selected.1
        let right = randomized ? selected.1 : selected.0
        return RatingsBattlePair(
            id: UUID().uuidString.lowercased(),
            left: left,
            right: right,
            pairKey: selected.2,
            displayedAt: .now
        )
        #else
        throw RatingsBattleError.firebaseUnavailable
        #endif
    }

    func submitVote(_ vote: RatingsBattleVote) async throws -> RatingsVoteReceipt {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let authenticatedId = try await authenticatedUserId()
        guard authenticatedId == vote.raterUserId else { throw RatingsBattleError.invalidSelection }
        let database = Firestore.firestore()
        let clock = try await synchronizeServerClock(userId: authenticatedId, database: database)
        return try await commitVote(vote, authoritativeNow: clock.now, database: database)
        #else
        throw RatingsBattleError.firebaseUnavailable
        #endif
    }
}

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
private extension RatingsBattleFirestoreService {
    struct ServerClock {
        let now: Date
        let rateData: [String: Any]
    }

    func synchronizeServerClock(userId: String, database: Firestore) async throws -> ServerClock {
        let reference = database.collection("ratingsProfiles")
            .document(userId)
            .collection("ratingSessions")
            .document(Self.activeSessionId)
        do {
            try await setData(
                [
                    "userId": userId,
                    "sessionId": Self.activeSessionId,
                    "clockProbeAt": FieldValue.serverTimestamp()
                ],
                on: reference,
                merge: true
            )
            let snapshot = try await getDocument(reference, source: .server)
            let data = snapshot.data() ?? [:]
            guard let timestamp = data["clockProbeAt"] as? Timestamp else {
                throw RatingsBattleError.serverUnavailable
            }
            return ServerClock(now: timestamp.dateValue(), rateData: data)
        } catch let error as RatingsBattleError {
            throw error
        } catch {
            throw RatingsBattleError.offline
        }
    }

    func throwIfBlocked(rateData: [String: Any], now: Date) throws {
        if let blockedUntil = (rateData["rateLimitedUntil"] as? Timestamp)?.dateValue(),
           blockedUntil > now {
            let signals = (rateData["lastAbuseSignals"] as? [String] ?? [])
                .compactMap(RatingsAbuseSignal.init(rawValue:))
            throw RatingsBattleError.rateLimited(until: blockedUntil, signals: signals)
        }
    }

    func refreshPairHistoryIfNeeded(userId: String, now: Date, database: Firestore) async throws {
        if let pairHistoryLoadedAt, now.timeIntervalSince(pairHistoryLoadedAt) < 5 * 60 { return }
        let query = database.collection("ratingsProfiles")
            .document(userId)
            .collection("pairHistory")
            .whereField("expiresAt", isGreaterThan: Timestamp(date: now))
            .order(by: "expiresAt")
            .limit(to: 200)
        let snapshot = try await getDocuments(query, source: .server)
        serverPairHistory = Set(snapshot.documents.map(\.documentID))
        pairHistoryLoadedAt = now
    }

    func refillCandidatePool(
        raterId: String,
        raterElo: Int,
        excludingRecentUserIds: Set<String>,
        database: Firestore
    ) async throws {
        let bands: [(String, ClosedRange<Int>)] = [
            ("150", max(100, raterElo - 150)...max(100, raterElo + 150)),
            ("300", max(100, raterElo - 300)...max(100, raterElo + 300)),
            ("broad", 100...4000)
        ]
        var seen = Set(candidatePool.map(\.id))
        seen.insert(raterId)
        seen.formUnion(excludingRecentUserIds)

        for (key, range) in bands where candidatePool.count < Self.targetPoolSize {
            var query: Query = database.collection("ratingsProfiles")
                .whereField("eligibleForRatings", isEqualTo: true)
                .whereField("isActive", isEqualTo: true)
                .whereField("elo", isGreaterThanOrEqualTo: range.lowerBound)
                .whereField("elo", isLessThanOrEqualTo: range.upperBound)
                .order(by: "elo")
                .limit(to: Self.candidatePageSize)
            if let cursor = pageCursors[key] {
                query = query.start(afterDocument: cursor)
            }

            let page: QuerySnapshot
            do {
                page = try await getDocuments(query, source: .server)
            } catch {
                if key == "broad" { throw RatingsBattleError.serverUnavailable }
                continue
            }
            if let cursor = page.documents.last { pageCursors[key] = cursor }
            if page.documents.isEmpty { pageCursors[key] = nil }

            for document in page.documents.shuffled() {
                guard !seen.contains(document.documentID),
                      let candidate = RatingsBattleFirestoreCodec.candidate(from: document) else {
                    continue
                }
                seen.insert(candidate.id)
                candidatePool.append(candidate)
                if candidatePool.count >= Self.targetPoolSize { break }
            }
        }
    }

    func commitVote(
        _ vote: RatingsBattleVote,
        authoritativeNow: Date,
        database: Firestore
    ) async throws -> RatingsVoteReceipt {
        let comparisonReference = database.collection("ratingsComparisons").document(vote.comparisonId)
        let raterReference = database.collection("ratingsProfiles").document(vote.raterUserId)
        let rateReference = raterReference.collection("ratingSessions").document(Self.activeSessionId)
        let leftReference = database.collection("ratingsProfiles").document(vote.leftUserId)
        let rightReference = database.collection("ratingsProfiles").document(vote.rightUserId)
        let choiceReference = raterReference.collection("choices").document(vote.comparisonId)
        let pairHistoryReference = raterReference.collection("pairHistory").document(vote.pairKey)
        let weekKey = RatingsWeeklyPeriod.id(for: authoritativeNow)

        let result: Any? = try await withCheckedThrowingContinuation { continuation in
            database.runTransaction({ transaction, errorPointer -> Any? in
                do {
                    let existingComparison = try transaction.getDocument(comparisonReference)
                    _ = try transaction.getDocument(raterReference)
                    let rateSnapshot = try transaction.getDocument(rateReference)
                    let leftSnapshot = try transaction.getDocument(leftReference)
                    let rightSnapshot = try transaction.getDocument(rightReference)
                    _ = try transaction.getDocument(pairHistoryReference)

                    let leftData = leftSnapshot.data() ?? [:]
                    let rightData = rightSnapshot.data() ?? [:]
                    let guardFailure = RatingsVoteGuard.validate(
                        vote: vote,
                        comparisonAlreadyExists: existingComparison.exists,
                        leftStillEligible: RatingsBattleFirestoreCodec.isEligible(leftData),
                        rightStillEligible: RatingsBattleFirestoreCodec.isEligible(rightData),
                        currentLeftPhotoId: leftData["activePhotoId"] as? String ?? "",
                        currentRightPhotoId: rightData["activePhotoId"] as? String ?? ""
                    )
                    var rateState = RatingsBattleFirestoreCodec.rateState(
                        from: rateSnapshot.data() ?? [:],
                        now: authoritativeNow
                    )

                    if let guardFailure {
                        let signal = RatingsBattleFirestoreCodec.signal(for: guardFailure)
                        let rejection = RatingsBattleFirestoreCodec.recordInvalidAttempt(
                            signal: signal,
                            state: &rateState,
                            now: authoritativeNow
                        )
                        transaction.setData(
                            RatingsBattleFirestoreCodec.ratePayload(
                                rateState,
                                userId: vote.raterUserId,
                                sessionId: Self.activeSessionId,
                                signals: [signal]
                            ),
                            forDocument: rateReference,
                            merge: true
                        )
                        if existingComparison.exists {
                            transaction.setData(
                                [
                                    "lastRejectedAttemptAt": FieldValue.serverTimestamp(),
                                    "abuseSignals": FieldValue.arrayUnion([signal.rawValue]),
                                    "rejectedAttemptCount": FieldValue.increment(Int64(1))
                                ],
                                forDocument: comparisonReference,
                                merge: true
                            )
                        } else {
                            transaction.setData(
                                RatingsBattleFirestoreCodec.rejectedComparisonPayload(
                                    vote: vote,
                                    reason: guardFailure.rawValue,
                                    signals: [signal]
                                ),
                                forDocument: comparisonReference
                            )
                        }
                        return RatingsBattleFirestoreCodec.outcome(
                            accepted: false,
                            affectedElo: false,
                            signals: [signal],
                            blockedUntil: rejection,
                            nextDelayMilliseconds: 0
                        )
                    }

                    let rateDecision = RatingsRateLimitService.evaluate(
                        state: rateState,
                        side: vote.selectedSide,
                        responseDurationMilliseconds: vote.responseDurationMilliseconds,
                        now: authoritativeNow
                    )
                    transaction.setData(
                        RatingsBattleFirestoreCodec.ratePayload(
                            rateDecision.state,
                            userId: vote.raterUserId,
                            sessionId: Self.activeSessionId,
                            signals: rateDecision.signals
                        ),
                        forDocument: rateReference,
                        merge: true
                    )
                    let winnerIsLeft = vote.selectedUserId == vote.leftUserId
                    let winnerReference = winnerIsLeft ? leftReference : rightReference
                    let loserReference = winnerIsLeft ? rightReference : leftReference
                    let winnerData = winnerIsLeft ? leftData : rightData
                    let loserData = winnerIsLeft ? rightData : leftData
                    let winnerElo = RatingsBattleFirestoreCodec.int(winnerData["elo"], default: 1000)
                    let loserElo = RatingsBattleFirestoreCodec.int(loserData["elo"], default: 1000)
                    let winnerReceived = RatingsBattleFirestoreCodec.int(
                        winnerData["comparisonsReceivedCount"],
                        default: 0
                    )
                    let loserReceived = RatingsBattleFirestoreCodec.int(
                        loserData["comparisonsReceivedCount"],
                        default: 0
                    )
                    let eloUpdate = RatingsEloService.update(
                        winnerElo: winnerElo,
                        loserElo: loserElo,
                        winnerComparisonsReceived: winnerReceived,
                        loserComparisonsReceived: loserReceived
                    )

                    let commonPayload = RatingsBattleFirestoreCodec.acceptedVotePayload(
                        vote: vote,
                        winnerUserId: vote.selectedUserId,
                        loserUserId: winnerIsLeft ? vote.rightUserId : vote.leftUserId,
                        winnerEloBefore: winnerElo,
                        loserEloBefore: loserElo,
                        eloUpdate: eloUpdate,
                        affectedElo: rateDecision.shouldAffectElo,
                        signals: rateDecision.signals
                    )
                    transaction.setData(commonPayload, forDocument: comparisonReference)
                    transaction.setData(commonPayload, forDocument: choiceReference)
                    transaction.setData(
                        [
                            "pairKey": vote.pairKey,
                            "firstUserId": min(vote.leftUserId, vote.rightUserId),
                            "secondUserId": max(vote.leftUserId, vote.rightUserId),
                            "lastComparisonId": vote.comparisonId,
                            "lastShownAt": FieldValue.serverTimestamp(),
                            "expiresAt": Timestamp(date: authoritativeNow.addingTimeInterval(Self.pairHistoryLifetime))
                        ],
                        forDocument: pairHistoryReference,
                        merge: true
                    )

                    transaction.setData(
                        [
                            "userId": vote.raterUserId,
                            "ratingsGivenCount": FieldValue.increment(Int64(1)),
                            "lastRatingGivenComparisonId": vote.comparisonId,
                            "lastRatingGivenAt": FieldValue.serverTimestamp(),
                            "updatedAt": FieldValue.serverTimestamp()
                        ],
                        forDocument: raterReference,
                        merge: true
                    )
                    if rateDecision.shouldAffectElo {
                        transaction.setData(
                            RatingsBattleFirestoreCodec.profileEloPayload(
                                currentData: winnerData,
                                newElo: eloUpdate.winnerRating,
                                didWin: true,
                                eloDelta: eloUpdate.winnerDelta,
                                weeklyPeriodId: weekKey,
                                comparisonId: vote.comparisonId
                            ),
                            forDocument: winnerReference,
                            merge: true
                        )
                        transaction.setData(
                            RatingsBattleFirestoreCodec.profileEloPayload(
                                currentData: loserData,
                                newElo: eloUpdate.loserRating,
                                didWin: false,
                                eloDelta: eloUpdate.loserDelta,
                                weeklyPeriodId: weekKey,
                                comparisonId: vote.comparisonId
                            ),
                            forDocument: loserReference,
                            merge: true
                        )
                    }
                    return RatingsBattleFirestoreCodec.outcome(
                        accepted: true,
                        affectedElo: rateDecision.shouldAffectElo,
                        signals: rateDecision.signals,
                        blockedUntil: rateDecision.blockedUntil,
                        nextDelayMilliseconds: rateDecision.nextDelayMilliseconds
                    )
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }, completion: { result, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: result) }
            })
        }

        guard let payload = result as? [String: Any] else {
            throw RatingsBattleError.serverUnavailable
        }
        let accepted = payload["accepted"] as? Bool ?? false
        let signals = (payload["signals"] as? [String] ?? [])
            .compactMap(RatingsAbuseSignal.init(rawValue:))
        let blockedUntil = (payload["blockedUntil"] as? Timestamp)?.dateValue()
        let affectedElo = payload["affectedElo"] as? Bool ?? false
        let nextDelayMilliseconds = RatingsBattleFirestoreCodec.int(
            payload["nextDelayMilliseconds"],
            default: 0
        )
        if !accepted {
            if let blockedUntil {
                throw RatingsBattleError.rateLimited(until: blockedUntil, signals: signals)
            }
            if signals.contains(.duplicateComparison) { throw RatingsBattleError.duplicateComparison }
            if signals.contains(.stalePair) { throw RatingsBattleError.stalePair }
            throw RatingsBattleError.invalidSelection
        }
        serverPairHistory.insert(vote.pairKey)
        return RatingsVoteReceipt(
            comparisonId: vote.comparisonId,
            accepted: true,
            affectedElo: affectedElo,
            abuseSignals: signals,
            rateLimitedUntil: blockedUntil,
            nextDelayMilliseconds: nextDelayMilliseconds
        )
    }

    func getDocument(_ reference: DocumentReference, source: FirestoreSource) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument(source: source) { snapshot, error in
                if let error { continuation.resume(throwing: error) }
                else if let snapshot { continuation.resume(returning: snapshot) }
                else { continuation.resume(throwing: RatingsBattleError.serverUnavailable) }
            }
        }
    }

    func getDocuments(_ query: Query, source: FirestoreSource) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments(source: source) { snapshot, error in
                if let error { continuation.resume(throwing: error) }
                else if let snapshot { continuation.resume(returning: snapshot) }
                else { continuation.resume(throwing: RatingsBattleError.serverUnavailable) }
            }
        }
    }

    func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }
}

private enum RatingsBattleFirestoreCodec {
    static func candidate(from snapshot: DocumentSnapshot) -> RatingsBattleCandidate? {
        let data = snapshot.data() ?? [:]
        guard isEligible(data),
              let photoId = (data["activePhotoId"] as? String)?.nonempty,
              let urlString = (data["activePhotoURL"] as? String)?.nonempty,
              let imageURL = URL(string: urlString) else {
            return nil
        }
        let elo = int(data["elo"], default: 1000)
        let comparisons = int(
            data["receivedRatingCount"] ?? data["comparisonsReceivedCount"],
            default: 0
        )
        return RatingsBattleCandidate(
            id: snapshot.documentID,
            activePhotoId: photoId,
            imageURL: imageURL,
            elo: elo,
            comparisonsReceived: comparisons,
            league: RatingsEloService.league(for: elo)
        )
    }

    static func isEligible(_ data: [String: Any]) -> Bool {
        data["eligibleForRatings"] as? Bool == true
            && data["isActive"] as? Bool == true
            && (data["activePhotoId"] as? String)?.nonempty != nil
    }

    static func int(_ value: Any?, default defaultValue: Int) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? Int64 { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        return defaultValue
    }

    static func rateState(from data: [String: Any], now: Date) -> RatingsRateLimitState {
        RatingsRateLimitState(
            startedAt: (data["startedAt"] as? Timestamp)?.dateValue() ?? now,
            lastActionAt: (data["lastActionAt"] as? Timestamp)?.dateValue(),
            ratingCount: int(data["ratingCount"], default: 0),
            recentActionTimestamps: (data["recentActionTimestamps"] as? [Timestamp] ?? [])
                .map { $0.dateValue() },
            leftSelectionCount: int(data["leftSelectionCount"], default: 0),
            rightSelectionCount: int(data["rightSelectionCount"], default: 0),
            sameDirectionStreak: int(data["sameDirectionStreak"], default: 0),
            alternatingPatternCount: int(data["alternatingPatternCount"], default: 0),
            averageDecisionTime: double(data["averageDecisionTime"], default: 0),
            suspicionScore: double(data["suspicionScore"], default: 0),
            rateLimitedUntil: (data["rateLimitedUntil"] as? Timestamp)?.dateValue(),
            lastSelectionSide: (data["lastSelectionSide"] as? String)
                .flatMap(RatingsBattleSide.init(rawValue:)),
            dailyWindowStartedAt: (data["dailyWindowStartedAt"] as? Timestamp)?.dateValue() ?? now,
            dailyRatingCount: int(data["dailyRatingCount"], default: 0),
            suspiciousSessionCount: int(data["suspiciousSessionCount"], default: 0),
            duplicateComparisonCount: int(data["duplicateComparisonCount"], default: 0),
            stalePairCount: int(data["stalePairCount"], default: 0)
        )
    }

    static func double(_ value: Any?, default defaultValue: Double) -> Double {
        if let value = value as? Double { return value }
        if let value = value as? NSNumber { return value.doubleValue }
        return defaultValue
    }

    static func signal(for failure: RatingsVoteGuardFailure) -> RatingsAbuseSignal {
        switch failure {
        case .duplicateComparison: .duplicateComparison
        case .stalePhoto, .ineligibleProfile: .stalePair
        case .invalidSelection, .sameUser, .raterIsCandidate: .invalidSelection
        }
    }

    static func recordInvalidAttempt(
        signal: RatingsAbuseSignal,
        state: inout RatingsRateLimitState,
        now: Date
    ) -> Date? {
        switch signal {
        case .duplicateComparison:
            state.duplicateComparisonCount += 1
        case .stalePair:
            state.stalePairCount += 1
        default:
            state.suspicionScore += 15
        }
        let attempts = state.duplicateComparisonCount + state.stalePairCount
        state.suspicionScore += 10
        guard attempts >= 3 else { return nil }
        state.suspiciousSessionCount += 1
        let duration: TimeInterval = attempts >= 10 ? 10 * 60 : 30
        let blockedUntil = now.addingTimeInterval(duration)
        state.rateLimitedUntil = blockedUntil
        return blockedUntil
    }

    static func ratePayload(
        _ state: RatingsRateLimitState,
        userId: String,
        sessionId: String,
        signals: [RatingsAbuseSignal]
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "userId": userId,
            "sessionId": sessionId,
            "startedAt": Timestamp(date: state.startedAt),
            "ratingCount": state.ratingCount,
            "recentActionTimestamps": state.recentActionTimestamps.map(Timestamp.init(date:)),
            "leftSelectionCount": state.leftSelectionCount,
            "rightSelectionCount": state.rightSelectionCount,
            "sameDirectionStreak": state.sameDirectionStreak,
            "alternatingPatternCount": state.alternatingPatternCount,
            "averageDecisionTime": state.averageDecisionTime,
            "suspicionScore": state.suspicionScore,
            "dailyWindowStartedAt": Timestamp(date: state.dailyWindowStartedAt),
            "dailyRatingCount": state.dailyRatingCount,
            "suspiciousSessionCount": state.suspiciousSessionCount,
            "duplicateComparisonCount": state.duplicateComparisonCount,
            "stalePairCount": state.stalePairCount,
            "lastAbuseSignals": signals.map(\.rawValue),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if let lastActionAt = state.lastActionAt {
            payload["lastActionAt"] = Timestamp(date: lastActionAt)
        }
        if let side = state.lastSelectionSide { payload["lastSelectionSide"] = side.rawValue }
        if let blockedUntil = state.rateLimitedUntil {
            payload["rateLimitedUntil"] = Timestamp(date: blockedUntil)
        } else {
            payload["rateLimitedUntil"] = FieldValue.delete()
        }
        return payload
    }

    static func rejectedComparisonPayload(
        vote: RatingsBattleVote,
        reason: String,
        signals: [RatingsAbuseSignal]
    ) -> [String: Any] {
        return [
            "comparisonId": vote.comparisonId,
            "pairKey": vote.pairKey,
            "raterUserId": vote.raterUserId,
            "leftUserId": vote.leftUserId,
            "rightUserId": vote.rightUserId,
            "leftPhotoId": vote.leftPhotoId,
            "rightPhotoId": vote.rightPhotoId,
            "selectedUserId": vote.selectedUserId,
            "selectedSide": vote.selectedSide.rawValue,
            "responseDurationMilliseconds": vote.responseDurationMilliseconds,
            "status": "rejected",
            "rejectionReason": reason,
            "abuseSignals": signals.map(\.rawValue),
            "abuseFlags": signals.map(\.rawValue),
            "affectedElo": false,
            "createdAt": FieldValue.serverTimestamp()
        ]
    }

    static func acceptedVotePayload(
        vote: RatingsBattleVote,
        winnerUserId: String,
        loserUserId: String,
        winnerEloBefore: Int,
        loserEloBefore: Int,
        eloUpdate: RatingsEloUpdate,
        affectedElo: Bool,
        signals: [RatingsAbuseSignal]
    ) -> [String: Any] {
        return [
            "comparisonId": vote.comparisonId,
            "pairKey": vote.pairKey,
            "raterUserId": vote.raterUserId,
            "leftUserId": vote.leftUserId,
            "rightUserId": vote.rightUserId,
            "leftPhotoId": vote.leftPhotoId,
            "rightPhotoId": vote.rightPhotoId,
            "selectedUserId": vote.selectedUserId,
            "selectedSide": vote.selectedSide.rawValue,
            "winnerUserId": winnerUserId,
            "loserUserId": loserUserId,
            "responseDurationMilliseconds": vote.responseDurationMilliseconds,
            "winnerEloBefore": winnerEloBefore,
            "winnerEloAfter": affectedElo ? eloUpdate.winnerRating : winnerEloBefore,
            "loserEloBefore": loserEloBefore,
            "loserEloAfter": affectedElo ? eloUpdate.loserRating : loserEloBefore,
            "status": "accepted",
            "abuseSignals": signals.map(\.rawValue),
            "abuseFlags": signals.map(\.rawValue),
            "affectedElo": affectedElo,
            "createdAt": FieldValue.serverTimestamp()
        ]
    }

    static func profileEloPayload(
        currentData: [String: Any],
        newElo: Int,
        didWin: Bool,
        eloDelta: Int,
        weeklyPeriodId: String,
        comparisonId: String
    ) -> [String: Any] {
        let isCurrentPeriod = currentData["weeklyPeriodId"] as? String == weeklyPeriodId
        let weeklyWins = isCurrentPeriod ? int(currentData["weeklyWins"], default: 0) : 0
        let weeklyLosses = isCurrentPeriod ? int(currentData["weeklyLosses"], default: 0) : 0
        let weeklyEloChange = isCurrentPeriod
            ? int(currentData["weeklyEloChange"], default: 0)
            : 0
        return [
            "elo": newElo,
            "league": RatingsEloService.league(for: newElo).rawValue,
            "comparisonsReceivedCount": FieldValue.increment(Int64(1)),
            "receivedRatingCount": FieldValue.increment(Int64(1)),
            didWin ? "winsCount" : "lossesCount": FieldValue.increment(Int64(1)),
            didWin ? "wins" : "losses": FieldValue.increment(Int64(1)),
            "weeklyPeriodId": weeklyPeriodId,
            "weeklyWins": weeklyWins + (didWin ? 1 : 0),
            "weeklyLosses": weeklyLosses + (didWin ? 0 : 1),
            "weeklyEloChange": weeklyEloChange + eloDelta,
            "lastComparisonId": comparisonId,
            "lastComparedAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]
    }

    static func outcome(
        accepted: Bool,
        affectedElo: Bool,
        signals: [RatingsAbuseSignal],
        blockedUntil: Date?,
        nextDelayMilliseconds: Int
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "accepted": accepted,
            "affectedElo": affectedElo,
            "signals": signals.map(\.rawValue),
            "nextDelayMilliseconds": nextDelayMilliseconds
        ]
        if let blockedUntil { payload["blockedUntil"] = Timestamp(date: blockedUntil) }
        return payload
    }
}

private extension String {
    var nonempty: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
#endif
