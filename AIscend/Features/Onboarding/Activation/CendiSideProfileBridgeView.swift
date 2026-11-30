//
//  CendiSideProfileBridgeView.swift
//  AIscend
//
//  The one beat between the five pillars intro and the first scan: "OK, let's start
//  your scan now", one line, one button. Cendi shows the side-profile turn himself,
//  so the scan opening on its side step feels like the next line of the same conversation.
//

import SwiftUI

struct CendiSideProfileBridgeView: View {
    let firstName: String?
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cue: CendiCue?
    @State private var appeared = false
    @State private var isTalking = false
    @State private var frontPhotoReady = false
    @State private var line = ""
    @State private var didContinue = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()

                VStack(spacing: 18) {
                    Spacer(minLength: 0)

                    CendiCharacter(size: geometry.size.height < 760 ? 150 : 184, cue: cue, expression: .attention, isTalking: isTalking)
                        .scaleEffect(appeared || reduceMotion ? 1 : 0.85)

                    VStack(spacing: 8) {
                        Text(frontPhotoReady ? "NEXT · YOUR SIDE PROFILE" : "NEXT · YOUR FACE SCAN")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.8)
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        Text(firstName.map { "OK \($0), let’s start your scan now" } ?? "OK, let’s start your scan now")
                            .font(.system(size: 31, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }

                    if !line.isEmpty {
                        CendiBubble(text: line, fontSize: 16, tailEdge: .top, alignment: .center)
                    }

                    Spacer(minLength: 0)

                    Button {
                        guard !didContinue else { return }
                        didContinue = true
                        EntryOnboardingHaptics.advance()
                        onContinue()
                    } label: {
                        HStack(spacing: 10) {
                            Text(frontPhotoReady ? "Start my side profile" : "Start my face scan")
                            Image(systemName: "viewfinder")
                        }
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(EntryOnboardingStyle.primaryGradient, in: Capsule(style: .continuous))
                        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1))
                        .shadow(color: EntryOnboardingStyle.purple.opacity(0.34), radius: 22, y: 10)
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .accessibilityIdentifier("post-sign-in-side-profile-start")
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
                .opacity(appeared ? 1 : 0)
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("post-sign-in-side-profile-bridge")
        .task {
            // The scan reuses the onboarding face photo (FirstScanPhotoHandoff), so only claim it when it exists.
            frontPhotoReady = EntryOnboardingVariant.current == .streamlined
                && (PendingBestVersionOnboardingStore.load()?.capture ?? EntrySymmetryOnboardingPage.savedBaselineCapture()) != nil
            line = frontPhotoReady
                ? "I’ve already got your front photo. One side shot and I can read your jaw, chin and profile."
                : "A front photo, then one from the side. That’s how I read your jaw, chin and profile."

            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75)) { appeared = true }
            cue = CendiCue(.journey(.sideTurn), id: "side-profile-bridge")
            guard !reduceMotion else { return }
            isTalking = true
            try? await Task.sleep(for: .seconds(min(Double(line.count) / CendiTypewriterText.defaultSpeed, 3.8)))
            guard !Task.isCancelled else { return }
            isTalking = false
        }
    }
}
