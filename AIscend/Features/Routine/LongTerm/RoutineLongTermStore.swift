//
//  RoutineLongTermStore.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class RoutineLongTermStore: ObservableObject {
    @Published private(set) var summary: RoutineHistorySummary
    @Published private(set) var latestMilestones: [LongTermMilestone] = []

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var namespace: String
    private var authenticatedUserID: String?

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        authenticatedUserID = Self.normalized(userID)
        namespace = Self.namespace(userID)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
        summary = Self.load(defaults: defaults, decoder: decoder, namespace: namespace)
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let nextID = Self.normalized(userID)
        let nextNamespace = Self.namespace(nextID)
        guard nextNamespace != namespace else { return }
        authenticatedUserID = nextID
        namespace = nextNamespace
        summary = Self.load(defaults: defaults, decoder: decoder, namespace: namespace)
        latestMilestones = []
    }

    func ingest(
        days: [RoutineDayState],
        journeyDay: Int,
        longestStreak: Int,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        var next = RoutineHistoryService().summary(
            from: days,
            previous: summary,
            longestStreak: longestStreak,
            calendar: calendar
        )
        let milestones = LongTermMilestoneService().newlyReached(
            in: next,
            journeyDay: journeyDay,
            now: now
        )
        next.achievedMilestoneIDs.formUnion(milestones.map(\.id))
        summary = next
        latestMilestones = milestones
        persist()
        syncToCloud()
    }

    func dismissMilestones() {
        latestMilestones = []
    }

    private func persist() {
        guard let data = try? encoder.encode(summary) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func syncToCloud() {
        guard let authenticatedUserID else { return }
        let snapshot = summary
        Task {
            #if canImport(FirebaseFirestore)
            var payload: [String: Any] = [
                "userId": authenticatedUserID,
                "ownerUid": authenticatedUserID,
                "activeDays": snapshot.activeDays,
                "meaningfulActions": snapshot.meaningfulActions,
                "scheduledActions": snapshot.scheduledActions,
                "qualifiedDays": snapshot.qualifiedDays,
                "longestStreak": snapshot.longestStreak,
                "achievedMilestoneIds": Array(snapshot.achievedMilestoneIDs).sorted(),
                "recentDays": snapshot.recentDays.map { day in
                    [
                        "dateKey": day.dateKey,
                        "active": day.active,
                        "meaningfulActions": day.meaningfulActions,
                        "scheduledActions": day.scheduledActions,
                        "qualified": day.qualified
                    ] as [String: Any]
                },
                "schemaVersion": snapshot.schemaVersion,
                "updatedAt": FieldValue.serverTimestamp()
            ]
            if let firstActivityAt = snapshot.firstActivityAt {
                payload["firstActivityAt"] = Timestamp(date: firstActivityAt)
            }
            if let lastActivityAt = snapshot.lastActivityAt {
                payload["lastActivityAt"] = Timestamp(date: lastActivityAt)
            }
            try? await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, Error>) in
                Firestore.firestore()
                    .collection("Routines")
                    .document(authenticatedUserID)
                    .collection("longTerm")
                    .document("state")
                    .setData(payload, merge: true) { error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume(returning: ()) }
                    }
            }
            #else
            _ = snapshot
            #endif
        }
    }

    private var storageKey: String { "aiscend.routineLongTerm.v1.\(namespace)" }

    private static func load(
        defaults: UserDefaults,
        decoder: JSONDecoder,
        namespace: String
    ) -> RoutineHistorySummary {
        guard let data = defaults.data(forKey: "aiscend.routineLongTerm.v1.\(namespace)"),
              let value = try? decoder.decode(RoutineHistorySummary.self, from: data) else {
            return .empty
        }
        return value
    }

    private static func namespace(_ userID: String?) -> String {
        normalized(userID) ?? "guest"
    }

    private static func normalized(_ userID: String?) -> String? {
        let value = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }
}
