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
    @State private var model = AppModel()
    @State private var session = AuthSessionStore()

    init() {
        AIscendTheme.configureSystemAppearance()
        // Renders the sound buffers off the main thread so the first cue is instant.
        AIscendSound.prepare()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--cendi-playground") {
                CendiPlaygroundView()
                    .preferredColorScheme(.dark)
            } else if ProcessInfo.processInfo.arguments.contains("--skin-labs-push-preview") || ProcessInfo.processInfo.arguments.contains("--final-upsell-preview") {
                PostScanClosingScreensPreview()
            } else if ProcessInfo.processInfo.arguments.contains("--streak-playground") {
                StreaksPlaygroundView()
                    .preferredColorScheme(.dark)
            } else if ProcessInfo.processInfo.arguments.contains("--pillars-explainer-preview") {
                CendiPillarsExplainerView(insights: .previewFixture, onDone: {})
            } else if ProcessInfo.processInfo.arguments.contains("--fitness-cendi-preview") {
                FitnessCendiIntroView(onFinish: {})
            } else if ProcessInfo.processInfo.arguments.contains("--cendi-rig-prototype") {
                CendiRigPrototypeView()
                    .preferredColorScheme(.dark)
            } else if ScanFlowDebugPreview.isRequested {
                ScanFlowDebugPreview()
                    .preferredColorScheme(.dark)
            } else if ProcessInfo.processInfo.arguments.contains("--value-moment-preview") {
                // The scan "YOUR FULL REPORT" teaser with a sample 60 → 81 gap.
                PremiumValueMomentView(
                    context: PremiumValueContext(
                        projection: PremiumScanProjection(baseline: 60, potential: 81),
                        eyebrow: "", title: "", summary: "",
                        sourceKind: .savedScan, hasRealData: true, signals: [],
                        calibrationPrompt: nil, calibrationOptions: []
                    ),
                    surface: .contextual,
                    selectedCalibration: [],
                    onToggleCalibration: { _ in },
                    onContinue: {},
                    onDismiss: {}
                )
            } else if ProcessInfo.processInfo.arguments.contains("--post-scan-plan-preview") {
                PostScanAscensionPreviewRoot()
            } else if ProcessInfo.processInfo.arguments.contains("--skin-labs-preview") {
                SkinLabsPreviewHarness()
            } else {
                appRoot
            }
            #else
            appRoot
            #endif
        }
    }

    private var appRoot: some View {
        ContentView(model: model, session: session)
            .preferredColorScheme(.dark)
            // Every screen scrolls vertically only. Inherited by all ScrollViews below,
            // so no page can be nudged side to side; real carousels still scroll.
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .task {
                AnalyticsManager.configureDefaultUserProperties()
                await RemoteConfigManager.shared.configureDefaultsAndFetch()
                await RetentionAnalyticsManager.shared.handleAppLaunch()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    RetentionAnalyticsManager.shared.handleAppBackgrounded()
                }
            }
    }
}
