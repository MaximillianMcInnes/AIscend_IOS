//
//  EntryLongTermResultsPage.swift
//  AIscend
//

import SwiftUI

/// Legacy page kept decodable for in-flight onboarding progress (see
/// `EntryOnboardingFlowView.activePages`'s note on legacy pages); no longer
/// reachable from the active flow, superseded by `EntryPotentialProjectionOnboardingPage`
/// which draws the same curve concept from the user's real symmetry score.
struct EntryLongTermResultsPage: View {
    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your looks progress should be visible",
            subtitle: "Consistent scans and tiny daily actions make change easier to see instead of guess."
        ) {
            EntryProjectionChartCard(title: "Progress curve", curves: [untracked, free, premium])
                .padding(.top, 26)
        }
        .onAppear {
            AnalyticsManager.noteResultPreviewSeen()
            AnalyticsManager.log(.resultPreviewSeen, parameters: [
                "preview_type": "onboarding_progress_curve"
            ])
        }
    }

    private var untracked: ProgressCurve {
        ProgressCurve(
            title: "Untracked",
            color: Color(hex: "FF553E"),
            lineWidth: 4,
            glowRadius: 10,
            glowOpacity: 0.30,
            endProgress: 0.94,
            startY: 0.76,
            endY: 0.60,
            control1Y: 0.70,
            control2Y: 0.64
        )
    }

    private var free: ProgressCurve {
        ProgressCurve(
            title: "AIscend Free",
            color: EntryOnboardingStyle.purpleSoft,
            lineWidth: 5,
            glowRadius: 12,
            glowOpacity: 0.34,
            endProgress: 0.98,
            startY: 0.76,
            endY: 0.36,
            control1Y: 0.62,
            control2Y: 0.46
        )
    }

    private var premium: ProgressCurve {
        ProgressCurve(
            title: "AIscend Premium",
            color: EntryOnboardingStyle.mint,
            lineWidth: 6,
            glowRadius: 18,
            glowOpacity: 0.56,
            endProgress: 1,
            startY: 0.76,
            endY: 0.10,
            control1Y: 0.52,
            control2Y: 0.21
        )
    }
}

#Preview {
    EntryLongTermResultsPage()
        .background(Color.black)
}
