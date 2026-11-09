//
//  WidgetSnapshotDecodingTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct WidgetSnapshotDecodingTests {
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    /// A snapshot written by the first widget build, before scan/health/premium fields existed.
    @Test func decodesSnapshotsWrittenBeforeNewFields() throws {
        let legacy = """
        {
          "routineDateKey": "2026-09-13", "routineCompletedCount": 3, "routineTotalCount": 5, "routineStreakDays": 4,
          "hydrationDateKey": "2026-09-13", "hydrationTotalMl": 1200, "hydrationTargetMl": 2800,
          "electrolyteDateKey": "2026-09-13", "electrolyteSodiumMg": 500, "electrolytePotassiumMg": 200, "electrolyteMagnesiumMg": 50,
          "checkInStreakDays": 9, "checkedInToday": true, "photoStreakDays": 2, "hasPhotoToday": false,
          "updatedAt": "2026-09-13T10:00:00Z"
        }
        """
        let snapshot = try decoder.decode(AIscendWidgetSnapshot.self, from: Data(legacy.utf8))
        #expect(snapshot.routineCompletedCount == 3)
        #expect(snapshot.isPremium == nil)
        #expect(!snapshot.hasPremium)
        #expect(snapshot.scan == nil)
        #expect(snapshot.health == nil)
        #expect(snapshot.consistency == nil)
        #expect(snapshot.today == nil)
        #expect(snapshot.bedtime == nil)
        #expect(snapshot.hidesPersonalDetails == nil)
    }

    @Test func roundTripsEveryField() throws {
        let original = AIscendWidgetSnapshot.preview(isPremium: true)
        let decoded = try decoder.decode(AIscendWidgetSnapshot.self, from: encoder.encode(original))
        #expect(decoded.scan?.overall == original.scan?.overall)
        #expect(decoded.scan?.deltas == original.scan?.deltas)
        #expect(decoded.health == original.health)
        #expect(decoded.week?.days == original.week?.days)
        #expect(decoded.consistency == original.consistency)
        #expect(decoded.today == original.today)
        #expect(decoded.bedtime == original.bedtime)
        #expect(decoded.hasPremium)
    }

    @Test func percentOfPotentialIsClamped() {
        var scan = AIscendWidgetSnapshot.preview().scan!
        scan.overall = 72
        scan.potential = 84
        #expect(abs(scan.percentOfPotential - 72.0 / 84.0) < 0.0001)
        scan.potential = 0
        #expect(scan.percentOfPotential == 0)
    }

    @Test func staleHealthIsHidden() {
        var snapshot = AIscendWidgetSnapshot.preview()
        #expect(snapshot.healthToday != nil)
        snapshot.health?.dateKey = "2000-01-01"
        #expect(snapshot.healthToday == nil)
    }
}
