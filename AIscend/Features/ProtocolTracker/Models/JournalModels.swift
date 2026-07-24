//
//  JournalModels.swift
//  AIscend
//

import Foundation

struct JournalEntry: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var title: String
    var body: String
    var mood: Int
    var energy: Int
    var hunger: Int
    var sleep: Double
    var sideEffects: [String]
    var tags: [String]
    var relatedProtocolIds: [String]
    var createdAt: Date
}
