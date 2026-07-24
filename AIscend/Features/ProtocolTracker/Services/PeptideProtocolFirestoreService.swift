//
//  PeptideProtocolFirestoreService.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

actor PeptideProtocolFirestoreService {
    func getPeptides() async throws -> [PeptideReference] {
        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
            ProtocolTrackerFirestoreCodec.publicCollection(.peptides)
                .order(by: "name")
        )
        return snapshot.documents.map { PeptideReference(id: $0.documentID, data: $0.data()) }
        #else
        return []
        #endif
    }

    func getPeptideById(_ id: String) async throws -> PeptideReference? {
        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return nil
        }

        let snapshot = try await ProtocolTrackerFirestoreCodec.getDocument(
            ProtocolTrackerFirestoreCodec.publicCollection(.peptides).document(id)
        )
        guard let data = snapshot.data() else {
            return nil
        }
        return PeptideReference(id: snapshot.documentID, data: data)
        #else
        return nil
        #endif
    }

    func createProtocol(uid: String, data protocolItem: AIScendProtocol) async throws {
        #if canImport(FirebaseFirestore)
        var payload = protocolItem.firestorePayload()
        payload["createdAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        payload["updatedAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.setData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .protocols).document(protocolItem.id),
            merge: true
        )
        #endif
    }

    func updateProtocol(uid: String, protocolId: String, data: [String: Any]) async throws {
        #if canImport(FirebaseFirestore)
        var payload = data
        payload["updatedAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.updateData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .protocols).document(protocolId)
        )
        #endif
    }

    func updateProtocol(uid: String, protocolItem: AIScendProtocol) async throws {
        #if canImport(FirebaseFirestore)
        var payload = protocolItem.firestorePayload()
        payload["updatedAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.setData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .protocols).document(protocolItem.id),
            merge: true
        )
        #endif
    }

    func deleteProtocol(uid: String, protocolId: String) async throws {
        #if canImport(FirebaseFirestore)
        try await ProtocolTrackerFirestoreCodec.deleteDocument(
            ProtocolTrackerFirestoreCodec.collection(userID: uid, .protocols).document(protocolId)
        )
        #endif
    }

    func logDose(uid: String, data doseLog: DoseLog) async throws {
        #if canImport(FirebaseFirestore)
        var payload = doseLog.firestorePayload()
        payload["type"] = "dose"
        payload["createdAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.setData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .doseLogs).document(doseLog.id),
            merge: true
        )

        let protocolUpdate: [String: Any] = [
            "lastLoggedAt": doseLog.takenAt ?? Date.now,
            "totalLogs": FieldValue.increment(Int64(1)),
            "updatedAt": ProtocolTrackerFirestoreCodec.serverTimestamp
        ]
        try? await ProtocolTrackerFirestoreCodec.updateData(
            protocolUpdate,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .protocols).document(doseLog.protocolId)
        )
        #endif
    }

    func logWellbeing(uid: String, data wellbeingLog: WellbeingLog) async throws {
        #if canImport(FirebaseFirestore)
        var payload = wellbeingLog.firestorePayload()
        payload["createdAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.setData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .doseLogs).document(wellbeingLog.id),
            merge: true
        )
        #endif
    }

    func getUserProtocols(uid: String) async throws -> [AIScendProtocol] {
        #if canImport(FirebaseFirestore)
        let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
            ProtocolTrackerFirestoreCodec.collection(userID: uid, .protocols)
                .order(by: "createdAt", descending: true)
        )
        return snapshot.documents.compactMap { AIScendProtocol(firestoreID: $0.documentID, data: $0.data()) }
        #else
        return []
        #endif
    }

    func getUserLogs(uid: String) async throws -> ([DoseLog], [WellbeingLog]) {
        #if canImport(FirebaseFirestore)
        let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
            ProtocolTrackerFirestoreCodec.collection(userID: uid, .doseLogs)
                .order(by: "createdAt", descending: true)
        )
        let doseLogs = snapshot.documents.compactMap { DoseLog(firestoreID: $0.documentID, data: $0.data()) }
        let wellbeingLogs = snapshot.documents.compactMap { WellbeingLog(firestoreID: $0.documentID, data: $0.data()) }
        return (doseLogs, wellbeingLogs)
        #else
        return ([], [])
        #endif
    }

    func getInventory(uid: String) async throws -> [InventoryItem] {
        #if canImport(FirebaseFirestore)
        let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
            ProtocolTrackerFirestoreCodec.collection(userID: uid, .inventoryItems)
                .order(by: "createdAt", descending: true)
        )
        return snapshot.documents.compactMap { InventoryItem(firestoreID: $0.documentID, data: $0.data()) }
        #else
        return []
        #endif
    }

    func updateInventory(uid: String, itemId: String, data: [String: Any]) async throws {
        #if canImport(FirebaseFirestore)
        var payload = data
        payload["updatedAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.updateData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .inventoryItems).document(itemId)
        )
        #endif
    }

    func updateInventory(uid: String, item: InventoryItem) async throws {
        #if canImport(FirebaseFirestore)
        var payload = item.firestorePayload()
        payload["updatedAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
        try await ProtocolTrackerFirestoreCodec.setData(
            payload,
            on: ProtocolTrackerFirestoreCodec.collection(userID: uid, .inventoryItems).document(item.id),
            merge: true
        )
        #endif
    }
}
