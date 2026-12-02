//
//  AIscendPresentationGate.swift
//  AIscend
//

import UIKit

/// UIKit silently drops a full-screen cover that's presented while another one
/// is still animating away. Chained covers (face scan → Skin Labs) wait here
/// until the dismissal has actually finished instead of guessing a delay.
@MainActor
enum AIscendPresentationGate {
    static func waitUntilIdle(
        minimumDelay: TimeInterval = 0.3,
        timeout: TimeInterval = 3
    ) async {
        try? await Task.sleep(nanoseconds: UInt64(minimumDelay * 1_000_000_000))
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, isPresentingOrDismissing {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    /// True while any sheet or cover is on screen, wherever in the view tree it was presented.
    static var hasPresentedController: Bool {
        keyRoots.contains { $0.presentedViewController != nil }
    }

    private static var keyRoots: [UIViewController] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .filter(\.isKeyWindow)
            .compactMap(\.rootViewController)
    }

    private static var isPresentingOrDismissing: Bool {
        for root in keyRoots {
            var controller: UIViewController? = root
            while let current = controller {
                if current.isBeingPresented || current.isBeingDismissed || current.transitionCoordinator != nil {
                    return true
                }
                controller = current.presentedViewController
            }
        }
        return false
    }
}
