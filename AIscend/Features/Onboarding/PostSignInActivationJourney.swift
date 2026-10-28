//
//  PostSignInActivationJourney.swift
//  AIscend
//

import Foundation
import SwiftUI

enum PostSignInActivationStage: String, Codable, CaseIterable, Sendable {
    case featureTour
    case premiumTour
    case premiumUpsell
    case reviewMoment
    case paywall
    case firstFaceScan
    case finalUpsell
    case completed
}

/// Carries the onboarding face photo into the first full scan, so the scan opens
/// on the side-profile step instead of asking for a front photo a third time.
enum FirstScanPhotoHandoff {
    @MainActor
    static func seedIfNeeded(userID: String) {
        guard ScanCaptureDraftStore.loadAvailable(userID: userID).front == nil else { return }
        // The Best Self photo is the newest pick; the symmetry baseline is the fallback.
        guard let capture = PendingBestVersionOnboardingStore.load()?.capture
            ?? EntrySymmetryOnboardingPage.savedBaselineCapture()
        else { return }

        do {
            try ScanCaptureDraftStore.savePhoto(capture.imageData, side: false, userID: userID)
            AnalyticsManager.logRaw("first_scan_front_photo_reused", parameters: ["app_area": "onboarding"])
        } catch {
            // Without the draft the scan simply asks for the front photo as before.
        }
    }
}

enum PostSignInActivationProgressStore {
    private static let keyPrefix = "aiscend.postSignInActivation.stage.v1."

    static func load(
        for userID: String,
        defaults: UserDefaults = .standard
    ) -> PostSignInActivationStage {
        guard let rawValue = defaults.string(forKey: key(for: userID)),
              let stage = PostSignInActivationStage(rawValue: rawValue)
        else {
            return .featureTour
        }
        return stage
    }

    static func stage(
        for userID: String,
        defaults: UserDefaults = .standard
    ) -> PostSignInActivationStage {
        let loadedStage = load(for: userID, defaults: defaults)
        switch loadedStage {
        case .reviewMoment, .paywall:
            // These two sales/review interruptions were removed from activation.
            // Migrate an in-progress account forward instead of replaying either one.
            save(.firstFaceScan, for: userID, defaults: defaults)
            return .firstFaceScan
        default:
            return loadedStage
        }
    }

    static func requiresActivation(
        for userID: String,
        defaults: UserDefaults = .standard
    ) -> Bool {
        stage(for: userID, defaults: defaults) != .completed
    }

    static func save(
        _ stage: PostSignInActivationStage,
        for userID: String,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(stage.rawValue, forKey: key(for: userID))
    }

    static func advance(
        to stage: PostSignInActivationStage,
        for userID: String,
        defaults: UserDefaults = .standard
    ) {
        save(stage, for: userID, defaults: defaults)
    }

    static func complete(
        for userID: String,
        defaults: UserDefaults = .standard
    ) {
        save(.completed, for: userID, defaults: defaults)
    }

    static func reset(
        for userID: String,
        defaults: UserDefaults = .standard
    ) {
        defaults.removeObject(forKey: key(for: userID))
    }

    private static let scanFlowAfterSignInKey = "aiscend.postSignInActivation.scanFlowAfterSignIn.v1"

    /// Called when someone signs in with Apple or Google. The next time that account is
    /// prepared, activation restarts so the scan flow runs again, even for an account
    /// whose setup was already finished (or restored from the server).
    static func requireScanFlowAfterSignIn(
        for userID: String,
        defaults: UserDefaults = .standard
    ) {
        guard !userID.isEmpty else { return }
        defaults.set(userID, forKey: scanFlowAfterSignInKey)
    }

    /// Applies a pending sign-in requirement once. Run after the returning-account restore,
    /// which would otherwise mark activation complete.
    static func applyScanFlowAfterSignInIfNeeded(
        for userID: String,
        defaults: UserDefaults = .standard
    ) {
        guard defaults.string(forKey: scanFlowAfterSignInKey) == userID else { return }
        defaults.removeObject(forKey: scanFlowAfterSignInKey)
        reset(for: userID, defaults: defaults)
    }

    private static func key(for userID: String) -> String {
        keyPrefix + userID
    }
}

