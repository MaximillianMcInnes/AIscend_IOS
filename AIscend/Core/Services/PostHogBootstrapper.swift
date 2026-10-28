//
//  PostHogBootstrapper.swift
//  AIscend
//

import Foundation
import UIKit

#if canImport(PostHog)
import PostHog
#endif

enum PostHogBootstrapper {
    private static let fallbackProjectToken = "phc_nZ6qEcD7hHUV4RhxDPSusVobedUjPMJfFL9AfAXUAGEb"
    private static let fallbackHost = "https://eu.i.posthog.com"

    private(set) static var isReady = false

    /// PostHog collects in every build. Debug events carry `app_environment = dev` so dashboards
    /// can filter them out; pass `--disable-posthog` to silence a local run entirely.
    static var shouldCollect: Bool {
        #if DEBUG
        !ProcessInfo.processInfo.arguments.contains("--disable-posthog")
        #else
        true
        #endif
    }

    static func configure() {
        #if canImport(PostHog)
        guard !isReady else {
            return
        }

        let config = PostHogConfig(projectToken: projectToken, host: host)
        config.optOut = !shouldCollect
        config.personProfiles = .always
        #if DEBUG
        config.debug = true
        #endif

        // SwiftUI screens are named explicitly with `aiscendScreen(_:)`; UIKit autocapture only
        // reports `UIHostingController`.
        config.captureScreenViews = false
        config.captureApplicationLifecycleEvents = true
        // Rage-click detection walks and reflects on the whole SwiftUI view tree on the main
        // thread at the end of every touch (~200ms per lift in profiles), so every tap and
        // every flick ended with a stall.
        config.rageClickConfig.enabled = false

        // Wireframe replay cannot render SwiftUI, so capture screenshots with every image and
        // sandboxed view (camera, pickers) masked. Face photos never leave the device.
        //
        // `maskAllTextInputs` is off on purpose: the SDK treats every SwiftUI `Text` and `Button`
        // as a text input, so turning it on paints every label as a solid block and the replays
        // are unreadable. Free-text fields are masked with `.aiscendReplayMask()`, and screens
        // holding private content (chat, protocols, check-ins) pause recording with
        // `.aiscendReplayPrivate()`. Secure fields are always masked by the SDK.
        config.sessionReplay = true
        config.sessionReplayConfig.screenshotMode = true
        config.sessionReplayConfig.maskAllImages = true
        config.sessionReplayConfig.maskAllTextInputs = false
        config.sessionReplayConfig.maskAllSandboxedViews = true
        config.sessionReplayConfig.captureNetworkTelemetry = false
        // Every replay frame is a full-window drawHierarchy on the main thread (~100–150ms with
        // our blurs and shadows). At the default 1s that dropped frames every second and froze
        // fast scrolls, so shoot half as often and let `ReplayGuard` pause it while scrolling or
        // while the screen is being recorded.
        config.sessionReplayConfig.throttleDelay = 2

        PostHogSDK.shared.setup(config)
        isReady = true

        registerSuperProperties()
        if Thread.isMainThread {
            MainActor.assumeIsolated { ReplayGuard.install() }
        } else {
            DispatchQueue.main.async { ReplayGuard.install() }
        }
        #else
        #if DEBUG
        print("PostHog skipped: PostHog is not linked yet.")
        #endif
        #endif
    }

    /// Adds properties to every subsequent PostHog event.
    static func register(_ properties: [String: Any]) {
        #if canImport(PostHog)
        guard isReady else { return }
        PostHogSDK.shared.register(properties)
        #else
        _ = properties
        #endif
    }

    private static var privateAreaDepth = 0
    private static var isScrolling = false
    private static var isScreenCaptured = false
    private static var isReplayPaused = false

    /// Pauses session replay while any private screen is on screen. Nested screens are counted
    /// so closing an inner one does not resume recording under an outer one.
    @MainActor
    static func enterPrivateArea() {
        privateAreaDepth += 1
        updateReplayRecording()
    }

    @MainActor
    static func leavePrivateArea() {
        guard privateAreaDepth > 0 else { return }
        privateAreaDepth -= 1
        updateReplayRecording()
    }

    @MainActor
    fileprivate static func setScrolling(_ scrolling: Bool) {
        guard scrolling != isScrolling else { return }
        isScrolling = scrolling
        updateReplayRecording()
    }

