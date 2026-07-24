import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class VoiceSessionStore: ObservableObject {
    @Published private(set) var sessions: [VoiceSession] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published var settings: VoiceSettings
    @Published private(set) var goalProfile: VoiceGoalProfile?
    @Published private(set) var weeklyPlan: VoiceWeeklyPlan?
    @Published private(set) var trainingSessions: [VoiceTrainingSession] = []

    private let userId: String
    private let localRepository: VoiceLocalRepository
    private let trainingRepository: VoiceLocalTrainingRepository
    private var hasLoaded = false

    init(userId: String) {
        self.userId = userId
        self.localRepository = VoiceLocalRepository(userId: userId)
        self.trainingRepository = VoiceLocalTrainingRepository(userId: userId)
        self.settings = VoiceLocalRepository.loadSettings(userId: userId)
        self.goalProfile = VoiceLocalRepository.loadGoalProfile(userId: userId)
        self.weeklyPlan = VoiceLocalRepository.loadWeeklyPlan(userId: userId)
    }

    var latestSession: VoiceSession? { sessions.first }
    var completedSessionCount: Int { sessions.count }
    var hasCompletedOnboarding: Bool { goalProfile?.completedAt != nil }

    var currentStreak: Int {
        let days = Set(sessions.map { Calendar.current.startOfDay(for: $0.createdAt) }).sorted(by: >)
        guard let first = days.first else { return 0 }
        let today = Calendar.current.startOfDay(for: .now)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        guard first == today || first == yesterday else { return 0 }
        var count = 1
        for pair in zip(days, days.dropFirst()) {
            guard Calendar.current.dateComponents([.day], from: pair.1, to: pair.0).day == 1 else { break }
            count += 1
        }
        return count
    }
    var longestStreak: Int { VoiceProgressAnalytics.longestStreak(sessions) }

    func load() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        isLoading = true
        defer { isLoading = false }
        do {
            sessions = try await localRepository.load().sorted { $0.createdAt > $1.createdAt }
            trainingSessions = try await trainingRepository.load().sorted { $0.startedAt > $1.startedAt }
            if settings.syncsMetrics {
                let remote = try await VoiceFirestoreRepository.load(userId: userId)
                merge(remote)
                mergeTrainingSessions(try await VoiceFirestoreRepository.loadTrainingSessions(userId: userId))
                if let cloudProfile = try await VoiceFirestoreRepository.loadGoalProfile(userId: userId) {
                    goalProfile = cloudProfile.profile
                    weeklyPlan = cloudProfile.plan
                    VoiceLocalRepository.saveGoalProfile(cloudProfile.profile, plan: cloudProfile.plan, userId: userId)
                }
                try await localRepository.save(sessions)
                try await trainingRepository.save(trainingSessions)
            }
        } catch {
            errorMessage = "Your local voice history is available, but cloud sync could not finish. \(error.localizedDescription)"
        }
    }

    func add(_ session: VoiceSession) async {
        sessions.removeAll { $0.id == session.id }
        sessions.insert(session, at: 0)
        do {
            try await localRepository.save(sessions)
            if settings.syncsMetrics {
                try await VoiceFirestoreRepository.save(session)
                try await VoiceFirestoreRepository.saveSupportingDocuments(session)
                try await VoiceFirestoreRepository.saveAchievements(
                    userId: userId,
                    achievements: VoiceProgressAnalytics.achievements(sessions).filter(\.earned)
                )
                try await VoiceFirestoreRepository.saveProfile(VoiceProfileAggregator.make(userId: userId, sessions: sessions))
            }
        } catch {
            errorMessage = "The analysis finished, but the session could not be synced. \(error.localizedDescription)"
        }
    }

    func delete(_ session: VoiceSession) async {
        do { try await removeAudio(for: session) }
        catch {
            errorMessage = "The session was kept because its recording could not be deleted safely. Try again when connected. \(error.localizedDescription)"
            return
        }
        sessions.removeAll { $0.id == session.id }
        try? await localRepository.save(sessions)
        try? await VoiceFirestoreRepository.delete(session)
        if settings.syncsMetrics { try? await VoiceFirestoreRepository.saveProfile(VoiceProfileAggregator.make(userId: userId, sessions: sessions)) }
    }

    @discardableResult
    func deleteRecording(_ session: VoiceSession, reportErrors: Bool = true) async -> VoiceSession? {
        guard session.audioStoragePath != nil else { return copy(session, audioStoragePath: nil) }
        do {
            try await removeAudio(for: session)
            let updated = copy(session, audioStoragePath: nil)
            replaceSession(session, audioStoragePath: nil)
            try await localRepository.save(sessions)
            try await VoiceFirestoreRepository.markAudioDeleted(sessionId: session.id, userId: userId)
            return updated
        } catch {
            if reportErrors { errorMessage = "The recording could not be deleted. Your metrics were left unchanged. \(error.localizedDescription)" }
            return nil
        }
    }

    /// Removes audio associated with a result that has not been added to history.
    /// No Firestore session document is touched because the draft does not exist there yet.
    @discardableResult
    func discardDraftRecording(_ session: VoiceSession, reportErrors: Bool = true) async -> VoiceSession? {
        guard session.audioStoragePath != nil else { return copy(session, audioStoragePath: nil) }
        do {
            try await removeAudio(for: session)
            return copy(session, audioStoragePath: nil)
        } catch {
            if reportErrors { errorMessage = "The draft recording could not be deleted safely. Try again when connected. \(error.localizedDescription)" }
            return nil
        }
    }

    func deleteAllRecordings() async {
        do {
            try await VoiceAudioStorageService.deleteAll(userId: userId)
            for session in sessions where session.audioStoragePath?.hasPrefix("/") == true {
                if let path = session.audioStoragePath { try? FileManager.default.removeItem(at: URL(fileURLWithPath: path)) }
            }
            sessions = sessions.map { copy($0, audioStoragePath: nil) }
            try await localRepository.save(sessions)
            try await VoiceFirestoreRepository.markAllAudioDeleted(userId: userId)
        } catch { errorMessage = "Some recordings could not be deleted. \(error.localizedDescription)" }
    }

    func deleteAllVoiceData() async {
        do {
            // Delete cloud audio first. If this fails, retain Firestore paths so
            // the user can retry instead of leaving an unreachable object.
            try await VoiceAudioStorageService.deleteAll(userId: userId)
            for session in sessions where session.audioStoragePath?.hasPrefix("/") == true {
                if let path = session.audioStoragePath { try? FileManager.default.removeItem(at: URL(fileURLWithPath: path)) }
            }
            try await VoiceFirestoreRepository.deleteAll(userId: userId)
            sessions = []
            trainingSessions = []
            try await localRepository.deleteAll()
            try await trainingRepository.deleteAll()
            VoiceLocalRepository.deleteSettings(userId: userId)
            settings = VoiceSettings()
            goalProfile = nil
            weeklyPlan = nil
        } catch { errorMessage = "VoiceMaxxing data deletion could not finish. \(error.localizedDescription)" }
    }

    func exportSessionMetrics() throws -> URL {
        let values = sessions.sorted { $0.createdAt < $1.createdAt }.map(VoiceMetricsExport.init)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AIscend-Voice-Metrics-\(userId.prefix(8)).json")
        try encoder.encode(values).write(to: url, options: .atomic)
        return url
    }

    func updateSettings(_ next: VoiceSettings) {
        settings = next
        VoiceLocalRepository.saveSettings(next, userId: userId)
    }

    func saveGoalProfile(_ profile: VoiceGoalProfile, plan: VoiceWeeklyPlan?) async {
        goalProfile = profile
        weeklyPlan = plan
        settings.cloudPrivacyMode = profile.saveRecordingPreference.cloudMode
        settings.syncSessionMetrics = profile.saveRecordingPreference != .doNotUpload
        VoiceLocalRepository.saveSettings(settings, userId: userId)
        VoiceLocalRepository.saveGoalProfile(profile, plan: plan, userId: userId)
        guard settings.syncsMetrics else { return }
        do { try await VoiceFirestoreRepository.saveGoalProfile(profile, plan: plan, userId: userId, sessions: sessions) }
        catch { errorMessage = "Your voice goals were saved on this device, but cloud sync did not finish. \(error.localizedDescription)" }
    }

    func saveTrainingSession(_ session: VoiceTrainingSession) async {
        trainingSessions.removeAll { $0.id == session.id }
        trainingSessions.append(session)
        trainingSessions.sort { $0.startedAt > $1.startedAt }
        do {
            try await trainingRepository.save(trainingSessions)
            if settings.syncsMetrics { try await VoiceFirestoreRepository.saveTrainingSession(session, userId: userId) }
        } catch {
            errorMessage = "The training session is saved on this device, but cloud sync could not finish. \(error.localizedDescription)"
        }
    }

    func pitchTrend(days: Int) -> [VoiceSession] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        return sessions.filter { $0.createdAt >= cutoff && $0.metrics.averagePitchHz != nil }.reversed()
    }

    private func merge(_ remote: [VoiceSession]) {
        var byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        remote.forEach { remoteSession in
            let local = byID[remoteSession.id]
            byID[remoteSession.id] = VoiceSession(
                id: remoteSession.id, userId: remoteSession.userId, createdAt: remoteSession.createdAt,
                durationSeconds: remoteSession.durationSeconds, recordingType: remoteSession.recordingType,
                promptId: remoteSession.promptId,
                audioStoragePath: local?.audioStoragePath ?? remoteSession.audioStoragePath,
                metrics: remoteSession.metrics, coaching: remoteSession.coaching,
                pitchAnalysis: local?.pitchAnalysis ?? remoteSession.pitchAnalysis,
                context: local?.context ?? remoteSession.context
            )
        }
        sessions = byID.values.sorted { $0.createdAt > $1.createdAt }
    }

    private func mergeTrainingSessions(_ remote: [VoiceTrainingSession]) {
        var byID = Dictionary(uniqueKeysWithValues: trainingSessions.map { ($0.id, $0) })
        remote.forEach { byID[$0.id] = $0 }
        trainingSessions = byID.values.sorted { $0.startedAt > $1.startedAt }
    }

    private func replaceSession(_ session: VoiceSession, audioStoragePath: String?) {
        guard let index = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[index] = copy(session, audioStoragePath: audioStoragePath)
    }

    private func removeAudio(for session: VoiceSession) async throws {
        guard let path = session.audioStoragePath else { return }
        if path.hasPrefix("voice_recordings/") { try await VoiceAudioStorageService.delete(path: path, userId: userId) }
        else { try FileManager.default.removeItem(at: URL(fileURLWithPath: path)) }
    }

    private func copy(_ session: VoiceSession, audioStoragePath: String?) -> VoiceSession {
        VoiceSession(id: session.id, userId: session.userId, createdAt: session.createdAt,
            durationSeconds: session.durationSeconds, recordingType: session.recordingType,
            promptId: session.promptId, audioStoragePath: audioStoragePath, metrics: session.metrics,
            coaching: session.coaching, pitchAnalysis: session.pitchAnalysis, context: session.context)
    }
}

