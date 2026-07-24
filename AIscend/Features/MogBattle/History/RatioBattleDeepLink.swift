//
//  RatioBattleDeepLink.swift
//  AIscend
//

import Foundation

enum RatioBattleDeepLink: Equatable, Sendable {
    case history
    case result(id: String)

    static func parse(_ url: URL) -> RatioBattleDeepLink? {
        let components = url.pathComponents.filter { $0 != "/" }
        if url.scheme?.lowercased() == "aiscend" {
            let host = url.host?.lowercased()
            if host == "battles" || host == "battle" {
                guard let id = components.first?.removingPercentEncoding?.trimmedNonEmpty else { return .history }
                return .result(id: id)
            }
        }

        let lowered = components.map { $0.lowercased() }
        guard let index = lowered.firstIndex(where: { $0 == "battle" || $0 == "battles" }) else { return nil }
        let next = components.index(after: index)
        guard components.indices.contains(next), let id = components[next].removingPercentEncoding?.trimmedNonEmpty else {
            return .history
        }
        return .result(id: id)
    }
}

private extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
