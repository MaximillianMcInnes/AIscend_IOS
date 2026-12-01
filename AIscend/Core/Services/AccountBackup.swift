//
//  AccountBackup.swift
//  AIscend
//
//  Some progress lives only in UserDefaults (sleep log, care routine, ...), so a new
//  phone or a reinstall used to wipe it. Each of those stores is copied, as the same
//  JSON it keeps locally, to Users/{uid}/localBackups/{kind}.
//
//  Cost rules (see FirestoreReadPolicy): one cache-first query per account per
//  install restores everything; after that nothing is read again. Writes wait for a
//  quiet moment (or the app going to the background) and go out as one batch.
//  Uploads for an account start only after its restore check, so an empty new
//  phone can never overwrite a fuller backup.
//

import Combine
import Foundation

#if canImport(FirebaseFirestore)
import FirebaseAuth
import FirebaseFirestore
#endif

enum AccountBackupKind: String, CaseIterable, Sendable {
    case sleepLog
    case careRoutine
    case supplements
    case learnProgress
    case todayPlan
    case knowledgeTasks
    case facialTraining
    case skinCareSessions

    func localKey(_ namespace: String) -> String {
        switch self {
        case .sleepLog: SleepLogStore.storageKey(namespace)
        case .careRoutine: CareRoutineStore.storageKey(namespace)
        case .supplements: SupplementStore.storageKey(namespace)
        case .learnProgress: LearnProgressStore.key(namespace)
        case .todayPlan: TodayPlanStore.storageKey(namespace)
        case .knowledgeTasks: KnowledgeTaskStore.storageKey(namespace)
        case .facialTraining: FacialTrainingStore.storageKey(namespace)
        case .skinCareSessions: SkinCareSessionStore.storageKey(namespace)
        }
    }

    /// Union of the device copy and the backup; nil when the backup can't be read.
    func merged(local: Data?, remote: Data) -> Data? {
        switch self {
        case .sleepLog: SleepLogStore.mergedBackup(local: local, remote: remote)
        case .careRoutine: CareRoutineStore.mergedBackup(local: local, remote: remote)
        case .supplements: SupplementStore.mergedBackup(local: local, remote: remote)
        case .learnProgress: LearnProgressStore.mergedBackup(local: local, remote: remote)
        case .todayPlan: TodayPlanStore.mergedBackup(local: local, remote: remote)
        case .knowledgeTasks: KnowledgeTaskStore.mergedBackup(local: local, remote: remote)
        case .facialTraining: FacialTrainingStore.mergedBackup(local: local, remote: remote)
        case .skinCareSessions: SkinCareSessionStore.mergedBackup(local: local, remote: remote)
        }
    }

    /// Tells live stores the device copy changed under them.
    @MainActor
    func reload(namespace: String) {
        switch self {
        case .sleepLog: SleepLogStore.reloadAll(namespace: namespace)
        case .careRoutine: CareRoutineStore.shared.reload(namespace: namespace)
        // Learn's store is rebuilt each time Learn opens, so it reads the restored copy then.
        case .supplements, .learnProgress, .todayPlan, .knowledgeTasks, .facialTraining, .skinCareSessions:
            NotificationCenter.default.post(name: AccountBackup.didRestore, object: rawValue, userInfo: ["namespace": namespace])
        }
    }
}

@MainActor
final class AccountBackup {
    static let shared = AccountBackup()

    /// Posted after a restore rewrote a store's device copy; object is the kind's raw
    /// value, userInfo["namespace"] the account. Stores without a shared instance observe it.
    static let didRestore = Notification.Name("aiscend.localBackup.didRestore")
    static let collectionName = "localBackups"
    static let schemaVersion = 1
    static let debounce: Duration = .seconds(15)

    private let defaults: UserDefaults
    private var pending: [String: (uid: String, kind: AccountBackupKind, data: Data)] = [:]
    private var flushTask: Task<Void, Never>?
    private var restoring: Set<String> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Runs `reload` with the account namespace whenever a restore rewrites `kind`.
    static func onRestore(_ kind: AccountBackupKind, reload: @escaping @MainActor (String) -> Void) -> AnyCancellable {
        NotificationCenter.default.publisher(for: didRestore)
            .filter { $0.object as? String == kind.rawValue }
            .compactMap { $0.userInfo?["namespace"] as? String }
            .receive(on: DispatchQueue.main)
            .sink { namespace in MainActor.assumeIsolated { reload(namespace) } }
    }

    private static func restoredKey(_ uid: String) -> String { "aiscend.localBackup.restored.v1.\(uid)" }

    func hasRestored(_ uid: String) -> Bool { defaults.bool(forKey: Self.restoredKey(uid)) }

    // MARK: Upload

