//
//  AscensionPlanRepository.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAuth)
  import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
  import FirebaseFirestore
#endif

protocol AscensionPlanPersisting: Sendable {
  func load(userID: String) async -> AscensionPlanSnapshot?
  func save(_ snapshot: AscensionPlanSnapshot) async throws
}

enum AscensionPlanPersistenceError: LocalizedError {
  case encodingFailed
  case missingSnapshot

  var errorDescription: String? {
    switch self {
    case .encodingFailed:
      "Your plan was saved on this device, but its cloud copy could not be prepared."
    case .missingSnapshot: "The saved Ascension Plan could not be read."
    }
  }
}

actor AscensionPlanRepository: AscensionPlanPersisting {
  private static let localKeyPrefix = "aiscend.ascensionPlan.v1"
  private static let remoteDocumentID = "first"

  private let defaults: UserDefaults
  private let encoder: JSONEncoder
  private let decoder: JSONDecoder

  #if canImport(FirebaseFirestore)
    private let firestore: Firestore
  #endif

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    self.encoder = encoder
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    self.decoder = decoder

    #if canImport(FirebaseFirestore)
      firestore = Firestore.firestore()
    #endif
  }

  func load(userID: String) async -> AscensionPlanSnapshot? {
    let normalizedUserID = normalized(userID)
    guard !normalizedUserID.isEmpty else { return nil }
    let local = loadLocal(userID: normalizedUserID)

    #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
      guard Auth.auth().currentUser?.uid == normalizedUserID else {
        return local
      }

      do {
        let document = try await getDocument(planReference(userID: normalizedUserID))
        guard document.exists,
          let json = document.data()?["snapshotJSON"] as? String,
          let data = json.data(using: .utf8),
          let remote = try? decoder.decode(AscensionPlanSnapshot.self, from: data)
        else {
          return local
        }

        let resolved = [local, remote]
          .compactMap { $0 }
          .max { $0.updatedAt < $1.updatedAt }
        if let resolved {
          saveLocal(resolved)
        }
        return resolved
      } catch {
        return local
      }
    #else
      return local
    #endif
  }

  func save(_ snapshot: AscensionPlanSnapshot) async throws {
    saveLocal(snapshot)

    #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
      guard Auth.auth().currentUser?.uid == snapshot.userID else {
        return
      }

      try await ensureRoutineDocument(userID: snapshot.userID)
      try await setData(
        try firestorePayload(snapshot),
        on: planReference(userID: snapshot.userID),
        merge: true
      )
      try await syncRoutineTasks(from: snapshot)
    #endif
  }

  private func localKey(userID: String) -> String {
    "\(Self.localKeyPrefix).\(normalized(userID))"
  }

  private func loadLocal(userID: String) -> AscensionPlanSnapshot? {
    guard let data = defaults.data(forKey: localKey(userID: userID)) else { return nil }
    return try? decoder.decode(AscensionPlanSnapshot.self, from: data)
  }

  private func saveLocal(_ snapshot: AscensionPlanSnapshot) {
    guard let data = try? encoder.encode(snapshot) else { return }
    defaults.set(data, forKey: localKey(userID: snapshot.userID))
  }

  private func normalized(_ value: String) -> String {
    value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  #if canImport(FirebaseFirestore)
    private func firestorePayload(_ snapshot: AscensionPlanSnapshot) throws -> [String: Any] {
      guard let json = String(data: try encoder.encode(snapshot), encoding: .utf8) else {
        throw AscensionPlanPersistenceError.encodingFailed
      }

      var data: [String: Any] = [
        "id": snapshot.id,
        "userId": snapshot.userID,
        "ownerUid": snapshot.userID,
        "sourceScanId": snapshot.sourceScanID,
        "sourceScanType": snapshot.sourceScanType,
        "baselineScore": snapshot.baselineScore,
        "strongestAreaTitle": snapshot.strongestAreaTitle,
        "recommendedGoalId": snapshot.recommendedGoalID,
        "priorities": snapshot.priorities.map(priorityPayload),
        "tasks": snapshot.tasks.map(taskPayload),
        "onboardingStage": snapshot.onboardingStage.rawValue,
        "firstActionCompleted": snapshot.firstActionCompleted,
        "journeyDay": snapshot.journeyDay,
        "journeyDefinitionId": snapshot.journeyDefinitionID,
        "recordedAnalyticsEvents": snapshot.recordedAnalyticsEvents,
        "snapshotJSON": json,
        "schemaVersion": snapshot.schemaVersion,
        "isActive": true,
        "createdAt": snapshot.createdAt,
        "updatedAt": FieldValue.serverTimestamp(),
      ]
      if let selectedGoalID = snapshot.selectedGoalID {
        data["selectedGoalId"] = selectedGoalID
      } else {
        data["selectedGoalId"] = FieldValue.delete()
      }
      if let completedAt = snapshot.completedAt {
        data["completedAt"] = completedAt
      } else {
        data["completedAt"] = FieldValue.delete()
      }
      return data
    }

    private func priorityPayload(_ priority: ImprovementPriority) -> [String: Any] {
      [
        "id": priority.id,
        "category": priority.category.rawValue,
        "title": priority.title,
        "reason": priority.reason,
        "currentScore": priority.currentScore,
        "targetScore": priority.targetScore,
        "priorityScore": priority.priorityScore,
        "estimatedDifficulty": priority.estimatedDifficulty.rawValue,
        "estimatedTimeframe": priority.estimatedTimeframe,
        "recommendedActions": priority.recommendedActions,
        "sourceScanMetric": priority.sourceScanMetric,
      ]
    }

    private func taskPayload(_ task: AscensionRoutineTask) -> [String: Any] {
      var data: [String: Any] = [
        "id": task.id,
        "userId": task.userID,
        "category": task.category.rawValue,
        "title": task.title,
        "shortDescription": task.shortDescription,
        "reason": task.reason,
        "estimatedDuration": task.estimatedDuration,
        "frequency": task.frequency.rawValue,
        "preferredTimeWindow": task.preferredTimeWindow.rawValue,
        "priority": task.priority.rawValue,
        "completionState": task.completionState.rawValue,
        "createdAt": task.createdAt,
        "source": task.source,
        "goalId": task.goalID,
      ]
      if let completedAt = task.completedAt {
        data["completedAt"] = completedAt
      }
      return data
    }

    private func ensureRoutineDocument(userID: String) async throws {
      try await setData(
        [
          "id": userID,
          "uid": userID,
          "uuid": userID,
          "userId": userID,
          "ownerUid": userID,
          "routineId": userID,
          "routineType": "ascension",
          "isActive": true,
          "updatedAt": FieldValue.serverTimestamp(),
        ],
        on: routineReference(userID: userID),
        merge: true
      )
    }

    private func syncRoutineTasks(from snapshot: AscensionPlanSnapshot) async throws {
      for task in AscensionRoutineTaskAdapter.routineTasks(from: snapshot) {
        try await setData(
          task.firestorePayload,
          on: routineReference(userID: snapshot.userID)
            .collection("routineTasks")
            .document(task.id),
          merge: true
        )
      }
    }

    private func routineReference(userID: String) -> DocumentReference {
      firestore.collection("Routines").document(userID)
    }

    private func planReference(userID: String) -> DocumentReference {
      routineReference(userID: userID)
        .collection("ascensionPlans")
        .document(Self.remoteDocumentID)
    }

    private func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool)
      async throws
    {
      try await withCheckedThrowingContinuation {
        (continuation: CheckedContinuation<Void, Error>) in
        reference.setData(data, merge: merge) { error in
          if let error {
            continuation.resume(throwing: error)
          } else {
            continuation.resume(returning: ())
          }
        }
      }
    }

    private func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
      try await withCheckedThrowingContinuation {
        (continuation: CheckedContinuation<DocumentSnapshot, Error>) in
        reference.getDocument { snapshot, error in
          if let error {
            continuation.resume(throwing: error)
          } else if let snapshot {
            continuation.resume(returning: snapshot)
          } else {
            continuation.resume(throwing: AscensionPlanPersistenceError.missingSnapshot)
          }
        }
      }
    }
  #endif
}
