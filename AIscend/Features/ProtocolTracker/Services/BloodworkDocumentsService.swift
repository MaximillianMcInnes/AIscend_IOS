//
//  BloodworkDocumentsService.swift
//  AIscend
//

import Foundation

struct BloodworkDocumentsService {
    func fetchBloodTests(userID: String?) async -> [BloodTest] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .bloodTests)
                    .order(by: "testDate", descending: true)
            )
            let tests = snapshot.documents.compactMap { BloodTest(firestoreID: $0.documentID, data: $0.data()) }
            return tests
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func fetchBloodworkResults(userID: String?) async -> [BloodworkResult] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .bloodworkResults)
                    .order(by: "testDate", descending: true)
            )
            let results = snapshot.documents.compactMap { BloodworkResult(firestoreID: $0.documentID, data: $0.data()) }
            return results
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func fetchDocuments(userID: String?) async -> [ProtocolTrackerDocument] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .documents)
                    .order(by: "uploadedAt", descending: true)
            )
            let documents = snapshot.documents.compactMap { ProtocolTrackerDocument(firestoreID: $0.documentID, data: $0.data()) }
            return documents
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func storeDocumentMetadata(_ document: ProtocolTrackerDocument, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                document.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .documents).document(document.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    func storeBloodworkManualEntry(_ result: BloodworkResult, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                result.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .bloodworkResults).document(result.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    func storeBloodTest(_ test: BloodTest, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                test.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .bloodTests).document(test.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    func deleteBloodTest(_ test: BloodTest, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.deleteDocument(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .bloodTests).document(test.id)
            )
        } catch {
            return
        }
        #endif
    }

    func status(value: Double, rangeLow: Double?, rangeHigh: Double?) -> BloodworkStatus {
        guard let rangeLow, let rangeHigh else {
            return .flaggedForReview
        }

        if value < rangeLow {
            return .low
        }

        if value > rangeHigh {
            return .high
        }

        return .normal
    }
}