struct PostSignInFeatureTourView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let firstName: String?
    let goalTitles: [String]
    let generatedBestVersion: Bool
    let onSkip: () -> Void
    let onComplete: () -> Void

    @State private var pageIndex = 0
    @State private var appeared = false
    @State private var visualProgress = 0.0

    private var pages: [PostSignInFeatureTourPage] {
        PostSignInFeatureTourPage.pages(
            firstName: cleanFirstName,
            goalTitles: goalTitles,
            generatedBestVersion: generatedBestVersion
        )
    }

    private var cleanFirstName: String? {
        let value = firstName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private var activePage: PostSignInFeatureTourPage {
        pages[min(pageIndex, pages.count - 1)]
    }

    private var isLastPage: Bool {
        pageIndex == pages.count - 1
    }

    var body: some View {
        GeometryReader { geometry in
            let compactHeight = geometry.size.height < 760

            ZStack {
                activationBackground

                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, 20)
                        .padding(.top, max(geometry.safeAreaInsets.top, 12))

                    Spacer(minLength: compactHeight ? 12 : 24)

                    visual
                        .frame(height: compactHeight ? 220 : 270)
                        .padding(.horizontal, 24)

                    VStack(spacing: compactHeight ? 8 : 11) {
                        Text(activePage.eyebrow.uppercased())
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.7)
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                        Text(activePage.title)
                            .font(.system(size: compactHeight ? 30 : 37, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)
                            .accessibilityAddTraits(.isHeader)

                        Text(activePage.subtitle)
                            .font(.system(size: compactHeight ? 15 : 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .id("activation-copy-\(pageIndex)")
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                    .padding(.horizontal, 25)

                    progress
                        .padding(.horizontal, 54)
                        .padding(.top, compactHeight ? 16 : 23)

                    Spacer(minLength: compactHeight ? 12 : 24)

                    Button(action: advance) {
                        HStack(spacing: 10) {
                            Text(isLastPage ? "See what Pro unlocks" : "Continue")
                            Image(systemName: isLastPage ? "crown.fill" : "arrow.right")
                        }
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(EntryOnboardingStyle.primaryGradient, in: Capsule(style: .continuous))
                        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1))
                        .shadow(color: EntryOnboardingStyle.purple.opacity(0.34), radius: 22, y: 10)
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .accessibilityIdentifier("post-sign-in-feature-next")
                    .padding(.horizontal, 24)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 12)
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("post-sign-in-feature-tour")
        .onAppear(perform: reveal)
        .onChange(of: pageIndex) { _, _ in
            animateVisual()
        }
    }

    private var activationBackground: some View {
        ZStack {
            EntryOnboardingBackdrop()
            RadialGradient(
                colors: [EntryOnboardingStyle.purple.opacity(0.22), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 370
            )
            .offset(x: 100, y: -120)

            ActivationSparkleField(tint: EntryOnboardingStyle.purpleSoft)
                .opacity(0.7)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var topBar: some View {
        HStack {
            Button {
                guard pageIndex > 0 else { return }
                EntryOnboardingHaptics.tap()
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86)) {
                    pageIndex -= 1
                }
            } label: {
                Image(systemName: "arrow.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(pageIndex == 0)
            .opacity(pageIndex == 0 ? 0 : 1)
            .accessibilityLabel("Previous feature")
            .accessibilityIdentifier("post-sign-in-feature-back")

            Spacer()

            if !isLastPage {
                Button {
                    EntryOnboardingHaptics.tap()
                    onSkip()
                } label: {
                    Text("Skip tour")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(Color.white.opacity(0.07), in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Continues to your first scan")
                .accessibilityIdentifier("post-sign-in-feature-skip")
            }
        }
        .frame(height: 44)
    }

    @ViewBuilder
    private var visual: some View {
        switch activePage.visual {
        case .direction:
            PostSignInDirectionVisual(
                generatedBestVersion: generatedBestVersion,
                goalTitles: goalTitles,
                progress: visualProgress
            )
        case .baseline:
            PostSignInBaselineVisual(progress: visualProgress)
        case .actions:
            PostSignInActionsVisual(progress: visualProgress)
        case .tracking:
            PostSignInTrackingVisual(progress: visualProgress)
        case .ready:
            PostSignInReadyVisual(progress: visualProgress)
        }
    }

    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index <= pageIndex ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient) : AnyShapeStyle(Color.white.opacity(0.14)))
                    .frame(maxWidth: .infinity)
                    .frame(height: 5)
                    .shadow(color: index == pageIndex ? EntryOnboardingStyle.purple.opacity(0.9) : .clear, radius: 6)
                    .scaleEffect(y: index == pageIndex ? 1.4 : 1)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.75), value: pageIndex)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Feature page \(pageIndex + 1) of \(pages.count)")
        .accessibilityIdentifier("post-sign-in-feature-progress")
    }

    private func advance() {
        EntryOnboardingHaptics.advance()
        if isLastPage {
            onComplete()
            return
        }

        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86)) {
            pageIndex += 1
        }
        if pageIndex == pages.count - 1 {
            AIscendHaptics.softImpact()
        }
    }

    private func reveal() {
        guard !appeared else { return }
        if reduceMotion {
            appeared = true
            visualProgress = 1
        } else {
            withAnimation(.easeOut(duration: 0.28)) {
                appeared = true
            }
            animateVisual()
        }
    }

    private func animateVisual() {
        guard !reduceMotion else {
            visualProgress = 1
            return
        }
        visualProgress = 0
        withAnimation(.easeOut(duration: 0.48).delay(0.06)) {
            visualProgress = 1
        }
    }
}

