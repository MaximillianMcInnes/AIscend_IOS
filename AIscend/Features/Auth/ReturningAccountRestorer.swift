//
//  ReturningAccountRestorer.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

/// Onboarding and activation gates live in UserDefaults, which is wiped by a reinstall and
/// empty on a new phone. Without this, a returning account is routed through entry onboarding,
/// the Best Version capture and the activation tour again, as if it were brand new.
///
/// The growth profile is written to Firestore once an account reaches the app shell, so it is
/// the server-side proof that this account already finished setup.
@MainActor
enum ReturningAccountRestorer {
    private static let lookupTimeout: Duration = .seconds(5)

    static func restoreIfNeeded(
        userID: String,
        model: AppModel,
        defaults: UserDefaults = .standard,
        growthService: GrowthSystemService = GrowthSystemService()
    ) async {
        guard !userID.isEmpty, userID != "ui-test-user" else { return }

        let needsRestore = !model.hasCompletedEntryOnboarding
            || !PostSignInBestVersionGateStore.isCompleted(for: userID, defaults: defaults)
            || PostSignInActivationProgressStore.requiresActivation(for: userID, defaults: defaults)
        guard needsRestore else { return }

        guard await hasCompletedSetupOnServer(userID: userID, growthService: growthService) else { return }

        model.completeEntryOnboarding()
        if !PostSignInBestVersionGateStore.isCompleted(for: userID, defaults: defaults) {
            PostSignInBestVersionGateStore.markCompleted(for: userID, generatedPreview: false, defaults: defaults)
        }
        PostSignInActivationProgressStore.complete(for: userID, defaults: defaults)
        if !model.hasCompletedOnboarding {
            model.hasCompletedOnboarding = true
        }

        AnalyticsManager.logRaw("returning_account_restored", parameters: ["app_area": "auth"])
    }

    /// Returns false on timeout or error so a slow or offline launch falls back to local state
    /// instead of blocking sign-in. Firestore reads cannot be cancelled, so the timeout races
    /// them rather than waiting for them (a task group would wait for the slow read).
    private static func hasCompletedSetupOnServer(
        userID: String,
        growthService: GrowthSystemService
    ) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let gate = FirstResultGate(continuation)
            Task { @MainActor in
                let profile = try? await growthService.loadProfile(userID: userID)
                if profile?.onboardingComplete == true {
                    gate.resume(true)
                    return
                }
                // Accounts from builds before the growth profile existed: any saved scan
                // proves the account already went through setup.
                gate.resume(await hasSavedScans(userID: userID))
            }
            Task { @MainActor in
                try? await Task.sleep(for: lookupTimeout)
                gate.resume(false)
            }
        }
    }

    private static func hasSavedScans(userID: String) async -> Bool {
        #if canImport(FirebaseFirestore)
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            Firestore.firestore()
                .collection(ScanPersistenceSchema.collectionName)
                .whereField("ownerUid", isEqualTo: userID)
                .limit(to: 1)
                .getDocuments { snapshot, _ in
                    continuation.resume(returning: snapshot?.isEmpty == false)
                }
        }
        #else
        false
        #endif
    }
}

@MainActor
private final class FirstResultGate {
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Bool) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
