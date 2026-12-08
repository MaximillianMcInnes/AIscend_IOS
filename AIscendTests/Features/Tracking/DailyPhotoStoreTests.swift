import Foundation
import Testing

@testable import AIscend

struct DailyPhotoStoreTests {
    @MainActor
    @Test func retakeReplacesTheImageAndKeepsTheSameDayAndNotes() throws {
        let namespace = "DailyPhotoStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: namespace))
        defer { defaults.removePersistentDomain(forName: namespace) }

        let store = DailyPhotoStore(defaults: defaults, userID: namespace)
        let first = try store.saveTodayPhoto(data: Data([1]))
        let firstURL = try #require(store.imageURL(for: first))
        defer { try? FileManager.default.removeItem(at: firstURL.deletingLastPathComponent()) }

        store.updateEntryMetadata(first, notes: "Keep this", mood: nil, weight: nil,
                                  routineCompleted: true, scanLinked: false, linkedScanScore: nil)

        let retake = try store.saveTodayPhoto(data: Data([2]), now: first.createdAt)
        let retakeURL = try #require(store.imageURL(for: retake))
        let reopened = DailyPhotoStore(defaults: defaults, userID: namespace)

        #expect(retake.id == first.id)
        #expect(retakeURL != firstURL)
        #expect(!FileManager.default.fileExists(atPath: firstURL.path))
        #expect(try Data(contentsOf: retakeURL) == Data([2]))
        #expect(reopened.captureCount == 1)
        #expect(reopened.entry(for: first.createdAt)?.notes == "Keep this")
        #expect(reopened.entry(for: first.createdAt)?.routineCompleted == true)
    }
}
