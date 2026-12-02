//
//  ScanReviewAskPage.swift
//  AIscend
//
//  The one full-page App Store ask, right after the first face scan's results
//  (onboarding 3D read and a fresh in-app report). Cendi explains why ratings
//  help; "Rate AIscend" opens the system review sheet, "Not now" just moves on.
//  App Review 5.6.1: no gating on the answer, nothing offered in return, no
//  "do you like us?" filter. iOS decides whether the sheet actually shows.
//  Callers gate it with `ReviewMoments.claimPage`, which applies the usual caps.
//

import StoreKit
import SwiftUI

struct ScanReviewAskPage: View {
    let moment: ReviewMoment
    let onFinish: () -> Void

    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var isLeaving = false

    private let reasons: [(symbol: String, tint: Color, text: String)] = [
        ("star.fill", AIscendTheme.Colors.accentGlow, "Ratings are how people find AIscend on the App Store."),
        ("text.bubble.fill", AIscendTheme.Colors.accentMint, "Reviews tell us what to build next."),
        ("hand.thumbsup.fill", AIscendTheme.Colors.accentCyan, "Any honest rating helps. It takes a few seconds, right here.")
    ]

    var body: some View {
        // Scrolls only on short phones; the spacers centre it everywhere else.
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                page.frame(minHeight: geo.size.height)
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("scan-review-ask")
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { shown = true }
        }
    }

    private var page: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer(minLength: 12)

            VStack(spacing: 14) {
                Text(moment.cendiLine.text)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(AIscendTheme.Colors.surfaceGlass.opacity(0.9)))
                    .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.35), lineWidth: 1))

                CendiView(mood: .celebrating, size: 150, wavesOnAppear: true, isInteractive: false)
                    .accessibilityHidden(true)
            }
            .scaleEffect(shown ? 1 : 0.9)

            VStack(spacing: AIscendTheme.Spacing.small) {
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { _ in
                        Image(systemName: "star.fill")
                    }
                }
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.6), radius: 8)
                .accessibilityHidden(true)

                Text("Help others find AIscend")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: reason.symbol)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(reason.tint)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(reason.tint.opacity(0.15)))
                        Text(reason.text)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08)))
                    .accessibilityElement(children: .combine)
                }
            }

            Spacer(minLength: 8)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Button {
                    finish(rated: true)
                } label: {
                    AIscendButtonLabel(title: "Rate AIscend", leadingSymbol: "star.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("review-ask-rate")

                Button("Not now") { finish(rated: false) }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("review-ask-not-now")
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 12)
    }

    private func finish(rated: Bool) {
        guard !isLeaving else { return }
        isLeaving = true
        AIscendHaptics.selection()
        if rated {
            AnalyticsManager.logRaw("review_requested", parameters: ["moment": moment.rawValue, "app_area": "review_page"])
            requestReview()
        } else {
            AnalyticsManager.logRaw("review_page_dismissed", parameters: ["moment": moment.rawValue])
        }
        onFinish()
    }
}

#Preview {
    ZStack {
        AIscendBackdrop()
        ScanReviewAskPage(moment: .scanResultsRead, onFinish: {})
    }
}
