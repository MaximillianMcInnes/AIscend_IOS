//
//  GrowthFirestoreRepository.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum GrowthFirestoreSchema {
    static let users = "Users"
    static let profile = "profile"
    static let profileDocument = "growth"
    static let actions = "growthActions"
    static let plans = "growthPlans"
    static let completions = "growthActionCompletions"
    static let progressEvents = "growthProgressEvents"
    static let habitPlans = "growthHabitPlans"
    static let opportunities = "growthHabitOpportunities"
    static let automaticityCheckIns = "growthAutomaticityCheckIns"
    static let weeklyReports = "growthWeeklyReports"
    static let notificationDecisions = "growthNotificationDecisions"
    static let xpEvents = "growthXPEvents"

    static let userSubcollections = [
        actions, plans, completions, progressEvents, habitPlans, opportunities,
        automaticityCheckIns, weeklyReports, notificationDecisions, xpEvents
    ]

    static func documentID(for value: String) -> String {
        value
            .replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "/", with: "%2F")
    }
}

enum GrowthProfileBootstrapResult: Hashable, Sendable {
    case created
    case defaultedMissingFields(Int)
    case unchanged
}

struct GrowthCompletionWriteResult: Hashable, Sendable {
    let didCreate: Bool
    let totalXP: Int
    let ascendLevel: Int
}

struct GrowthPage<Value: Sendable>: Sendable {
    let values: [Value]
    let nextCursor: String?
}

