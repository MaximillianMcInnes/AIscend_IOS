//
//  StyleProfilePersistence.swift
//  AIscend
//

import Foundation
import OSLog

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum StyleProfileLogger {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.AIscend",
        category: "StyleProfile"
    )

    static func event(_ name: String, scanID: String? = nil, error: Error? = nil) {
        if let error {
            logger.error("\(name, privacy: .public) scan_id=\(scanID ?? "none", privacy: .private(mask: .hash)) error=\(error.localizedDescription, privacy: .public)")
        } else {
            logger.debug("\(name, privacy: .public) scan_id=\(scanID ?? "none", privacy: .private(mask: .hash))")
        }
    }
}

protocol PhenotypeRepositoryProtocol: Sendable {
    func saveLatestPhenotype(_ phenotype: UserPhenotype) async throws
    func loadCachedPhenotype() async -> UserPhenotype?
    func loadLatestPhenotype() async throws -> UserPhenotype?
}

protocol StyleRecommendationsRepositoryProtocol: Sendable {
    func saveLatestRecommendations(_ recommendations: StyleRecommendations) async throws
    func loadCachedRecommendations() async -> StyleRecommendations?
    func loadLatestRecommendations() async throws -> StyleRecommendations?
}

protocol StyleProfileRemoteStoreProtocol: Sendable {
    func savePhenotype(_ phenotype: UserPhenotype, userID: String) async throws
    func loadPhenotype(userID: String) async throws -> UserPhenotype?
    func saveRecommendations(_ recommendations: StyleRecommendations, userID: String) async throws
    func loadRecommendations(userID: String) async throws -> StyleRecommendations?
}

