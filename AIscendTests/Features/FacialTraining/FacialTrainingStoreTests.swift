import Foundation
import Testing

@testable import AIscend

/// Resume, history and plan progress: per account, and through the account backup.
@MainActor
struct FacialTrainingStoreTests {
    private let uid = "facial-tester"

    private func phone() -> UserDefaults {
        UserDefaults(suiteName: "FacialTrainingStoreTests.\(UUID().uuidString)")!
    }

    private func store(_ defaults: UserDefaults, user: String? = nil) -> FacialTrainingStore {
        FacialTrainingStore(defaults: defaults, userID: user ?? uid)
    }

    private func feedback(for routine: FacialRoutine) -> SessionFeedback {
        SessionFeedback(routineID: routine.id, difficulty: 3, soreness: 2, enjoyment: 4, tensionLevel: 2, fatigue: 2)
    }

    private func snapshot(daysAgo: Int, routineID: UUID = UUID(), now: Date = .now) -> ProgressSnapshot {
        ProgressSnapshot(
            date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!,
            completedRoutineID: routineID,
            weekIndex: 1,
            durationSeconds: 600,
            completedExerciseIDs: [],
            readinessScore: 0.8
        )
    }

    // MARK: Resume

    @Test func resumeIsKeptPerAccountAndSurvivesARelaunch() throws {
        let defaults = phone()
        let first = store(defaults)
        first.generateInitialPlan(profile: .empty)
        let routine = try #require(first.todayRoutine)
        first.saveResume(FacialSessionResume(routineID: routine.id, index: 2, isResting: true, elapsedSeconds: 7, savedAt: .now))

        let relaunched = store(defaults)
        let todays = try #require(relaunched.todayRoutine)
        let resume = try #require(relaunched.resumePoint(for: todays))
        #expect(resume.index == 2)
        #expect(resume.isResting)
        #expect(resume.elapsedSeconds == 7)

        #expect(store(defaults, user: "someone-else").resumePoint == nil)
    }

    @Test func noSessionListsTheSameMoveTwice() {
        let plan = FacialTrainingSessionEngine().generatePlan(profile: .empty)
        for routine in plan.weeks.flatMap(\.routines) {
            let ids = routine.prescriptions.map(\.exercise.id)
            #expect(Set(ids).count == ids.count, "\(routine.title) repeats a move")
        }
    }

    @Test func resumeOnlyCountsForTheSameRoutineTheSameDay() throws {
        let routine = try #require(FacialTrainingSessionEngine().generatePlan(profile: .empty).weeks.first?.routines.first)
        let calendar = Calendar.current
        let now = Date()
        func resume(index: Int = 1, routineID: UUID? = nil, elapsed: Int = 20, savedAt: Date = now) -> FacialSessionResume {
            FacialSessionResume(routineID: routineID ?? routine.id, index: index, isResting: false, elapsedSeconds: elapsed, savedAt: savedAt)
        }

        #expect(FacialTrainingStore.validResume(resume(), for: routine, now: now, calendar: calendar) != nil)
        #expect(FacialTrainingStore.validResume(resume(routineID: UUID()), for: routine, now: now, calendar: calendar) == nil)
        #expect(FacialTrainingStore.validResume(resume(savedAt: now.addingTimeInterval(-86_400 * 2)), for: routine, now: now, calendar: calendar) == nil)
        #expect(FacialTrainingStore.validResume(resume(index: routine.prescriptions.count), for: routine, now: now, calendar: calendar) == nil)
        // A few seconds into the first move isn't worth offering.
        #expect(FacialTrainingStore.validResume(resume(index: 0, elapsed: 4), for: routine, now: now, calendar: calendar) == nil)
        var trackedResume = resume(index: 0, elapsed: 4)
        trackedResume.completedMoveIndices = []
        #expect(FacialTrainingStore.validResume(trackedResume, for: routine, now: now, calendar: calendar) != nil)
    }

    @Test func finishingClearsTheResumePoint() throws {
        let store = store(phone())
        store.generateInitialPlan(profile: .empty)
        let routine = try #require(store.todayRoutine)
        store.saveResume(FacialSessionResume(routineID: routine.id, index: 1, isResting: false, elapsedSeconds: 12, savedAt: .now))
        store.recordCompletion(routine: routine, feedback: feedback(for: routine))
        #expect(store.resumePoint == nil)
    }

