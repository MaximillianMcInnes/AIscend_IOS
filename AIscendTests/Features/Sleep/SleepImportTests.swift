import Foundation
import Testing

@testable import AIscend

/// Tracker sleep through Apple Health: one source per night, the user's own log wins,
/// and imported nights are never saved or backed up (2026-12-07).
@MainActor
struct SleepImportTests {
    private let london = TimeZone(identifier: "Europe/London")!

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = london
        return calendar
    }

    /// Wednesday 2026-11-04 12:00 London.
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 12))!
    }

    private func at(daysAgo: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    private func window(endingDaysAgo daysAgo: Int) -> DateInterval {
        DateInterval(start: at(daysAgo: daysAgo + 1, 18), end: at(daysAgo: daysAgo, 18))
    }

    private func wakeDay(_ daysAgo: Int) -> Date {
        calendar.startOfDay(for: at(daysAgo: daysAgo, 12))
    }

    private func sample(_ start: Date, _ end: Date, _ kind: HealthSleepSample.Kind, _ source: String) -> HealthSleepSample {
        HealthSleepSample(interval: DateInterval(start: start, end: end), kind: kind, sourceName: source)
    }

    private func manual(daysAgo: Int, bed: (Int, Int), wake: (Int, Int), quality: Int? = nil) -> SleepLogEntry {
        let resolved = SleepLogStore.resolveNight(
            bedHour: bed.0, bedMinute: bed.1, wakeHour: wake.0, wakeMinute: wake.1,
            wakeDay: calendar.date(byAdding: .day, value: -daysAgo, to: now)!, timeZone: london
        )!
        return SleepLogEntry(
            id: UUID().uuidString, bedtime: resolved.bedtime, wakeTime: resolved.wakeTime,
            timeZoneIdentifier: london.identifier, source: .manualEstimate, createdAt: now, quality: quality
        )
    }

    private func trackerNight(daysAgo: Int, from start: Date, to end: Date, source: String = "WHOOP") -> HealthSleepNight {
        HealthSleepImport.night(
            wakeDay: wakeDay(daysAgo),
            window: window(endingDaysAgo: daysAgo),
            samples: [sample(start, end, .asleep, source)]
        )
    }

    // MARK: One source per night

    @Test func twoTrackersOnTheSameNightAreNeverAddedTogether() {
        let night = HealthSleepImport.night(wakeDay: wakeDay(0), window: window(endingDaysAgo: 0), samples: [
            // WHOOP: 23:00 → 07:00 asleep (8h).
            sample(at(daysAgo: 1, 23), at(daysAgo: 0, 7), .asleep, "WHOOP"),
            // Apple Watch: 23:30 → 06:30 asleep (7h), overlapping and shorter.
            sample(at(daysAgo: 1, 23, 30), at(daysAgo: 0, 6, 30), .asleep, "Apple Watch"),
            // iPhone in-bed only, earlier start: must not stretch WHOOP's night.
            sample(at(daysAgo: 1, 22), at(daysAgo: 0, 7, 30), .inBed, "iPhone")
        ])
        #expect(night.sourceName == "WHOOP")
        #expect(night.asleepSeconds == 8 * 3600)
        let block = SleepCoach.mainBlock(of: night)
        #expect(block?.start == at(daysAgo: 1, 23))
        #expect(block?.end == at(daysAgo: 0, 7))
    }

    @Test func awakeSamplesAreLeftOutAndTheWindowClipsSamples() {
        let night = HealthSleepImport.night(wakeDay: wakeDay(0), window: window(endingDaysAgo: 0), samples: [
            // Starts before the 18:00 window, so only 18:00 → 19:00 counts.
            sample(at(daysAgo: 1, 17), at(daysAgo: 1, 19), .asleep, "Oura"),
            sample(at(daysAgo: 1, 23), at(daysAgo: 0, 3), .asleep, "Oura"),
            sample(at(daysAgo: 0, 3), at(daysAgo: 0, 4), .awake, "Oura"),
            sample(at(daysAgo: 0, 4), at(daysAgo: 0, 7), .asleep, "Oura")
        ])
        #expect(night.sourceName == "Oura")
        #expect(night.asleepSeconds == 8 * 3600)
        #expect(night.inBedOrAsleep.first?.start == at(daysAgo: 1, 18))
    }

    @Test func aTieIsBrokenTheSameWayEveryTime() {
        let samples = [
            sample(at(daysAgo: 1, 23), at(daysAgo: 0, 7), .asleep, "Oura"),
            sample(at(daysAgo: 1, 23), at(daysAgo: 0, 7), .asleep, "Garmin Connect")
        ]
        let first = HealthSleepImport.night(wakeDay: wakeDay(0), window: window(endingDaysAgo: 0), samples: samples)
        let second = HealthSleepImport.night(wakeDay: wakeDay(0), window: window(endingDaysAgo: 0), samples: samples.reversed())
        #expect(first.sourceName == "Garmin Connect")
        #expect(second.sourceName == first.sourceName)
        #expect(first.asleepSeconds == 8 * 3600)
    }

    @Test func noSamplesMakesAnEmptyNightWithNoSource() {
        let night = HealthSleepImport.night(wakeDay: wakeDay(0), window: window(endingDaysAgo: 0), samples: [])
        #expect(night.sourceName == nil && night.asleepSeconds == 0 && night.inBedOrAsleep.isEmpty)
    }

    @Test func appleSourcesShowTheDeviceTypeNotThePersonalName() {
        #expect(HealthSleepImport.displayName(sourceName: "Max’s Apple Watch", bundleIdentifier: "com.apple.health.81AF", productType: "Watch7,3") == "Apple Watch")
        #expect(HealthSleepImport.displayName(sourceName: "Max’s iPhone", bundleIdentifier: "com.apple.health", productType: "iPhone17,1") == "iPhone")
        #expect(HealthSleepImport.displayName(sourceName: "WHOOP", bundleIdentifier: "com.whoop.iphone", productType: "iPhone17,1") == "WHOOP")
        #expect(HealthSleepImport.sourceLine("WHOOP") == "From WHOOP via Apple Health")
        #expect(HealthSleepImport.sourceLine(nil) == "From Apple Health")
    }

    // MARK: Merge with the user's logs

    @Test func aNightYouLoggedWinsOverTheTrackerForThatMorning() {
        let logged = manual(daysAgo: 0, bed: (23, 30), wake: (7, 15), quality: 4)
        let health = [
            trackerNight(daysAgo: 0, from: at(daysAgo: 1, 22, 45), to: at(daysAgo: 0, 6, 50)),
            trackerNight(daysAgo: 1, from: at(daysAgo: 2, 23), to: at(daysAgo: 1, 7))
        ]
        let nights = SleepNightMerge.nights(entries: [logged], health: health, now: now, calendar: calendar)
        #expect(nights.count == 2)
        // One night per morning.
        #expect(Set(nights.map(\.wakeDayKey)).count == nights.count)
        #expect(nights[0].id == logged.id && !nights[0].isImported && nights[0].quality == 4)
        #expect(nights[1].isImported && nights[1].sourceName == "WHOOP")
        #expect(nights[1].timeInBedMinutes == 480 && nights[1].quality == nil)
        #expect(nights[1].wakeDayKey == "2026-11-03")
    }

    @Test func nightsTooShortOrNotOverYetAreNotImported() {
        let health = [
            // A 90-minute nap is not a night.
            trackerNight(daysAgo: 1, from: at(daysAgo: 1, 14), to: at(daysAgo: 1, 15, 30)),
            // Ends after `now`.
            HealthSleepImport.night(wakeDay: wakeDay(-1), window: window(endingDaysAgo: -1), samples: [
                sample(at(daysAgo: 0, 23), at(daysAgo: -1, 7), .asleep, "WHOOP")
            ])
        ]
        #expect(SleepNightMerge.nights(entries: [], health: health, now: now, calendar: calendar).isEmpty)
    }

    @Test func importedNightsCountTowardProgressAndLastNight() {
        let health = (0..<4).map { trackerNight(daysAgo: $0, from: at(daysAgo: $0 + 1, 23), to: at(daysAgo: $0, 7)) }
        let nights = SleepNightMerge.nights(entries: [manual(daysAgo: 5, bed: (0, 0), wake: (8, 0))], health: health, now: now, calendar: calendar)
        let progress = SleepCoach.progress(entries: nights, now: now, calendar: calendar)
        #expect(progress.loggedCount == 5)
        #expect(progress.averageInBedMinutes == 480)
        #expect(SleepNightMerge.lastNight(in: nights, now: now, calendar: calendar)?.isImported == true)
        #expect(SleepNightMerge.importedSources(nights) == ["WHOOP"])
    }

    // MARK: Privacy

    @Test func importedNightsAreNeverSavedOrBackedUp() throws {
        let defaults = UserDefaults(suiteName: "SleepImportTests.\(UUID().uuidString)")!
        let store = SleepLogStore(defaults: defaults, userID: "import-test")
        let health = [trackerNight(daysAgo: 0, from: at(daysAgo: 1, 23), to: at(daysAgo: 0, 7))]
        let imported = try #require(SleepNightMerge.nights(entries: store.entries, health: health, now: now, calendar: calendar).first)
        #expect(imported.isImported)

        // Rating it saves a normal log for that morning, which is what gets stored.
        try store.logNight(bedtime: imported.bedtime, wakeTime: imported.wakeTime, quality: 5, timeZone: london, now: now)
        let raw = try #require(defaults.data(forKey: SleepLogStore.storageKey(HydrationDayKey.namespace(for: "import-test"))))
        let text = String(decoding: raw, as: UTF8.self)
        #expect(!text.contains("appleHealth"))
        #expect(!text.contains("WHOOP"))

        // Afterwards the log wins and the tracker night isn't shown twice.
        let merged = SleepNightMerge.nights(entries: store.entries, health: health, now: now, calendar: calendar)
        #expect(merged.count == 1 && merged[0].isImported == false && merged[0].quality == 5)
    }
}