protocol GrowthSystemRepository: Sendable {
    func bootstrapProfileIfNeeded(_ profile: UserGrowthProfile) async throws -> GrowthProfileBootstrapResult
    func loadProfile(userID: String) async throws -> UserGrowthProfile?
    func saveProfile(_ profile: UserGrowthProfile) async throws
    func saveDailyPlan(_ plan: DailyGrowthPlan, actions: [GrowthAction]) async throws
    func loadDailyPlan(userID: String, dateKey: String) async throws -> DailyGrowthPlan?
    func loadAction(userID: String, actionID: String) async throws -> GrowthAction?
    func recordCompletion(_ completion: GrowthActionCompletion) async throws -> GrowthCompletionWriteResult
    func loadRecentCompletions(userID: String, limit: Int) async throws -> [GrowthActionCompletion]
    func appendProgressEvent(_ event: GrowthProgressEvent) async throws
    func saveHabitPlan(_ plan: GrowthHabitPlan) async throws
    func loadHabitPlans(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthHabitPlan>
    func saveOpportunity(_ opportunity: GrowthHabitOpportunity) async throws
    func loadOpportunities(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthHabitOpportunity>
    func saveAutomaticityCheckIn(_ checkIn: HabitAutomaticityCheckIn) async throws
    func loadAutomaticityCheckIns(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<HabitAutomaticityCheckIn>
    func saveWeeklyReport(_ report: GrowthWeeklyReportRecord) async throws
    func loadWeeklyReports(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthWeeklyReportRecord>
    func saveNotificationDecision(_ decision: GrowthNotificationDecisionRecord) async throws
    func loadNotificationDecisions(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthNotificationDecisionRecord>
    func saveXPEvent(_ event: GrowthXPEvent) async throws
    func loadXPEvents(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthXPEvent>
}

// Backward-compatible defaults keep focused in-memory repositories small while
// the production Firestore repository provides every lifecycle collection.
extension GrowthSystemRepository {
    func saveHabitPlan(_ plan: GrowthHabitPlan) async throws { _ = plan }
    func loadHabitPlans(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthHabitPlan> {
        _ = (userID, limit, cursor); return GrowthPage(values: [], nextCursor: nil)
    }
    func saveOpportunity(_ opportunity: GrowthHabitOpportunity) async throws { _ = opportunity }
    func loadOpportunities(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthHabitOpportunity> {
        _ = (userID, limit, cursor); return GrowthPage(values: [], nextCursor: nil)
    }
    func saveAutomaticityCheckIn(_ checkIn: HabitAutomaticityCheckIn) async throws { _ = checkIn }
    func loadAutomaticityCheckIns(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<HabitAutomaticityCheckIn> {
        _ = (userID, limit, cursor); return GrowthPage(values: [], nextCursor: nil)
    }
    func saveWeeklyReport(_ report: GrowthWeeklyReportRecord) async throws { _ = report }
    func loadWeeklyReports(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthWeeklyReportRecord> {
        _ = (userID, limit, cursor); return GrowthPage(values: [], nextCursor: nil)
    }
    func saveNotificationDecision(_ decision: GrowthNotificationDecisionRecord) async throws { _ = decision }
    func loadNotificationDecisions(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthNotificationDecisionRecord> {
        _ = (userID, limit, cursor); return GrowthPage(values: [], nextCursor: nil)
    }
    func saveXPEvent(_ event: GrowthXPEvent) async throws { _ = event }
    func loadXPEvents(userID: String, limit: Int, cursor: String?) async throws -> GrowthPage<GrowthXPEvent> {
        _ = (userID, limit, cursor); return GrowthPage(values: [], nextCursor: nil)
    }
}

actor FirestoreGrowthSystemRepository: GrowthSystemRepository {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func bootstrapProfileIfNeeded(_ profile: UserGrowthProfile) async throws -> GrowthProfileBootstrapResult {
        #if canImport(FirebaseFirestore)
        let reference = profileReference(userID: profile.userID)
        let incoming = GrowthFirestoreCodec.profilePayload(profile)
        let result: Any? = try await withCheckedThrowingContinuation { continuation in
            firestore.runTransaction({ transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(reference)
                    guard snapshot.exists else {
                        var data = incoming
                        data["createdAt"] = FieldValue.serverTimestamp()
                        data["updatedAt"] = FieldValue.serverTimestamp()
                        transaction.setData(data, forDocument: reference, merge: false)
                        return ["status": "created", "count": data.count]
                    }

                    let existing = snapshot.data() ?? [:]
                    var missing = incoming.filter { existing[$0.key] == nil }
                    for key in ["notificationPreferences", "currentConsistency", "continuity", "extensionData"] {
                        let prior = GrowthFirestoreCodec.map(existing[key])
                        let defaults = GrowthFirestoreCodec.map(incoming[key])
                        guard !defaults.isEmpty else { continue }
                        var repaired = prior
                        for (nestedKey, nestedValue) in defaults where repaired[nestedKey] == nil {
                            repaired[nestedKey] = nestedValue
                        }
                        if repaired.count != prior.count { missing[key] = repaired }
                    }
                    let priorSchema = GrowthFirestoreCodec.int(existing["schemaVersion"]) ?? 0
                    let priorMigration = GrowthFirestoreCodec.int(existing["migrationVersion"]) ?? 0
                    if priorSchema < UserGrowthProfile.schemaVersion {
                        missing["schemaVersion"] = UserGrowthProfile.schemaVersion
                    }
                    if priorMigration < UserGrowthProfile.migrationVersion {
                        missing["migrationVersion"] = UserGrowthProfile.migrationVersion
                        missing["migrationCheckpoint"] = [
                            "id": "growth_semantic_v\(UserGrowthProfile.migrationVersion)",
                            "status": "completed",
                            "previousSchemaVersion": priorSchema,
                            "previousMigrationVersion": priorMigration,
                            "strategy": "non_destructive_defaults_only",
                            "updatedAt": FieldValue.serverTimestamp()
                        ]
                    }
                    if existing["createdAt"] == nil {
                        missing["createdAt"] = FieldValue.serverTimestamp()
                    }
                    guard !missing.isEmpty else {
                        return ["status": "unchanged", "count": 0]
                    }

                    missing["updatedAt"] = FieldValue.serverTimestamp()
                    transaction.setData(missing, forDocument: reference, merge: true)
                    return ["status": "defaulted", "count": missing.count - 1]
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }, completion: { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            })
        }

        let payload = result as? [String: Any]
        switch payload?["status"] as? String {
        case "created": return .created
        case "defaulted": return .defaultedMissingFields(GrowthFirestoreCodec.int(payload?["count"]) ?? 0)
        default: return .unchanged
        }
        #else
        _ = profile
        return .unchanged
        #endif
    }

    func loadProfile(userID: String) async throws -> UserGrowthProfile? {
        #if canImport(FirebaseFirestore)
        let snapshot = try await getDocument(profileReference(userID: userID))
        guard snapshot.exists, let data = snapshot.data() else { return nil }
        return GrowthFirestoreCodec.profile(from: data, fallbackUserID: userID)
        #else
        _ = userID
        return nil
        #endif
    }

    func saveProfile(_ profile: UserGrowthProfile) async throws {
        #if canImport(FirebaseFirestore)
        var data = GrowthFirestoreCodec.profilePayload(profile)
        data["updatedAt"] = FieldValue.serverTimestamp()
        if profile.createdAt == nil {
            data["createdAt"] = FieldValue.serverTimestamp()
        }
        try await setData(data, on: profileReference(userID: profile.userID), merge: true)
        #else
        _ = profile
        #endif
    }

    func saveDailyPlan(_ plan: DailyGrowthPlan, actions: [GrowthAction]) async throws {
        #if canImport(FirebaseFirestore)
        let user = userReference(userID: plan.userID)
        let batch = firestore.batch()

        for action in actions {
            guard action.userID == plan.userID else { continue }
            var data = GrowthFirestoreCodec.actionPayload(action)
            data["updatedAt"] = FieldValue.serverTimestamp()
            let reference = user.collection(GrowthFirestoreSchema.actions)
                .document(GrowthFirestoreSchema.documentID(for: action.id))
            batch.setData(data, forDocument: reference, merge: true)
        }

        var planData = GrowthFirestoreCodec.planPayload(plan)
        planData["generatedAt"] = FieldValue.serverTimestamp()
        planData["updatedAt"] = FieldValue.serverTimestamp()
        let planReference = user.collection(GrowthFirestoreSchema.plans)
            .document(GrowthFirestoreSchema.documentID(for: plan.id))
        batch.setData(planData, forDocument: planReference, merge: true)
        try await commit(batch)
        #else
        _ = plan
        _ = actions
        #endif
    }

    func loadDailyPlan(userID: String, dateKey: String) async throws -> DailyGrowthPlan? {
        #if canImport(FirebaseFirestore)
        let reference = userReference(userID: userID)
            .collection(GrowthFirestoreSchema.plans)
            .document(GrowthFirestoreSchema.documentID(for: dateKey))
        let snapshot = try await getDocument(reference)
        guard snapshot.exists, let data = snapshot.data() else { return nil }
        return GrowthFirestoreCodec.plan(from: data, fallbackID: dateKey, fallbackUserID: userID)
        #else
        _ = userID
        _ = dateKey
        return nil
        #endif
    }

    func loadAction(userID: String, actionID: String) async throws -> GrowthAction? {
        #if canImport(FirebaseFirestore)
        let reference = userReference(userID: userID)
            .collection(GrowthFirestoreSchema.actions)
            .document(GrowthFirestoreSchema.documentID(for: actionID))
        let snapshot = try await getDocument(reference)
        guard snapshot.exists, let data = snapshot.data() else { return nil }
        return GrowthFirestoreCodec.action(from: data, fallbackID: actionID, fallbackUserID: userID)
        #else
        _ = userID
        _ = actionID
        return nil
        #endif
    }

    func recordCompletion(_ completion: GrowthActionCompletion) async throws -> GrowthCompletionWriteResult {
        #if canImport(FirebaseFirestore)
        let user = userReference(userID: completion.userID)
        let completionReference = user.collection(GrowthFirestoreSchema.completions)
            .document(GrowthFirestoreSchema.documentID(for: completion.id))
        let xpEventReference = user.collection(GrowthFirestoreSchema.xpEvents)
            .document(GrowthFirestoreSchema.documentID(for: completion.id))
        let profileReference = user.collection(GrowthFirestoreSchema.profile)
            .document(GrowthFirestoreSchema.profileDocument)
        let planReference = completion.planID.map {
            user.collection(GrowthFirestoreSchema.plans)
                .document(GrowthFirestoreSchema.documentID(for: $0))
        }
        let actionReference = user.collection(GrowthFirestoreSchema.actions)
            .document(GrowthFirestoreSchema.documentID(for: completion.actionID))

        let result: Any? = try await withCheckedThrowingContinuation { continuation in
            firestore.runTransaction({ transaction, errorPointer -> Any? in
                do {
                    let existingCompletion = try transaction.getDocument(completionReference)
                    let profileSnapshot = try transaction.getDocument(profileReference)
                    let actionSnapshot = try transaction.getDocument(actionReference)
                    let planSnapshot = try planReference.map(transaction.getDocument)
                    let currentXP = GrowthFirestoreCodec.int(profileSnapshot.data()?["xp"]) ?? 0
                    let currentLevel = GrowthFirestoreCodec.int(profileSnapshot.data()?["ascendLevel"]) ?? 1

                    guard !existingCompletion.exists else {
                        return ["created": false, "xp": currentXP, "level": currentLevel]
                    }

                    var completionData = GrowthFirestoreCodec.completionPayload(completion)
                    completionData["recordedAt"] = FieldValue.serverTimestamp()
                    transaction.setData(completionData, forDocument: completionReference, merge: false)

                    transaction.setData(
                        GrowthFirestoreCodec.xpEventPayload(
                            GrowthXPEvent(
                                id: completion.id,
                                userID: completion.userID,
                                completionID: completion.id,
                                amount: completion.xpGained,
                                source: completion.outcomeMetadata["source"] ?? "growth_completion",
                                dateKey: completion.dateKey,
                                timeZoneIdentifier: completion.timeZoneIdentifier,
                                occurredAt: completion.timestamp,
                                confirmedAt: nil,
                                schemaVersion: GrowthXPEvent.schemaVersion
                            )
                        ),
                        forDocument: xpEventReference,
                        merge: false
                    )

                    let totalXP = max(currentXP + completion.xpGained, 0)
                    let level = max(XPSystem.level(for: totalXP), 1)
                    let actionData = actionSnapshot.data()
                    let meaningful = GrowthFirestoreCodec.bool(actionData?["isMeaningfulGrowthAction"])
                        ?? GrowthFirestoreCodec.bool(completion.outcomeMetadata["isMeaningfulGrowthAction"])
                        ?? true
                    let countsForContinuity = GrowthFirestoreCodec.bool(actionData?["countsTowardDailyContinuity"])
                        ?? GrowthFirestoreCodec.bool(completion.outcomeMetadata["countsTowardDailyContinuity"])
                        ?? false
                    var newlyQualifiedDay = false

                    if let planReference, let planData = planSnapshot?.data() {
                        var completed = GrowthFirestoreCodec.stringArray(planData["completedActionIDs"])
                        if !completed.contains(completion.actionID) {
                            completed.append(completion.actionID)
                        }
                        let core = Set(GrowthFirestoreCodec.stringArray(planData["coreActionIDs"]))
                        let completedSet = Set(completed)
                        let previousState = GrowthPlanCompletionState(
                            rawValue: GrowthFirestoreCodec.string(planData["completionState"])
                                ?? GrowthPlanCompletionState.notStarted.rawValue
                        )
                        let state: GrowthPlanCompletionState
                        if !core.isEmpty, core.isSubset(of: completedSet) {
                            state = .completed
                        } else if countsForContinuity || previousState == .continuityQualified {
                            state = .continuityQualified
                        } else {
                            state = .inProgress
                        }
                        newlyQualifiedDay = countsForContinuity
                            && previousState != .continuityQualified
                            && previousState != .completed
                        transaction.setData(
                            [
                                "completedActionIDs": completed,
                                "completionState": state.rawValue,
                                "updatedAt": FieldValue.serverTimestamp()
                            ],
                            forDocument: planReference,
                            merge: true
                        )
                    }

                    var consistency = GrowthFirestoreCodec.map(profileSnapshot.data()?["currentConsistency"])
                    let meaningfulTotal = GrowthFirestoreCodec.int(consistency["lifetimeMeaningfulActions"]) ?? 0
                    let qualifiedTotal = GrowthFirestoreCodec.int(consistency["lifetimeQualifiedDays"]) ?? 0
                    consistency["lifetimeMeaningfulActions"] = meaningfulTotal + (meaningful ? 1 : 0)
                    consistency["lifetimeQualifiedDays"] = qualifiedTotal + (newlyQualifiedDay ? 1 : 0)

                    var profileUpdate: [String: Any] = [
                        "userID": completion.userID,
                        "userId": completion.userID,
                        "ownerUid": completion.userID,
                        "xp": totalXP,
                        "ascendLevel": level,
                        "currentConsistency": consistency,
                        "schemaVersion": UserGrowthProfile.schemaVersion,
                        "updatedAt": FieldValue.serverTimestamp()
                    ]
                    if !profileSnapshot.exists {
                        profileUpdate["migrationVersion"] = UserGrowthProfile.migrationVersion
                        profileUpdate["createdAt"] = FieldValue.serverTimestamp()
                    }
                    transaction.setData(profileUpdate, forDocument: profileReference, merge: true)

                    return ["created": true, "xp": totalXP, "level": level]
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }, completion: { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            })
        }

        let payload = result as? [String: Any]
        return GrowthCompletionWriteResult(
            didCreate: GrowthFirestoreCodec.bool(payload?["created"]) ?? false,
            totalXP: GrowthFirestoreCodec.int(payload?["xp"]) ?? 0,
            ascendLevel: GrowthFirestoreCodec.int(payload?["level"]) ?? 1
        )
        #else
        return GrowthCompletionWriteResult(didCreate: true, totalXP: completion.xpGained, ascendLevel: 1)
        #endif
    }

    func loadRecentCompletions(userID: String, limit: Int) async throws -> [GrowthActionCompletion] {
        #if canImport(FirebaseFirestore)
        let safeLimit = min(max(limit, 1), 500)
        let query = userReference(userID: userID)
            .collection(GrowthFirestoreSchema.completions)
            .order(by: "recordedAt", descending: true)
            .limit(to: safeLimit)
        let snapshot = try await getDocuments(query)
        return snapshot.documents.compactMap {
            GrowthFirestoreCodec.completion(
                from: $0.data(),
                fallbackID: $0.documentID,
                fallbackUserID: userID
            )
        }
        #else
        _ = userID
        _ = limit
        return []
        #endif
    }

    func appendProgressEvent(_ event: GrowthProgressEvent) async throws {
        #if canImport(FirebaseFirestore)
        var data = GrowthFirestoreCodec.progressEventPayload(event)
        data["recordedAt"] = FieldValue.serverTimestamp()
        let reference = userReference(userID: event.userID)
            .collection(GrowthFirestoreSchema.progressEvents)
            .document(GrowthFirestoreSchema.documentID(for: event.id))
        try await setData(data, on: reference, merge: false)
        #else
        _ = event
        #endif
    }

    func saveHabitPlan(_ plan: GrowthHabitPlan) async throws {
        try await saveLifecycleValue(plan, userID: plan.userID, id: plan.id, collection: GrowthFirestoreSchema.habitPlans, sortDate: plan.updatedAt)
    }

    func loadHabitPlans(userID: String, limit: Int = 50, cursor: String? = nil) async throws -> GrowthPage<GrowthHabitPlan> {
        try await loadLifecycleValues(userID: userID, collection: GrowthFirestoreSchema.habitPlans, limit: limit, cursor: cursor)
    }

    func saveOpportunity(_ opportunity: GrowthHabitOpportunity) async throws {
        try await saveLifecycleValue(
            opportunity,
            userID: opportunity.userID,
            id: opportunity.id,
            collection: GrowthFirestoreSchema.opportunities,
            sortDate: opportunity.scheduledAt ?? opportunity.completedAt ?? .now
        )
    }

    func loadOpportunities(userID: String, limit: Int = 100, cursor: String? = nil) async throws -> GrowthPage<GrowthHabitOpportunity> {
        try await loadLifecycleValues(userID: userID, collection: GrowthFirestoreSchema.opportunities, limit: limit, cursor: cursor)
    }

    func saveAutomaticityCheckIn(_ checkIn: HabitAutomaticityCheckIn) async throws {
        try await saveLifecycleValue(checkIn, userID: checkIn.userID, id: checkIn.id, collection: GrowthFirestoreSchema.automaticityCheckIns, sortDate: checkIn.recordedAt)
    }

    func loadAutomaticityCheckIns(userID: String, limit: Int = 50, cursor: String? = nil) async throws -> GrowthPage<HabitAutomaticityCheckIn> {
        try await loadLifecycleValues(userID: userID, collection: GrowthFirestoreSchema.automaticityCheckIns, limit: limit, cursor: cursor)
    }

    func saveWeeklyReport(_ report: GrowthWeeklyReportRecord) async throws {
        try await saveLifecycleValue(report, userID: report.userID, id: report.id, collection: GrowthFirestoreSchema.weeklyReports, sortDate: report.generatedAt)
    }

    func loadWeeklyReports(userID: String, limit: Int = 52, cursor: String? = nil) async throws -> GrowthPage<GrowthWeeklyReportRecord> {
        try await loadLifecycleValues(userID: userID, collection: GrowthFirestoreSchema.weeklyReports, limit: limit, cursor: cursor)
    }

    func saveNotificationDecision(_ decision: GrowthNotificationDecisionRecord) async throws {
        try await saveLifecycleValue(decision, userID: decision.userID, id: decision.id, collection: GrowthFirestoreSchema.notificationDecisions, sortDate: decision.decidedAt)
    }

    func loadNotificationDecisions(userID: String, limit: Int = 100, cursor: String? = nil) async throws -> GrowthPage<GrowthNotificationDecisionRecord> {
        try await loadLifecycleValues(userID: userID, collection: GrowthFirestoreSchema.notificationDecisions, limit: limit, cursor: cursor)
    }

    func saveXPEvent(_ event: GrowthXPEvent) async throws {
        try await saveLifecycleValue(event, userID: event.userID, id: event.id, collection: GrowthFirestoreSchema.xpEvents, sortDate: event.occurredAt)
    }

    func loadXPEvents(userID: String, limit: Int = 200, cursor: String? = nil) async throws -> GrowthPage<GrowthXPEvent> {
        try await loadLifecycleValues(userID: userID, collection: GrowthFirestoreSchema.xpEvents, limit: limit, cursor: cursor)
    }

    #if canImport(FirebaseFirestore)
    private func saveLifecycleValue<Value: Encodable>(
        _ value: Value,
        userID: String,
        id: String,
        collection: String,
        sortDate: Date
    ) async throws {
        var data = try GrowthFirestoreCodec.codablePayload(value)
        data["userID"] = userID
        data["userId"] = userID
        data["ownerUid"] = userID
        data["sortTimestamp"] = Timestamp(date: sortDate)
        data["updatedAt"] = FieldValue.serverTimestamp()
        let reference = userReference(userID: userID)
            .collection(collection)
            .document(GrowthFirestoreSchema.documentID(for: id))
        try await setData(data, on: reference, merge: true)
    }

    private func loadLifecycleValues<Value: Decodable & Sendable>(
        userID: String,
        collection: String,
        limit: Int,
        cursor: String?
    ) async throws -> GrowthPage<Value> {
        let reference = userReference(userID: userID).collection(collection)
        var query: Query = reference
            .order(by: "sortTimestamp", descending: true)
            .limit(to: min(max(limit, 1), 500))
        if let cursor {
            let cursorSnapshot = try await getDocument(reference.document(cursor))
            if cursorSnapshot.exists { query = query.start(afterDocument: cursorSnapshot) }
        }
        let snapshot = try await getDocuments(query)
        let values: [Value] = snapshot.documents.compactMap { try? GrowthFirestoreCodec.codableValue(from: $0.data()) }
        return GrowthPage(values: values, nextCursor: snapshot.documents.last?.documentID)
    }

    private func userReference(userID: String) -> DocumentReference {
        firestore.collection(GrowthFirestoreSchema.users).document(userID)
    }

    private func profileReference(userID: String) -> DocumentReference {
        userReference(userID: userID)
            .collection(GrowthFirestoreSchema.profile)
            .document(GrowthFirestoreSchema.profileDocument)
    }

    // Both honour `FirestoreReadPolicy`, so a recent sync can be served from the device.
    private func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await reference.aiscendGetDocument()
    }

    private func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await query.aiscendGetDocuments()
    }

    private func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: ()) }
            }
        }
    }

    private func commit(_ batch: WriteBatch) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            batch.commit { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: ()) }
            }
        }
    }
    #endif
}

enum GrowthFirestoreCodec {
    static func codablePayload<Value: Encodable>(_ value: Value) throws -> [String: Any] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let data = try encoder.encode(value)
        let object = try JSONSerialization.jsonObject(with: data)
        guard let dictionary = object as? [String: Any] else {
            throw NSError(domain: "AIscendGrowthFirestore", code: -3)
        }
        return ["value": dictionary]
    }

