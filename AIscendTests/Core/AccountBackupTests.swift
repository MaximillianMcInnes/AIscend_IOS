import Foundation
import Testing

@testable import AIscend

/// Encode on one phone → restore into another → merge with what's already there.
@MainActor
struct AccountBackupTests {
    private let uid = "backup-tester"
    private let london = TimeZone(identifier: "Europe/London")!
    /// Whole seconds, so ISO-8601 round trips compare equal.
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    private func phone() -> UserDefaults {
        UserDefaults(suiteName: "AccountBackupTests.\(UUID().uuidString)")!
    }

    private func logNight(_ store: SleepLogStore, daysAgo: Int, hours: Double, note: String? = nil, loggedAt: Date? = nil) throws {
        let wake = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        try store.logNight(
            bedtime: wake.addingTimeInterval(-hours * 3600), wakeTime: wake,
            note: note, timeZone: london, now: loggedAt ?? now
        )
    }

    // MARK: Sleep log

    @Test func sleepLogRestoresIntoAnEmptyPhone() throws {
        let oldPhone = phone()
        let old = SleepLogStore(defaults: oldPhone, userID: uid)
        try logNight(old, daysAgo: 1, hours: 7)
        try logNight(old, daysAgo: 2, hours: 8, note: "late film")
        old.setGoal(minutes: 450)
        old.saveCoach(SleepCoachPreferences(wakeMinutes: 420))
        let backup = try #require(oldPhone.data(forKey: SleepLogStore.storageKey(uid)))

        let newPhone = phone()
        #expect(AccountBackup.applyRemote(backup, kind: .sleepLog, namespace: uid, defaults: newPhone) != nil)
        let restored = SleepLogStore(defaults: newPhone, userID: uid)
        #expect(restored.entries == old.entries)
        #expect(restored.goalMinutes == 450)
        #expect(restored.coach == old.coach)
    }

    @Test func sleepLogMergeKeepsBothPhonesNightsAndTheLaterEdit() throws {
        let remoteDefaults = phone()
        let remote = SleepLogStore(defaults: remoteDefaults, userID: uid)
        try logNight(remote, daysAgo: 1, hours: 6, loggedAt: now.addingTimeInterval(3600))
        try logNight(remote, daysAgo: 3, hours: 8)
        remote.setGoal(minutes: 450)
        let backup = try #require(remoteDefaults.data(forKey: SleepLogStore.storageKey(uid)))

        let localDefaults = phone()
        let local = SleepLogStore(defaults: localDefaults, userID: uid)
        try logNight(local, daysAgo: 1, hours: 9)
        try logNight(local, daysAgo: 2, hours: 7)

        AccountBackup.applyRemote(backup, kind: .sleepLog, namespace: uid, defaults: localDefaults)
        let merged = SleepLogStore(defaults: localDefaults, userID: uid)
        #expect(merged.entries.count == 3)
        #expect(merged.entries.first?.timeInBedMinutes == 360)
        #expect(merged.goalMinutes == 450)
    }

    @Test func unreadableBackupLeavesThePhoneAlone() throws {
        let defaults = phone()
        let store = SleepLogStore(defaults: defaults, userID: uid)
        try logNight(store, daysAgo: 1, hours: 7)
        let before = defaults.data(forKey: SleepLogStore.storageKey(uid))
        #expect(AccountBackup.applyRemote(Data("nope".utf8), kind: .sleepLog, namespace: uid, defaults: defaults) == nil)
        #expect(defaults.data(forKey: SleepLogStore.storageKey(uid)) == before)
    }

    // MARK: Care routine

    @Test func careRoutineRestoresIntoAnEmptyPhone() throws {
        let today = RoutineDateKey.value(for: .now)
        let oldPhone = phone()
        let old = CareRoutineStore(defaults: oldPhone, userID: uid)
        var preferences = CareRoutinePreferences()
        preferences.brushingEnabled = true
        preferences.whiteningMinutes = 30
        old.setPreferences(preferences)
        old.complete("oral.brush@am", on: today)
        let backup = try #require(oldPhone.data(forKey: CareRoutineStore.storageKey(uid)))

        let newPhone = phone()
        AccountBackup.applyRemote(backup, kind: .careRoutine, namespace: uid, defaults: newPhone)
        let restored = CareRoutineStore(defaults: newPhone, userID: uid)
        #expect(restored.state == old.state)
    }

