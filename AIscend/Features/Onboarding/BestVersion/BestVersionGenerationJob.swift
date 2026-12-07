//
//  BestVersionGenerationJob.swift
//  AIscend
//
//  One "See yourself as a 10" generation, owned outside the page so leaving the
//  app or the page does not cancel it. The long `improvement` call runs in a
//  background URLSession (BestVersionBackgroundTransport), which iOS finishes
//  while the app is suspended; the page reads `state` again when it comes back.
//

import Foundation
import UIKit
import UserNotifications

@MainActor
final class BestVersionGenerationJob: ObservableObject {
    static let shared = BestVersionGenerationJob()

    enum Stage {
        case preparing, uploading, creating, finalising
    }

    enum State {
        case idle
        case running(Stage, startedAt: Date)
        case finished(Result<BestVersionScanResponse, Error>)
    }

    @Published private(set) var state: State = .idle
    /// The upload attempt (`PreauthImageUploadStore.activeUploadAttemptID`) `state` belongs to.
    private(set) var attemptID: String?

    private var task: Task<Void, Never>?
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    /// True when this attempt is already generating or has its result, so the page shows that instead.
    func hasWork(for attemptID: String) -> Bool {
        guard self.attemptID == attemptID else { return false }
        switch state {
        case .running, .finished(.success): return true
        case .idle, .finished(.failure): return false
        }
    }

    func start(
        capture: EntryFaceScanCapture,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        attemptID: String,
        service: BestVersionScanServiceProtocol
    ) {
        guard !hasWork(for: attemptID) else { return }
        cancel()
        self.attemptID = attemptID
        state = .running(.preparing, startedAt: Date())
        beginBackgroundExecution()

        task = Task {
            do {
                try await Task.sleep(nanoseconds: 220_000_000)
                // Crop, face check and JPEG encode stay off the main thread.
                let (previewImage, imageData) = await Task.detached(priority: .userInitiated) {
                    let image = capture.image.aiscendCroppedToScanPortrait()
                    return (image, image.jpegData(compressionQuality: 0.86) ?? capture.imageData)
                }.value
                let validation = try await FaceVerificationService.validateExactlyOneFace(in: previewImage)
                guard validation.isValid else {
                    throw BestVersionScanError.localFaceValidation(
                        validation.errorMessage ?? FaceVerificationUserMessage.unreadableImage
                    )
                }

                self.advance(to: .uploading)
                let imageURL = try await service.uploadBestVersionImage(imageData, deviceID: attemptID)

                self.advance(to: .creating)
                let response = try await service.generateBestVersionScan(
                    imageURL: imageURL,
                    userImprovements: userImprovements,
                    userGoals: userGoals,
                    userLookmodels: userLookmodels,
                    deviceID: attemptID
                )

                self.advance(to: .finalising)
                try await Task.sleep(nanoseconds: 280_000_000)
                self.finish(.success(response))
            } catch {
                guard !Task.isCancelled else { return }
                self.finish(.failure(error))
            }
        }
    }

    /// Skip, retake or continue: drop this attempt.
    func cancel() {
        task?.cancel()
        task = nil
        attemptID = nil
        state = .idle
        endBackgroundExecution()
    }

    private func advance(to stage: Stage) {
        guard !Task.isCancelled, case .running(_, let startedAt) = state else { return }
        state = .running(stage, startedAt: startedAt)
    }

    private func finish(_ result: Result<BestVersionScanResponse, Error>) {
        guard !Task.isCancelled else { return }
        state = .finished(result)
        task = nil
        if case .success = result, UIApplication.shared.applicationState != .active {
            Self.postReadyNotification()
        }
        endBackgroundExecution()
    }

    /// Covers the short steps (face check, upload, preauth) if the person leaves right away;
    /// the long call does not need it, it runs in the background URLSession.
    private func beginBackgroundExecution() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "AIscendBestVersion") { [weak self] in
            // Called on the main thread: end synchronously, a hop here is what gets the app killed.
            MainActor.assumeIsolated { self?.endBackgroundExecution() }
        }
    }

    private func endBackgroundExecution() {
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
    }

    private static func postReadyNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Your best version is ready"
        content.body = "Open AIscend to see it."
        content.sound = .default
        // Without permission iOS drops it, which is fine: the page still shows the result.
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "aiscend.bestVersion.ready", content: content, trigger: nil)
        )
    }
}

/// Runs a request in a background URLSession: iOS keeps it going while the app
/// is suspended and delivers the response when the app runs again.
final class BestVersionBackgroundTransport: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    static let shared = BestVersionBackgroundTransport()

    private let lock = NSLock()
    private var bodies: [Int: Data] = [:]
    private var waiters: [Int: CheckedContinuation<(Data, URLResponse), Error>] = [:]

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: "uk.co.aiscend.bestVersion.improvement")
        configuration.isDiscretionary = false
        configuration.timeoutIntervalForRequest = 240
        configuration.timeoutIntervalForResource = 600
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        // Background sessions only upload from a file.
        let bodyFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("best-version-\(UUID().uuidString).json")
        try (request.httpBody ?? Data()).write(to: bodyFile)
        defer { try? FileManager.default.removeItem(at: bodyFile) }

        var fileRequest = request
        fileRequest.httpBody = nil
        let task = session.uploadTask(with: fileRequest, fromFile: bodyFile)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock { waiters[task.taskIdentifier] = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.withLock { bodies[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let (waiter, body) = lock.withLock {
            (waiters.removeValue(forKey: task.taskIdentifier), bodies.removeValue(forKey: task.taskIdentifier))
        }
        // No waiter: a task left over from a previous launch, nobody to hand it to.
        if let error {
            waiter?.resume(throwing: error)
        } else if let response = task.response {
            waiter?.resume(returning: (body ?? Data(), response))
        } else {
            waiter?.resume(throwing: URLError(.badServerResponse))
        }
    }
}