    @Test func completedMovesSurviveRelaunchWhenReviewReturnsToTheFirstMove() throws {
        let defaults = phone()
        let first = store(defaults)
        first.generateInitialPlan(profile: .empty)
        let routine = try #require(first.todayRoutine)
        let checkpoint = FacialSessionResume(
            routineID: routine.id, index: 0, isResting: false, elapsedSeconds: 0, savedAt: .now,
            completedMoveIndices: [1], needsReview: true
        )
        first.saveResume(checkpoint)
        #expect(store(defaults).resumePoint(for: routine) == checkpoint)
    }

    // MARK: History

    @Test func historyIsPerAccountAndOnePerDay() throws {
        let defaults = phone()
        let store = store(defaults)
        store.generateInitialPlan(profile: .empty)
        let routine = try #require(store.todayRoutine)
        store.recordCompletion(routine: routine, feedback: feedback(for: routine))
        store.recordCompletion(routine: routine, feedback: feedback(for: routine))
        #expect(store.progress.count == 1)
        #expect(store.hasCompletedToday)
        #expect(store.feedbackHistory.count == 1)

        #expect(self.store(defaults).progress.count == 1)
        #expect(self.store(defaults, user: "someone-else").progress.isEmpty)
    }

    @Test func workoutIsSavedBeforeFeedbackAndFeedbackUpdatesThatWorkout() throws {
        let defaults = phone()
        let store = store(defaults)
        store.generateInitialPlan(profile: .empty)
        let routine = try #require(store.todayRoutine)
        let completionID = try #require(store.recordCompletion(routine: routine))
        #expect(self.store(defaults).hasCompletedToday)
        #expect(self.store(defaults).feedbackHistory.isEmpty)

        let feedback = feedback(for: routine)
        store.saveFeedback(feedback, completionID: UUID())
        #expect(store.feedbackHistory.isEmpty)
        store.saveFeedback(feedback, completionID: completionID)
        store.saveFeedback(feedback, completionID: completionID)
        let persisted = self.store(defaults)
        #expect(persisted.progress.map(\.id) == [completionID])
        #expect(persisted.progress.first?.readinessScore == feedback.readinessScore)
        #expect(persisted.feedbackHistory.map(\.id) == [feedback.id])
    }

    @Test func todayChecklistTickCountsOnceAndCanBeUndone() {
        let store = store(phone())
        store.generateInitialPlan(profile: .empty)
        #expect(store.completeToday())
        #expect(store.completeToday())
        #expect(store.progress.count == 1)
        store.undoToday()
        #expect(!store.hasCompletedToday)
        #expect(store.progress.isEmpty)
    }

    @Test func completeTodayWithoutAPlanSavesNothing() {
        let store = store(phone())
        #expect(!store.completeToday())
        #expect(store.progress.isEmpty)
    }

    // MARK: Plan progress

    @Test func planProgressCountsDistinctDaysSinceThePlanStarted() throws {
        let calendar = Calendar.current
        var plan = FacialTrainingSessionEngine().generatePlan(profile: .empty)
        plan.createdAt = calendar.date(byAdding: .day, value: -10, to: .now)!
        let target = plan.weeks.reduce(0) { $0 + $1.targetSessions }
        let progress = [
            snapshot(daysAgo: 0), snapshot(daysAgo: 2), snapshot(daysAgo: 5),
            snapshot(daysAgo: 30) // before this plan began
        ]
        let result = FacialTrainingStore.planProgress(plan: plan, progress: progress, calendar: calendar)
        #expect(result.done == 3)
        #expect(result.target == target)
        let none = FacialTrainingStore.planProgress(plan: nil, progress: progress, calendar: calendar)
        #expect(none.done == 0 && none.target == 0)
    }

    // MARK: Backup

    @Test func backupRestoresIntoAnEmptyPhone() throws {
        let oldPhone = phone()
        let old = store(oldPhone)
        old.generateInitialPlan(profile: .empty)
        let routine = try #require(old.todayRoutine)
        old.recordCompletion(routine: routine, feedback: feedback(for: routine))
        let backup = try #require(oldPhone.data(forKey: FacialTrainingStore.storageKey(uid)))

        let newPhone = phone()
        #expect(AccountBackup.applyRemote(backup, kind: .facialTraining, namespace: uid, defaults: newPhone) != nil)
        let restored = store(newPhone)
        #expect(restored.plan?.id == old.plan?.id)
        #expect(restored.progress.map(\.id) == old.progress.map(\.id))
        #expect(restored.feedbackHistory.map(\.id) == old.feedbackHistory.map(\.id))
        #expect(restored.hasCompletedToday)
    }

