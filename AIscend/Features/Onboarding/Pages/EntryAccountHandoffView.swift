//
//  EntryAccountHandoffView.swift
//  AIscend
//

import SwiftUI
import UIKit

/// Shown after the onboarding scan uploads and before sign-in. Cendi confirms the plan
/// is built and the scan is in, then makes the case for an account in their own voice.
struct EntryAccountHandoffView: View {
    let onContinue: () -> Void
    let onRetakePhoto: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var shownMessages = 0
    @State private var isTyping = false
    @State private var nudgeCount = 0
    @State private var nudge: String?
    @State private var sequenceTask: Task<Void, Never>?

    private static let messages = [
        "Okay, I’ve got your scan and your plan is built. 🙌",
        "Make an account and I’ll show you your results. I’ll never lose your progress either."
    ]

    var body: some View {
        ZStack {
            // Solid first: nothing from the face-scan page underneath may show through.
            EntryOnboardingStyle.canvasMid.ignoresSafeArea()
            EntryOnboardingBackdrop()

            RadialGradient(
                colors: [EntryOnboardingStyle.purple.opacity(0.26), .clear],
                center: UnitPoint(x: 0.5, y: 0.18),
                startRadius: 10,
                endRadius: 320
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    cendiHeader
                        .entrance(appeared, index: 0, reduceMotion: reduceMotion)

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(Self.messages.prefix(shownMessages).enumerated()), id: \.offset) { _, message in
                            EntryCendiMessageBubble(text: message)
                                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                        }

                        if isTyping {
                            EntryCendiTypingBubble()
                                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
                    .accessibilityElement(children: .combine)

                    if shownMessages == Self.messages.count {
                        savedCard
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    progressStrip
                        .entrance(appeared, index: 2, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .top, spacing: 0) {
                LinearGradient(
                    colors: [AIscendTheme.Colors.canvasTop, AIscendTheme.Colors.canvasTop.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 20)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 10) {
                    Button {
                        EntryOnboardingHaptics.success()
                        onContinue()
                    } label: {
                        EntryOnboardingPrimaryButtonLabel(
                            title: "Save my results",
                            isActive: true,
                            progress: 1
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .accessibilityLabel("Create account or log in")
                    .accessibilityIdentifier("onboarding-account-handoff-continue")

                    Button(action: onRetakePhoto) {
                        Text("Use a different photo")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.6))
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 8)
                .background(
                    LinearGradient(
                        colors: [AIscendTheme.Colors.canvasBottom.opacity(0), AIscendTheme.Colors.canvasBottom.opacity(0.95), AIscendTheme.Colors.canvasBottom],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.35)
                    )
                    .ignoresSafeArea(edges: .bottom)
                )
                .entrance(appeared, index: 4, reduceMotion: reduceMotion)
            }
        }
        .onAppear {
            guard !appeared else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.6, dampingFraction: 0.86)) {
                appeared = true
            }
            startConversation()
        }
        .onDisappear {
            sequenceTask?.cancel()
            sequenceTask = nil
        }
    }

    /// Cendi, celebrating the finished plan, with a nudge line that changes on tap
    /// and if the user lingers.
    private var cendiHeader: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [EntryOnboardingStyle.mint.opacity(0.22), EntryOnboardingStyle.purple.opacity(0.2), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 100
                        )
                    )
                    .frame(width: 200, height: 200)

                // Onboarding is done: the one big-ish celebration, still no bouncing.
                CendiCharacter(size: 120, cue: CendiCue(.celebrate, id: "plan-ready")) {
                    showNudge()
                }

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white, EntryOnboardingStyle.mint)
                    .background(Circle().fill(AIscendTheme.Colors.appBackground).padding(3))
                    .offset(x: 46, y: 42)
                    .accessibilityHidden(true)
            }
            .frame(height: 160)

            Text("Your plan is ready.")
                .font(.system(size: 32, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)

            Text(nudge ?? "Scan in. Plan built. One step left.")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .multilineTextAlignment(.center)
                .frame(minHeight: 20)
                .id(nudge ?? "")
                .transition(.opacity)
        }
    }

    private func startConversation() {
        sequenceTask?.cancel()
        guard !reduceMotion else {
            shownMessages = Self.messages.count
            return
        }
        sequenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            for index in Self.messages.indices {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { isTyping = true }
                try? await Task.sleep(for: .milliseconds(index == 0 ? 650 : 950))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
                    isTyping = false
                    shownMessages = index + 1
                }
                EntryOnboardingHaptics.selection()
                try? await Task.sleep(for: .milliseconds(350))
            }

            // If they linger, Cendi gives a friendly nudge now and then.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                showNudge()
            }
        }
    }

    private func showNudge() {
        let line = CendiDialogue.accountNudge(nudgeCount)
        nudgeCount += 1
        withAnimation(.smooth(duration: 0.25)) { nudge = line }
        UIAccessibility.post(notification: .announcement, argument: line)
    }

    /// What the account keeps. Only stores that really sync (scans, AccountBackup's
    /// Today plan / routine / sleep kinds, chat threads); Cendi's check-ins and
    /// memory stay on the iPhone, so don't promise those here.
    private var savedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.icloud.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.mint)
                Text("Your account saves all of it")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }

            savedRow(title: "Your scan and results", detail: "Every scan kept, so you can see the change") {
                Image(systemName: "faceid")
            }
            savedRow(title: "Your plan’s progress", detail: "Today plan, routines and sleep log") {
                Image(systemName: "calendar.badge.checkmark")
            }
            savedRow(title: "Your chats with Cendi", detail: "Pick up where you left off, on any iPhone") {
                CendiCharacter(size: 30, expression: .happiness, showsHalo: false)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.purple.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func savedRow<Icon: View>(title: String, detail: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 12) {
            icon()
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.white.opacity(0.07)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)

            Spacer(minLength: 0)
        }
    }

    private var progressStrip: some View {
        HStack(spacing: 8) {
            step("Plan", done: true)
            connector
            step("Scan", done: true)
            connector
            step("Account", done: false)
            connector
            step("Results", done: false, dimmed: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 1))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plan done. Scan done. Next: account, then results.")
    }

    private func step(_ title: String, done: Bool, dimmed: Bool = false) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(done ? AnyShapeStyle(EntryOnboardingStyle.mint) : AnyShapeStyle(Color.white.opacity(dimmed ? 0.06 : 0.12)))
                    .frame(width: 28, height: 28)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(.black)
                } else if !dimmed {
                    Circle()
                        .stroke(EntryOnboardingStyle.purpleSoft, lineWidth: 2)
                        .frame(width: 28, height: 28)
                }
            }

            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(dimmed ? 0.4 : 0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var connector: some View {
        Capsule()
            .fill(Color.white.opacity(0.14))
            .frame(height: 2)
            .frame(maxWidth: 24)
            .padding(.bottom, 18)
    }
}

private extension View {
    func entrance(_ appeared: Bool, index: Int, reduceMotion: Bool) -> some View {
        self
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 16)
            .animation(
                reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.6, dampingFraction: 0.86).delay(Double(index) * 0.06),
                value: appeared
            )
    }
}

#Preview {
    EntryAccountHandoffView(onContinue: {}, onRetakePhoto: {})
}