    @MainActor
    fileprivate static func setScreenCaptured(_ captured: Bool) {
        guard captured != isScreenCaptured else { return }
        isScreenCaptured = captured
        updateReplayRecording()
    }

    /// Replay records only when no private screen is up, nothing is scrolling and the screen
    /// is not being recorded or mirrored. Start/stop fire only on a change of that verdict.
    @MainActor
    private static func updateReplayRecording() {
        let shouldPause = privateAreaDepth > 0 || isScrolling || isScreenCaptured
        guard shouldPause != isReplayPaused else { return }
        isReplayPaused = shouldPause
        #if canImport(PostHog)
        guard isReady else { return }
        if shouldPause {
            PostHogSDK.shared.stopSessionRecording()
        } else {
            PostHogSDK.shared.startSessionRecording(resumeCurrent: true)
        }
        #endif
    }

    /// Keeps replay screenshots out of the way of the two moments they froze the app:
    /// fast scrolling (a snapshot landed mid-fling every throttle tick) and screen recording
    /// (the snapshot and ReplayKit both wait on the render server, so each one stalled for
    /// far longer).
    #if canImport(PostHog)
    @MainActor
    private enum ReplayGuard {
        private static var isInstalled = false
        private static var trackingObserver: CFRunLoopObserver?
        private static var pendingResume: DispatchWorkItem?

        static func install() {
            guard !isInstalled else { return }
            isInstalled = true

            // Every UIScrollView (SwiftUI ScrollView/List included) runs the main run loop in
            // UITrackingRunLoopMode while it is dragged and decelerating, so the mode's
            // entry/exit brackets every scroll in the app without touching each screen.
            let observer = CFRunLoopObserverCreateWithHandler(
                kCFAllocatorDefault,
                CFRunLoopActivity.entry.rawValue | CFRunLoopActivity.exit.rawValue,
                true,
                0
            ) { _, activity in
                MainActor.assumeIsolated {
                    activity == .entry ? scrollBegan() : scrollEnded()
                }
            }
            CFRunLoopAddObserver(
                CFRunLoopGetMain(),
                observer,
                CFRunLoopMode(RunLoop.Mode.tracking.rawValue as CFString)
            )
            trackingObserver = observer

            NotificationCenter.default.addObserver(
                forName: UIScreen.capturedDidChangeNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { refreshCaptureState() }
            }
            NotificationCenter.default.addObserver(
                forName: UIScene.didActivateNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { refreshCaptureState() }
            }
            refreshCaptureState()

            // A private screen or a recording that began before setup already flipped the
            // paused verdict, but the SDK started recording on its own when it was set up.
            if PostHogBootstrapper.isReplayPaused {
                PostHogSDK.shared.stopSessionRecording()
            }
        }

        private static func scrollBegan() {
            pendingResume?.cancel()
            pendingResume = nil
            PostHogBootstrapper.setScrolling(true)
        }

        private static func scrollEnded() {
            // Back-to-back flicks leave tracking mode for a moment between gestures; wait for
            // the list to really settle before the next full-window snapshot.
            pendingResume?.cancel()
            let work = DispatchWorkItem {
                MainActor.assumeIsolated { PostHogBootstrapper.setScrolling(false) }
            }
            pendingResume = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
        }

        private static func refreshCaptureState() {
            let captured = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .contains { $0.traitCollection.sceneCaptureState == .active }
            PostHogBootstrapper.setScreenCaptured(captured)
        }
    }
    #endif

    private static var projectToken: String {
        infoValue(for: "POSTHOG_PROJECT_TOKEN") ?? fallbackProjectToken
    }

    private static var host: String {
        infoValue(for: "POSTHOG_HOST") ?? fallbackHost
    }

    private static func infoValue(for key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.hasPrefix("$(") ? nil : trimmed
    }

    #if canImport(PostHog)
    private static func registerSuperProperties() {
        PostHogSDK.shared.register([
            "platform": "ios",
            "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
            "app_build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
            "app_environment": appEnvironment,
            "country_bucket": Locale.current.region?.identifier ?? "unknown"
        ])
    }

    private static var appEnvironment: String {
        #if DEBUG
        "dev"
        #else
        "prod"
        #endif
    }
    #endif
}
