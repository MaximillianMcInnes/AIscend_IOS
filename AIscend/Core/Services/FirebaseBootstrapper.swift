//
//  FirebaseBootstrapper.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import Foundation

#if canImport(FirebaseCore)
import FirebaseCore
#endif

#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif

enum FirebaseBootstrapper {
    enum State: Equatable {
        case idle
        case ready
        case missingGoogleServiceInfo
        case missingFirebaseCore
    }

    private(set) static var state: State = .idle

    static var isReady: Bool {
        state == .ready
    }

    static var shouldCollectAnalytics: Bool {
        #if DEBUG
        let processInfo = ProcessInfo.processInfo
        return processInfo.arguments.contains("--enable-firebase-analytics")
            || processInfo.environment["AISCEND_ENABLE_FIREBASE_ANALYTICS"] == "1"
        #else
        return true
        #endif
    }

    static var statusMessage: String? {
        switch state {
        case .idle, .ready:
            return nil
        case .missingGoogleServiceInfo:
            return "Add `GoogleService-Info.plist` to the AIscend app target so Firebase Auth can finish configuring."
        case .missingFirebaseCore:
            return "FirebaseCore is not linked yet, so authentication is unavailable."
        }
    }

    static func configure() {
        #if canImport(FirebaseCore)
        guard state != .ready else {
            return
        }

        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            state = .missingGoogleServiceInfo
            #if DEBUG
            print("Firebase skipped: add GoogleService-Info.plist to the AIscend app target.")
            #endif
            return
        }

        #if DEBUG
        FirebaseConfiguration.shared.setLoggerLevel(.min)
        #endif

        #if canImport(FirebaseAppCheck)
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        #endif
        #endif
        FirebaseApp.configure()
        #if canImport(FirebaseAnalytics)
        Analytics.setAnalyticsCollectionEnabled(shouldCollectAnalytics)
        #endif
        state = .ready
        #else
        state = .missingFirebaseCore
        #if DEBUG
        print("Firebase skipped: FirebaseCore is not linked yet.")
        #endif
        #endif
    }
}
