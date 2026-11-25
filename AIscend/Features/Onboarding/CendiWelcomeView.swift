//
//  CendiWelcomeView.swift
//  AIscend
//
//  A brief bridge after "Get started" on the welcome slides. Cendi waves while
//  a caption sets up the personalized plan, then points toward the first step.
//  Tapping hurries the current line; "Let’s go" remains the explicit continuation.
//
import SwiftUI

/// Older builds let the welcome pick a role and stored its deep link here; the tab
/// shell still opens (and clears) a stored link once after sign-in.
enum CendiWelcomeRole {
    static let pendingRouteKey = "aiscend.welcome.pendingRoute"

    /// The route chosen on the welcome, once. Nil after it has been used.
    static func takePendingRoute(defaults: UserDefaults = .standard) -> URL? {
        defer { defaults.removeObject(forKey: pendingRouteKey) }
        return defaults.string(forKey: pendingRouteKey).flatMap(URL.init(string:))
    }
}

struct CendiWelcomeView: View {
    /// The intro has played to the end and the user tapped "Let’s go".
    let onFinish: () -> Void

    /// Caption pace for the short welcome.
    private static let typingSpeed = 80.0

    @State private var cue: CendiCue?
    @State private var line = ""
    @State private var isTalking = false
    // Tap to hurry the current beat.
    @State private var hurry = false
    @State private var canFinish = false
    @State private var hasAppeared = false
    @State private var isLeaving = false
    @State private var actTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 700
            let cendiSize = min(geometry.size.width * 0.5, compact ? 160 : 210)
            VStack(spacing: compact ? 8 : 14) {
                Spacer(minLength: 0)

                Text("CENDI")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(EntryOnboardingStyle.purple)
                    .frame(height: 22)
                    .accessibilityHidden(true)

                CendiCharacter(size: cendiSize, cue: cue, expression: .happiness, isTalking: isTalking)
                    .frame(width: cendiSize * 1.6, height: cendiSize * 1.45)

                // Fixed height so the bubble growing or shrinking never moves Cendi.
                ZStack(alignment: .top) {
                    if !line.isEmpty {
                        CendiBubble(text: line, tint: EntryOnboardingStyle.purple, fontSize: compact ? 19 : 21, tailEdge: .top, alignment: .center, speed: Self.typingSpeed)
                            .accessibilityLabel("Cendi says: \(line)")
                            .accessibilityIdentifier("cendi-welcome-caption")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: compact ? 62 : 74, alignment: .top)
                .padding(.horizontal, 8)

                Spacer(minLength: 0)

                Button {
                    // Reject repeats: taps during the exit transition must not finish twice.
                    guard !isLeaving else { return }
                    isLeaving = true
                    actTask?.cancel()
                    AIscendHaptics.mediumImpact()
                    onFinish()
                } label: {
                    Text("Let’s go")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(Capsule(style: .continuous).fill(EntryOnboardingStyle.primaryGradient))
                        .shadow(color: EntryOnboardingStyle.purple.opacity(0.45), radius: 24, y: 10)
                }
                .buttonStyle(.plain)
                .opacity(canFinish ? 1 : 0)
                .scaleEffect(canFinish ? 1 : 0.92)
                .allowsHitTesting(canFinish)
                .accessibilityHidden(!canFinish)
                .accessibilityIdentifier("cendi-welcome-lets-go")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(background)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !canFinish else { return }
            hurry = true
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            actTask = Task { await perform() }
        }
        .onDisappear { actTask?.cancel() }
    }

    // MARK: Layout

    private var background: some View {
        ZStack {
            EntryOnboardingBackdrop()
            RadialGradient(
                colors: [EntryOnboardingStyle.purple.opacity(0.34), EntryOnboardingStyle.purple.opacity(0.1), .clear],
                center: UnitPoint(x: 0.5, y: 0.38), startRadius: 8, endRadius: 400
            )
            .ignoresSafeArea()
        }
    }

    // MARK: Performance

    @MainActor
    private func perform() async {
        cue = CendiCue(.wave, then: .happiness)
        guard await hold(0.2) else { return }
        guard await say("Your answers will shape a plan around your real life.", hold: 0.25) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { canFinish = true }
        cue = CendiCue(.introduce(toward: CGPoint(x: 0, y: 0.9)))
        _ = await say("Let’s get started.", hold: 0)
    }

    /// Shows a line in the bubble, moves Cendi's mouth while it types, then holds it.
    @MainActor
    private func say(_ text: String, hold seconds: Double) async -> Bool {
        guard !Task.isCancelled else { return false }
        line = text
        isTalking = true
        let typing = Double(text.count) / Self.typingSpeed
        let ok = await hold(typing)
        isTalking = false
        guard ok else { return false }
        return await hold(seconds)
    }

    /// Waits, returning early when the user taps to hurry. False once the intro is cancelled.
    @MainActor
    private func hold(_ seconds: Double) async -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            if hurry { break }
            try? await Task.sleep(for: .milliseconds(25))
            if Task.isCancelled { return false }
        }
        hurry = false
        return !Task.isCancelled
    }
}
