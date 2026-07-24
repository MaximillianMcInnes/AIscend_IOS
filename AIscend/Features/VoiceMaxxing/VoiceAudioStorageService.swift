import Foundation

#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

enum VoiceAudioStorageError: LocalizedError {
    case invalidIdentifier
    case unavailable
    case fileTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidIdentifier: "The recording could not be assigned a safe private storage path."
        case .unavailable: "Private recording storage is not configured in this build."
        case .fileTooLarge: "This recording exceeds the 25 MB private upload limit."
        }
    }
}

enum VoiceAudioStorageService {
    static let maximumUploadBytes: Int64 = 25 * 1024 * 1024

    static func path(userId: String, sessionId: String, fileExtension: String = "caf") throws -> String {
        guard safe(userId) == userId, safe(sessionId) == sessionId else { throw VoiceAudioStorageError.invalidIdentifier }
        let ext = ["caf", "wav", "m4a", "aac"].contains(fileExtension.lowercased()) ? fileExtension.lowercased() : "caf"
        return "voice_recordings/\(userId)/\(sessionId)/analysis.\(ext)"
    }

    static func upload(fileURL: URL, userId: String, sessionId: String) async throws -> String {
        let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
        guard Int64(values.fileSize ?? 0) <= maximumUploadBytes else {
            throw VoiceAudioStorageError.fileTooLarge
        }
        let objectPath = try path(userId: userId, sessionId: sessionId, fileExtension: fileURL.pathExtension)
        #if canImport(FirebaseStorage)
        guard FirebaseBootstrapper.isReady else { throw VoiceAudioStorageError.unavailable }
        let metadata = StorageMetadata()
        metadata.contentType = contentType(for: fileURL.pathExtension)
        metadata.cacheControl = "private, no-store"
        metadata.customMetadata = ["uid": userId, "sessionId": sessionId, "kind": "voice_recording"]
        try await putFile(fileURL, metadata: metadata, reference: Storage.storage().reference(withPath: objectPath))
        return objectPath
        #else
        throw VoiceAudioStorageError.unavailable
        #endif
    }

    static func delete(path: String, userId: String) async throws {
        guard path.hasPrefix("voice_recordings/\(userId)/") else { throw VoiceAudioStorageError.invalidIdentifier }
        #if canImport(FirebaseStorage)
        guard FirebaseBootstrapper.isReady else { throw VoiceAudioStorageError.unavailable }
        try await delete(Storage.storage().reference(withPath: path))
        #endif
    }

    static func deleteAll(userId: String) async throws {
        guard safe(userId) == userId else { throw VoiceAudioStorageError.invalidIdentifier }
        #if canImport(FirebaseStorage)
        guard FirebaseBootstrapper.isReady else { throw VoiceAudioStorageError.unavailable }
        let root = Storage.storage().reference(withPath: "voice_recordings/\(userId)")
        let result = try await listAll(root)
        for item in result.items { try await delete(item) }
        for prefix in result.prefixes {
            let nested = try await listAll(prefix)
            for item in nested.items { try await delete(item) }
        }
        #endif
    }

    private static func safe(_ value: String) -> String {
        String(value.unicodeScalars.filter { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-")).contains($0) })
    }

    private static func contentType(for ext: String) -> String {
        switch ext.lowercased() { case "wav": "audio/wav"; case "m4a": "audio/mp4"; case "aac": "audio/aac"; default: "audio/x-caf" }
    }

    #if canImport(FirebaseStorage)
    private static func putFile(_ url: URL, metadata: StorageMetadata, reference: StorageReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.putFile(from: url, metadata: metadata) { _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
    private static func delete(_ reference: StorageReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.delete { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
    private static func listAll(_ reference: StorageReference) async throws -> StorageListResult {
        try await withCheckedThrowingContinuation { continuation in
            reference.listAll { result, error in
                if let error { continuation.resume(throwing: error) }
                else if let result { continuation.resume(returning: result) }
                else { continuation.resume(throwing: VoiceAudioStorageError.unavailable) }
            }
        }
    }
    #endif
}
