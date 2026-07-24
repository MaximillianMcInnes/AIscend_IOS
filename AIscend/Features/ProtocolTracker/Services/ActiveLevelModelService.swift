//
//  ActiveLevelModelService.swift
//  AIscend
//

import Foundation

struct ActiveLevelModelService {
    func fetchLevelModels(userID: String?) async -> [LevelModel] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .levelModels)
                    .order(by: "generatedAt", descending: true)
            )
            return snapshot.documents.compactMap { LevelModel(firestoreID: $0.documentID, data: $0.data()) }
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func saveLevelModel(_ model: LevelModel, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                model.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .levelModels).document(model.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }
}
