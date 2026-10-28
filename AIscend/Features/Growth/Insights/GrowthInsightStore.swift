//
//  GrowthInsightStore.swift
//  AIscend
//

import Foundation

private struct GrowthInsightPersistedState: Codable {
    var insightsByUser: [String: [GrowthInsight]] = [:]
    var presentationsByUser: [String: [GrowthInsightPresentation]] = [:]
    var hiddenCategoriesByUser: [String: Set<GrowthInsightCategory>] = [:]
}

actor GrowthInsightStore {
    static let shared = GrowthInsightStore()

    private let fileURL: URL
    private var state: GrowthInsightPersistedState?

    init(directoryURL: URL? = nil) {
        let base = directoryURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("AIscend", isDirectory: true)
        fileURL = base.appendingPathComponent("growth-insights-v1.json")
    }

    func context(userID: String) throws -> ([GrowthInsightPresentation], Set<GrowthInsightCategory>) {
        let value = try load()
        return (
            value.presentationsByUser[userID, default: []],
            value.hiddenCategoriesByUser[userID, default: []]
        )
    }

    func latestInsight(userID: String) throws -> GrowthInsight? {
        let value = try load()
        let dismissed = Set(
            value.presentationsByUser[userID, default: []]
                .filter { $0.dismissedAt != nil }
                .map(\.insightID)
        )
        return value.insightsByUser[userID, default: []]
            .filter { !dismissed.contains($0.id) }
            .sorted { $0.generatedAt > $1.generatedAt }
            .first
    }

    func recordGenerated(_ insight: GrowthInsight) throws {
        guard !insight.userID.isEmpty else { return }
        var value = try load()
        var insights = value.insightsByUser[insight.userID, default: []]
        guard !insights.contains(where: { $0.fingerprint == insight.fingerprint }) else { return }
        insights.append(insight)
        value.insightsByUser[insight.userID] = Array(insights.sorted { $0.generatedAt > $1.generatedAt }.prefix(100))
        var presentations = value.presentationsByUser[insight.userID, default: []]
        presentations.append(
            GrowthInsightPresentation(
                id: "presentation|\(insight.id)",
                userID: insight.userID,
                insightID: insight.id,
                category: insight.category,
                fingerprint: insight.fingerprint,
                generatedAt: insight.generatedAt,
                revealedAt: nil,
                dismissedAt: nil
            )
        )
        value.presentationsByUser[insight.userID] = Array(presentations.sorted { $0.generatedAt > $1.generatedAt }.prefix(200))
        try persist(value)
    }

    func markRevealed(insightID: String, userID: String, at date: Date = .now) throws {
        try mutatePresentation(insightID: insightID, userID: userID) { $0.revealedAt = date }
    }

    func dismiss(insightID: String, userID: String, hideCategory: Bool, at date: Date = .now) throws {
        var value = try load()
        guard var presentations = value.presentationsByUser[userID],
              let index = presentations.firstIndex(where: { $0.insightID == insightID }) else { return }
        presentations[index].dismissedAt = date
        value.presentationsByUser[userID] = presentations
        if hideCategory {
            value.hiddenCategoriesByUser[userID, default: []].insert(presentations[index].category)
        }
        try persist(value)
    }

    private func mutatePresentation(
        insightID: String,
        userID: String,
        mutation: (inout GrowthInsightPresentation) -> Void
    ) throws {
        var value = try load()
        guard var presentations = value.presentationsByUser[userID],
              let index = presentations.firstIndex(where: { $0.insightID == insightID }) else { return }
        mutation(&presentations[index])
        value.presentationsByUser[userID] = presentations
        try persist(value)
    }

    private func load() throws -> GrowthInsightPersistedState {
        if let state { return state }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let value = GrowthInsightPersistedState()
            state = value
            return value
        }
        let value = try JSONDecoder().decode(GrowthInsightPersistedState.self, from: Data(contentsOf: fileURL))
        state = value
        return value
    }

    private func persist(_ value: GrowthInsightPersistedState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: fileURL, options: [.atomic, .completeFileProtection])
        state = value
    }
}
