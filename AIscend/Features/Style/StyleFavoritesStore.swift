//
//  StyleFavoritesStore.swift
//  AIscend
//

import Combine
import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

struct StyleFavoritesSnapshot: Codable, Equatable, Sendable {
    var colors: [StyleColorSwatch]
    var formulas: [StyleOutfitFormula]
    var modifiedAt: Date

    static let empty = StyleFavoritesSnapshot(colors: [], formulas: [], modifiedAt: .distantPast)

    init(
        colors: [StyleColorSwatch],
        formulas: [StyleOutfitFormula],
        modifiedAt: Date = .distantPast
    ) {
        self.colors = colors
        self.formulas = formulas
        self.modifiedAt = modifiedAt
    }

    private enum CodingKeys: String, CodingKey {
        case colors
        case formulas
        case modifiedAt = "modified_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        colors = try container.decodeIfPresent([StyleColorSwatch].self, forKey: .colors) ?? []
        formulas = try container.decodeIfPresent([StyleOutfitFormula].self, forKey: .formulas) ?? []
        modifiedAt = try container.decodeIfPresent(Date.self, forKey: .modifiedAt) ?? .distantPast
        normalize()
    }

    mutating func normalize() {
        colors = Self.unique(colors, id: \.id)
        formulas = Self.unique(formulas, id: \.id)
    }

    private static func unique<T>(_ values: [T], id: KeyPath<T, String>) -> [T] {
        var seen = Set<String>()
        return values.filter { seen.insert($0[keyPath: id]).inserted }
    }
}

protocol StyleFavoritesRepositoryProtocol: Sendable {
    func load() async -> StyleFavoritesSnapshot
    func save(_ snapshot: StyleFavoritesSnapshot) async throws
}