    @Test func careRoutineMergeUnitesDaysAndDoneBeatsSkipped() throws {
        let today = RoutineDateKey.value(for: .now)
        let remoteDefaults = phone()
        let remote = CareRoutineStore(defaults: remoteDefaults, userID: uid)
        var preferences = CareRoutinePreferences()
        preferences.flossEnabled = true
        remote.setPreferences(preferences)
        remote.complete("oral.brush@am", on: today)
        remote.skip("oral.floss", on: today)
        remote.setStepsFinished(2, for: "oral.brush@pm", on: today)
        let backup = try #require(remoteDefaults.data(forKey: CareRoutineStore.storageKey(uid)))

        let localDefaults = phone()
        let local = CareRoutineStore(defaults: localDefaults, userID: uid)
        local.complete("oral.floss", on: today)
        local.setStepsFinished(1, for: "oral.brush@pm", on: today)

        AccountBackup.applyRemote(backup, kind: .careRoutine, namespace: uid, defaults: localDefaults)
        local.reload(namespace: uid)
        #expect(local.preferences.flossEnabled)
        #expect(local.isDone("oral.brush@am", on: today))
        #expect(local.isDone("oral.floss", on: today))
        #expect(!local.isSkipped("oral.floss", on: today))
        #expect(local.stepsFinished("oral.brush@pm", on: today) == 2)
    }

    // MARK: Supplements

    private func vitaminD() -> Supplement {
        var supplement = Supplement.new(colorIndex: 0, now: now)
        supplement.name = "Vitamin D"
        supplement.servingAmount = 1
        supplement.servingUnit = .softgel
        supplement.schedule = SupplementSchedule(times: [480], weekdays: [])
        return supplement
    }

    @Test func supplementsRestoreIntoAnEmptyPhone() throws {
        let oldPhone = phone()
        let old = SupplementStore(defaults: oldPhone, userID: uid)
        let item = vitaminD()
        try old.save(item)
        old.logSlot(item, minutes: 480)
        let backup = try #require(oldPhone.data(forKey: SupplementStore.storageKey(uid)))

        let newPhone = phone()
        AccountBackup.applyRemote(backup, kind: .supplements, namespace: uid, defaults: newPhone)
        let restored = SupplementStore(defaults: newPhone, userID: uid)
        #expect(restored.supplements.map(\.id) == [item.id])
        #expect(restored.logs.map(\.id) == old.logs.map(\.id))
    }

    @Test func supplementsMergeKeepsOneLogPerSlotAndBothLists() throws {
        let shared = vitaminD()
        var magnesium = Supplement.new(colorIndex: 1, now: now)
        magnesium.name = "Magnesium"
        magnesium.servingAmount = 1
        magnesium.servingUnit = .softgel
        let remoteDefaults = phone()
        let remote = SupplementStore(defaults: remoteDefaults, userID: uid)
        try remote.save(shared)
        try remote.save(magnesium)
        remote.logSlot(shared, minutes: 480)
        let backup = try #require(remoteDefaults.data(forKey: SupplementStore.storageKey(uid)))

        let localDefaults = phone()
        let local = SupplementStore(defaults: localDefaults, userID: uid)
        try local.save(shared)
        let localLog = local.logSlot(shared, minutes: 480)

        AccountBackup.applyRemote(backup, kind: .supplements, namespace: uid, defaults: localDefaults)
        let merged = SupplementStore(defaults: localDefaults, userID: uid)
        #expect(Set(merged.supplements.map(\.id)) == [shared.id, magnesium.id])
        #expect(merged.logs.count == 1)
        #expect(merged.logs.first?.id == localLog.id)
    }

