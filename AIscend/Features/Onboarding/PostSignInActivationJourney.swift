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

                    CendiView(
                        mood: activePage.mood,
                        size: compactHeight ? 150 : 190,
                        wavesOnAppear: true,
                        outfit: activePage.outfit
                    )

                    VStack(spacing: compactHeight ? 12 : 16) {
                        Text(activePage.title)
                            .font(.system(size: compactHeight ? 28 : 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)
                            .accessibilityAddTraits(.isHeader)

                        CendiBubble(
                            text: activePage.cendiLine,
                            fontSize: compactHeight ? 15 : 17,
                            tailEdge: .top,
                            alignment: .center
                        )
                    }
                    .padding(.top, compactHeight ? 10 : 16)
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("post-sign-in-feature-tour")
        .onAppear(perform: reveal)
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
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
            appeared = true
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

private struct PostSignInFeatureTourPage {
    let title: String
    /// What Cendi says, first person and plain.
    let cendiLine: String
    let mood: AIscendMascot.Mood
    var outfit: AIscendMascot.Outfit = .none

    static func pages(
        firstName: String?,
        goalTitles: [String],
        generatedBestVersion: Bool
    ) -> [PostSignInFeatureTourPage] {
        let goals = goalTitles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
            .prefix(2)
            .joined(separator: " and ")
        let goalLine = goals.isEmpty
            ? "I'll be with you every day and keep it simple."
            : "You told me you want to work on \(goals). I'll keep us focused on that."

        return [
            PostSignInFeatureTourPage(
                title: firstName.map { "Hey \($0), I'm Cendi" } ?? "Hey, I'm Cendi",
                cendiLine: goalLine,
                mood: .happy
            ),
            PostSignInFeatureTourPage(
                title: "First, a quick face scan",
                cendiLine: "It takes about a minute and shows me where you're starting from.",
                mood: .scanning
            ),
            PostSignInFeatureTourPage(
                title: "Then one short plan a day",
                cendiLine: "Each day I'll show you the next step. Tap Start and follow me. Scan again later to see what changed.",
                mood: .proud,
                outfit: .skincare
            )
        ]
    }
}
