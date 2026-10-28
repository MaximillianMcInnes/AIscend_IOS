//
//  MogBattleDiagnostics.swift
//  AIscend
//

import Foundation
import OSLog

enum MogBattleDiagnostics {
    static let maximumJSONLogChunkLength = 2_000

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
        #if DEBUG
        let message = "stage=\(stage) error_type=\(String(describing: type(of: error))) domain=\(nsError.domain) code=\(nsError.code) message=\(singleLine(error.localizedDescription))"
        logger.error("\(message, privacy: .public)")
        debugPrint(level: "ERROR", message: message)
        #else
        let message = "stage=\(stage) error_type=\(String(describing: type(of: error))) domain=\(nsError.domain) code=\(nsError.code)"
        logger.error("\(message, privacy: .public)")
        #endif
    }

    static func responseBody(stage: String, statusCode: Int, data: Data) {
        #if DEBUG
        for (offset, message) in responseLogMessages(
            stage: stage,
            statusCode: statusCode,
            data: data
        ).enumerated() {
            logger.info("\(message, privacy: .public)")
            debugPrint(level: offset == 0 ? "RESULT" : "RESULT_JSON", message: message)
        }
        #endif
    }

    static func responseLogMessages(stage: String, statusCode: Int, data: Data) -> [String] {
        let body = sanitizedBody(from: data)
        let chunks = chunked(body, maximumLength: maximumJSONLogChunkLength)
        let summary = "stage=\(stage) status=\(statusCode) response_bytes=\(data.count) chunks=\(chunks.count)"
        let bodyMessages = chunks.enumerated().map { offset, chunk in
            "stage=\(stage) status=\(statusCode) return_json_chunk=\(offset + 1)/\(chunks.count) json=\(chunk)"
        }
        return [summary] + bodyMessages
    }

    static func decodingFailure(stage: String, error: Error) {
        #if DEBUG
        let message = "stage=\(stage) \(decodingFailureDescription(error))"
        logger.error("\(message, privacy: .public)")
        debugPrint(level: "DECODE", message: message)
        #else
        let message = "stage=\(stage) error_type=decoding_failure"
        logger.error("\(message, privacy: .public)")
        #endif
    }

    private static func debugPrint(level: String, message: String) {
        #if DEBUG
        print("[MogBattle][\(level)] \(message)")
        #endif
    }

    static func sanitizedBody(from data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data),
           JSONSerialization.isValidJSONObject(object),
           let sanitizedData = try? JSONSerialization.data(
               withJSONObject: sanitize(object),
               options: [.sortedKeys]
           ),
           let json = String(data: sanitizedData, encoding: .utf8) {
            return json
        }

        return "<non-json response: \(data.count) bytes>"
    }

    private static func sanitize(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.reduce(into: [String: Any]()) { result, entry in
                let normalizedKey = entry.key
                    .lowercased()
                    .filter { $0.isLetter || $0.isNumber }
                if normalizedKey.contains("token")
                    || normalizedKey.contains("authorization")
                    || normalizedKey.contains("apikey")
                    || normalizedKey.contains("secret") {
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
           scheme == "http" || scheme == "https" {
            return "<redacted-url>"
        }

        return value
    }

    private static func singleLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }

    static func chunked(_ value: String, maximumLength: Int) -> [String] {
        guard !value.isEmpty else { return [""] }
        guard maximumLength > 0 else { return [value] }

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

    static func decodingFailureDescription(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return "error_type=\(String(describing: type(of: error))) message=\(singleLine(error.localizedDescription))"
        }

        let context: DecodingError.Context
        let expected: String
        switch decodingError {
        case .typeMismatch(let type, let value):
            context = value
            expected = String(describing: type)
        case .valueNotFound(let type, let value):
            context = value
            expected = String(describing: type)
        case .keyNotFound(let key, let value):
            context = value
            expected = "key:\(key.stringValue)"
        case .dataCorrupted(let value):
            context = value
            expected = "valid_data"
        @unknown default:
            return "error_type=DecodingError path=<unknown> expected=<unknown>"
        }

        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return "error_type=DecodingError path=\(path.isEmpty ? "<root>" : path) expected=\(expected) message=\(singleLine(context.debugDescription))"
    }
}