    static func codableValue<Value: Decodable>(from data: [String: Any]) throws -> Value {
        let object = map(data["value"])
        let encoded = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(Value.self, from: encoded)
    }

    static func profilePayload(_ value: UserGrowthProfile) -> [String: Any] {
        [
            "userID": value.userID,
            "userId": value.userID,
            "ownerUid": value.userID,
            "primaryGoals": value.primaryGoals.map(goalPayload),
            "secondaryGoals": value.secondaryGoals.map(goalPayload),
            "selectedDomains": value.selectedDomains.map(\.rawValue),
            "preferredRoutineTimes": value.preferredRoutineTimes.map(routineTimePayload),
            "preferredContextualAnchors": value.preferredContextualAnchors.map(anchorPayload),
            "currentGrowthStage": value.currentGrowthStage.rawValue,
            "onboardingComplete": value.onboardingComplete,
            "timeZoneIdentifier": value.timeZoneIdentifier,
            "notificationPreferences": notificationPayload(value.notificationPreferences),
            "difficultyPreference": value.difficultyPreference.rawValue,
            "currentConsistency": consistencyPayload(value.currentConsistency),
            "continuity": continuityPayload(value.continuity),
            "recoveryState": value.recoveryState.rawValue,
            "xp": value.xp,
            "ascendLevel": value.ascendLevel,
            "currentPlan": value.currentPlan.map(planReferencePayload) ?? NSNull(),
            "schemaVersion": value.schemaVersion,
            "migrationVersion": value.migrationVersion,
            "extensionData": value.extensionData
        ]
    }

