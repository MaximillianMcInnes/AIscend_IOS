import Foundation

enum ScanCaptureDraftStore {
    static func directory(userID: String?) throws -> URL {
        let owner = Data((userID ?? "pending").utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var directory = root.appendingPathComponent("ScanDrafts", isDirectory: true).appendingPathComponent(owner, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    static func save(front: Data, side: Data, userID: String?) throws {
        let directory = try directory(userID: userID)
        try front.write(to: directory.appendingPathComponent("front.jpg"), options: [.atomic, .completeFileProtection])
        try side.write(to: directory.appendingPathComponent("side.jpg"), options: [.atomic, .completeFileProtection])
        UserDefaults.standard.set(true, forKey: completionKey(userID) + ".frontValid")
        UserDefaults.standard.set(true, forKey: completionKey(userID) + ".sideValid")
        UserDefaults.standard.set(false, forKey: completionKey(userID))
    }

    static func savePhoto(_ data: Data, side: Bool, userID: String?) throws {
        let directory = try directory(userID: userID)
        try data.write(to: directory.appendingPathComponent(side ? "side.jpg" : "front.jpg"), options: [.atomic, .completeFileProtection])
        if UserDefaults.standard.bool(forKey: completionKey(userID)) {
            UserDefaults.standard.set(false, forKey: completionKey(userID) + ".frontValid")
            UserDefaults.standard.set(false, forKey: completionKey(userID) + ".sideValid")
        }
        UserDefaults.standard.set(true, forKey: completionKey(userID) + (side ? ".sideValid" : ".frontValid"))
        UserDefaults.standard.set(false, forKey: completionKey(userID))
    }

    private static func completionKey(_ userID: String?) -> String {
        "aiscend.scanDraft.completed.\(userID ?? "pending")"
    }

    static func markCompleted(userID: String?) {
        UserDefaults.standard.set(true, forKey: completionKey(userID))
        UserDefaults.standard.set(false, forKey: completionKey(userID) + ".frontValid")
        UserDefaults.standard.set(false, forKey: completionKey(userID) + ".sideValid")
    }

    static func load(userID: String?) -> (front: Data, side: Data)? {
        let draft = loadAvailable(userID: userID)
        guard let front = draft.front, let side = draft.side else { return nil }
        return (front, side)
    }

    /// Whichever photos of an unfinished scan are still valid, so a flow closed
    /// after the front selfie reopens on the side-profile step.
    static func loadAvailable(userID: String?) -> (front: Data?, side: Data?) {
        guard !UserDefaults.standard.bool(forKey: completionKey(userID)),
              let directory = try? directory(userID: userID) else { return (nil, nil) }
        func photo(_ name: String, validKey suffix: String) -> Data? {
            let key = completionKey(userID) + suffix
            if UserDefaults.standard.object(forKey: key) != nil,
               !UserDefaults.standard.bool(forKey: key) { return nil }
            return try? Data(contentsOf: directory.appendingPathComponent(name))
        }
        return (photo("front.jpg", validKey: ".frontValid"), photo("side.jpg", validKey: ".sideValid"))
    }
}
