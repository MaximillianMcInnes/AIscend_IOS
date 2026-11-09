//
//  PostHogBootstrapper.swift
//  AIscend
//

import Foundation
import UIKit
import UIKit.UIGestureRecognizerSubclass

#if canImport(PostHog)
import PostHog
#endif

enum PostHogBootstrapper {
    private static let fallbackProjectToken = "phc_nZ6qEcD7hHUV4RhxDPSusVobedUjPMJfFL9AfAXUAGEb"
    private static let fallbackHost = "https://eu.i.posthog.com"

    private(set) static var isReady = false

    /// Off since 2026-11-06 at the user's request: even with `ReplayGuard`, each replay frame
    /// was a full-window redraw on the main thread (~570 ms in a Debug simulator), so the app
    /// still stuttered. Events, screen names and identity are unaffected. Turning it back on
    /// also re-arms `ReplayGuard`.
    static let isSessionReplayEnabled = false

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
        config.sessionReplay = isSessionReplayEnabled
        config.sessionReplayConfig.screenshotMode = true
        config.sessionReplayConfig.maskAllImages = true
        config.sessionReplayConfig.maskAllTextInputs = false
        config.sessionReplayConfig.maskAllSandboxedViews = true
        config.sessionReplayConfig.captureNetworkTelemetry = false
        // Every replay frame is a full-window drawHierarchy on the main thread (~100–150ms with
        // our blurs and shadows). At the default 1s that dropped frames every second and froze
        // fast scrolls, so shoot half as often and let `ReplayGuard` pause it while scrolling,
        // while a finger is down (tap bursts froze the tab bar) or while the screen is recorded.
        config.sessionReplayConfig.throttleDelay = 2

        PostHogSDK.shared.setup(config)
        isReady = true

        registerSuperProperties()
        guard isSessionReplayEnabled else { return }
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
    private static var isTouching = false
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
    fileprivate static func setTouching(_ touching: Bool) {
        guard touching != isTouching else { return }
        isTouching = touching
        updateReplayRecording()
    }

    @MainActor
    fileprivate static func setScreenCaptured(_ captured: Bool) {
        guard captured != isScreenCaptured else { return }
        isScreenCaptured = captured
        updateReplayRecording()
    }

    /// Replay records only when no private screen is up, nothing is scrolling or being touched,
    /// and the screen is not being recorded or mirrored. Start/stop fire only on a change of
    /// that verdict.
    @MainActor
    private static func updateReplayRecording() {
        let shouldPause = privateAreaDepth > 0 || isScrolling || isTouching || isScreenCaptured
        guard shouldPause != isReplayPaused else { return }
        isReplayPaused = shouldPause
        #if canImport(PostHog)
        // `startSessionRecording` would install replay even when the config turned it off.
        guard isReady, isSessionReplayEnabled else { return }
        if shouldPause {
            PostHogSDK.shared.stopSessionRecording()
        } else {
            PostHogSDK.shared.startSessionRecording(resumeCurrent: true)
        }
        #endif
    }

    /// Keeps replay screenshots out of the way of the moments they froze the app:
    /// fast scrolling (a snapshot landed mid-fling every throttle tick), tap bursts (any layout
    /// arms a snapshot, so rapid taps on the tab bar or buttons got a full-window drawHierarchy
    /// plus two view-tree walks on the main thread every 2s, in between the taps) and screen
    /// recording (the snapshot and ReplayKit both wait on the render server, so each one
    /// stalled for far longer).
    #if canImport(PostHog)
    @MainActor
    private enum ReplayGuard {
        private static var isInstalled = false
        private static var trackingObserver: CFRunLoopObserver?
        private static var pendingResume: DispatchWorkItem?
        private static var pendingTouchResume: DispatchWorkItem?
        /// How long input must be quiet before the next full-window snapshot may run.
        private static let settleDelay: TimeInterval = 1.2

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
                MainActor.assumeIsolated {
                    refreshCaptureState()
                    observeTouchesInAllWindows()
                }
            }
            // Sheets, alerts and covers can bring their own window; watch each as it becomes key.
            NotificationCenter.default.addObserver(
                forName: UIWindow.didBecomeKeyNotification,
                object: nil,
                queue: .main
            ) { notification in
                MainActor.assumeIsolated {
                    if let window = notification.object as? UIWindow { observeTouches(in: window) }
                }
            }
            refreshCaptureState()
            observeTouchesInAllWindows()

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
            DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: work)
        }

        fileprivate static func touchBegan() {
            pendingTouchResume?.cancel()
            pendingTouchResume = nil
            PostHogBootstrapper.setTouching(true)
        }

        fileprivate static func touchesEnded() {
            // Coalesce a burst of taps into one pause; resume once the user has stopped.
            pendingTouchResume?.cancel()
            let work = DispatchWorkItem {
                MainActor.assumeIsolated { PostHogBootstrapper.setTouching(false) }
            }
            pendingTouchResume = work
            DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: work)
        }

        private static func observeTouchesInAllWindows() {
            for scene in UIApplication.shared.connectedScenes {
                guard let windowScene = scene as? UIWindowScene else { continue }
                windowScene.windows.forEach(observeTouches(in:))
            }
        }

        private static func observeTouches(in window: UIWindow) {
            let recognizers = window.gestureRecognizers ?? []
            guard !recognizers.contains(where: { $0 is TouchObserver }) else { return }
            let observer = TouchObserver(target: nil, action: nil)
            observer.cancelsTouchesInView = false
            observer.delaysTouchesBegan = false
            observer.delaysTouchesEnded = false
            window.addGestureRecognizer(observer)
        }

        /// Sees every touch in its window without taking part in gesture recognition: it never
        /// recognises, never cancels or delays touches, and can't block or be blocked by others.
        private final class TouchObserver: UIGestureRecognizer {
            override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
                ReplayGuard.touchBegan()
            }

            override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
                finishIfLifted(event)
            }

            override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
                finishIfLifted(event)
            }

            override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
            override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

            private func finishIfLifted(_ event: UIEvent) {
                let stillDown = event.allTouches?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
                guard !stillDown else { return }
                ReplayGuard.touchesEnded()
                state = .failed
            }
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