struct PostSignInReviewMomentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let firstName: String?
    let isPremium: Bool
    let onSettled: () -> Void
    let onPrivateFeedback: () -> Void
    let onContinue: () -> Void

    @State private var visibleStars = 0
    @State private var showsActions = false
    @State private var revealTask: Task<Void, Never>?

    private var cleanFirstName: String? {
        let value = firstName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private var title: String {
        cleanFirstName.map { "\($0), help AIscend grow" } ?? "Help AIscend grow"
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                EntryOnboardingBackdrop()

                RadialGradient(
                    colors: [EntryOnboardingStyle.purple.opacity(0.28), .clear],
                    center: .center,
                    startRadius: 15,
                    endRadius: 340
                )
                .ignoresSafeArea()
                .accessibilityHidden(true)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Spacer(minLength: max(geometry.safeAreaInsets.top, 28))

                        starConstellation
                            .frame(height: geometry.size.height < 740 ? 230 : 285)

                        VStack(spacing: 13) {
                            Text("YOU’RE PART OF THIS")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .tracking(1.8)
                                .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                            Text(title)
                                .font(.system(size: geometry.size.height < 740 ? 31 : 38, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)

                            Text("An honest App Store rating helps more people find AIscend and helps us keep improving what comes next.")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.68))
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Apple decides whether the native rating card appears. Your answer never changes your access or experience.")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.46))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 28)

                        Spacer(minLength: 26)

                        VStack(spacing: 12) {
                            Button {
                                AIscendHaptics.selection()
                                onContinue()
                            } label: {
                                HStack(spacing: 10) {
                                    Text(isPremium ? "Continue to my scan" : "Continue to Premium")
                                    Image(systemName: isPremium ? "viewfinder" : "crown.fill")
                                }
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 58)
                                .background(EntryOnboardingStyle.primaryGradient, in: Capsule(style: .continuous))
                                .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1))
                            }
                            .buttonStyle(EntryOnboardingTactileButtonStyle())
                            .accessibilityIdentifier("post-sign-in-review-continue")

                            Button {
                                AIscendHaptics.selection()
                                onPrivateFeedback()
                            } label: {
                                Label("Share private feedback", systemImage: "bubble.left.and.text.bubble.right.fill")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.72))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens optional private feedback for every user")
                            .accessibilityIdentifier("post-sign-in-private-feedback")
                        }
                        .padding(.horizontal, 24)
                        .opacity(showsActions ? 1 : 0)
                        .offset(y: showsActions || reduceMotion ? 0 : 10)
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                    }
                    .frame(minHeight: geometry.size.height)
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("post-sign-in-review-moment")
        .onAppear(perform: startReveal)
        .onDisappear {
            revealTask?.cancel()
            revealTask = nil
        }
    }

    private var starConstellation: some View {
        ZStack {
            Circle()
                .fill(EntryOnboardingStyle.purple.opacity(0.12))
                .frame(width: 178, height: 178)
                .scaleEffect(visibleStars == 5 ? 1 : 0.86)

            Circle()
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.30), lineWidth: 1)
                .frame(width: 210, height: 210)
                .scaleEffect(visibleStars == 5 ? 1 : 0.9)

            AIscendBrandMark(size: 98, showsWordmark: false)
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.55), radius: 30, y: 12)

            ForEach(0..<5, id: \.self) { index in
                let angle = Angle.degrees(Double(index) * 72 - 90)
                Image(systemName: "star.fill")
                    .font(.system(size: index == 0 ? 25 : 20, weight: .black))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [EntryOnboardingStyle.purpleSoft, EntryOnboardingStyle.purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: EntryOnboardingStyle.purple.opacity(0.60), radius: 10)
                    .offset(x: cos(angle.radians) * 112, y: sin(angle.radians) * 92)
                    .scaleEffect(index < visibleStars ? 1 : 0.15)
                    .opacity(index < visibleStars ? 1 : 0)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.72), value: visibleStars)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func startReveal() {
        guard revealTask == nil else { return }
        revealTask = Task { @MainActor in
            if reduceMotion {
                visibleStars = 5
                showsActions = true
            } else {
                for count in 1...5 {
                    guard !Task.isCancelled else { return }
                    visibleStars = count
                    try? await Task.sleep(for: .milliseconds(110))
                }
                AIscendHaptics.softImpact()
                withAnimation(.easeOut(duration: 0.24)) {
                    showsActions = true
                }
            }

            try? await Task.sleep(for: reduceMotion ? .seconds(2) : .milliseconds(1_350))
            guard !Task.isCancelled else { return }
            onSettled()
            revealTask = nil
        }
    }
}