    static func profile(from data: [String: Any], fallbackUserID: String) -> UserGrowthProfile {
        let notification = map(data["notificationPreferences"])
        let tone = AIScendNotificationTone(rawValue: string(notification["notificationTone"]) ?? "") ?? .motivational
        return UserGrowthProfile(
            userID: string(data["userID"]) ?? string(data["userId"]) ?? fallbackUserID,
            primaryGoals: mapArray(data["primaryGoals"]).map(goal),
            secondaryGoals: mapArray(data["secondaryGoals"]).map(goal),
            selectedDomains: stringArray(data["selectedDomains"]).map(GrowthDomain.init(rawValue:)),
            preferredRoutineTimes: mapArray(data["preferredRoutineTimes"]).compactMap(routineTime),
            preferredContextualAnchors: mapArray(data["preferredContextualAnchors"]).compactMap(anchor),
            currentGrowthStage: GrowthStage(rawValue: string(data["currentGrowthStage"]) ?? GrowthStage.start.rawValue),
            onboardingComplete: bool(data["onboardingComplete"]) ?? false,
            timeZoneIdentifier: string(data["timeZoneIdentifier"]) ?? "UTC",
            notificationPreferences: AIScendNotificationPreferences(
                notificationsEnabled: bool(notification["notificationsEnabled"]) ?? true,
                routineRemindersEnabled: bool(notification["routineRemindersEnabled"]) ?? true,
                streakRemindersEnabled: bool(notification["streakRemindersEnabled"]) ?? true,
                hydrationRemindersEnabled: bool(notification["hydrationRemindersEnabled"]) ?? true,
                dailyPhotoRemindersEnabled: bool(notification["dailyPhotoRemindersEnabled"]) ?? true,
                scanProgressRemindersEnabled: bool(notification["scanProgressRemindersEnabled"]) ?? true,
                comebackRemindersEnabled: bool(notification["comebackRemindersEnabled"]) ?? true,
                protocolTrackingRemindersEnabled: bool(notification["protocolTrackingRemindersEnabled"]) ?? true,
                sleepAccountabilityRemindersEnabled: bool(notification["sleepAccountabilityRemindersEnabled"]) ?? true,
                preferredReminderHour: int(notification["preferredReminderHour"]) ?? 20,
                preferredReminderMinute: int(notification["preferredReminderMinute"]) ?? 30,
                maxNotificationsPerDay: int(notification["maxNotificationsPerDay"]) ?? 2,
                notificationTone: tone,
                hasRequestedPermissionAfterFirstAction: bool(notification["hasRequestedPermissionAfterFirstAction"]) ?? false,
                routineReminderTitle: string(notification["routineReminderTitle"]),
                routineReminderBody: string(notification["routineReminderBody"]),
                lastSyncedAt: date(notification["lastSyncedAt"])
            ),
            difficultyPreference: GrowthDifficulty(rawValue: string(data["difficultyPreference"]) ?? GrowthDifficulty.adaptive.rawValue),
            currentConsistency: consistency(from: map(data["currentConsistency"])),
            continuity: continuity(from: map(data["continuity"])),
            recoveryState: RecoveryState(rawValue: string(data["recoveryState"]) ?? RecoveryState.freshStart.rawValue),
            xp: int(data["xp"]) ?? 0,
            ascendLevel: int(data["ascendLevel"]) ?? 1,
            currentPlan: planReference(from: map(data["currentPlan"])),
            schemaVersion: int(data["schemaVersion"]) ?? 1,
            migrationVersion: int(data["migrationVersion"]) ?? 0,
            createdAt: date(data["createdAt"]),
            updatedAt: date(data["updatedAt"]),
            extensionData: stringMap(data["extensionData"])
        )
    }

