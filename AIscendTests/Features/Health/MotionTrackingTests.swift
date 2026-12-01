import Foundation
import Testing

@testable import AIscend

@MainActor
struct MotionTrackingTests {
    private func phone() -> UserDefaults {
        UserDefaults(suiteName: "MotionTrackingTests.\(UUID().uuidString)")!
    }

    private var london: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        london.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    // MARK: Step day log

    @Test func savedStepsKeepTheLargerTotalAndSkipEmptyDays() {
        let defaults = phone()
        StepDayLog.record(["2026-11-30": 8_000, "2026-12-01": 1_200], defaults: defaults)
        // Health disconnected: the motion sensor reads less for yesterday and nothing for a new day.
        let saved = StepDayLog.record(["2026-11-30": 6_500, "2026-12-01": 3_400, "2026-12-02": 0], defaults: defaults)
        #expect(saved == ["2026-11-30": 8_000, "2026-12-01": 3_400])
        #expect(StepDayLog.load(defaults: defaults) == saved)
    }

    @Test func savedStepsKeepTheNewestDaysWhenFull() {
        var days: [String: Int] = [:]
        for offset in 0..<(StepDayLog.maxDays + 5) {
            let day = Calendar.current.date(byAdding: .day, value: -offset, to: date(1, 12))!
            days[AIscendDayKey.string(for: day)] = 100 + offset
        }
        let kept = StepDayLog.merged([:], days)
        #expect(kept.count == StepDayLog.maxDays)
        #expect(kept[AIscendDayKey.string(for: date(1, 12))] == 100)
        let oldest = Calendar.current.date(byAdding: .day, value: -(StepDayLog.maxDays + 4), to: date(1, 12))!
        #expect(kept[AIscendDayKey.string(for: oldest)] == nil)
    }

    // MARK: Active minutes

    @Test func activeMinutesCountWalkingUntilTheNextSample() {
        let samples = [
            ActiveMinutes.Sample(start: date(1, 8), isActive: false),
            ActiveMinutes.Sample(start: date(1, 9), isActive: true),
            ActiveMinutes.Sample(start: date(1, 9, 20), isActive: false),
            ActiveMinutes.Sample(start: date(1, 17), isActive: true)
        ]
        // 20 minutes in the morning, 10 open-ended minutes up to now.
        #expect(ActiveMinutes.minutes(samples, end: date(1, 17, 10)) == 30)
    }

    @Test func aGapInTheRecordIsNotHoursOfWalking() {
        let samples = [
            ActiveMinutes.Sample(start: date(1, 12), isActive: true),
            ActiveMinutes.Sample(start: date(1, 15), isActive: false)
        ]
        #expect(ActiveMinutes.minutes(samples, end: date(1, 18)) == 30)
        #expect(ActiveMinutes.minutes([], end: date(1, 18)) == 0)
    }

    // MARK: Reminders

    @Test func eveningPlanCoversAWeekAndDropsTodayOnceTheGoalIsMet() {
        var preferences = MotionReminderPreferences()
        preferences.evening = true
        preferences.eveningMinutes = 19 * 60 + 30

        let behind = MotionReminders.eveningPlan(preferences, stepsToday: 4_000, goal: 8_000, now: date(1, 18), calendar: london)
        #expect(behind.count == MotionReminders.daysAhead)
        #expect(behind.first?.id == "aiscend.motion.evening.2026-12-01")
        #expect(behind.first?.fire == date(1, 19, 30))
        #expect(behind.allSatisfy { $0.id.hasPrefix(MotionReminders.prefix) })

        let done = MotionReminders.eveningPlan(preferences, stepsToday: 8_000, goal: 8_000, now: date(1, 18), calendar: london)
        #expect(done.count == MotionReminders.daysAhead - 1)
        #expect(done.first?.id == "aiscend.motion.evening.2026-12-02")

        let late = MotionReminders.eveningPlan(preferences, stepsToday: 0, goal: 8_000, now: date(1, 20), calendar: london)
        #expect(late.first?.fire == date(2, 19, 30))

        preferences.evening = false
        #expect(MotionReminders.eveningPlan(preferences, stepsToday: 0, goal: 8_000, now: date(1, 18), calendar: london).isEmpty)
    }

    @Test func remindersAreOffByDefault() {
        let preferences = MotionReminderPreferences()
        #expect(!preferences.goalReached)
        #expect(!preferences.evening)
    }

    @Test func eveningWordingNeverStatesACount() {
        let body = MotionReminders.eveningBody(goal: 8_000)
        #expect(body.contains(8_000.formatted()))
        // The only number is the goal: no "you've done N" or "N to go".
        #expect(!body.lowercased().contains("to go"))
        #expect(!body.lowercased().contains("you've done"))
        #expect(MotionReminders.goalReachedBody(steps: 8_150, goal: 8_000, fromHealth: true).hasPrefix("Apple Health shows"))
    }
}