    // MARK: Learn

    @Test func learnProgressRestoresAndKeepsTheEarliestCompletion() throws {
        let lessons = Array(LearnCatalogue.visibleLessons.prefix(2))
        try #require(lessons.count == 2)
        let remoteDefaults = phone()
        let remote = LearnProgressStore(userID: uid, defaults: remoteDefaults, now: now)
        remote.complete(lessons[0], now: now)
        let backup = try #require(remoteDefaults.data(forKey: LearnProgressStore.key(uid)))

        let emptyPhone = phone()
        AccountBackup.applyRemote(backup, kind: .learnProgress, namespace: uid, defaults: emptyPhone)
        #expect(LearnProgressStore(userID: uid, defaults: emptyPhone, now: now).isCompleted(lessons[0]))

        let localDefaults = phone()
        let local = LearnProgressStore(userID: uid, defaults: localDefaults, now: now)
        local.complete(lessons[0], now: now.addingTimeInterval(3600))
        local.complete(lessons[1], now: now)
        AccountBackup.applyRemote(backup, kind: .learnProgress, namespace: uid, defaults: localDefaults)
        let merged = LearnProgressStore(userID: uid, defaults: localDefaults, now: now)
        #expect(merged.progress.completed[lessons[0].id] == now)
        #expect(merged.isCompleted(lessons[1]))
    }

    // MARK: Today plan

    @Test func todayPlanRestoresAndUnitesCompletedDays() throws {
        let day1 = RoutineDateKey.value(for: Date.now.addingTimeInterval(-2 * 86_400))
        let day2 = RoutineDateKey.value(for: Date.now.addingTimeInterval(-86_400))
        let remoteDefaults = phone()
        let remote = TodayPlanStore(defaults: remoteDefaults, userID: uid)
        #expect(remote.claimPlanCompleted(on: day1))
        remote.setOwnedProducts([.cleanser])
        let backup = try #require(remoteDefaults.data(forKey: TodayPlanStore.storageKey(uid)))

        let emptyPhone = phone()
        AccountBackup.applyRemote(backup, kind: .todayPlan, namespace: uid, defaults: emptyPhone)
        #expect(TodayPlanStore(defaults: emptyPhone, userID: uid).state == remote.state)

        let localDefaults = phone()
        let local = TodayPlanStore(defaults: localDefaults, userID: uid)
        #expect(local.claimPlanCompleted(on: day2))
        AccountBackup.applyRemote(backup, kind: .todayPlan, namespace: uid, defaults: localDefaults)
        let merged = TodayPlanStore(defaults: localDefaults, userID: uid)
        #expect(merged.state.planCompletedDates == [day1, day2])
        #expect(merged.state.ownedProducts == [.cleanser])
    }

    // MARK: Knowledge tasks

    @Test func knowledgeTasksRestoreAndDoneBeatsSkipped() throws {
        let today = RoutineDateKey.value(for: .now)
        let remoteDefaults = phone()
        let remote = KnowledgeTaskStore(defaults: remoteDefaults, userID: uid)
        remote.skip("task.a", on: today)
        remote.complete("task.b", on: today)
        let backup = try #require(remoteDefaults.data(forKey: KnowledgeTaskStore.storageKey(uid)))

        let emptyPhone = phone()
        AccountBackup.applyRemote(backup, kind: .knowledgeTasks, namespace: uid, defaults: emptyPhone)
        #expect(KnowledgeTaskStore(defaults: emptyPhone, userID: uid).state == remote.state)

        let localDefaults = phone()
        let local = KnowledgeTaskStore(defaults: localDefaults, userID: uid)
        local.complete("task.a", on: today)
        AccountBackup.applyRemote(backup, kind: .knowledgeTasks, namespace: uid, defaults: localDefaults)
        let merged = KnowledgeTaskStore(defaults: localDefaults, userID: uid)
        #expect(merged.isDone("task.a", on: today))
        #expect(merged.isDone("task.b", on: today))
        #expect(!merged.isSkipped("task.a", on: today))
    }
}