    static func actionPayload(_ value: GrowthAction) -> [String: Any] {
        [
            "id": value.id,
            "userID": value.userID,
            "userId": value.userID,
            "ownerUid": value.userID,
            "domain": value.domain.rawValue,
            "title": value.title,
            "description": value.description,
            "estimatedDurationSeconds": value.estimatedDurationSeconds,
            "priority": value.priority.rawValue,
            "difficulty": value.difficulty.rawValue,
            "actionType": value.actionType.rawValue,
            "completionCriteria": criteriaPayload(value.completionCriteria),
            "source": value.source,
            "reason": value.reason,
            "linkedAnalysis": value.linkedAnalysis.map(linkedAnalysisPayload) ?? NSNull(),
            "recurrence": recurrencePayload(value.recurrence),
            "contextAnchor": value.contextAnchor.map(anchorPayload) ?? NSNull(),
            "scheduledWindow": value.scheduledWindow.map(scheduledWindowPayload) ?? NSNull(),
            "minimumVersion": variantPayload(value.minimumVersion),
            "lightVersion": variantPayload(value.lightVersion),
            "fullVersion": variantPayload(value.fullVersion),
            "xpReward": value.xpReward,
            "countsTowardDailyContinuity": value.countsTowardDailyContinuity,
            "isMeaningfulGrowthAction": value.isMeaningfulGrowthAction,
            "isActive": value.isActive,
            "schemaVersion": value.schemaVersion,
            "extensionData": value.extensionData
        ]
    }

    static func action(from data: [String: Any], fallbackID: String, fallbackUserID: String) -> GrowthAction {
        let baseCriteria = criteria(from: map(data["completionCriteria"]))
        let baseDescription = string(data["description"]) ?? ""
        let baseDuration = int(data["estimatedDurationSeconds"]) ?? 0
        return GrowthAction(
            id: string(data["id"]) ?? fallbackID,
            userID: string(data["userID"]) ?? string(data["userId"]) ?? fallbackUserID,
            domain: GrowthDomain(rawValue: string(data["domain"]) ?? "future"),
            title: string(data["title"]) ?? "Growth action",
            description: baseDescription,
            estimatedDurationSeconds: baseDuration,
            priority: GrowthActionPriority(rawValue: int(data["priority"]) ?? 2) ?? .recommended,
            difficulty: GrowthDifficulty(rawValue: string(data["difficulty"]) ?? GrowthDifficulty.adaptive.rawValue),
            actionType: GrowthActionType(rawValue: string(data["actionType"]) ?? GrowthActionType.custom.rawValue),
            completionCriteria: baseCriteria,
            source: string(data["source"]) ?? "unknown",
            reason: string(data["reason"]) ?? "",
            linkedAnalysis: linkedAnalysis(from: map(data["linkedAnalysis"])),
            recurrence: recurrence(from: map(data["recurrence"])),
            contextAnchor: anchor(from: map(data["contextAnchor"])),
            scheduledWindow: scheduledWindow(from: map(data["scheduledWindow"])),
            minimumVersion: variant(from: map(data["minimumVersion"]), fallbackDescription: baseDescription, fallbackDuration: min(baseDuration, 120), fallbackCriteria: baseCriteria),
            lightVersion: variant(from: map(data["lightVersion"]), fallbackDescription: baseDescription, fallbackDuration: baseDuration / 2, fallbackCriteria: baseCriteria),
            fullVersion: variant(from: map(data["fullVersion"]), fallbackDescription: baseDescription, fallbackDuration: baseDuration, fallbackCriteria: baseCriteria),
            xpReward: int(data["xpReward"]) ?? 0,
            countsTowardDailyContinuity: bool(data["countsTowardDailyContinuity"]) ?? false,
            isMeaningfulGrowthAction: bool(data["isMeaningfulGrowthAction"]) ?? true,
            isActive: bool(data["isActive"]) ?? true,
            schemaVersion: int(data["schemaVersion"]) ?? 1,
            extensionData: stringMap(data["extensionData"])
        )
    }

