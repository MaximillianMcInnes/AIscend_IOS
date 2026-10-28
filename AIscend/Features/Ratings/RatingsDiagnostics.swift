import Foundation
import OSLog

enum RatingsDiagnostics {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.app",
        category: "Ratings"
    )

    static func info(_ message: @autoclosure () -> String) {
        #if DEBUG
        let message = singleLine(message())
        logger.info("\(message, privacy: .public)")
        print("[Ratings][INFO] \(message)")
        #endif
    }

    static func warning(_ message: @autoclosure () -> String) {
        #if DEBUG
        let message = singleLine(message())
        logger.warning("\(message, privacy: .public)")
        print("[Ratings][WARN] \(message)")
        #endif
    }

    static func error(_ stage: String, error: Error) {
        #if DEBUG
        let nsError = error as NSError
        let message = singleLine(
            "stage=\(stage) domain=\(nsError.domain) code=\(nsError.code) message=\(error.localizedDescription)"
        )
        logger.error("\(message, privacy: .public)")
        print("[Ratings][ERROR] \(message)")
        #endif
    }

    private static func singleLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }
}