actor PhenotypeRepository: PhenotypeRepositoryProtocol {
    private let defaults: UserDefaults
    private let remoteStore: StyleProfileRemoteStoreProtocol
    private let userIDProvider: @Sendable () async -> String?
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        defaults: UserDefaults = .standard,
        remoteStore: StyleProfileRemoteStoreProtocol = FirebaseStyleProfileRemoteStore(),
        userIDProvider: @escaping @Sendable () async -> String? = {
            await StyleProfileAuthentication.currentUserID()
        }
    ) {
        self.defaults = defaults
        self.remoteStore = remoteStore
        self.userIDProvider = userIDProvider
        self.encoder = Self.makeEncoder()
        self.decoder = Self.makeDecoder()
    }

    func saveLatestPhenotype(_ phenotype: UserPhenotype) async throws {
        let cacheKey = await cacheKey()
        if let current = load(UserPhenotype.self, forKey: cacheKey),
           current.scanId != phenotype.scanId,
           current.createdAt > phenotype.createdAt {
            StyleProfileLogger.event("older_phenotype_write_ignored", scanID: phenotype.scanId)
            return
        }
        try save(phenotype, forKey: cacheKey)
        StyleProfileLogger.event("phenotype_saved_locally", scanID: phenotype.scanId)

        guard let userID = await normalizedUserID() else { return }
        do {
            try await remoteStore.savePhenotype(phenotype, userID: userID)
            StyleProfileLogger.event("phenotype_saved_remotely", scanID: phenotype.scanId)
        } catch {
            StyleProfileLogger.event("phenotype_remote_save_failed", scanID: phenotype.scanId, error: error)
            throw error
        }
    }

    func loadCachedPhenotype() async -> UserPhenotype? {
        load(UserPhenotype.self, forKey: await cacheKey())
    }

    func loadLatestPhenotype() async throws -> UserPhenotype? {
        guard let userID = await normalizedUserID() else {
            return await loadCachedPhenotype()
        }
        if let remote = try await remoteStore.loadPhenotype(userID: userID) {
            if let cached = await loadCachedPhenotype(),
               cached.scanId != remote.scanId,
               cached.createdAt > remote.createdAt {
                try? await remoteStore.savePhenotype(cached, userID: userID)
                return cached
            }
            try save(remote, forKey: await cacheKey())
            return remote
        }
        return await loadCachedPhenotype()
    }

    private func normalizedUserID() async -> String? {
        let value = await userIDProvider()?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private func cacheKey() async -> String {
        "aiscend.style.phenotype.\(await normalizedUserID() ?? "guest").v1"
    }

    private func save<T: Encodable>(_ value: T, forKey key: String) throws {
        defaults.set(try encoder.encode(value), forKey: key)
    }

    private func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

actor StyleRecommendationsRepository: StyleRecommendationsRepositoryProtocol {
    private let defaults: UserDefaults
    private let remoteStore: StyleProfileRemoteStoreProtocol
    private let userIDProvider: @Sendable () async -> String?
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        defaults: UserDefaults = .standard,
        remoteStore: StyleProfileRemoteStoreProtocol = FirebaseStyleProfileRemoteStore(),
        userIDProvider: @escaping @Sendable () async -> String? = {
            await StyleProfileAuthentication.currentUserID()
        }
    ) {
        self.defaults = defaults
        self.remoteStore = remoteStore
        self.userIDProvider = userIDProvider
        self.encoder = Self.makeEncoder()
        self.decoder = Self.makeDecoder()
    }

    func saveLatestRecommendations(_ recommendations: StyleRecommendations) async throws {
        let cacheKey = await cacheKey()
        if let current = load(StyleRecommendations.self, forKey: cacheKey),
           shouldKeep(current, insteadOf: recommendations) {
            StyleProfileLogger.event(
                "older_style_recommendation_write_ignored",
                scanID: recommendations.scanId
            )
            return
        }
        try save(recommendations, forKey: cacheKey)

        guard let userID = await normalizedUserID() else {
            StyleProfileLogger.event("style_recommendations_saved", scanID: recommendations.scanId)
            return
        }
        do {
            try await remoteStore.saveRecommendations(recommendations, userID: userID)
            StyleProfileLogger.event("style_recommendations_saved", scanID: recommendations.scanId)
        } catch {
            StyleProfileLogger.event("style_recommendation_generation_failed", scanID: recommendations.scanId, error: error)
            throw error
        }
    }

    func loadCachedRecommendations() async -> StyleRecommendations? {
        let key = await cacheKey()
        var cached = load(StyleRecommendations.self, forKey: key)
        if cached == nil {
            let legacyKey = await cacheKey(version: 2)
            cached = load(StyleRecommendations.self, forKey: legacyKey)
            if let cached {
                try? save(cached, forKey: key)
                defaults.removeObject(forKey: legacyKey)
            }
        }
        if let cached {
            StyleProfileLogger.event("style_recommendations_loaded_from_cache", scanID: cached.scanId)
        }
        return cached
    }

    func loadLatestRecommendations() async throws -> StyleRecommendations? {
        guard let userID = await normalizedUserID() else {
            return await loadCachedRecommendations()
        }
        if let remote = try await remoteStore.loadRecommendations(userID: userID) {
            if let cached = await loadCachedRecommendations(),
               shouldKeep(cached, insteadOf: remote) {
                try? await remoteStore.saveRecommendations(cached, userID: userID)
                return cached
            }
            try save(remote, forKey: await cacheKey())
            return remote
        }
        return await loadCachedRecommendations()
    }

    private func normalizedUserID() async -> String? {
        let value = await userIDProvider()?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private func cacheKey() async -> String {
        await cacheKey(version: 3)
    }

    private func cacheKey(version: Int) async -> String {
        "aiscend.style.recommendations.\(await normalizedUserID() ?? "guest").v\(version)"
    }

    private func shouldKeep(
        _ current: StyleRecommendations,
        insteadOf incoming: StyleRecommendations
    ) -> Bool {
        guard current.scanId != incoming.scanId else { return false }
        let currentDate = current.metadata.sourceScanSavedAt ?? current.generatedAt
        let incomingDate = incoming.metadata.sourceScanSavedAt ?? incoming.generatedAt
        return currentDate > incomingDate
    }

    private func save<T: Encodable>(_ value: T, forKey key: String) throws {
        defaults.set(try encoder.encode(value), forKey: key)
    }

    private func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

enum StyleProfileAuthentication {
    static func currentUserID() async -> String? {
        #if canImport(FirebaseAuth)
        return Auth.auth().currentUser?.uid
        #else
        return nil
        #endif
    }
}

actor FirebaseStyleProfileRemoteStore: StyleProfileRemoteStoreProtocol {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func savePhenotype(_ phenotype: UserPhenotype, userID: String) async throws {
        #if canImport(FirebaseFirestore)
        try await save(
            phenotype,
            document: profileDocument(userID: userID, name: "phenotype")
        )
        #endif
    }

    func loadPhenotype(userID: String) async throws -> UserPhenotype? {
        #if canImport(FirebaseFirestore)
        return try await load(UserPhenotype.self, document: profileDocument(userID: userID, name: "phenotype"))
        #else
        return nil
        #endif
    }

    func saveRecommendations(_ recommendations: StyleRecommendations, userID: String) async throws {
        #if canImport(FirebaseFirestore)
        try await saveRecommendations(
            recommendations,
            userID: userID,
            document: profileDocument(userID: userID, name: "styleRecommendations")
        )
        #endif
    }

    func loadRecommendations(userID: String) async throws -> StyleRecommendations? {
        #if canImport(FirebaseFirestore)
        return try await load(
            StyleRecommendations.self,
            document: profileDocument(userID: userID, name: "styleRecommendations")
        )
        #else
        return nil
        #endif
    }
}

#if canImport(FirebaseFirestore)
private extension FirebaseStyleProfileRemoteStore {
    func profileDocument(userID: String, name: String) -> DocumentReference {
        firestore.collection("Users").document(userID).collection("profile").document(name)
    }

    func save<T: Encodable>(_ value: T, document: DocumentReference) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(value)
        guard var dictionary = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
            throw StyleProfilePersistenceError.malformedDocument
        }
        dictionary["updatedAt"] = FieldValue.serverTimestamp()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            document.setData(dictionary) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func saveRecommendations(
        _ recommendations: StyleRecommendations,
        userID: String,
        document: DocumentReference
    ) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(recommendations)
        guard var dictionary = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
            throw StyleProfilePersistenceError.malformedDocument
        }
        dictionary["schemaVersion"] = 3
        dictionary["recordType"] = "styleRecommendation"
        dictionary["sourceScanId"] = recommendations.scanId
        dictionary["ownerUserId"] = userID
        dictionary["engineVersion"] = recommendations.metadata.engineVersion
        dictionary["sourceScanSavedAt"] = recommendations.metadata.sourceScanSavedAt.map {
            Timestamp(date: $0)
        } ?? NSNull()
        dictionary["updatedAt"] = FieldValue.serverTimestamp()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            document.setData(dictionary) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func load<T: Decodable>(_ type: T.Type, document: DocumentReference) async throws -> T? {
        let data: [String: Any]? = try await withCheckedThrowingContinuation { continuation in
            document.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: snapshot?.data())
                }
            }
        }
        guard var data else { return nil }
        data.removeValue(forKey: "updatedAt")
        data.removeValue(forKey: "schemaVersion")
        data.removeValue(forKey: "recordType")
        data.removeValue(forKey: "sourceScanId")
        data.removeValue(forKey: "ownerUserId")
        data.removeValue(forKey: "engineVersion")
        data.removeValue(forKey: "sourceScanSavedAt")
        let encoded = try JSONSerialization.data(withJSONObject: data)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: encoded)
    }
}
#endif

enum StyleProfilePersistenceError: LocalizedError {
    case malformedDocument

    var errorDescription: String? {
        "The saved style profile could not be decoded."
    }
}