/// Synthetic device-motion traces at the tuned sample rate, modelled on a vertical hop:
/// - flight: free fall reads as ~1 g of user acceleration (gravity removed);
/// - landing: a sharp impact that rings for ~60 ms;
/// - ground contact: a push of up to ~0.8 g that falls to ~0 at take-off.
///
/// Device-only checks these can't cover (do them on an iPhone before changing `Tuning`):
/// - phone held in the hand vs in a zipped trouser pocket vs a loose hoodie pocket;
/// - small hops vs full jumps, carpet vs hard floor, heavy vs light landers;
/// - fast jumping jacks (under 0.3 s between landings) and whether arm swing in the
///   hand pushes flight above `highThreshold`;
/// - brisk walking and stairs with the phone in a pocket must stay at 0;
/// - the no-signal hint after `noSignalAfter` seconds of standing still.
struct WakeUpMovementTuningTests {
    private let tuning = JumpDetector.Tuning.standard
    private var dt: Double { 1 / tuning.sampleRate }

    /// Small deterministic jitter so traces aren't perfectly smooth.
    private struct Jitter {
        var state: UInt64 = 0x9E3779B97F4A7C15
        mutating func next(_ amplitude: Double) -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return (Double(state >> 33) / Double(1 << 31) - 0.5) * 2 * amplitude
        }
    }

    /// `count` hops; returns (time, magnitude) samples.
    private func hops(
        count: Int,
        flight: Double = 0.22,
        contact: Double = 0.32,
        impact: Double = 2.0,
        flightNoise: Double = 0.05
    ) -> [(Double, Double)] {
        var jitter = Jitter()
        var samples: [(Double, Double)] = []
        var t = 0.0
        // Standing still before the first hop.
        for _ in 0..<25 { samples.append((t, abs(jitter.next(0.05)))); t += dt }
        for _ in 0..<count {
            var phase = 0.0
            while phase < flight {
                samples.append((t, 1.0 + jitter.next(flightNoise))); t += dt; phase += dt
            }
            phase = 0
            while phase < contact {
                let push = 0.8 * sin(.pi * phase / contact)
                let ring = impact * exp(-phase / 0.025) * abs(cos(2 * .pi * phase / 0.04))
                samples.append((t, max(push, ring) + abs(jitter.next(0.02)))); t += dt; phase += dt
            }
        }
        for _ in 0..<25 { samples.append((t, abs(jitter.next(0.05)))); t += dt }
        return samples
    }

    private func landings(_ samples: [(Double, Double)]) -> Int {
        var detector = JumpDetector(tuning: tuning)
        for (t, g) in samples { detector.process(time: t, magnitude: g) }
        return detector.landings
    }

    @Test func tuningIsTheOneSetTheCounterUses() {
        #expect(JumpDetector().tuning == .standard)
        #expect(tuning.rearmThreshold < tuning.highThreshold)
        // A real landing's ringing (~60 ms) must fit inside the minimum gap.
        #expect(tuning.minInterval > 0.1)
    }

    @Test(arguments: [1.4, 2.0, 3.0])
    func fifteenHopsCountFifteen(impact: Double) {
        #expect(landings(hops(count: 15, impact: impact)) == 15)
    }

    @Test func noisyFlightStillCountsOncePerHop() {
        // Arm swing pushes flight readings past the landing threshold now and then.
        #expect(landings(hops(count: 15, flightNoise: 0.3)) == 15)
    }

    @Test func jumpingJacksCountOneRepPerTwoLandings() {
        let trace = hops(count: 30, flight: 0.16, contact: 0.24, impact: 1.6)
        let counted = landings(trace)
        #expect(counted == 30)
        #expect(JumpDetector.reps(landings: counted, task: .jumpingJacks) == 15)
    }

    @Test func pocketWalkingDoesNotCount() {
        var jitter = Jitter()
        // Two steps a second, heel strikes up to ~1 g, never a free-fall phase.
        let samples = (0..<(Int(tuning.sampleRate) * 20)).map { i -> (Double, Double) in
            let t = Double(i) * dt
            let stride = t.truncatingRemainder(dividingBy: 0.5)
            let strike = stride < 0.06 ? 0.95 : 0.25 + 0.2 * sin(2 * .pi * t * 2)
            return (t, max(0, strike + jitter.next(0.05)))
        }
        #expect(landings(samples) == 0)
    }

    @Test func puttingThePhoneDownCountsAtMostOnce() {
        let samples: [(Double, Double)] = [(0, 0.05), (0.02, 0.3), (0.04, 2.6), (0.06, 0.4), (0.08, 1.9), (0.10, 0.2), (0.12, 1.3), (0.2, 0.02), (1.0, 0.01)]
        #expect(landings(samples) == 1)
    }
}
