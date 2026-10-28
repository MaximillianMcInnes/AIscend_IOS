import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

protocol RatingsLeaderboardFirestoreServiceProtocol: Sendable {
    func loadPage(tab: RatingsLeaderboardTab, reset: Bool) async throws -> RatingsFirestoreLeaderboardPage
    func loadCurrentUserRanking() async throws -> RatingsCurrentUserRanking
}

actor RatingsLeaderboardFirestoreService: RatingsLeaderboardFirestoreServiceProtocol {
    private static let pageSize = 25

    #if canImport(FirebaseFirestore)
    private var cursors: [RatingsLeaderboardTab: DocumentSnapshot] = [:]
    private var loadedCounts: [RatingsLeaderboardTab: Int] = [:]
    #endif

    func loadPage(tab: RatingsLeaderboardTab, reset: Bool) async throws -> RatingsFirestoreLeaderboardPage {
        guard RatingsFeatureAvailability.rankingsEnabled else { throw RatingsError.configuration }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let userId = try authenticatedUserId()
        let database = Firestore.firestore()
        let ownSnapshot = try await getDocument(
            database.collection("ratingsProfiles").document(userId),
            source: .server
        )
        let ownElo = RatingsLeaderboardCodec.int(ownSnapshot.data()?["elo"], default: 1_000)
        let ownLeague = RatingsLeagueConfiguration.standard.league(for: ownElo)
        if reset {
            cursors[tab] = nil
            loadedCounts[tab] = 0
        }

        var query = baseEligibleQuery(database: database)
        switch tab {
        case .global:
            query = query.order(by: "elo", descending: true)
        case .myLeague:
            query = query
                .whereField("league", isEqualTo: ownLeague.rawValue)
                .order(by: "elo", descending: true)
        case .weeklyMovers:
            query = query
                .whereField(
                    "weeklyPeriodId",
                    isEqualTo: RatingsWeeklyPeriod.id(for: .now)
                )
                .order(by: "weeklyEloChange", descending: true)
                .order(by: "elo", descending: true)
        }
        query = query.limit(to: Self.pageSize)
        if let cursor = cursors[tab] {
            query = query.start(afterDocument: cursor)
        }

        let snapshot = try await getDocuments(query, source: .server)
        let startingRank = (loadedCounts[tab] ?? 0) + 1
        let profiles = snapshot.documents.enumerated().compactMap { index, document in
            RatingsLeaderboardCodec.profile(
                from: document,
                rank: startingRank + index
            )
        }
        if let cursor = snapshot.documents.last {
            cursors[tab] = cursor
        }
        loadedCounts[tab] = (loadedCounts[tab] ?? 0) + snapshot.documents.count
        return RatingsFirestoreLeaderboardPage(
            profiles: profiles,
            hasMore: snapshot.documents.count == Self.pageSize
        )
        #else
        throw RatingsBattleError.firebaseUnavailable
        #endif
    }

    func loadCurrentUserRanking() async throws -> RatingsCurrentUserRanking {
        guard RatingsFeatureAvailability.rankingsEnabled else { throw RatingsError.configuration }
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let userId = try authenticatedUserId()
        let database = Firestore.firestore()
        let reference = database.collection("ratingsProfiles").document(userId)
        let snapshot = try await getDocument(reference, source: .server)
        guard snapshot.exists else { throw RatingsBattleError.noCandidates }
        let data = snapshot.data() ?? [:]
        let elo = RatingsLeaderboardCodec.int(data["elo"], default: 1_000)
        let league = RatingsLeagueConfiguration.standard.league(for: elo)
        let ratingsReceived = RatingsLeaderboardCodec.receivedCount(data)
        let base = baseEligibleQuery(database: database)

        async let globalCountSnapshot = base
            .whereField("elo", isGreaterThan: elo)
            .count
            .getAggregation(source: .server)
        async let leagueCountSnapshot = base
            .whereField("league", isEqualTo: league.rawValue)
            .whereField("elo", isGreaterThan: elo)
            .count
            .getAggregation(source: .server)

        let globalRank = (try await globalCountSnapshot.count).intValue + 1
        let leagueRank = (try await leagueCountSnapshot.count).intValue + 1
        let currentPeriod = RatingsWeeklyPeriod.id(for: .now)
        return RatingsCurrentUserRanking(
            userId: userId,
            displayName: RatingsLeaderboardCodec.displayName(data),
            photoURL: RatingsLeaderboardCodec.photoURL(data),
            elo: elo,
            league: league,
            globalRank: globalRank,
            leagueRank: leagueRank,
            ratingsReceived: ratingsReceived,
            weeklyEloChange: data["weeklyPeriodId"] as? String == currentPeriod
                ? RatingsLeaderboardCodec.int(data["weeklyEloChange"], default: 0)
                : 0,
            isProvisional: ratingsReceived < 20,
            progress: RatingsLeagueConfiguration.standard.progress(for: elo)
        )
        #else
        throw RatingsBattleError.firebaseUnavailable
        #endif
    }
}

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
private extension RatingsLeaderboardFirestoreService {
    func authenticatedUserId() throws -> String {
        guard let userId = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty else {
            throw RatingsBattleError.notAuthenticated
        }
        return userId
    }

    func baseEligibleQuery(database: Firestore) -> Query {
        database.collection("ratingsProfiles")
            .whereField("eligibleForRatings", isEqualTo: true)
            .whereField("isActive", isEqualTo: true)
    }

    func getDocument(
        _ reference: DocumentReference,
        source: FirestoreSource
    ) async throws -> DocumentSnapshot {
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
}

private enum RatingsLeaderboardCodec {
    static func profile(
        from document: DocumentSnapshot,
        rank: Int
    ) -> RatingsLeaderboardProfile? {
        let data = document.data() ?? [:]
        guard data["eligibleForRatings"] as? Bool == true,
              data["isActive"] as? Bool == true,
              (data["activePhotoId"] as? String)?.isEmpty == false,
              let photoURL = photoURL(data) else {
            return nil
        }
        let elo = int(data["elo"], default: 1_000)
        let received = receivedCount(data)
        let currentPeriod = RatingsWeeklyPeriod.id(for: .now)
        return RatingsLeaderboardProfile(
            id: document.documentID,
            rank: rank,
            photoURL: photoURL,
            displayName: displayName(data),
            elo: elo,
            league: RatingsLeagueConfiguration.standard.league(for: elo),
            isProvisional: received < 20,
            weeklyEloChange: data["weeklyPeriodId"] as? String == currentPeriod
                ? int(data["weeklyEloChange"], default: 0)
                : 0,
            ratingsReceived: received
        )
    }

    static func int(_ value: Any?, default defaultValue: Int) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? Int64 { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        return defaultValue
    }

    static func receivedCount(_ data: [String: Any]) -> Int {
        int(
            data["receivedRatingCount"] ?? data["comparisonsReceivedCount"],
            default: 0
        )
    }

    static func displayName(_ data: [String: Any]) -> String {
        let value = (data["displayName"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value! : "AIscend Member"
    }

    static func photoURL(_ data: [String: Any]) -> URL? {
        (data["activePhotoURL"] as? String).flatMap(URL.init(string:))
    }
}
#endif
