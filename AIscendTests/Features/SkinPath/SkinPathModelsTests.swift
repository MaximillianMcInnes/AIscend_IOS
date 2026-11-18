//
//  SkinPathModelsTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SkinPathModelsTests {
    @Test func skinMapAccessEnforcesTheFreeLimitAndPremiumTracking() {
        #expect(SkinMapAccess.freeMapLimit == 1)

        #expect(SkinMapAccess(isPremium: false, savedMapCount: 0).canTakeNewMap)
        #expect(!SkinMapAccess(isPremium: false, savedMapCount: 1).canTakeNewMap)
        #expect(!SkinMapAccess(isPremium: false, savedMapCount: 3).canTakeNewMap)
        #expect(SkinMapAccess(isPremium: true, savedMapCount: 0).canTakeNewMap)
        #expect(SkinMapAccess(isPremium: true, savedMapCount: 5).canTakeNewMap)

        #expect(!SkinMapAccess(isPremium: false, savedMapCount: 0).showsTracking)
        #expect(SkinMapAccess(isPremium: true, savedMapCount: 0).showsTracking)
    }

    @Test func breakoutLabellerClassifiesPatternsAndAddsCheckInNotes() throws {
        let empty = BreakoutLabeller.read(area: .cheeks, spots: [])
        #expect(empty.mainType == nil)
        #expect(empty.spotCount == 0)
        #expect(empty.checkInNote == nil)

        let darkNose = BreakoutLabeller.read(
            area: .nose,
            spots: [spot(dark: true), spot(dark: true)]
        )
        #expect(darkNose.spotTypes == [.cloggedPores, .cloggedPores])
        #expect(darkNose.mainType == .cloggedPores)
        #expect(darkNose.checkInNote == nil)

        let redCheeks = BreakoutLabeller.read(
            area: .cheeks,
            spots: [spot(r: 0.02), spot(r: 0.02)]
        )
        #expect(redCheeks.spotTypes == [.inflamed, .inflamed])
        #expect(redCheeks.checkInNote == nil)

        let hormonalJaw = BreakoutLabeller.read(
            area: .jawChin,
            spots: [spot(), spot(), spot()]
        )
        #expect(hormonalJaw.spotTypes.allSatisfy { $0 == .hormonal })
        #expect(hormonalJaw.mainType == .hormonal)
        #expect(try #require(hormonalJaw.checkInNote).contains("GP"))

        let twoJawSpots = BreakoutLabeller.read(area: .jawChin, spots: [spot(), spot()])
        #expect(twoJawSpots.spotTypes == [.inflamed, .inflamed])

        let threeForeheadSpots = BreakoutLabeller.read(
            area: .forehead,
            spots: [spot(), spot(), spot()]
        )
        #expect(threeForeheadSpots.spotTypes.allSatisfy { $0 == .inflamed })

        let fungalForehead = BreakoutLabeller.read(
            area: .forehead,
            spots: (0..<12).map { _ in spot(r: 0.012) }
        )
        #expect(fungalForehead.spotTypes.allSatisfy { $0 == .possibleFungal })
        #expect(fungalForehead.mainType == .possibleFungal)
        #expect(try #require(fungalForehead.checkInNote).contains("pharmacist"))

        let variedForehead = BreakoutLabeller.read(
            area: .forehead,
            spots: (0..<12).map { spot(r: $0.isMultiple(of: 2) ? 0.005 : 0.03) }
        )
        #expect(variedForehead.spotTypes.allSatisfy { $0 == .inflamed })

        let uniformNose = BreakoutLabeller.read(
            area: .nose,
            spots: (0..<12).map { _ in spot(r: 0.012) }
        )
        #expect(uniformNose.spotTypes.allSatisfy { $0 == .inflamed })

        let manyVariedCheekSpots = BreakoutLabeller.read(
            area: .cheeks,
            spots: (0..<10).map { spot(r: 0.01 + (Double($0) * 0.005)) }
        )
        #expect(try #require(manyVariedCheekSpots.checkInNote).contains("GP"))

        let largeCheekSpot = BreakoutLabeller.read(area: .cheeks, spots: [spot(r: 0.07)])
        #expect(largeCheekSpot.checkInNote != nil)

        let mixedNose = BreakoutLabeller.read(
            area: .nose,
            spots: [spot(dark: true), spot(dark: true), spot(dark: true), spot()]
        )
        #expect(mixedNose.mainType == .cloggedPores)
        #expect(mixedNose.count(of: .cloggedPores) == 3)

        let tiedNose = BreakoutLabeller.read(
            area: .nose,
            spots: [spot(dark: true), spot()]
        )
        #expect(tiedNose.mainType == .inflamed)

        #expect(SkinMapReading.disclaimer.contains("not a medical diagnosis"))
    }

    @Test func weeklyCountsUsesTheLatestRecordFromEachWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))

        let thisMonday = try #require(calendar.date(from: DateComponents(
            timeZone: calendar.timeZone,
            year: 2026,
            month: 11,
            day: 16,
            hour: 12
        )))
        let lastMonday = try #require(calendar.date(byAdding: .day, value: -7, to: thisMonday))
        let tuesday = try #require(calendar.date(byAdding: .day, value: 1, to: thisMonday))

        let lastWeek = record(
            area: .jawChin,
            spots: (0..<5).map { _ in spot() },
            date: lastMonday
        )
        let thisWeek = record(
            area: .jawChin,
            spots: (0..<3).map { _ in spot() },
            date: thisMonday
        )
        let counts = SkinProgress.weeklyCounts([lastWeek, thisWeek], calendar: calendar)
        #expect(counts == [SkinAreaWeek(area: .jawChin, count: 3, previousCount: 5)])
        #expect(!counts.contains { $0.area == .forehead })

        let single = SkinProgress.weeklyCounts([thisWeek], calendar: calendar)
        #expect(single == [SkinAreaWeek(area: .jawChin, count: 3, previousCount: nil)])

        let laterThisWeek = record(
            area: .jawChin,
            spots: (0..<4).map { _ in spot() },
            date: tuesday
        )
        let sameWeek = SkinProgress.weeklyCounts([thisWeek, laterThisWeek], calendar: calendar)
        #expect(sameWeek == [SkinAreaWeek(area: .jawChin, count: 4, previousCount: nil)])
    }

    @Test func weeklyPairRequiresTheSameAreaAndAtLeastSixDaysBetweenRecords() throws {
        let reference = try #require(ISO8601DateFormatter().date(from: "2026-11-16T12:00:00Z"))
        let sevenDaysEarlier = reference.addingTimeInterval(-7 * 86_400)
        let twoDaysEarlier = reference.addingTimeInterval(-2 * 86_400)

        let older = record(area: .cheeks, spots: [spot()], date: sevenDaysEarlier)
        let newer = record(area: .cheeks, spots: [spot(), spot()], date: reference)
        let pair = try #require(SkinProgress.weeklyPair([newer, older], area: .cheeks))
        #expect(pair.before == older)
        #expect(pair.after == newer)

        let recent = record(area: .cheeks, spots: [spot()], date: twoDaysEarlier)
        #expect(SkinProgress.weeklyPair([newer, recent], area: .cheeks) == nil)

        let otherArea = record(area: .forehead, spots: [spot()], date: sevenDaysEarlier)
        #expect(SkinProgress.weeklyPair([newer, otherArea], area: .cheeks) == nil)
    }

    @Test func skinPlanSchedulesTreatmentAndEndsEachMorningWithSPF() {
        let cloggedPoresWeek = SkinPlan.week(for: .cloggedPores)
        #expect(cloggedPoresWeek.count == 7)
        #expect(cloggedPoresWeek.allSatisfy { $0.morning.last?.contains("SPF") == true })
        #expect(
            Set(cloggedPoresWeek.filter { $0.evening.contains(BreakoutType.cloggedPores.treatmentProduct) }.map(\.day))
                == Set([1, 3, 5])
        )

        let inflamedWeek = SkinPlan.week(for: .inflamed)
        #expect(
            Set(inflamedWeek.filter { $0.evening.contains(BreakoutType.inflamed.treatmentProduct) }.map(\.day))
                == Set([1, 3, 5, 7])
        )

        #expect(SkinPlan.week(for: nil).allSatisfy { $0.evening.count <= 2 })
    }

    @Test func appPathDefaultsToFaceAndPersistsSkinChoice() {
        #expect(AppPath.face.showsFaceScores)
        #expect(!AppPath.skin.showsFaceScores)

        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(AppPath.current(defaults: defaults) == .face)
        AppPath.choose(.skin, defaults: defaults)
        #expect(AppPath.current(defaults: defaults) == .skin)
        #expect(AppPath.hasChosen(defaults: defaults))
    }

    private func spot(
        _ x: Double = 0.5,
        _ y: Double = 0.5,
        r: Double = 0.02,
        dark: Bool = false
    ) -> BreakoutSpot {
        BreakoutSpot(x: x, y: y, radius: r, isDark: dark)
    }

    private func record(area: SkinArea, spots: [BreakoutSpot], date: Date) -> SkinMapRecord {
        SkinMapRecord(
            id: UUID(),
            createdAt: date,
            area: area,
            spots: spots,
            photoFileName: "x.jpg"
        )
    }
}
