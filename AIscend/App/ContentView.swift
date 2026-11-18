//
//  ContentView.swift
//  AIscend
//
//  Created by user294334 on 4/7/26.
//

import Foundation
import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    // Owned by AIscendApp. A default value here would be re-evaluated on every ContentView
    // init (e.g. each scene phase change), constructing throwaway stores that each attach
    // another Firebase auth listener.
    let model: AppModel
    let session: AuthSessionStore
    @StateObject private var networkMonitor = NetworkStatusMonitor(performsActiveProbes: false, pathFailureGrace: 15)
    @State private var displayedPhase: AuthSessionStore.Phase = .checking
    @State private var launchAnimationCompleted = false
    /// The launch loader sits above the root instead of being it, so the first real
    /// screen can build underneath it before the loader exits.
    @State private var showsLaunchLoader = true
    /// First launch only: the first-open sequence replaces the launch loader. Decided once.
    @State private var playsFirstOpen: Bool
    @State private var postSignInBestVersionRevision = 0
    @State private var hasDismissedConnectionNotice = false
    /// Re-renders the signed-out root once a path is chosen (the choice lives in UserDefaults).
    @State private var pathChoiceRevision = 0
    @State private var showsLimitedBanner = false
    @State private var showsBestVersionReminder = false
    @State private var resumesBestVersion = false
    /// The signed-in user whose local namespace is applied and whose server state is restored.
    /// Until it matches `session.user`, routing would read the previous account's (or an
    /// empty reinstall's) onboarding flags.
    @State private var preparedUserID: String?

    init(model: AppModel, session: AuthSessionStore) {
        self.model = model
        self.session = session
        // Installs from before the path choice have always been on the face path.
        if !AppPath.hasChosen(), model.hasCompletedEntryOnboarding {
            AppPath.choose(.face)
        }
        _playsFirstOpen = State(initialValue: FirstOpenSequence.shouldPlay(
            hasStartedOnboarding: model.hasCompletedEntryIntro || model.hasCompletedEntryOnboarding || EntryOnboardingProgressStore.hasSavedProgress(),
            isStreamlined: EntryOnboardingVariant.peek == .streamlined
        ))
    }

    var body: some View {
        ZStack(alignment: .top) {
            AIscendBackdrop()
            rootContent
                .id(displayedPhase.transitionID)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.995)),
                        removal: .opacity
                    )
                )

            if showsLimitedBanner {
                Text("Low Data Mode is on. Uploads may take longer.")
                    .font(.caption).padding(12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityIdentifier("connection-limited-banner")
            }
            if shouldShowConnectionNotice {
                if displayedPhase == .signedOut {
                    // Onboarding works offline; a compact banner reassures without
                    // blocking the page the way the full-screen notice did.
                    OfflineOnboardingBanner {
                        hasDismissedConnectionNotice = true
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(100)
                } else {
                    ConnectionUnavailableView(status: networkMonitor.status) {
                        hasDismissedConnectionNotice = true
                    }
                    .transition(.opacity.combined(with: .scale(scale: 1.015)))
                    .zIndex(100)
                }
            }

            if showsLaunchLoader, playsFirstOpen {
                FirstOpenSequenceView(
                    isReady: { launchIsReady },
                    asksFirstChange: { session.phase != .signedIn },
                    onHandOff: {
                        await handOffFromLaunchLoader()
                    },
                    onComplete: {
                        showsLaunchLoader = false
                    }
                )
                .zIndex(200)
            } else if showsLaunchLoader {
                // Also waits for a signed-in account to be prepared, so the loader hands
                // straight to the app instead of flashing a second loading screen.
                InitialAppLoader(
                    isReady: { launchIsReady },
                    onHandOff: {
                        await handOffFromLaunchLoader()
                    },
                    onComplete: {
                        showsLaunchLoader = false
                    }
                )
                .zIndex(200)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: session.user?.id) {
            model.applyAuthenticatedUserID(session.user?.id)
            if let user = session.user {
                await ReturningAccountRestorer.restoreIfNeeded(userID: user.id, model: model)
                guard !Task.isCancelled, session.user?.id == user.id else { return }
                PostSignInActivationProgressStore.applyScanFlowAfterSignInIfNeeded(for: user.id)
                preparedUserID = user.id

                async let scanRefresh = try? await ScanResultsRepository().refreshPersistedArchive()
                await PremiumAccessManager.shared.start(userID: user.id, email: user.email)
                await PremiumAccessManager.shared.refreshScanQuota()
                _ = await scanRefresh
            } else {
                preparedUserID = nil
                await PremiumAccessManager.shared.start(userID: nil, email: nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            model.reloadPersistedStateFromDisk()
        }
        .task(id: session.phase) {
            await synchronizeDisplayedPhase(with: session.phase)
        }
        .task {
            networkMonitor.refreshNow()
        }
        .task(id: "\(session.user?.id ?? "signed-out")-\(model.hasCompletedOnboarding)-\(scenePhase)") {
            guard model.hasCompletedOnboarding, let user = session.user,
                  scenePhase == .active,
                  PostSignInBestVersionGateStore.isCompleted(for: user.id),
                  !PostSignInActivationProgressStore.requiresActivation(for: user.id),
                  !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--uitest") }),
                  !PostSignInBestVersionGateStore.didGeneratePreview(for: user.id),
                  !UserDefaults.standard.bool(forKey: "aiscend.bestVersion.reminded.\(user.id)") else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard !Task.isCancelled, session.user?.id == user.id,
                  !PostSignInBestVersionGateStore.didGeneratePreview(for: user.id) else { return }
            UserDefaults.standard.set(true, forKey: "aiscend.bestVersion.reminded.\(user.id)")
            showsBestVersionReminder = true
        }
        .alert("See your Best Version", isPresented: $showsBestVersionReminder) {
            Button("Create my preview") { resumesBestVersion = true }
            Button("Keep my current plan", role: .cancel) {}
        } message: {
            Text("Create your optional visual preview and connect it to your goals. You can keep using your current plan either way.")
        }
        .fullScreenCover(isPresented: $resumesBestVersion) {
            PostSignInBestVersionFlowView(model: model, session: session) { generated in
                if let user = session.user {
                    PostSignInBestVersionGateStore.markCompleted(for: user.id, generatedPreview: generated)
                }
                resumesBestVersion = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                networkMonitor.refreshNow()
            }
        }
        .onChange(of: networkMonitor.status) { _, status in
            if status == .online {
                hasDismissedConnectionNotice = false
            }
        }
        .task(id: networkMonitor.status) {
            // A brief heads-up rather than a permanent pill over the top bar.
            guard networkMonitor.status == .limited else {
                withAnimation(.smooth(duration: 0.25)) { showsLimitedBanner = false }
                return
            }
            withAnimation(.smooth(duration: 0.25)) { showsLimitedBanner = true }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.25)) { showsLimitedBanner = false }
        }
        .animation(.smooth(duration: 0.28), value: shouldShowConnectionNotice)
        .animation(.smooth(duration: 0.35), value: model.hasCompletedEntryIntro)
        .animation(.smooth(duration: 0.35), value: model.hasCompletedEntryOnboarding)
        .animation(.smooth(duration: 0.35), value: model.hasCompletedOnboarding)
    }

    /// Auth has resolved and, when signed in, the account is prepared.
    private var launchIsReady: Bool {
        guard session.phase != .checking else { return false }
        guard session.phase == .signedIn, let user = session.user else { return true }
        return preparedUserID == user.id
    }

    @ViewBuilder
    private var rootContent: some View {
        switch displayedPhase {
        case .checking:
            // The launch loader covers this; nothing to build yet.
            Color.clear
        case .signedOut:
            if model.hasCompletedEntryOnboarding {
                AuthView(model: model, session: session)
            } else if (!AppPath.hasChosen() || AppPath.current() == .skin)
                        && !model.hasCompletedEntryIntro && !EntryOnboardingProgressStore.hasSavedProgress() {
                // Sign-in's back button resets the intro; a skin user goes back to the choice, not the face intro.
                pathChoice
            } else if model.hasCompletedEntryIntro || EntryOnboardingProgressStore.hasSavedProgress() {
                EntryOnboardingFlowView(model: model, session: session)
            } else {
                EntrySlideshowOnboardingView(model: model)
            }
        case .signedIn:
            ZStack {
                if let user = session.user, preparedUserID != user.id {
                    AccountPreparingView()
                        .transition(.opacity)
                } else {
                    signedInContent
                        .transition(.opacity)
                }
            }
            // When the setup loader is about to cover the shell, swap instantly: a
            // cross-fade showed both loaders' text stacked over the dimmed home tab.
            .animation(AppLaunchSetupGate.shouldShowOverlay ? nil : .smooth(duration: 0.4), value: preparedUserID)
        }
    }

    /// Face or skin, asked before any onboarding. Skin skips the face journey (and its
    /// scores) entirely and goes straight to account creation.
    private var pathChoice: some View {
        SkinPathChoiceView(
            onChooseFace: {
                AppPath.choose(.face)
                pathChoiceRevision += 1
            },
            onChooseSkin: {
                AppPath.choose(.skin)
                withAnimation(.smooth(duration: 0.32)) {
                    model.analysisGoals = [.skin]
                    model.completeEntryOnboarding()
                }
            }
        )
        .id(pathChoiceRevision)
    }

    @ViewBuilder
    private var signedInContent: some View {
        if !model.hasCompletedEntryOnboarding, AppPath.current() == .skin {
            pathChoice
        } else if !model.hasCompletedEntryOnboarding {
            EntryOnboardingFlowView(model: model, session: session)
        } else if let user = session.user, shouldShowPostSignInBestVersion(for: user) {
            PostSignInBestVersionFlowView(model: model, session: session) { generatedPreview in
                PostSignInBestVersionGateStore.markCompleted(
                    for: user.id,
                    generatedPreview: generatedPreview
                )
                withAnimation(.smooth(duration: 0.34)) {
                    postSignInBestVersionRevision += 1
                }
            }
        } else {
            AppShellView(model: model, session: session)
        }
    }

    private var shouldShowConnectionNotice: Bool {
        displayedPhase != .checking
            && networkMonitor.status.needsConnectionNotice
            && !hasDismissedConnectionNotice
    }

    private func shouldShowPostSignInBestVersion(for user: SessionUser) -> Bool {
        _ = postSignInBestVersionRevision
        guard user.id != "ui-test-user", AppPath.current() == .face else { return false }
        guard !PostSignInBestVersionGateStore.isCompleted(for: user.id) else { return false }
        // The user already chose "Will do later" on the last onboarding step; the
        // one-time home reminder offers it again later instead of blocking sign-in.
        if PendingBestVersionOnboardingStore.wasSkippedDuringOnboarding() {
            PostSignInBestVersionGateStore.markCompleted(for: user.id, generatedPreview: false)
            PendingBestVersionOnboardingStore.markSkippedDuringOnboarding(false)
            return false
        }
        return true
    }

    /// Swaps the first real screen in underneath the launch loader and waits for it to
    /// finish building. Swapping as the loader exited froze its exit burst for as long
    /// as the home tab took to build.
    @MainActor
    private func handOffFromLaunchLoader() async {
        let showsSetupOverlay = AppLaunchSetupGate.shouldShowOverlay && willShowAppShell
        launchAnimationCompleted = true
        if session.phase != .checking, displayedPhase != session.phase {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                displayedPhase = session.phase
            }
        }

        await AppLaunchSetupGate.waitForCalmMainThread(minimum: .milliseconds(250), maximum: 4)

        // The shell puts its own setup overlay up while its stores load. Stay on top
        // until it is gone, so the user never sees a second loader.
        guard showsSetupOverlay else { return }
        let deadline = Date.now.addingTimeInterval(6)
        while !AppLaunchSetupGate.hasFinished, Date.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        try? await Task.sleep(for: .milliseconds(200))
    }

    /// True when the signed-in tab shell (and its setup overlay) is what the loader hands to.
    private var willShowAppShell: Bool {
        guard session.phase == .signedIn, let user = session.user,
              preparedUserID == user.id, model.hasCompletedEntryOnboarding else { return false }
        return user.id == "ui-test-user"
            || PostSignInBestVersionGateStore.isCompleted(for: user.id)
            || PendingBestVersionOnboardingStore.wasSkippedDuringOnboarding()
    }

    @MainActor
    private func synchronizeDisplayedPhase(with phase: AuthSessionStore.Phase) async {
        guard phase != .checking, launchAnimationCompleted else {
            return
        }

        guard !Task.isCancelled, displayedPhase != phase else {
            return
        }

        // Sign-out and deletion can start from inside a sheet or full-screen cover
        // (the account exit form). Swapping the root while that modal is still up
        // leaves UIKit's presentation stuck and the screen frozen, so close any
        // presented modals before the signed-in shell is removed.
        if phase == .signedOut, displayedPhase == .signedIn {
            // Wait for UIKit to finish tearing the modal down. Swapping the root while the
            // dismissal is still in flight left the window showing an empty backdrop.
            await dismissPresentedModals()
            // Give UIKit one more frame to settle before the root changes.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled, session.phase == phase else { return }

            // Swap without an animated transition: an opacity transition that starts while
            // a modal is closing could stall at zero and leave only the backdrop visible.
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                displayedPhase = phase
            }
            return
        }

        // Signing in: the sign-in screen is already showing the same "Signing you in"
        // loader as AccountPreparingView, so swap instantly. A cross-fade here dimmed both
        // to the bare backdrop and read as a blank screen between sign-in and the app.
        if phase == .signedIn, displayedPhase == .signedOut, model.hasCompletedEntryOnboarding {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                displayedPhase = phase
            }
            return
        }

        withAnimation(.smooth(duration: 0.46)) {
            displayedPhase = phase
        }
    }

    @MainActor
    private func dismissPresentedModals() async {
        let rootControllers = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .compactMap(\.rootViewController)

        for root in rootControllers where root.presentedViewController != nil {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                root.dismiss(animated: false) {
                    continuation.resume()
                }
            }
        }
    }
}

private extension AuthSessionStore.Phase {
    var transitionID: String {
        switch self {
        case .checking:
            "checking"
        case .signedOut:
            "signedOut"
        case .signedIn:
            "signedIn"
        }
    }
}

private struct OfflineOnboardingBanner: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            VStack(alignment: .leading, spacing: 1) {
                Text("You’re offline")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("Keep going — anything that needs a connection will wait for you.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss offline notice")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1))
        .accessibilityIdentifier("offline-onboarding-banner")
    }
}

private struct AccountPreparingView: View {
    var body: some View {
        AIscendBrandLoadingView(
            title: "Signing you in",
            subtitle: "Loading your scans and plan"
        )
        .accessibilityIdentifier("account-preparing")
    }
}

#Preview {
    ContentView(model: AppModel(), session: AuthSessionStore())
}
