//
//  GrowthTimelineFirestoreRepository.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

protocol GrowthTimelinePaging: Sendable {
    func loadPage(userID: String, cursor: GrowthTimelineCursor?, limit: Int) async throws -> GrowthTimelinePage
}

actor GrowthTimelineFirestoreRepository: GrowthTimelinePaging {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func loadPage(userID: String, cursor: GrowthTimelineCursor?, limit: Int = 40) async throws -> GrowthTimelinePage {
        #if canImport(FirebaseFirestore)
        let safeLimit = min(max(limit, 1), 100)
        var query: Query = firestore.collection(GrowthFirestoreSchema.users)
            .document(userID)
            .collection(GrowthFirestoreSchema.progressEvents)
            .order(by: "occurredAt", descending: true)
            .order(by: FieldPath.documentID(), descending: true)
            .limit(to: safeLimit + 1)
        if let cursor {
            query = query.start(after: [Timestamp(date: cursor.occurredAt), GrowthFirestoreSchema.documentID(for: cursor.eventID)])
        }
        let snapshot = try await query.aiscendGetDocuments()
        let decoded = snapshot.documents.compactMap { document in
            GrowthFirestoreCodec.progressEvent(
                from: document.data(),
                fallbackID: document.documentID,
                fallbackUserID: userID
            )
        }
        let values = Array(decoded.prefix(safeLimit))
        let hasMore = decoded.count > values.count
        let next = hasMore ? values.last.map { GrowthTimelineCursor(occurredAt: $0.occurredAt, eventID: $0.id) } : nil
        return GrowthTimelinePage(events: values, nextCursor: next, hasMore: hasMore)
        #else
        _ = userID
        _ = cursor
        _ = limit
        return GrowthTimelinePage(events: [], nextCursor: nil, hasMore: false)
        #endif
    }
}