    @Test func mergeKeepsBothPhonesSessionsAndTheNewerPlan() {
        let engine = FacialTrainingSessionEngine()
        var olderPlan = engine.generatePlan(profile: .empty)
        olderPlan.lastUpdatedAt = Date(timeIntervalSinceNow: -3_600)
        let newerPlan = engine.generatePlan(profile: .empty)
        let sharedDay = snapshot(daysAgo: 1)
        let deviceVersionOfSharedDay = snapshot(daysAgo: 1)
        let device = FacialTrainingSaved(
            plan: olderPlan,
            progress: [snapshot(daysAgo: 0), deviceVersionOfSharedDay],
            reminder: FacialTrainingReminderSettings(enabled: true, minutesOfDay: 480)
        )
        let backup = FacialTrainingSaved(plan: newerPlan, progress: [sharedDay, snapshot(daysAgo: 3)])

        let merged = FacialTrainingSaved.merged(device: device, backup: backup)
        #expect(merged.plan?.id == newerPlan.id)
        #expect(merged.progress.count == 3)
        #expect(merged.progress.contains { $0.id == deviceVersionOfSharedDay.id })
        #expect(!merged.progress.contains { $0.id == sharedDay.id })
        #expect(merged.reminder.enabled)
        #expect(FacialTrainingStore.mergedBackup(local: nil, remote: Data("nope".utf8)) == nil)
    }

    @Test func backupCannotReviveACheckpointOlderThanTheCompletion() {
        let routineID = UUID()
        let finish = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let checkpoint = FacialSessionResume(
            routineID: routineID, index: 1, isResting: false, elapsedSeconds: 12,
            savedAt: finish.addingTimeInterval(-1)
        )
        let device = FacialTrainingSaved(progress: [snapshot(daysAgo: 0, routineID: routineID, now: finish)])
        let backup = FacialTrainingSaved(resume: checkpoint)
        #expect(FacialTrainingSaved.merged(device: device, backup: backup).resume == nil)
    }

    @Test func fullHistoryFitsTheBackupDocumentLimit() throws {
        let engine = FacialTrainingSessionEngine()
        let plan = engine.generatePlan(profile: .empty)
        let saved = FacialTrainingSaved(
            plan: plan,
            progress: (0..<FacialTrainingSaved.maxProgress).map { snapshot(daysAgo: $0) },
            feedback: (0..<FacialTrainingSaved.maxFeedback).map { _ in SessionFeedback(routineID: UUID(), difficulty: 3, soreness: 2, enjoyment: 3, tensionLevel: 2, fatigue: 2) }
        )
        // database_rules.md caps localBackups payloads at 500,000 bytes.
        #expect(try JSONEncoder().encode(saved).count < 500_000)
    }

    @Test func oldGlobalKeysMoveIntoTheFirstSignedInAccount() throws {
        let defaults = phone()
        let legacyPlan = FacialTrainingSessionEngine().generatePlan(profile: .empty)
        defaults.set(try JSONEncoder().encode(legacyPlan), forKey: "aiscend.facialTraining.plan")
        defaults.set(try JSONEncoder().encode([snapshot(daysAgo: 1)]), forKey: "aiscend.facialTraining.progress")

        let guest = FacialTrainingStore(defaults: defaults, userID: nil)
        #expect(guest.plan?.id == legacyPlan.id)
        #expect(defaults.data(forKey: "aiscend.facialTraining.plan") != nil)

        let signedIn = store(defaults)
        #expect(signedIn.plan?.id == legacyPlan.id)
        #expect(signedIn.progress.count == 1)
        #expect(defaults.data(forKey: "aiscend.facialTraining.plan") == nil)
        #expect(defaults.data(forKey: FacialTrainingStore.storageKey(uid)) != nil)
    }
}