private actor VoiceLocalRepository {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(userId: String) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceMaxxing", isDirectory: true)
        fileURL = base.appendingPathComponent("sessions-\(userId.replacingOccurrences(of: "/", with: "_"))").appendingPathExtension("json")
        encoder = JSONEncoder()
        decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        decoder.dateDecodingStrategy = .millisecondsSince1970
    }

    func load() throws -> [VoiceSession] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        return try decoder.decode([VoiceSession].self, from: Data(contentsOf: fileURL))
    }

    func save(_ sessions: [VoiceSession]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(sessions).write(to: fileURL, options: .atomic)
    }

    func deleteAll() throws {
        if FileManager.default.fileExists(atPath: fileURL.path) { try FileManager.default.removeItem(at: fileURL) }
    }

    static func loadSettings(userId: String) -> VoiceSettings {
        guard let data = UserDefaults.standard.data(forKey: "aiscend.voice.settings.\(userId)"),
              let value = try? JSONDecoder().decode(VoiceSettings.self, from: data) else { return VoiceSettings() }
        return value
    }

    static func saveSettings(_ settings: VoiceSettings, userId: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: "aiscend.voice.settings.\(userId)")
    }

    static func deleteSettings(userId: String) {
        UserDefaults.standard.removeObject(forKey: "aiscend.voice.settings.\(userId)")
        UserDefaults.standard.removeObject(forKey: "aiscend.voice.goal-profile.\(userId)")
        UserDefaults.standard.removeObject(forKey: "aiscend.voice.weekly-plan.\(userId)")
    }

    static func loadGoalProfile(userId: String) -> VoiceGoalProfile? {
        decode(VoiceGoalProfile.self, key: "aiscend.voice.goal-profile.\(userId)")
    }

    static func loadWeeklyPlan(userId: String) -> VoiceWeeklyPlan? {
        decode(VoiceWeeklyPlan.self, key: "aiscend.voice.weekly-plan.\(userId)")
    }

    static func saveGoalProfile(_ profile: VoiceGoalProfile, plan: VoiceWeeklyPlan?, userId: String) {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        UserDefaults.standard.set(try? encoder.encode(profile), forKey: "aiscend.voice.goal-profile.\(userId)")
        UserDefaults.standard.set(plan.flatMap { try? encoder.encode($0) }, forKey: "aiscend.voice.weekly-plan.\(userId)")
    }

    private static func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }
}