private enum PostSignInFeatureVisual {
    case direction
    case baseline
    case actions
    case tracking
    case ready
}

private struct PostSignInFeatureTourPage {
    let eyebrow: String
    let title: String
    let subtitle: String
    let visual: PostSignInFeatureVisual

    static func pages(
        firstName: String?,
        goalTitles: [String],
        generatedBestVersion: Bool
    ) -> [PostSignInFeatureTourPage] {
        let greeting = firstName.map { "Welcome to AIscend, \($0)" } ?? "Welcome to AIscend"
        let goalSummary = goalTitles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(2)
            .joined(separator: " and ")
        let direction = goalSummary.isEmpty
            ? "Your choices now shape the first baseline and the actions that follow."
            : "Your path will keep \(goalSummary.lowercased()) in focus without pretending progress is guaranteed."

        return [
            PostSignInFeatureTourPage(
                eyebrow: generatedBestVersion ? "Your Best Version" : "Your workspace",
                title: greeting,
                subtitle: generatedBestVersion
                    ? "Your genuine Best Version preview is connected to the priorities you chose. \(direction)"
                    : "You skipped the optional preview, and your free path is still ready. \(direction)",
                visual: .direction
            ),
            PostSignInFeatureTourPage(
                eyebrow: "Understand your baseline",
                title: "Scan the signals that are really there",
                subtitle: "Your first facial scan creates the source-backed baseline. Missing or unavailable signals stay clearly unavailable.",
                visual: .baseline
            ),
            PostSignInFeatureTourPage(
                eyebrow: "Turn insight into action",
                title: "Know exactly what to do next",
                subtitle: "Daily Ascend, your routine, and AI Coach connect the analysis to small actions you can actually repeat.",
                visual: .actions
            ),
            PostSignInFeatureTourPage(
                eyebrow: "Track what changes",
                title: "Your full toolkit stays connected",
                subtitle: "Progress, Skin Labs, Ratings, and Protocol Tracker keep their own clear boundaries while supporting the same journey.",
                visual: .tracking
            ),
            PostSignInFeatureTourPage(
                eyebrow: "Included free",
                title: "All of this is yours, free",
                subtitle: "Scans, Daily Ascend, your routine and AI Coach are ready to go. Next: see what Pro adds on top.",
                visual: .ready
            )
        ]
    }
}

private struct PostSignInDirectionVisual: View {
    let generatedBestVersion: Bool
    let goalTitles: [String]
    let progress: Double

