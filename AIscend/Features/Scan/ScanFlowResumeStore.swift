//
//  ScanFlowResumeStore.swift
//  AIscend
//
//  Remembers which scan flow was on screen, and how far it got, so that if
//  iOS closes the app mid-scan (or the person comes back through a scan
//  notification or Live Activity) AIscend reopens straight at that stage
//  instead of the home screen.
//

import Combine
import Foundation

enum FaceScanResumeStage: Codable, Equatable, Sendable {
    /// Taking photos; the drafts are on disk in `ScanCaptureDraftStore`.
    case capture
    /// The scan was submitted. Re-running it with the saved drafts picks the
    /// same server job back up through `PendingFaceScanStore`.
    case analysing
    /// The scan finished; reopen its results at the page last viewed.
    case results(scanID: String?, page: Int)
}

/// A Premium Skin Labs analysis that is running, or finished and not yet seen.
struct SkinLabsResumeState: Codable, Equatable, Sendable {
    /// The finished report the person hasn't opened yet.
    var unseenScanID: String?
    /// The flow was on screen when the app went away, so a relaunch reopens it.
    var isOnScreen: Bool
    /// When the server accepted the running analysis. The view model only keeps
    /// this in memory; if iOS fully terminates the suspended app mid-analysis,
    /// this is the only durable record of it, so the step schedule and ETA can
    /// be recovered instead of silently restarting from "now".
    var acceptedAt: Date?
}

@MainActor
enum ScanFlowResumeStore {
    /// Past this a half-finished flow is stale and the app opens normally.
    private static let maximumAge: TimeInterval = 24 * 60 * 60
    private static let faceKey = "aiscend.scanFlow.resume.face.v1"
    private static let skinLabsKey = "aiscend.scanFlow.resume.skinLabs.v1"

    private struct Entry<Value: Codable>: Codable {
        let value: Value
        let userID: String?
        let savedAt: Date
    }

    // MARK: Face scan

    static func faceStage(
        for userID: String?,
        defaults: UserDefaults = .standard
    ) -> FaceScanResumeStage? {
        load(FaceScanResumeStage.self, key: faceKey, userID: userID, defaults: defaults)
    }

    static func saveFace(
        _ stage: FaceScanResumeStage,
        userID: String?,
        defaults: UserDefaults = .standard
    ) {
        store(stage, key: faceKey, userID: userID, defaults: defaults)
    }

    static func saveFaceResultsPage(
        _ page: Int,
        userID: String?,
        defaults: UserDefaults = .standard
    ) {
        guard case .results(let scanID, let savedPage) = faceStage(for: userID, defaults: defaults),
              savedPage != page
        else { return }
        saveFace(.results(scanID: scanID, page: page), userID: userID, defaults: defaults)
    }

    static func clearFace(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: faceKey)
    }

    // MARK: Skin Labs

    static func skinLabsState(
        for userID: String?,
        defaults: UserDefaults = .standard
    ) -> SkinLabsResumeState? {
        load(SkinLabsResumeState.self, key: skinLabsKey, userID: userID, defaults: defaults)
    }

    static func saveSkinLabs(
        _ state: SkinLabsResumeState,
        userID: String?,
        defaults: UserDefaults = .standard
    ) {
        store(state, key: skinLabsKey, userID: userID, defaults: defaults)
    }

    static func clearSkinLabs(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: skinLabsKey)
    }

    // MARK: Storage

    private static func load<Value: Codable>(
        _ type: Value.Type,
        key: String,
        userID: String?,
        defaults: UserDefaults
    ) -> Value? {
        guard let data = defaults.data(forKey: key),
              let entry = try? JSONDecoder().decode(Entry<Value>.self, from: data)
        else { return nil }
        guard Date().timeIntervalSince(entry.savedAt) < maximumAge else {
            defaults.removeObject(forKey: key)
            return nil
        }
        return entry.userID == userID ? entry.value : nil
    }

    private static func store<Value: Codable>(
        _ value: Value,
        key: String,
        userID: String?,
        defaults: UserDefaults
    ) {
        guard let data = try? JSONEncoder().encode(Entry(value: value, userID: userID, savedAt: .now)) else { return }
        defaults.set(data, forKey: key)
    }
}

/// Deep links that reopen a scan flow at its last stage (notifications and Live Activities).
enum ScanFlowResumeLink {
    static let faceScan = "aiscend://scan/resume"
    static let skinLabs = "aiscend://skin-labs/resume"
}

/// Counts scan flows that are in the view hierarchy (even when covered by
/// their results), so a resume link never stacks a second copy on top of one
/// that is already open. Held as a `@StateObject`, so it lives exactly as long
/// as the flow's screen.
final class ScanFlowPresence: ObservableObject {
    enum Kind: Hashable {
        case faceScan
        case skinLabs
    }

    // Only touched from SwiftUI view state, which lives on the main thread.
    nonisolated(unsafe) private static var counts: [Kind: Int] = [:]

    static func isOnScreen(_ kind: Kind) -> Bool {
        counts[kind, default: 0] > 0
    }

    private let kind: Kind

    init(_ kind: Kind) {
        self.kind = kind
        Self.counts[kind, default: 0] += 1
    }

    deinit {
        Self.counts[kind, default: 0] = max(Self.counts[kind, default: 0] - 1, 0)
    }
}

/// The deep link of a notification tapped before the tab shell could receive
/// it (e.g. the tap that launched the app); the shell picks it up on appear.
@MainActor
enum PendingNotificationDeepLink {
    private static var url: URL?

    static func hold(_ url: URL) {
        self.url = url
    }

    static func take() -> URL? {
        defer { url = nil }
        return url
    }

    static func markHandled(_ handled: URL) {
        if url == handled { url = nil }
    }
}
