//
//  AIscendApp.swift
//  AIscend
//
//  Created by user294334 on 4/7/26.
//

import SwiftUI

@main
struct AIscendApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AIscendTheme.configureSystemAppearance()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .task {
                    AnalyticsManager.configureDefaultUserProperties()
                    await RemoteConfigManager.shared.configureDefaultsAndFetch()
                    PurchaseManager.shared.listenForTransactionUpdates()
                    await PurchaseManager.shared.loadProducts()
                    await EntitlementManager.shared.refreshEntitlementFromFirestore()
                    await RetentionAnalyticsManager.shared.handleAppLaunch()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background {
                        RetentionAnalyticsManager.shared.handleAppBackgrounded()
                    }
                }
        }
    }
}