    /// Called by a store after it saves. `namespace` is the store's account key; guest
    /// and test namespaces never match a restored Firebase account, so they stay local.
    func scheduleUpload(_ kind: AccountBackupKind, namespace: String, data: Data) {
        guard hasRestored(namespace) else { return }
        pending["\(namespace)/\(kind.rawValue)"] = (namespace, kind, data)
        flushTask?.cancel()
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            self?.flushNow()
        }
    }

    /// Sends everything waiting, as one batch. Firestore keeps the batch in its local
    /// queue when offline and sends it on the next connection.
    func flushNow() {
        flushTask?.cancel()
        flushTask = nil
        #if canImport(FirebaseFirestore)
        guard let currentUID = Auth.auth().currentUser?.uid else { return }
        let ready = pending.values.filter { $0.uid == currentUID }
        // Another account's leftovers can't be written by this user; drop them.
        pending.removeAll()
        guard !ready.isEmpty else { return }
        let firestore = Firestore.firestore()
        let batch = firestore.batch()
        for item in ready {
            batch.setData([
                "payload": item.data,
                "schemaVersion": Self.schemaVersion,
                "updatedAt": FieldValue.serverTimestamp()
            ], forDocument: Self.document(firestore, uid: item.uid, kind: item.kind))
        }
        batch.commit { error in
            #if DEBUG
            if let error { print("AIscend local backup write failed:", error.localizedDescription) }
            #endif
        }
        #else
        pending.removeAll()
        #endif
    }

    /// Removes one store's backup, for "delete all" actions in the app.
    func deleteBackup(_ kind: AccountBackupKind, namespace: String) {
        pending["\(namespace)/\(kind.rawValue)"] = nil
        #if canImport(FirebaseFirestore)
        guard Auth.auth().currentUser?.uid == namespace else { return }
        Self.document(Firestore.firestore(), uid: namespace, kind: kind).delete()
        #endif
    }

    // MARK: Restore

    /// Once per account per install: reads the backups (cache first) and merges each
    /// into the device copy. Failure leaves the flag unset, so the next sign-in or
    /// launch tries again, and uploads stay off until it works.
    func restoreIfNeeded(userID: String?) async {
        #if canImport(FirebaseFirestore)
        guard let uid = userID?.trimmingCharacters(in: .whitespacesAndNewlines), !uid.isEmpty,
              uid == Auth.auth().currentUser?.uid,
              !hasRestored(uid), !restoring.contains(uid) else { return }
        restoring.insert(uid)
        defer { restoring.remove(uid) }
        let collection = Firestore.firestore().collection("Users").document(uid).collection(Self.collectionName)
        guard let snapshot = try? await FirestoreReadPolicy.$prefersCache.withValue(true, operation: {
            try await collection.aiscendGetDocuments()
        }) else { return }
        var remote: [AccountBackupKind: Data] = [:]
        for document in snapshot.documents {
            if let kind = AccountBackupKind(rawValue: document.documentID),
               let data = document.data()["payload"] as? Data {
                remote[kind] = data
            }
        }
        defaults.set(true, forKey: Self.restoredKey(uid))
        for kind in AccountBackupKind.allCases {
            let local = defaults.data(forKey: kind.localKey(uid))
            if let backup = remote[kind] {
                // An unreadable backup is left alone rather than replaced by the device copy.
                guard let merged = Self.applyRemote(backup, kind: kind, namespace: uid, defaults: defaults) else { continue }
                kind.reload(namespace: uid)
                if merged != backup { scheduleUpload(kind, namespace: uid, data: merged) }
            } else if let local {
                // Nothing backed up yet (first run after this update): send the device copy.
                scheduleUpload(kind, namespace: uid, data: local)
            }
        }
        #endif
    }

    /// Merges a backup into the device copy and saves the result. Returns what was saved.
    @discardableResult
    nonisolated static func applyRemote(_ remote: Data, kind: AccountBackupKind, namespace: String, defaults: UserDefaults) -> Data? {
        let key = kind.localKey(namespace)
        guard let merged = kind.merged(local: defaults.data(forKey: key), remote: remote) else { return nil }
        defaults.set(merged, forKey: key)
        return merged
    }

    #if canImport(FirebaseFirestore)
    private static func document(_ firestore: Firestore, uid: String, kind: AccountBackupKind) -> DocumentReference {
        firestore.collection("Users").document(uid).collection(collectionName).document(kind.rawValue)
    }

    /// Paths account deletion removes; known up front so deleting costs no reads.
    nonisolated static func documents(uid: String) -> [DocumentReference] {
        AccountBackupKind.allCases.map {
            Firestore.firestore().collection("Users").document(uid).collection(collectionName).document($0.rawValue)
        }
    }
    #endif
}
