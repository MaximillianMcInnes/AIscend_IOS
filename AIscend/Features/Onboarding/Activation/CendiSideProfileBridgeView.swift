//
//  CendiSideProfileBridgeView.swift
//  AIscend
//
//  The beat between the post-sign-in tour/pitch and the first scan. Cendi shows
//  the side-profile turn himself, so the scan opening on its side step feels
//  like the next line of the same conversation. Same deep purple as the scan.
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
                        Text("NEXT · YOUR SIDE PROFILE")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.8)
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        Text(firstName.map { "\($0), turn like this" } ?? "Turn like this")
                            .font(.system(size: 31, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }

                    if !line.isEmpty {
                        CendiBubble(text: line, fontSize: 16, tailEdge: .top, alignment: .center)
                    }

                    GlowPlanFlowRow(spacing: 8) {
                        tip("arrow.left.and.right", "Ear to the camera")
                        tip("level", "Chin level")
                        tip("face.smiling", "Jaw relaxed")
                    }
                    .opacity(appeared ? 1 : 0)
                    .accessibilityElement(children: .combine)

                    Spacer(minLength: 0)

                    Button {
                        guard !didContinue else { return }
                        didContinue = true
                        EntryOnboardingHaptics.advance()
                        onContinue()
                    } label: {
                        HStack(spacing: 10) {
                            Text("Start my side profile")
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

    private func tip(_ symbol: String, _ title: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(EntryOnboardingStyle.purple.opacity(0.16), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).stroke(EntryOnboardingStyle.purple.opacity(0.45), lineWidth: 1))
    }
}
