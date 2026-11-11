//
//  GreetingName.swift
//  AIscend
//
//  Picks the first name to greet the user with. Firebase falls back to the account
//  email when Apple hides the name, so auth names can be relay IDs like "7579kzj2xx".
//

import Foundation

enum GreetingName {
    /// The first candidate that reads like a real first name, in order; nil greets without a name.
    static func resolve(_ candidates: String?...) -> String? {
        candidates.lazy.compactMap { $0.flatMap(firstName) }.first
    }

    /// First word of `raw` if it looks human-typed, capitalised; nil for emails, IDs and placeholders.
    static func firstName(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains("@"),
              let word = trimmed.split(whereSeparator: \.isWhitespace).first.map(String.init),
              word.count >= 2,
              word.caseInsensitiveCompare("Climber") != .orderedSame,
              word.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) || "-'".unicodeScalars.contains($0) })
        else { return nil }

        // A long Latin word with no vowels ("xqzvkt") is a generated handle, not a name.
        if word.count >= 4, word.allSatisfy(\.isASCII), !word.lowercased().contains(where: "aeiouy".contains) {
            return nil
        }
        return word.prefix(1).uppercased() + word.dropFirst()
    }
}
