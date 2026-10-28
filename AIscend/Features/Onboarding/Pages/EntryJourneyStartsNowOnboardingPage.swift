//
//  EntryJourneyStartsNowOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryJourneyStartsNowOnboardingPage: View {
    var body: some View {
        EntryOnboardingPageContainer(
            title: "Your journey starts now",
            subtitle: "Become the version of yourself you already glimpsed."
        ) {
            DisciplinePathCard()
                .padding(.top, 30)
        }
    }
}

private struct DisciplinePathCard: View {
    @State private var reveal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 18) {
            EntryProjectionChartCard(
                title: "Discipline path",
                curves: [
                    ProgressCurve(
                        title: "Casual approach",
                        color: Color(hex: "FF553E"),
                        lineWidth: 4,
                        glowRadius: 10,
                        glowOpacity: 0.30,
                        endProgress: 0.94,
                        startY: 0.62,
                        endY: 0.68,
                        control1Y: 0.50,
                        control2Y: 0.74
                    ),
                    ProgressCurve(
                        title: "AIscend Premium",
                        color: EntryOnboardingStyle.mint,
                        lineWidth: 6,
                        glowRadius: 18,
                        glowOpacity: 0.56,
                        endProgress: 1,
                        startY: 0.62,
                        endY: 0.10,
                        control1Y: 0.50,
                        control2Y: 0.22
                    )
                ]
            )

            Text("Small, consistent actions compound. This is where you start.")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("Illustrative paths only. Your score changes only when a later scan measures a real difference.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.44))
                .multilineTextAlignment(.center)
        }
        .opacity(reveal ? 1 : 0)
        .offset(y: reveal ? 0 : 12)
        .onAppear {
            guard !reduceMotion else {
                reveal = true
                return
            }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82).delay(0.1)) {
                reveal = true
            }
        }
    }
}

#Preview {
    EntryJourneyStartsNowOnboardingPage()
        .background(Color.black)
}