    static func planPayload(_ value: DailyGrowthPlan) -> [String: Any] {
        [
            "id": value.id,
            "dateKey": value.dateKey,
            "userID": value.userID,
            "userId": value.userID,
            "ownerUid": value.userID,
            "timeZoneIdentifier": value.timeZoneIdentifier,
            "generatedActionIDs": value.generatedActionIDs,
            "coreActionIDs": value.coreActionIDs,
            "recommendedActionIDs": value.recommendedActionIDs,
            "optionalActionIDs": value.optionalActionIDs,
            "completedActionIDs": value.completedActionIDs,
            "completionState": value.completionState.rawValue,
            "mode": value.mode.rawValue,
            "generatedBy": value.generatedBy,
            "generationVersion": value.generationVersion,
            "schemaVersion": value.schemaVersion,
            "extensionData": value.extensionData
        ]
    }

    static func plan(from data: [String: Any], fallbackID: String, fallbackUserID: String) -> DailyGrowthPlan {
        DailyGrowthPlan(
            id: string(data["id"]) ?? fallbackID,
            dateKey: string(data["dateKey"]) ?? fallbackID,
            userID: string(data["userID"]) ?? string(data["userId"]) ?? fallbackUserID,
            timeZoneIdentifier: string(data["timeZoneIdentifier"]) ?? "UTC",
            generatedActionIDs: stringArray(data["generatedActionIDs"]),
            coreActionIDs: stringArray(data["coreActionIDs"]),
            recommendedActionIDs: stringArray(data["recommendedActionIDs"]),
            optionalActionIDs: stringArray(data["optionalActionIDs"]),
            completedActionIDs: stringArray(data["completedActionIDs"]),
            completionState: GrowthPlanCompletionState(rawValue: string(data["completionState"]) ?? GrowthPlanCompletionState.notStarted.rawValue),
            mode: GrowthPlanMode(rawValue: string(data["mode"]) ?? GrowthPlanMode.full.rawValue),
            generatedAt: date(data["generatedAt"]),
            generatedBy: string(data["generatedBy"]) ?? "unknown",
            generationVersion: string(data["generationVersion"]) ?? "unknown",
            schemaVersion: int(data["schemaVersion"]) ?? 1,
            extensionData: stringMap(data["extensionData"])
        )
    }

    static func completionPayload(_ value: GrowthActionCompletion) -> [String: Any] {
        var data: [String: Any] = [
            "id": value.id,
            "actionID": value.actionID,
            "userID": value.userID,
            "userId": value.userID,
            "ownerUid": value.userID,
            "dateKey": value.dateKey,
            "timeZoneIdentifier": value.timeZoneIdentifier,
            "timestamp": timestamp(value.timestamp),
            "completionMode": value.completionMode.rawValue,
            "initiatedFromPushNotification": value.initiatedFromPushNotification,
            "initiatedUnprompted": value.initiatedUnprompted,
            "xpGained": value.xpGained,
            "outcomeMetadata": value.outcomeMetadata,
            "schemaVersion": value.schemaVersion
        ]
        data["planID"] = value.planID ?? NSNull()
        data["timeFromAppOpenSeconds"] = value.timeFromAppOpenSeconds ?? NSNull()
        return data
    }

    static func xpEventPayload(_ value: GrowthXPEvent) -> [String: Any] {
        [
            "id": value.id,
            "userID": value.userID,
            "userId": value.userID,
            "ownerUid": value.userID,
            "completionID": value.completionID,
            "amount": value.amount,
            "source": value.source,
            "dateKey": value.dateKey,
            "timeZoneIdentifier": value.timeZoneIdentifier,
            "occurredAt": timestamp(value.occurredAt),
            "confirmedAt": value.confirmedAt.map(timestamp) ?? NSNull(),
            "sortTimestamp": timestamp(value.occurredAt),
            "schemaVersion": value.schemaVersion
        ]
    }

    static func completion(from data: [String: Any], fallbackID: String, fallbackUserID: String) -> GrowthActionCompletion? {
        guard let occurredAt = date(data["timestamp"]) else { return nil }
        return GrowthActionCompletion(
            id: string(data["id"]) ?? fallbackID,
            actionID: string(data["actionID"]) ?? "",
            userID: string(data["userID"]) ?? string(data["userId"]) ?? fallbackUserID,
            planID: string(data["planID"]),
            dateKey: string(data["dateKey"]) ?? "",
            timeZoneIdentifier: string(data["timeZoneIdentifier"]) ?? "UTC",
            timestamp: occurredAt,
            recordedAt: date(data["recordedAt"]),
            completionMode: GrowthActionCompletionMode(rawValue: string(data["completionMode"]) ?? GrowthActionCompletionMode.full.rawValue),
            initiatedFromPushNotification: bool(data["initiatedFromPushNotification"]) ?? false,
            initiatedUnprompted: bool(data["initiatedUnprompted"]) ?? false,
            timeFromAppOpenSeconds: double(data["timeFromAppOpenSeconds"]),
            xpGained: int(data["xpGained"]) ?? 0,
            outcomeMetadata: stringMap(data["outcomeMetadata"]),
            schemaVersion: int(data["schemaVersion"]) ?? 1
        )
    }

    static func progressEventPayload(_ value: GrowthProgressEvent) -> [String: Any] {
        [
            "id": value.id,
            "userID": value.userID,
            "userId": value.userID,
            "ownerUid": value.userID,
            "type": value.type.rawValue,
            "domain": value.domain.rawValue,
            "title": value.title,
            "summary": value.summary,
            "occurredAt": timestamp(value.occurredAt),
            "sourceID": value.sourceID ?? NSNull(),
            "sourceCollection": value.sourceCollection ?? NSNull(),
            "previousValue": value.previousValue ?? NSNull(),
            "currentValue": value.currentValue ?? NSNull(),
            "unit": value.unit ?? NSNull(),
            "mediaStoragePaths": value.mediaStoragePaths,
            "metadata": value.metadata,
            "schemaVersion": value.schemaVersion
        ]
    }