    var body: some View {
        VStack(spacing: 16) {
            AIscendBrandMark(size: 82, showsWordmark: false)
                .scaleEffect(0.9 + (0.1 * progress))
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.42 * progress), radius: 26, y: 12)

            Label(
                generatedBestVersion ? "Best Version preview connected" : "Free path ready",
                systemImage: generatedBestVersion ? "checkmark.seal.fill" : "arrow.forward.circle.fill"
            )
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
            .padding(.horizontal, 16)
            .frame(minHeight: 42)
            .background(EntryOnboardingStyle.purple.opacity(0.13), in: Capsule(style: .continuous))

            if !goalTitles.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(goalTitles.prefix(2)), id: \.self) { goal in
                        Text(goal)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.78))
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(Color.white.opacity(0.06), in: Capsule(style: .continuous))
                    }
                }
                .opacity(progress)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct PostSignInBaselineVisual: View {
    let progress: Double

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(RoundedRectangle(cornerRadius: 36, style: .continuous).stroke(Color.white.opacity(0.11)))

            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .trim(from: 0, to: progress)
                .stroke(
                    EntryOnboardingStyle.primaryGradient,
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .frame(width: 122, height: 156)
                .rotationEffect(.degrees(-90))

            Image(systemName: "faceid")
                .font(.system(size: 70, weight: .semibold))
                .foregroundStyle(.white.opacity(0.94))

            Capsule(style: .continuous)
                .fill(EntryOnboardingStyle.primaryGradient)
                .frame(width: 150, height: 4)
                .offset(y: -68 + (136 * progress))
                .opacity(progress < 1 ? 1 : 0.45)
        }
        .frame(maxWidth: 330, maxHeight: 220)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Illustration of a private facial baseline scan")
    }
}

private struct PostSignInActionsVisual: View {
    let progress: Double

    private let actions = [
        ("Daily Ascend", "sparkles", "One clear move"),
        ("Routine", "checklist", "Repeatable steps"),
        ("AI Coach", "message.badge.waveform.fill", "Context when needed")
    ]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                HStack(spacing: 13) {
                    Image(systemName: action.1)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        .frame(width: 38, height: 38)
                        .background(EntryOnboardingStyle.purple.opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(action.0)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(action.2)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.54))
                    }

                    Spacer()

                    Image(systemName: index == actions.count - 1 ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft.opacity(0.82))
                }
                .padding(.horizontal, 15)
                .frame(maxWidth: 340, minHeight: 56)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .opacity(progress == 0 ? 0 : 1)
                .offset(y: progress == 0 ? 10 : 0)
                .animation(.easeOut(duration: 0.24).delay(Double(index) * 0.06), value: progress)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct PostSignInTrackingVisual: View {
    let progress: Double

    private let tools = [
        ("Progress", "chart.line.uptrend.xyaxis", "Saved change"),
        ("Skin Labs", "sparkles", "Cosmetic signals"),
        ("Ratings", "star.bubble.fill", "Subjective context"),
        ("Protocols", "waveform.path.ecg.rectangle.fill", "Educational log")
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(Array(tools.enumerated()), id: \.offset) { index, tool in
                VStack(alignment: .leading, spacing: 7) {
                    Image(systemName: tool.1)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    Text(tool.0)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(tool.2)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.52))
                }
                .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
                .padding(13)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .opacity(progress == 0 ? 0 : 1)
                .scaleEffect(progress == 0 ? 0.94 : 1)
                .animation(.easeOut(duration: 0.24).delay(Double(index) * 0.05), value: progress)
            }
        }
        .frame(maxWidth: 350, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct PostSignInReadyVisual: View {
    let progress: Double

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.22 - Double(index) * 0.045), lineWidth: 1)
                    .frame(width: 220 - CGFloat(index * 42), height: 220 - CGFloat(index * 42))
                    .scaleEffect(1.18 - (0.18 * progress))
            }

            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(EntryOnboardingStyle.primaryGradient, lineWidth: 3)
                .frame(width: 116, height: 150)
                .scaleEffect(0.88 + (0.12 * progress))
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.48 * progress), radius: 24)

            AIscendBrandMark(size: 54, showsWordmark: false)
                .opacity(0.55 + (0.45 * progress))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your first face scan is ready")
    }
}
