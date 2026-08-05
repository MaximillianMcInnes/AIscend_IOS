//
//  MogBattleDiagnostics.swift
//  AIscend
//

import Foundation
import OSLog

enum MogBattleDiagnostics {
    private static let maximumJSONLogChunkLength = 2_000

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.app",
        category: "MogBattle"
    )

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        debugPrint(level: "INFO", message: message)
    }

    static func warning(_ message: String) {
        logger.warning("\(message, privacy: .public)")
        debugPrint(level: "WARN", message: message)
    }

    static func error(_ stage: String, error: Error) {
        let nsError = error as NSError
        let message = "stage=\(stage) error_type=\(String(describing: type(of: error))) domain=\(nsError.domain) code=\(nsError.code) message=\(singleLine(error.localizedDescription))"
        logger.error("\(message, privacy: .public)")
        debugPrint(level: "ERROR", message: message)
    }

    static func responseBody(stage: String, data: Data) {
        let body = sanitizedBody(from: data)
        let chunks = chunked(body, maximumLength: maximumJSONLogChunkLength)
        let summary = "stage=\(stage) return_json_bytes=\(body.utf8.count) chunks=\(chunks.count)"
        logger.info("\(summary, privacy: .public)")
        debugPrint(level: "RESULT", message: summary)

        for (offset, chunk) in chunks.enumerated() {
            let message = "stage=\(stage) return_json_chunk=\(offset + 1)/\(chunks.count) json=\(chunk)"
            logger.info("\(message, privacy: .public)")
            debugPrint(level: "RESULT_JSON", message: message)
        }
    }

    private static func debugPrint(level: String, message: String) {
        #if DEBUG
        print("[MogBattle][\(level)] \(message)")
        #endif
    }

    private static func sanitizedBody(from data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data),
           JSONSerialization.isValidJSONObject(object),
           let sanitizedData = try? JSONSerialization.data(
               withJSONObject: sanitize(object),
               options: [.sortedKeys]
           ),
           let json = String(data: sanitizedData, encoding: .utf8) {
            return json
        }

        let text = String(data: data, encoding: .utf8) ?? "<non-utf8 response: \(data.count) bytes>"
        return singleLine(text)
    }

    private static func sanitize(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.reduce(into: [String: Any]()) { result, entry in
                let normalizedKey = entry.key.lowercased()
                if normalizedKey.contains("token")
                    || normalizedKey.contains("authorization")
                    || normalizedKey.contains("api_key")
                    || normalizedKey.contains("apikey") {
                    result[entry.key] = "<redacted>"
                } else {
                    result[entry.key] = sanitize(entry.value)
                }
            }
        }

        if let array = value as? [Any] {
            return array.map(sanitize)
        }

        if let string = value as? String,
           let url = URL(string: string),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https",
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.queryItems = components.queryItems?.map { item in
                let sensitive = item.name.lowercased().contains("token")
                    || item.name.lowercased().contains("key")
                return URLQueryItem(name: item.name, value: sensitive ? "<redacted>" : item.value)
            }
            return components.string ?? string
        }

        return value
    }

    private static func singleLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }

    private static func chunked(_ value: String, maximumLength: Int) -> [String] {
        guard !value.isEmpty else { return [""] }

        var result: [String] = []
        var start = value.startIndex
        while start < value.endIndex {
            let end = value.index(
                start,
                offsetBy: maximumLength,
                limitedBy: value.endIndex
            ) ?? value.endIndex
            result.append(String(value[start..<end]))
            start = end
        }
        return result
    }
}