/// The animation and the rep counter read the same rhythm, so they can't drift apart.
struct FacialRepRhythmTests {
    @Test func everyExerciseHasAGuideAndAMatchingCounter() {
        for exercise in FacialTrainingExerciseLibrary.all {
            let rhythm = FacialRepRhythm.rhythm(for: exercise.animation.pattern, durationSeconds: exercise.baseDurationSeconds)
            #expect(rhythm.cycleSeconds > 0, "\(exercise.id)")
            // Holds have no counter; counted exercises reach their target exactly at the end.
            if exercise.reps == nil || rhythm.sides == .halves {
                #expect(rhythm.totalReps == nil || rhythm.isBreath, "\(exercise.id)")
            } else {
                #expect(rhythm.totalReps != nil, "\(exercise.id)")
                #expect(rhythm.rep(at: Double(exercise.baseDurationSeconds) - 0.01) == rhythm.totalReps, "\(exercise.id)")
            }
        }
    }

    @Test func repTicksOverWhenTheMovementReturns() {
        let rhythm = FacialRepRhythm.rhythm(for: .chinTuck, durationSeconds: 56) // 8 reps, 7 s each
        #expect(rhythm.rep(at: 0) == 1)
        #expect(rhythm.pose(at: 0) == 0)
        #expect(rhythm.pose(at: 3.5) == 1) // holding the tuck mid-rep
        #expect(rhythm.rep(at: 6.99) == 1)
        #expect(rhythm.pose(at: 6.99) < 0.01) // back to start just as the count moves on
        #expect(rhythm.rep(at: 7.01) == 2)
        #expect(rhythm.rep(at: 500) == 8)
        #expect(rhythm.counterLabel(at: 7.5) == "2/8")
    }

    @Test func eachSideCountersAlternate() {
        let sweep = FacialRepRhythm.rhythm(for: .lymphaticMassage, durationSeconds: 75) // 5 each side
        #expect(sweep.counterLabel(at: 1) == "L 1/5")
        #expect(sweep.counterLabel(at: 8) == "R 1/5")
        #expect(sweep.counterLabel(at: 16) == "L 2/5")

        let chewing = FacialRepRhythm.rhythm(for: .chewingProtocol, durationSeconds: 90)
        #expect(chewing.counterLabel(at: 10) == "Left side")
        #expect(chewing.counterLabel(at: 50) == "Right side")
    }

    @Test func breathingIsFourInSixOut() {
        let breath = FacialRepRhythm.rhythm(for: .breathingReset, durationSeconds: 70)
        #expect(breath.isInhaling(at: 3.9))
        #expect(!breath.isInhaling(at: 4.1))
        #expect(breath.pose(at: 4) == 1)
        #expect(breath.counterLabel(at: 12) == "In 2/7")
    }

    @Test func clockStopsWhilePaused() {
        let start = Date(timeIntervalSince1970: 1_000)
        var clock = FacialSessionClock()
        clock.reset(running: true, at: start)
        #expect(clock.seconds(at: start.addingTimeInterval(5)) == 5)
        clock.pause(at: start.addingTimeInterval(5))
        #expect(clock.seconds(at: start.addingTimeInterval(60)) == 5)
        clock.run(at: start.addingTimeInterval(60))
        #expect(clock.seconds(at: start.addingTimeInterval(62)) == 7)
    }
}

struct FacialTrainingReminderTests {
    private let calendar = Calendar(identifier: .gregorian)

    @Test func skipsTodayOnceTrainedAndBooksAWeek() throws {
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!
        let open = FacialTrainingReminderScheduler.fireDates(minutesOfDay: 18 * 60, doneToday: false, now: morning, calendar: calendar)
        #expect(open.count == 7)
        #expect(calendar.isDate(try #require(open.first), inSameDayAs: morning))

        let done = FacialTrainingReminderScheduler.fireDates(minutesOfDay: 18 * 60, doneToday: true, now: morning, calendar: calendar)
        #expect(done.count == 7)
        #expect(!calendar.isDate(try #require(done.first), inSameDayAs: morning))

        let late = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 19))!
        let afterTime = FacialTrainingReminderScheduler.fireDates(minutesOfDay: 18 * 60, doneToday: false, now: late, calendar: calendar)
        #expect(afterTime.allSatisfy { $0 > late })
        #expect(FacialTrainingReminderScheduler.identifiers.allSatisfy { $0.hasPrefix("aiscend.facialtraining.") })
    }
}