private actor VoiceLocalTrainingRepository {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(userId: String) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceMaxxing", isDirectory: true)
        fileURL = base.appendingPathComponent("training-sessions-\(userId.replacingOccurrences(of: "/", with: "_"))").appendingPathExtension("json")
        encoder = JSONEncoder(); encoder.dateEncodingStrategy = .millisecondsSince1970
        decoder = JSONDecoder(); decoder.dateDecodingStrategy = .millisecondsSince1970
    }

    func load() throws -> [VoiceTrainingSession] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        return try decoder.decode([VoiceTrainingSession].self, from: Data(contentsOf: fileURL))
    }

    func save(_ sessions: [VoiceTrainingSession]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(sessions).write(to: fileURL, options: .atomic)
    }

    func deleteAll() throws {
        if FileManager.default.fileExists(atPath: fileURL.path) { try FileManager.default.removeItem(at: fileURL) }
    }
}

private enum VoiceFirestoreRepository {
    typealias CloudGoalProfile = (profile: VoiceGoalProfile, plan: VoiceWeeklyPlan?)
    static func save(_ session: VoiceSession) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        try await Firestore.firestore()
            .collection("users").document(session.userId)
            .collection("voice_sessions").document(session.id)
            .setData(payload(session))
        #endif
    }

    static func load(userId: String) async throws -> [VoiceSession] {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return [] }
        let modern = try await Firestore.firestore()
            .collection("users").document(userId)
            .collection("voice_sessions")
            .order(by: "createdAt", descending: true).limit(to: 250).getDocuments()
        let legacy = try await Firestore.firestore()
            .collection("users").document(userId).collection("voiceSessions")
            .order(by: "createdAt", descending: true).limit(to: 250).getDocuments()
        var byID = Dictionary(uniqueKeysWithValues: legacy.documents.compactMap { decode($0.data()) }.map { ($0.id, $0) })
        modern.documents.compactMap { decode($0.data()) }.forEach { byID[$0.id] = $0 }
        return byID.values.sorted { $0.createdAt > $1.createdAt }
        #else
        return []
        #endif
    }

    static func loadTrainingSessions(userId: String) async throws -> [VoiceTrainingSession] {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return [] }
        let snapshot = try await Firestore.firestore().collection("users").document(userId)
            .collection("voice_training_sessions").order(by: "startedAt", descending: true).limit(to: 100).getDocuments()
        return snapshot.documents.compactMap { document in
            let data = document.data()
            guard let id = data["id"] as? String,
                  let startedAt = (data["startedAt"] as? Timestamp)?.dateValue(),
                  let planned = data["plannedExerciseIds"] as? [String],
                  let completed = data["completedExerciseIds"] as? [String],
                  let duration = (data["totalDurationSeconds"] as? NSNumber)?.doubleValue,
                  let pre = data["preSessionCheckin"] as? [String: Any],
                  let pain = pre["hasThroatPain"] as? Bool,
                  let hoarse = pre["isUnusuallyHoarse"] as? Bool,
                  let effortful = pre["speakingFeelsEffortful"] as? Bool,
                  let heavy = pre["trainedHeavilyYesterday"] as? Bool else { return nil }
            let post = (data["postSessionCheckin"] as? [String: Any]).flatMap { value -> VoiceSessionReflection? in
                guard let comfort = (value["comfortScore"] as? NSNumber)?.intValue,
                      let tension = value["feltThroatTension"] as? Bool,
                      let postPain = value["experiencedPain"] as? Bool,
                      let becameHoarse = value["becameHoarse"] as? Bool,
                      let difficulty = (value["difficultyScore"] as? NSNumber)?.intValue,
                      let repeatSession = value["wouldRepeat"] as? Bool else { return nil }
                return VoiceSessionReflection(comfortScore: comfort, feltThroatTension: tension,
                    experiencedPain: postPain, becameHoarse: becameHoarse,
                    difficultyScore: difficulty, wouldRepeat: repeatSession)
            }
            return VoiceTrainingSession(id: id, startedAt: startedAt,
                completedAt: (data["completedAt"] as? Timestamp)?.dateValue(),
                plannedExerciseIds: planned, completedExerciseIds: completed,
                totalDurationSeconds: duration,
                preSessionCheckin: VoiceSafetyCheckin(hasThroatPain: pain, isUnusuallyHoarse: hoarse,
                    speakingFeelsEffortful: effortful, trainedHeavilyYesterday: heavy),
                postSessionCheckin: post,
                practiceRecordingSessionId: data["practiceRecordingSessionId"] as? String)
        }
        #else
        return []
        #endif
    }

    static func saveTrainingSession(_ session: VoiceTrainingSession, userId: String) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        var data: [String: Any] = [
            "id": session.id, "userId": userId, "startedAt": Timestamp(date: session.startedAt),
            "plannedExerciseIds": session.plannedExerciseIds,
            "completedExerciseIds": session.completedExerciseIds,
            "totalDurationSeconds": session.totalDurationSeconds,
            "preSessionCheckin": [
                "hasThroatPain": session.preSessionCheckin.hasThroatPain,
                "isUnusuallyHoarse": session.preSessionCheckin.isUnusuallyHoarse,
                "speakingFeelsEffortful": session.preSessionCheckin.speakingFeelsEffortful,
                "trainedHeavilyYesterday": session.preSessionCheckin.trainedHeavilyYesterday
            ]
        ]
        if let completedAt = session.completedAt { data["completedAt"] = Timestamp(date: completedAt) }
        if let recordingId = session.practiceRecordingSessionId { data["practiceRecordingSessionId"] = recordingId }
        if let reflection = session.postSessionCheckin {
            data["postSessionCheckin"] = [
                "comfortScore": reflection.comfortScore,
                "feltThroatTension": reflection.feltThroatTension,
                "experiencedPain": reflection.experiencedPain,
                "becameHoarse": reflection.becameHoarse,
                "difficultyScore": reflection.difficultyScore,
                "wouldRepeat": reflection.wouldRepeat
            ]
        }
        try await Firestore.firestore().collection("users").document(userId)
            .collection("voice_training_sessions").document(session.id).setData(data)
        #endif
    }

    static func loadGoalProfile(userId: String) async throws -> CloudGoalProfile? {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return nil }
        let snapshot = try await Firestore.firestore().collection("users").document(userId)
            .collection("voice_profile").document("current").getDocument()
        guard let data = snapshot.data(), let rawGoals = data["goals"] as? [String],
              let experienceRaw = data["experienceLevel"] as? String,
              let experience = VoiceTrainingExperience(rawValue: experienceRaw),
              let minutes = (data["preferredDailyMinutes"] as? NSNumber)?.intValue,
              let privacyRaw = data["recordingPrivacyMode"] as? String,
              let privacy = VoiceRecordingPrivacyMode(rawValue: privacyRaw),
              let reminders = data["remindersEnabled"] as? Bool,
              let baseline = data["baselineCompleted"] as? Bool else { return nil }
        let reminder = (data["reminderSchedule"] as? [String: Any]).map {
            VoiceReminderSchedule(weekdays: $0["weekdays"] as? [Int] ?? [],
                hour: ($0["hour"] as? NSNumber)?.intValue ?? 18,
                minute: ($0["minute"] as? NSNumber)?.intValue ?? 0)
        }
        let profile = VoiceGoalProfile(goals: rawGoals.compactMap(VoiceGoal.init(rawValue:)),
            experienceLevel: experience, preferredDailyMinutes: minutes, saveRecordingPreference: privacy,
            remindersEnabled: reminders, baselineCompleted: baseline,
            hasCurrentThroatPain: data["hasCurrentThroatPain"] as? Bool ?? false,
            hasPersistentHoarseness: data["hasPersistentHoarseness"] as? Bool ?? false,
            previouslyWorkedWithVoiceCoach: data["previouslyWorkedWithVoiceCoach"] as? Bool ?? false,
            reminderSchedule: reminder, completedAt: (data["onboardingCompletedAt"] as? Timestamp)?.dateValue())
        return (profile, decodePlan(data["weeklyPlan"] as? [String: Any]))
        #else
        return nil
        #endif
    }

    static func saveGoalProfile(_ profile: VoiceGoalProfile, plan: VoiceWeeklyPlan?, userId: String, sessions: [VoiceSession]) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        let user = Firestore.firestore().collection("users").document(userId)
        var data = profilePayload(VoiceProfileAggregator.make(userId: userId, sessions: sessions,
            preferredGoalIds: profile.goals.map(\.rawValue)))
        data["goals"] = profile.goals.map(\.rawValue)
        data["experienceLevel"] = profile.experienceLevel.rawValue
        data["preferredDailyMinutes"] = profile.preferredDailyMinutes
        data["recordingPrivacyMode"] = profile.saveRecordingPreference.rawValue
        data["remindersEnabled"] = profile.remindersEnabled
        data["baselineCompleted"] = profile.baselineCompleted
        data["hasCurrentThroatPain"] = profile.hasCurrentThroatPain
        data["hasPersistentHoarseness"] = profile.hasPersistentHoarseness
        data["previouslyWorkedWithVoiceCoach"] = profile.previouslyWorkedWithVoiceCoach
        if let completedAt = profile.completedAt { data["onboardingCompletedAt"] = Timestamp(date: completedAt) }
        else { data["onboardingCompletedAt"] = FieldValue.delete() }
        if let schedule = profile.reminderSchedule {
            data["reminderSchedule"] = ["weekdays": schedule.weekdays, "hour": schedule.hour, "minute": schedule.minute]
        } else { data["reminderSchedule"] = FieldValue.delete() }
        data["weeklyPlan"] = plan.map(planPayload) ?? FieldValue.delete()
        try await user.collection("voice_profile").document("current").setData(data, merge: true)

        let selected = Set(profile.goals.map(\.rawValue))
        let existing = try await user.collection("voice_goals").getDocuments()
        for document in existing.documents where !selected.contains(document.documentID) { try await document.reference.delete() }
        for goal in profile.goals {
            let document = user.collection("voice_goals").document(goal.rawValue)
            var goalData: [String: Any] = ["id": goal.rawValue, "userId": userId, "title": goal.title,
                "metric": goal.rawValue, "targetDirection": goal.firestoreDirection, "isActive": true]
            let goalSnapshot = try await document.getDocument()
            if !goalSnapshot.exists { goalData["createdAt"] = FieldValue.serverTimestamp() }
            try await document.setData(goalData, merge: true)
        }
        #endif
    }

    static func delete(_ session: VoiceSession) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        let user = Firestore.firestore().collection("users").document(session.userId)
        try await user.collection("voice_sessions").document(session.id).delete()
        try? await user.collection("voice_checkins").document(session.id).delete()
        try? await user.collection("voice_training_sessions").document(session.id).delete()
        #endif
    }

    static func markAudioDeleted(sessionId: String, userId: String) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        try await Firestore.firestore().collection("users").document(userId).collection("voice_sessions").document(sessionId)
            .updateData(["audioStoragePath": FieldValue.delete(), "audioDeletedAt": FieldValue.serverTimestamp()])
        #endif
    }

    static func markAllAudioDeleted(userId: String) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        let documents = try await Firestore.firestore().collection("users").document(userId).collection("voice_sessions").getDocuments()
        for document in documents.documents {
            try await document.reference.updateData(["audioStoragePath": FieldValue.delete(), "audioDeletedAt": FieldValue.serverTimestamp()])
        }
        #endif
    }

    static func saveProfile(_ profile: VoiceProfileSummary) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        try await Firestore.firestore().collection("users").document(profile.userId)
            .collection("voice_profile").document("current").setData(profilePayload(profile), merge: true)
        #endif
    }

    static func saveSupportingDocuments(_ session: VoiceSession) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady, let context = session.context else { return }
        let user = Firestore.firestore().collection("users").document(session.userId)
        var checkin: [String: Any] = [
            "id": session.id, "userId": session.userId, "createdAt": FieldValue.serverTimestamp(),
            "sessionId": session.id, "strainScore": context.reportedStrain ? 1 : 0,
            "hoarseness": context.reportedHoarseness, "pain": context.reportedPain
        ]
        if let comfort = context.comfortScore { checkin["comfortScore"] = comfort }
        try await user.collection("voice_checkins").document(session.id).setData(checkin, merge: true)
        if let exerciseId = context.completedExerciseId {
            try await user.collection("voice_training_sessions").document(session.id).setData([
                "id": session.id, "userId": session.userId, "exerciseId": exerciseId,
                "startedAt": Timestamp(date: session.createdAt.addingTimeInterval(-session.durationSeconds)),
                "completedAt": FieldValue.serverTimestamp(), "durationSeconds": session.durationSeconds,
                "completed": true
            ], merge: true)
        }
        #endif
    }

    static func saveAchievements(userId: String, achievements: [VoiceAchievement]) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        let collection = Firestore.firestore().collection("users").document(userId).collection("voice_achievements")
        for achievement in achievements {
            let document = collection.document(achievement.id)
            let existing = try await document.getDocument()
            guard !existing.exists else { continue }
            try await document.setData([
                "id": achievement.id, "userId": userId, "achievementId": achievement.id,
                "earnedAt": FieldValue.serverTimestamp()
            ])
        }
        #endif
    }

    static func deleteAll(userId: String) async throws {
        #if canImport(FirebaseFirestore)
        guard FirebaseBootstrapper.isReady else { return }
        let collections = ["voice_sessions", "voiceSessions", "voice_training_sessions", "voice_goals", "voice_checkins", "voice_achievements"]
        for name in collections {
            let snapshot = try await Firestore.firestore().collection("users").document(userId).collection(name).getDocuments()
            for document in snapshot.documents { try await document.reference.delete() }
        }
        try await Firestore.firestore().collection("users").document(userId).collection("voice_profile").document("current").delete()
        #endif
    }

    #if canImport(FirebaseFirestore)
    private static func payload(_ session: VoiceSession) -> [String: Any] {
        let m = session.metrics
        var metrics: [String: Any] = ["confidenceScore": m.confidenceScore]
        func set(_ key: String, _ value: Double?) { if let value { metrics[key] = value } }
        set("averagePitchHz", m.averagePitchHz); set("medianPitchHz", m.medianPitchHz)
        set("minimumPitchHz", m.minimumPitchHz); set("maximumPitchHz", m.maximumPitchHz)
        set("pitchRangeHz", m.pitchRangeHz); set("pitchRangeSemitones", m.pitchRangeSemitones)
        set("pitchVariation", m.pitchVariation); set("voicedPercentage", m.voicedPercentage)
        set("speakingRateWordsPerMinute", m.speakingRateWordsPerMinute)
        set("averagePauseDuration", m.averagePauseDuration); set("vocalStabilityScore", m.vocalStabilityScore)
        set("estimatedResonanceScore", m.estimatedResonanceScore)
        var value: [String: Any] = [
            "id": session.id, "userId": session.userId, "createdAt": FieldValue.serverTimestamp(),
            "durationSeconds": session.durationSeconds, "recordingType": session.recordingType.rawValue,
            "metrics": metrics, "schemaVersion": 4, "analysisVersion": "voice-v1", "qualityWarnings": []
        ]
        setMetric(&metrics, key: "comfortableLowHz", value: session.pitchAnalysis?.percentile10Hz)
        setMetric(&metrics, key: "comfortableHighHz", value: session.pitchAnalysis?.percentile90Hz)
        value["metrics"] = metrics
        if let promptId = session.promptId { value["promptId"] = promptId }
        if let path = session.audioStoragePath, path.hasPrefix("voice_recordings/\(session.userId)/\(session.id)/") { value["audioStoragePath"] = path }
        if let context = session.context {
            var encoded: [String: Any] = [
                "trainingMinutes": context.trainingMinutes, "reportedStrain": context.reportedStrain,
                "reportedHoarseness": context.reportedHoarseness, "reportedPain": context.reportedPain
            ]
            if let exercise = context.completedExerciseId { encoded["completedExerciseId"] = exercise }
            if let comfort = context.comfortScore { encoded["comfortScore"] = comfort }
            if let route = context.microphoneRoute { encoded["microphoneRoute"] = route }
            if let environment = context.recordingEnvironment { encoded["recordingEnvironment"] = environment.rawValue }
            if let quality = context.signalQualityScore { encoded["signalQualityScore"] = quality }
            value["context"] = encoded
            var checkin: [String: Any] = ["strainScore": context.reportedStrain ? 1 : 0,
                "hoarseness": context.reportedHoarseness, "pain": context.reportedPain]
            if let comfort = context.comfortScore { checkin["comfortScore"] = comfort }
            value["checkin"] = checkin
        }
        // Local filesystem paths stay on device. This field remains decodable
        // only for a future backend-issued Firebase Storage object path.
        if let coaching = session.coaching {
            func encodedPoint(_ point: VoiceCoachingPoint) -> [String: Any] {
                ["category": point.category.rawValue, "score": point.score, "status": point.status.rawValue,
                 "observation": point.observation, "recommendation": point.recommendation,
                 "exerciseIds": point.exerciseIds, "priority": point.priority.rawValue]
            }
            value["coaching"] = [
                "summary": coaching.summary,
                "strengthPoints": coaching.strengths.map(encodedPoint), "priorityPoints": coaching.priorities.map(encodedPoint),
                "recommendedExercises": coaching.recommendedExercises, "safetyWarnings": coaching.safetyWarnings,
                "nextSessionGoal": coaching.nextSessionGoal,
                // Keep the original envelope for installed clients that predate category coaching.
                "strengths": coaching.strengths.map(\.observation), "focusAreas": coaching.focusAreas,
                "recommendedExerciseIds": coaching.recommendedExerciseIds, "safetyNote": coaching.safetyNote
            ]
            value["coachingSummary"] = ["summary": coaching.summary, "priorityExerciseIds": coaching.recommendedExercises]
        }
        return value
    }

    private static func setMetric(_ metrics: inout [String: Any], key: String, value: Double?) { if let value { metrics[key] = value } }

    private static func profilePayload(_ profile: VoiceProfileSummary) -> [String: Any] {
        func aggregate(_ value: VoiceAggregate) -> [String: Any] {
            var data: [String: Any] = ["sessionCount": value.sessionCount]
            setMetric(&data, key: "averagePitchHz", value: value.averagePitchHz)
            setMetric(&data, key: "medianPitchHz", value: value.medianPitchHz)
            setMetric(&data, key: "comfortableLowHz", value: value.comfortableLowHz)
            setMetric(&data, key: "comfortableHighHz", value: value.comfortableHighHz)
            setMetric(&data, key: "averageStabilityScore", value: value.averageStabilityScore)
            setMetric(&data, key: "averageComfortScore", value: value.averageComfortScore)
            return data
        }
        func snapshot(_ value: VoiceProfileSessionSnapshot) -> [String: Any] {
            var data: [String: Any] = ["sessionId": value.sessionId, "createdAt": Timestamp(date: value.createdAt),
                "recordingType": value.recordingType.rawValue, "confidenceScore": value.confidenceScore]
            setMetric(&data, key: "averagePitchHz", value: value.averagePitchHz)
            setMetric(&data, key: "medianPitchHz", value: value.medianPitchHz)
            setMetric(&data, key: "comfortableLowHz", value: value.comfortableLowHz)
            setMetric(&data, key: "comfortableHighHz", value: value.comfortableHighHz)
            setMetric(&data, key: "stabilityScore", value: value.stabilityScore)
            return data
        }
        var data: [String: Any] = [
            "userId": profile.userId, "updatedAt": FieldValue.serverTimestamp(), "schemaVersion": 1,
            "sevenDayAggregate": aggregate(profile.sevenDay), "thirtyDayAggregate": aggregate(profile.thirtyDay),
            "allTimeAggregate": aggregate(profile.allTime), "currentStreak": profile.currentStreakDays,
            "longestStreak": profile.longestStreakDays, "preferredGoals": profile.preferredGoalIds,
            "safetySettings": ["stopOnPain": profile.stopOnPain, "stopOnHoarseness": profile.stopOnHoarseness]
        ]
        data["firstBaselineSessionId"] = profile.firstBaselineSessionId ?? FieldValue.delete()
        data["latestSessionId"] = profile.latestSessionId ?? FieldValue.delete()
        data["firstBaseline"] = profile.firstBaseline.map(snapshot) ?? FieldValue.delete()
        data["latestSession"] = profile.latestSession.map(snapshot) ?? FieldValue.delete()
        if let date = profile.lastTrainingDate { data["lastTrainingDate"] = Timestamp(date: date) }
        else { data["lastTrainingDate"] = FieldValue.delete() }
        return data
    }

    private static func planPayload(_ plan: VoiceWeeklyPlan) -> [String: Any] {
        ["week": plan.week, "dailyTargetMinutes": plan.dailyTargetMinutes,
         "sessions": plan.sessions.map { ["day": $0.day, "exerciseIds": $0.exerciseIds, "isRestDay": $0.isRestDay] },
         "safetyHold": plan.safetyHold, "generatedAt": Timestamp(date: plan.generatedAt)]
    }

    private static func decodePlan(_ data: [String: Any]?) -> VoiceWeeklyPlan? {
        guard let data, let week = (data["week"] as? NSNumber)?.intValue,
              let minutes = (data["dailyTargetMinutes"] as? NSNumber)?.intValue,
              let safetyHold = data["safetyHold"] as? Bool,
              let generated = data["generatedAt"] as? Timestamp else { return nil }
        let days = (data["sessions"] as? [[String: Any]] ?? []).compactMap { value -> VoiceWeeklyPlanDay? in
            guard let day = (value["day"] as? NSNumber)?.intValue,
                  let exerciseIds = value["exerciseIds"] as? [String],
                  let rest = value["isRestDay"] as? Bool else { return nil }
            return VoiceWeeklyPlanDay(day: day, exerciseIds: exerciseIds, isRestDay: rest)
        }
        return VoiceWeeklyPlan(week: week, dailyTargetMinutes: minutes, sessions: days,
            safetyHold: safetyHold, generatedAt: generated.dateValue())
    }

    private static func decode(_ data: [String: Any]) -> VoiceSession? {
        guard let id = data["id"] as? String, let userId = data["userId"] as? String,
              let timestamp = data["createdAt"] as? Timestamp,
              let duration = data["durationSeconds"] as? Double,
              let rawType = data["recordingType"] as? String, let type = VoiceRecordingType(rawValue: rawType),
              let m = data["metrics"] as? [String: Any] else { return nil }
        func number(_ key: String) -> Double? { (m[key] as? NSNumber)?.doubleValue }
        let metrics = VoiceMetrics(
            averagePitchHz: number("averagePitchHz"), medianPitchHz: number("medianPitchHz"),
            minimumPitchHz: number("minimumPitchHz"), maximumPitchHz: number("maximumPitchHz"),
            pitchRangeHz: number("pitchRangeHz"), pitchRangeSemitones: number("pitchRangeSemitones"),
            pitchVariation: number("pitchVariation"), voicedPercentage: number("voicedPercentage"),
            speakingRateWordsPerMinute: number("speakingRateWordsPerMinute"), averagePauseDuration: number("averagePauseDuration"),
            vocalStabilityScore: number("vocalStabilityScore"), estimatedResonanceScore: number("estimatedResonanceScore"),
            confidenceScore: number("confidenceScore") ?? 0
        )
        let coachingData = data["coaching"] as? [String: Any]
        let coaching = coachingData.flatMap { item -> VoiceCoachingResult? in
            guard let summary = item["summary"] as? String else { return nil }
            func decodedPoints(_ key: String) -> [VoiceCoachingPoint] {
                guard let values = item[key] as? [[String: Any]] else { return [] }
                return values.compactMap { value in
                    guard let rawCategory = value["category"] as? String, let category = VoiceCoachingCategory(rawValue: rawCategory),
                          let score = (value["score"] as? NSNumber)?.intValue,
                          let rawStatus = value["status"] as? String, let status = VoiceCoachingStatus(rawValue: rawStatus),
                          let observation = value["observation"] as? String, let recommendation = value["recommendation"] as? String,
                          let rawPriority = value["priority"] as? String, let priority = VoiceCoachingPriority(rawValue: rawPriority) else { return nil }
                    return VoiceCoachingPoint(category: category, score: score, status: status, observation: observation,
                        recommendation: recommendation, exerciseIds: value["exerciseIds"] as? [String] ?? [], priority: priority)
                }
            }
            var strengths = decodedPoints("strengthPoints")
            var priorities = decodedPoints("priorityPoints")
            if strengths.isEmpty {
                strengths = (item["strengths"] as? [String] ?? []).map { VoiceCoachingPoint(category: .pitchStability, score: 70, status: .stable, observation: $0, recommendation: "Continue comfortable practice.", exerciseIds: [], priority: .low) }
            }
            if priorities.isEmpty {
                priorities = (item["focusAreas"] as? [String] ?? []).map { VoiceCoachingPoint(category: .strainPrevention, score: 50, status: .focus, observation: $0, recommendation: $0, exerciseIds: ["vocal_warm_up_01"], priority: .medium) }
            }
            return VoiceCoachingResult(summary: summary, strengths: strengths, priorities: priorities,
                recommendedExercises: item["recommendedExercises"] as? [String] ?? item["recommendedExerciseIds"] as? [String] ?? [],
                safetyWarnings: item["safetyWarnings"] as? [String] ?? [item["safetyNote"] as? String ?? VoiceSafety.shortDisclaimer],
                nextSessionGoal: item["nextSessionGoal"] as? String ?? "Repeat the same phrase with a relaxed, comfortable voice.")
        }
        let contextData = data["context"] as? [String: Any]
        let context = contextData.map { value in
            VoiceSessionContext(
                trainingMinutes: (value["trainingMinutes"] as? NSNumber)?.doubleValue ?? 0,
                completedExerciseId: value["completedExerciseId"] as? String,
                comfortScore: (value["comfortScore"] as? NSNumber)?.doubleValue,
                reportedStrain: value["reportedStrain"] as? Bool ?? false,
                reportedHoarseness: value["reportedHoarseness"] as? Bool ?? false,
                reportedPain: value["reportedPain"] as? Bool ?? false,
                microphoneRoute: value["microphoneRoute"] as? String,
                recordingEnvironment: (value["recordingEnvironment"] as? String).flatMap(VoiceRecordingEnvironment.init(rawValue:)),
                signalQualityScore: (value["signalQualityScore"] as? NSNumber)?.doubleValue
            )
        }
        return VoiceSession(id: id, userId: userId, createdAt: timestamp.dateValue(), durationSeconds: duration,
            recordingType: type, promptId: data["promptId"] as? String, audioStoragePath: data["audioStoragePath"] as? String,
            metrics: metrics, coaching: coaching, context: context)
    }
    #endif
}