actor StyleFavoritesRepository: StyleFavoritesRepositoryProtocol {
    private let defaults: UserDefaults
    private let userIDProvider: @Sendable () async -> String?
    private let remote: StyleFavoritesRemoteStoreProtocol

    init(
        defaults: UserDefaults = .standard,
        remote: StyleFavoritesRemoteStoreProtocol = FirebaseStyleFavoritesRemoteStore(),
        userIDProvider: @escaping @Sendable () async -> String? = {
            await StyleProfileAuthentication.currentUserID()
        }
    ) {
        self.defaults = defaults
        self.remote = remote
        self.userIDProvider = userIDProvider
    }

    func load() async -> StyleFavoritesSnapshot {
        let key = await cacheKey()
        var local = loadLocal(forKey: key)
        if let userID = await normalizedUserID(),
           let cloud = try? await remote.load(userID: userID) {
            if local.modifiedAt == .distantPast, cloud.modifiedAt == .distantPast {
                local.colors.append(contentsOf: cloud.colors)
                local.formulas.append(contentsOf: cloud.formulas)
                local.normalize()
            } else if cloud.modifiedAt > local.modifiedAt {
                local = cloud
            } else if local.modifiedAt > cloud.modifiedAt {
                try? await remote.save(local, userID: userID)
            }
            try? saveLocal(local, forKey: key)
        }
        return local
    }

    func save(_ snapshot: StyleFavoritesSnapshot) async throws {
        var normalized = snapshot
        normalized.normalize()
        normalized.modifiedAt = .now
        try saveLocal(normalized, forKey: await cacheKey())
        guard let userID = await normalizedUserID() else { return }
        try await remote.save(normalized, userID: userID)
    }

    private func normalizedUserID() async -> String? {
        let value = await userIDProvider()?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private func cacheKey() async -> String {
        let identity = await normalizedUserID() ?? "guest"
        let current = "aiscend.style.favorites.\(identity).v2"
        let legacy = "aiscend.style.favorites.\(identity).v1"
        if defaults.data(forKey: current) == nil,
           let legacyData = defaults.data(forKey: legacy) {
            defaults.set(legacyData, forKey: current)
            defaults.removeObject(forKey: legacy)
        }
        return current
    }

    private func loadLocal(forKey key: String) -> StyleFavoritesSnapshot {
        guard let data = defaults.data(forKey: key) else {
            return .empty
        }
        return (try? Self.decoder.decode(StyleFavoritesSnapshot.self, from: data)) ?? .empty
    }

    private func saveLocal(_ snapshot: StyleFavoritesSnapshot, forKey key: String) throws {
        defaults.set(try Self.encoder.encode(snapshot), forKey: key)
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()
}

protocol StyleFavoritesRemoteStoreProtocol: Sendable {
    func load(userID: String) async throws -> StyleFavoritesSnapshot?
    func save(_ snapshot: StyleFavoritesSnapshot, userID: String) async throws
}

actor FirebaseStyleFavoritesRemoteStore: StyleFavoritesRemoteStoreProtocol {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func load(userID: String) async throws -> StyleFavoritesSnapshot? {
        #if canImport(FirebaseFirestore)
        let document = profileDocument(userID: userID)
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
        let encoded = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(StyleFavoritesSnapshot.self, from: encoded)
        #else
        return nil
        #endif
    }

    func save(_ snapshot: StyleFavoritesSnapshot, userID: String) async throws {
        #if canImport(FirebaseFirestore)
        let encoded = try JSONEncoder().encode(snapshot)
        guard var dictionary = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
            throw StyleProfilePersistenceError.malformedDocument
        }
        dictionary["schemaVersion"] = 2
        dictionary["recordType"] = "styleFavorites"
        dictionary["updatedAt"] = FieldValue.serverTimestamp()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            profileDocument(userID: userID).setData(dictionary) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        #endif
    }

    #if canImport(FirebaseFirestore)
    private func profileDocument(userID: String) -> DocumentReference {
        firestore.collection("Users").document(userID).collection("profile").document("styleFavorites")
    }
    #endif
}

@MainActor
final class StyleFavoritesStore: ObservableObject {
    @Published private(set) var colors: [StyleColorSwatch] = []
    @Published private(set) var formulas: [StyleOutfitFormula] = []
    @Published private(set) var syncMessage: String?

    private let repository: StyleFavoritesRepositoryProtocol
    private var hasLoaded = false
    private var persistenceTask: Task<Void, Never>?

    init(repository: StyleFavoritesRepositoryProtocol = StyleFavoritesRepository()) {
        self.repository = repository
    }

    func load() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        let snapshot = await repository.load()
        colors = snapshot.colors
        formulas = snapshot.formulas
    }

    func contains(color: StyleColorSwatch) -> Bool { colors.contains { $0.id == color.id } }
    func contains(formula: StyleOutfitFormula) -> Bool { formulas.contains { $0.id == formula.id } }

    func toggle(color: StyleColorSwatch) {
        if let index = colors.firstIndex(where: { $0.id == color.id }) {
            colors.remove(at: index)
        } else {
            colors.append(color)
            AnalyticsManager.logRaw("colour_saved", parameters: ["colour_id": color.id])
        }
        persist()
    }

    func toggle(formula: StyleOutfitFormula) {
        if let index = formulas.firstIndex(where: { $0.id == formula.id }) {
            formulas.remove(at: index)
        } else {
            formulas.append(formula)
            AnalyticsManager.logRaw("outfit_formula_saved", parameters: ["formula_id": formula.id])
        }
        persist()
    }

    private func persist() {
        let snapshot = StyleFavoritesSnapshot(colors: colors, formulas: formulas)
        let previous = persistenceTask
        persistenceTask = Task { [weak self] in
            if let previous {
                await previous.value
            }
            guard let self else { return }
            do {
                try await repository.save(snapshot)
                syncMessage = nil
            } catch {
                syncMessage = "Saved on this device. Cloud sync will retry next time."
            }
        }
    }
}