    static func progressEvent(
        from data: [String: Any],
        fallbackID: String,
        fallbackUserID: String
    ) -> GrowthProgressEvent? {
        guard let occurredAt = date(data["occurredAt"]) else { return nil }
        return GrowthProgressEvent(
            id: string(data["id"]) ?? fallbackID,
            userID: string(data["userID"]) ?? string(data["userId"]) ?? fallbackUserID,
            type: GrowthProgressEventType(rawValue: string(data["type"]) ?? "custom"),
            domain: GrowthDomain(rawValue: string(data["domain"]) ?? "custom"),
            title: string(data["title"]) ?? "Progress update",
            summary: string(data["summary"]) ?? "",
            occurredAt: occurredAt,
            recordedAt: date(data["recordedAt"]),
            sourceID: string(data["sourceID"]),
            sourceCollection: string(data["sourceCollection"]),
            previousValue: double(data["previousValue"]),
            currentValue: double(data["currentValue"]),
            unit: string(data["unit"]),
            mediaStoragePaths: stringArray(data["mediaStoragePaths"]),
            metadata: stringMap(data["metadata"]),
            schemaVersion: int(data["schemaVersion"]) ?? 1
        )
    }

    static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? Int64 { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        return nil
    }

    static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        return nil
    }

    static func stringArray(_ value: Any?) -> [String] {
        value as? [String] ?? (value as? [Any])?.compactMap(string) ?? []
    }

    static func string(_ value: Any?) -> String? {
        guard !(value is NSNull) else { return nil }
        return value as? String
    }

    private static func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }

    static func map(_ value: Any?) -> [String: Any] {
        value as? [String: Any] ?? [:]
    }

    private static func mapArray(_ value: Any?) -> [[String: Any]] {
        value as? [[String: Any]] ?? (value as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
    }

    private static func stringMap(_ value: Any?) -> [String: String] {
        value as? [String: String] ?? map(value).compactMapValues(string)
    }

    private static func date(_ value: Any?) -> Date? {
        #if canImport(FirebaseFirestore)
        if let value = value as? Timestamp { return value.dateValue() }
        #endif
        return value as? Date
    }

    private static func timestamp(_ value: Date) -> Any {
        #if canImport(FirebaseFirestore)
        return Timestamp(date: value)
        #else
        return value
        #endif
    }

    private static func goalPayload(_ value: GrowthGoal) -> [String: Any] {
        ["id": value.id, "title": value.title, "domain": value.domain.rawValue, "source": value.source, "metadata": value.metadata]
    }

    private static func goal(from data: [String: Any]) -> GrowthGoal {
        GrowthGoal(
            id: string(data["id"]) ?? UUID().uuidString,
            title: string(data["title"]) ?? "Growth goal",
            domain: GrowthDomain(rawValue: string(data["domain"]) ?? "future"),
            source: string(data["source"]) ?? "unknown",
            metadata: stringMap(data["metadata"])
        )
    }

    private static func routineTimePayload(_ value: GrowthRoutineTimePreference) -> [String: Any] {
        ["id": value.id, "label": value.label, "hour": value.time.hour, "minute": value.time.minute, "weekdayNumbers": value.weekdayNumbers, "isEnabled": value.isEnabled]
    }

    private static func routineTime(from data: [String: Any]) -> GrowthRoutineTimePreference? {
        guard let id = string(data["id"]) else { return nil }
        return GrowthRoutineTimePreference(
            id: id,
            label: string(data["label"]) ?? id,
            time: GrowthClockTime(hour: int(data["hour"]) ?? 7, minute: int(data["minute"]) ?? 0),
            weekdayNumbers: (data["weekdayNumbers"] as? [Int]) ?? [],
            isEnabled: bool(data["isEnabled"]) ?? true
        )
    }

    private static func anchorPayload(_ value: GrowthContextAnchor) -> [String: Any] {
        ["id": value.id, "title": value.title, "detail": value.detail ?? NSNull(), "source": value.source]
    }

    private static func anchor(from data: [String: Any]) -> GrowthContextAnchor? {
        guard let id = string(data["id"]) else { return nil }
        return GrowthContextAnchor(id: id, title: string(data["title"]) ?? id, detail: string(data["detail"]), source: string(data["source"]) ?? "unknown")
    }

    private static func notificationPayload(_ value: AIScendNotificationPreferences) -> [String: Any] {
        var data: [String: Any] = [
            "notificationsEnabled": value.notificationsEnabled,
            "routineRemindersEnabled": value.routineRemindersEnabled,
            "streakRemindersEnabled": value.streakRemindersEnabled,
            "hydrationRemindersEnabled": value.hydrationRemindersEnabled,
            "dailyPhotoRemindersEnabled": value.dailyPhotoRemindersEnabled,
            "scanProgressRemindersEnabled": value.scanProgressRemindersEnabled,
            "comebackRemindersEnabled": value.comebackRemindersEnabled,
            "protocolTrackingRemindersEnabled": value.protocolTrackingRemindersEnabled,
            "sleepAccountabilityRemindersEnabled": value.sleepAccountabilityRemindersEnabled,
            "preferredReminderHour": value.preferredReminderHour,
            "preferredReminderMinute": value.preferredReminderMinute,
            "maxNotificationsPerDay": value.maxNotificationsPerDay,
            "notificationTone": value.notificationTone.rawValue,
            "hasRequestedPermissionAfterFirstAction": value.hasRequestedPermissionAfterFirstAction
        ]
        data["routineReminderTitle"] = value.routineReminderTitle ?? NSNull()
        data["routineReminderBody"] = value.routineReminderBody ?? NSNull()
        if let lastSyncedAt = value.lastSyncedAt { data["lastSyncedAt"] = timestamp(lastSyncedAt) }
        return data
    }

    private static func consistencyPayload(_ value: GrowthConsistencySummary) -> [String: Any] {
        var data: [String: Any] = [
            "sevenDayRate": value.sevenDayRate,
            "thirtyDayRate": value.thirtyDayRate,
            "ninetyDayRate": value.ninetyDayRate,
            "lifetimeQualifiedDays": value.lifetimeQualifiedDays,
            "lifetimeMeaningfulActions": value.lifetimeMeaningfulActions
        ]
        if let lastCalculatedAt = value.lastCalculatedAt { data["lastCalculatedAt"] = timestamp(lastCalculatedAt) }
        return data
    }

    private static func consistency(from data: [String: Any]) -> GrowthConsistencySummary {
        GrowthConsistencySummary(
            sevenDayRate: double(data["sevenDayRate"]) ?? 0,
            thirtyDayRate: double(data["thirtyDayRate"]) ?? 0,
            ninetyDayRate: double(data["ninetyDayRate"]) ?? 0,
            lifetimeQualifiedDays: int(data["lifetimeQualifiedDays"]) ?? 0,
            lifetimeMeaningfulActions: int(data["lifetimeMeaningfulActions"]) ?? 0,
            lastCalculatedAt: date(data["lastCalculatedAt"])
        )
    }

    private static func continuityPayload(_ value: GrowthContinuityInfo) -> [String: Any] {
        var data: [String: Any] = [
            "currentDays": value.currentDays,
            "longestDays": value.longestDays,
            "lastQualifiedDateKey": value.lastQualifiedDateKey ?? NSNull(),
            "graceDaysRemaining": value.graceDaysRemaining
        ]
        if let lastRecoveryAt = value.lastRecoveryAt { data["lastRecoveryAt"] = timestamp(lastRecoveryAt) }
        return data
    }

    private static func continuity(from data: [String: Any]) -> GrowthContinuityInfo {
        GrowthContinuityInfo(
            currentDays: int(data["currentDays"]) ?? 0,
            longestDays: int(data["longestDays"]) ?? 0,
            lastQualifiedDateKey: string(data["lastQualifiedDateKey"]),
            graceDaysRemaining: int(data["graceDaysRemaining"]) ?? 0,
            lastRecoveryAt: date(data["lastRecoveryAt"])
        )
    }

    private static func planReferencePayload(_ value: GrowthPlanReference) -> [String: Any] {
        ["id": value.id, "version": value.version, "dateKey": value.dateKey ?? NSNull(), "sourceCollection": value.sourceCollection]
    }

    private static func planReference(from data: [String: Any]) -> GrowthPlanReference? {
        guard let id = string(data["id"]), let version = string(data["version"]) else { return nil }
        return GrowthPlanReference(id: id, version: version, dateKey: string(data["dateKey"]), sourceCollection: string(data["sourceCollection"]) ?? GrowthFirestoreSchema.plans)
    }

    private static func criteriaPayload(_ value: GrowthCompletionCriteria) -> [String: Any] {
        ["kind": value.kind.rawValue, "targetValue": value.targetValue ?? NSNull(), "unit": value.unit ?? NSNull(), "checklistItemIDs": value.checklistItemIDs, "metadata": value.metadata]
    }

    private static func criteria(from data: [String: Any]) -> GrowthCompletionCriteria {
        GrowthCompletionCriteria(
            kind: GrowthCompletionCriteriaKind(rawValue: string(data["kind"]) ?? GrowthCompletionCriteriaKind.acknowledgement.rawValue),
            targetValue: double(data["targetValue"]),
            unit: string(data["unit"]),
            checklistItemIDs: stringArray(data["checklistItemIDs"]),
            metadata: stringMap(data["metadata"])
        )
    }

    private static func linkedAnalysisPayload(_ value: GrowthLinkedAnalysis) -> [String: Any] {
        ["analysisID": value.analysisID, "analysisType": value.analysisType, "collectionPath": value.collectionPath ?? NSNull(), "metricIDs": value.metricIDs]
    }

    private static func linkedAnalysis(from data: [String: Any]) -> GrowthLinkedAnalysis? {
        guard let id = string(data["analysisID"]) else { return nil }
        return GrowthLinkedAnalysis(analysisID: id, analysisType: string(data["analysisType"]) ?? "unknown", collectionPath: string(data["collectionPath"]), metricIDs: stringArray(data["metricIDs"]))
    }

    private static func recurrencePayload(_ value: GrowthRecurrence) -> [String: Any] {
        ["kind": value.kind.rawValue, "interval": value.interval, "weekdayNumbers": value.weekdayNumbers, "endDateKey": value.endDateKey ?? NSNull()]
    }

    private static func recurrence(from data: [String: Any]) -> GrowthRecurrence {
        GrowthRecurrence(kind: GrowthRecurrenceKind(rawValue: string(data["kind"]) ?? GrowthRecurrenceKind.oneOff.rawValue), interval: max(int(data["interval"]) ?? 1, 1), weekdayNumbers: (data["weekdayNumbers"] as? [Int]) ?? [], endDateKey: string(data["endDateKey"]))
    }

    private static func scheduledWindowPayload(_ value: GrowthScheduledWindow) -> [String: Any] {
        ["start": value.start.map(clockPayload) ?? NSNull(), "end": value.end.map(clockPayload) ?? NSNull(), "timeZoneIdentifier": value.timeZoneIdentifier, "weekdayNumbers": value.weekdayNumbers, "anchorID": value.anchorID ?? NSNull()]
    }

    private static func scheduledWindow(from data: [String: Any]) -> GrowthScheduledWindow? {
        guard !data.isEmpty else { return nil }
        return GrowthScheduledWindow(start: clock(from: map(data["start"])), end: clock(from: map(data["end"])), timeZoneIdentifier: string(data["timeZoneIdentifier"]) ?? "UTC", weekdayNumbers: (data["weekdayNumbers"] as? [Int]) ?? [], anchorID: string(data["anchorID"]))
    }

    private static func clockPayload(_ value: GrowthClockTime) -> [String: Any] {
        ["hour": value.hour, "minute": value.minute]
    }

    private static func clock(from data: [String: Any]) -> GrowthClockTime? {
        guard let hour = int(data["hour"]) else { return nil }
        return GrowthClockTime(hour: hour, minute: int(data["minute"]) ?? 0)
    }

    private static func variantPayload(_ value: GrowthActionVariant) -> [String: Any] {
        ["title": value.title ?? NSNull(), "description": value.description, "estimatedDurationSeconds": value.estimatedDurationSeconds, "completionCriteria": criteriaPayload(value.completionCriteria)]
    }

    private static func variant(from data: [String: Any], fallbackDescription: String, fallbackDuration: Int, fallbackCriteria: GrowthCompletionCriteria) -> GrowthActionVariant {
        guard !data.isEmpty else { return GrowthActionVariant(description: fallbackDescription, estimatedDurationSeconds: fallbackDuration, completionCriteria: fallbackCriteria) }
        return GrowthActionVariant(title: string(data["title"]), description: string(data["description"]) ?? fallbackDescription, estimatedDurationSeconds: int(data["estimatedDurationSeconds"]) ?? fallbackDuration, completionCriteria: criteria(from: map(data["completionCriteria"])))
    }
}
