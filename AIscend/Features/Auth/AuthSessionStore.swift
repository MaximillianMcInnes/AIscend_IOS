//
//  AuthSessionStore.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import Security
import UIKit

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseCore)
import FirebaseCore
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif

#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

struct SessionUser: Equatable, Identifiable, Sendable {
    let id: String
    let displayName: String
    let email: String?
    let providerLabels: [String]
    let photoURL: URL?

    var subtitle: String {
        if let email, !email.isEmpty {
            return email
        }

        return providerLabels.joined(separator: " + ")
    }

    var initials: String {
        let words = displayName
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .compactMap { $0.first }

        let letters = String(words)
        return letters.isEmpty ? "AI" : letters.uppercased()
    }

    var isGoogleAuthenticated: Bool {
        providerLabels.contains { label in
            label.caseInsensitiveCompare("Google") == .orderedSame
        }
    }
}

@MainActor
@Observable
final class AuthSessionStore {
    enum Phase {
        case checking
        case signedOut
        case signedIn
    }

    private enum SessionError: LocalizedError {
        case firebaseUnavailable(String)
        case missingPresenter
        case missingGoogleClientID
        case missingGoogleIDToken
        case missingAppleNonce
        case missingAppleIdentityToken
        case invalidAppleCredential

        var errorDescription: String? {
            switch self {
            case .firebaseUnavailable(let message):
                message
            case .missingPresenter:
                "AIscend could not find a screen to present the sign-in flow."
            case .missingGoogleClientID:
                "Firebase is configured, but the Google client ID is missing."
            case .missingGoogleIDToken:
                "Google Sign-In finished without an ID token for Firebase."
            case .missingAppleNonce:
                "Apple Sign-In could not validate the request nonce."
            case .missingAppleIdentityToken:
                "Apple Sign-In finished without an identity token for Firebase."
            case .invalidAppleCredential:
                "Apple Sign-In returned an unexpected credential type."
            }
        }
    }

    var phase: Phase = .checking
    var user: SessionUser?
    var errorMessage: String?
    var configurationMessage: String?
    var isPerformingAuthAction: Bool = false

    private var currentNonce: String?

    #if canImport(FirebaseAuth)
    private var authStateHandle: AuthStateDidChangeListenerHandle?
    private var protectedDataObserver: NSObjectProtocol?
    /// Credential from a sign-in method that collided with an existing account for the same
    /// email. It is linked once the user signs in with their original method, so both methods
    /// open the same account (and the same scans) instead of an empty second account.
    private var pendingLinkCredential: AuthCredential?
    private var pendingLinkEmail: String?
    private var isAutoLinking = false
    #endif

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        FirebaseBootstrapper.configure()

        #if DEBUG
        if arguments.contains("--uitest-force-signed-in") {
            phase = .signedIn
            user = SessionUser(
                id: "ui-test-user",
                displayName: "UI Test User",
                email: "uitest@aiscend.local",
                providerLabels: ["UI Test"],
                photoURL: nil
            )
            return
        }

        if arguments.contains("--uitest-force-signed-out") {
            phase = .signedOut
            user = nil
            return
        }
        #endif

        refreshAvailability()
        beginListeningIfNeeded()
    }

    var canUseAppleSignIn: Bool {
        configurationMessage == nil
    }

    var canUseGoogleSignIn: Bool {
        configurationMessage == nil && googleSDKStatusMessage == nil
    }

    var providerSummary: String {
        user?.providerLabels.joined(separator: " + ") ?? "No provider connected yet"
    }

    var isSignedInWithGoogle: Bool {
        phase == .signedIn && user?.isGoogleAuthenticated == true
    }

    var googleSDKStatusMessage: String? {
        #if canImport(GoogleSignIn)
        nil
        #else
        "GoogleSignIn is not linked yet, so Google auth is disabled."
        #endif
    }

    func refreshAvailability() {
        configurationMessage = firebaseConfigurationStatusMessage()
        if configurationMessage != nil {
            phase = .signedOut
            user = nil
        }
    }

    func signInWithGoogle() async {
        refreshAvailability()

        if let configurationMessage {
            errorMessage = configurationMessage
            return
        }

        if let googleSDKStatusMessage {
            errorMessage = googleSDKStatusMessage
            return
        }

        #if canImport(FirebaseAuth) && canImport(FirebaseCore) && canImport(GoogleSignIn)
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = SessionError.missingGoogleClientID.localizedDescription
            return
        }

        guard let presenter = UIApplication.shared.aiscendTopViewController else {
            errorMessage = SessionError.missingPresenter.localizedDescription
            return
        }

        isPerformingAuthAction = true
        errorMessage = nil
        Self.logAuthEvent(.authStarted, method: "google")

        defer {
            isPerformingAuthAction = false
        }

        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

            let result: GIDSignInResult = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<GIDSignInResult, Error>) in
                GIDSignIn.sharedInstance.signIn(withPresenting: presenter) { result, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let result {
                        continuation.resume(returning: result)
                    } else {
                        continuation.resume(throwing: SessionError.missingGoogleIDToken)
                    }
                }
            }

            guard let idToken = result.user.idToken?.tokenString else {
                throw SessionError.missingGoogleIDToken
            }

            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )

            try await signInToFirebase(with: credential)
            errorMessage = nil
        } catch {
            if capturePendingLink(from: error) {
                await continueWithOriginalProvider()
            } else {
                Self.logAuthFailed(error)
                errorMessage = userFacingMessage(for: error)
            }
        }
        #else
        errorMessage = "Google Sign-In is unavailable in this build."
        #endif
    }

    func prepareAppleSignInRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonceString()
        currentNonce = nonce
        errorMessage = nil
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
        Self.logAuthEvent(.authStarted, method: "apple")
    }

    func handleAppleSignInCompletion(_ result: Result<ASAuthorization, Error>) {
        Task {
            await completeAppleSignIn(result)
        }
    }

    func signOut() {
        refreshAvailability()

        if let configurationMessage {
            errorMessage = configurationMessage
            return
        }

        #if canImport(FirebaseAuth)
        do {
            try Auth.auth().signOut()
            AnalyticsManager.log(.authSignedOut, parameters: ["app_area": "auth"])
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
            currentNonce = nil
            errorMessage = nil
            // Leave the signed-in state now instead of waiting for the auth listener's
            // callback, so the UI never sits on a half-torn-down shell in between.
            user = nil
            phase = .signedOut
        } catch {
            errorMessage = userFacingMessage(for: error)
        }
        #else
        errorMessage = "FirebaseAuth is unavailable in this build."
        #endif
    }

    /// `clearLocalData` runs right before the session flips to signed out, so the app
    /// wipes local state while the signed-in screen is still up instead of mutating
    /// the model in the middle of the root swap (which could leave a blank screen).
    /// Firebase requires a sign-in within roughly five minutes to delete an account.
    private static let recentSignInWindow: TimeInterval = 4 * 60

    func deleteAccount(clearLocalData: () -> Void = {}) async -> Bool {
        refreshAvailability()

        if let configurationMessage {
            errorMessage = configurationMessage
            return false
        }

        #if canImport(FirebaseAuth)
        // A forced UI-test session must never reach a real Firebase account that happens to
        // be cached on the device; it only clears local state.
        if user?.id == "ui-test-user" {
            clearLocalData()
            currentNonce = nil
            user = nil
            phase = .signedOut
            errorMessage = nil
            return true
        }

        guard let firebaseUser = Auth.auth().currentUser else {
            errorMessage = "Sign in again before deleting this account."
            return false
        }

        // Firebase only deletes an account after a recent sign-in. Check that up front:
        // deleting the cloud data first and then failing on the account left people with
        // an empty account they could still sign in to.
        if let lastSignIn = firebaseUser.metadata.lastSignInDate,
           Date().timeIntervalSince(lastSignIn) > Self.recentSignInWindow {
            errorMessage = "For your security, sign out and sign back in, then delete your account. Nothing has been deleted."
            return false
        }

        let userID = firebaseUser.uid
        let email = firebaseUser.email

        isPerformingAuthAction = true
        defer { isPerformingAuthAction = false }

        // Clients can't delete everything (Users/{uid}, Routines, Storage photos,
        // subscription mappings), so a server worker finishes the job from this
        // request. It must exist before the Firebase user is gone; if it can't be
        // written, stop before anything is deleted.
        do {
            try await recordAccountDeletionRequest(userID: userID, email: email)
        } catch {
            errorMessage = "Account deletion couldn't start. Check your connection and try again. Nothing has been deleted."
            return false
        }
        await withdrawRatingsProfile(userID: userID)

        // Backend cleanup is best effort: a missing route (404), App Check or network failure
        // must never stop the account itself from being deleted (App Store 5.1.1(v)).
        do {
            try await AscendTogetherAPI().deleteAccountData()
        } catch {
            #if DEBUG
            print("AIscend social data deletion failed:", error.localizedDescription)
            #endif
        }
        do {
            try await deleteRatingsBackendData(firebaseUser: firebaseUser)
        } catch {
            #if DEBUG
            print("AIscend ratings data deletion failed:", error.localizedDescription)
            #endif
        }

        do {
            await deleteKnownFirestoreData(userID: userID, email: email)
            try await delete(firebaseUser: firebaseUser)
            AnalyticsManager.log(.accountDeleted, parameters: ["app_area": "auth"])
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
            clearLocalData()
            currentNonce = nil
            user = nil
            phase = .signedOut
            errorMessage = nil
            return true
        } catch {
            errorMessage = accountDeletionMessage(for: error)
            return false
        }
        #else
        errorMessage = "FirebaseAuth is unavailable in this build."
        return false
        #endif
    }

    func updateDisplayName(_ displayName: String) async {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Name cannot be empty."
            return
        }

        refreshAvailability()

        #if canImport(FirebaseAuth)
        guard configurationMessage == nil else {
            return
        }

        guard let firebaseUser = Auth.auth().currentUser else {
            if let currentUser = user {
                user = SessionUser(
                    id: currentUser.id,
                    displayName: trimmedName,
                    email: currentUser.email,
                    providerLabels: currentUser.providerLabels,
                    photoURL: currentUser.photoURL
                )
            }
            return
        }

        isPerformingAuthAction = true
        defer { isPerformingAuthAction = false }

        do {
            let changeRequest = firebaseUser.createProfileChangeRequest()
            changeRequest.displayName = trimmedName
            try await commitProfileChanges(changeRequest)
            try await reload(firebaseUser: firebaseUser)
            user = SessionUser(firebaseUser: firebaseUser)
            errorMessage = nil
        } catch {
            errorMessage = userFacingMessage(for: error)
        }
        #else
        if let currentUser = user {
            user = SessionUser(
                id: currentUser.id,
                displayName: trimmedName,
                email: currentUser.email,
                providerLabels: currentUser.providerLabels,
                photoURL: currentUser.photoURL
            )
        }
        #endif
    }

    private func beginListeningIfNeeded() {
        refreshAvailability()

        guard configurationMessage == nil else {
            return
        }

        #if canImport(FirebaseAuth)
        guard authStateHandle == nil else {
            return
        }

        phase = .checking
        // Firebase delivers auth state on the main queue. Applying it synchronously keeps
        // back-to-back sign-out/sign-in events in order; hopping through a Task could reorder them.
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, firebaseUser in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.applyAuthState(firebaseUser)
                }
            } else {
                Task { @MainActor in
                    self?.applyAuthState(firebaseUser)
                }
            }
        }
        #else
        phase = .signedOut
        #endif
    }

    #if canImport(FirebaseAuth)
    private func applyAuthState(_ firebaseUser: User?) {
        if firebaseUser == nil, !UIApplication.shared.isProtectedDataAvailable {
            // iOS can prewarm/launch the app before the first unlock after a reboot. The keychain
            // is unreadable then, so Firebase reports "no user" even though one is saved. Treating
            // that as a sign-out kicks people to the login screen, so wait for the unlock instead.
            waitForProtectedDataThenRecheck()
            return
        }

        // A restored Firebase session arrives while the store is still `.checking`; that is
        // an app launch, not a new sign-in. A real signed-out -> signed-in transition must
        // always replay the welcome journey, even when this account completed it before.
        if phase == .signedOut, let userID = firebaseUser?.uid {
            PostSignInActivationProgressStore.reset(for: userID)
        }

        let sessionUser = firebaseUser.map(SessionUser.init(firebaseUser:))
        user = sessionUser
        phase = firebaseUser == nil ? .signedOut : .signedIn
        AIScendPaywallAnalytics.setUserID(firebaseUser?.uid)
        if let firebaseUID = firebaseUser?.uid {
            AnalyticsManager.identifyUser(firebaseUID: firebaseUID)
        } else {
            AnalyticsManager.resetUser()
        }
        AIScendPaywallAnalytics.track(
            "auth_state_changed",
            params: ["signed_in": firebaseUser != nil]
        )

        // Premium state is refreshed by ContentView's user-keyed task; refreshing it here too
        // raced that call and could leave the previous account's entitlement applied.
        Task {
            if let sessionUser {
                await syncAuthenticatedUserDocument(sessionUser)
            }
            await RetentionAnalyticsManager.shared.mirrorSummaryToFirestore(userID: firebaseUser?.uid)
        }
    }

    private func waitForProtectedDataThenRecheck() {
        guard protectedDataObserver == nil else { return }

        protectedDataObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.protectedDataDidBecomeAvailableNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let observer = self.protectedDataObserver {
                    NotificationCenter.default.removeObserver(observer)
                    self.protectedDataObserver = nil
                }

                // Firebase reloads the saved user on its own queue after unlock and notifies the
                // listener if one exists. Only settle the state ourselves if that never arrives.
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(2))
                    guard let self, self.phase == .checking else { return }
                    self.applyAuthState(Auth.auth().currentUser)
                }
            }
        }
    }
    #endif

    private func completeAppleSignIn(_ result: Result<ASAuthorization, Error>) async {
        refreshAvailability()

        if let configurationMessage {
            errorMessage = configurationMessage
            return
        }

        #if canImport(FirebaseAuth)
        isPerformingAuthAction = true

        defer {
            isPerformingAuthAction = false
            currentNonce = nil
        }

        do {
            let authorization = try result.get()

            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                throw SessionError.invalidAppleCredential
            }

            guard let currentNonce else {
                throw SessionError.missingAppleNonce
            }

            guard
                let tokenData = credential.identityToken,
                let idToken = String(data: tokenData, encoding: .utf8)
            else {
                throw SessionError.missingAppleIdentityToken
            }

            let firebaseCredential = OAuthProvider.appleCredential(
                withIDToken: idToken,
                rawNonce: currentNonce,
                fullName: credential.fullName
            )

            try await signInToFirebase(with: firebaseCredential)
            errorMessage = nil
        } catch {
            if capturePendingLink(from: error) {
                await continueWithOriginalProvider()
            } else {
                Self.logAuthFailed(error)
                errorMessage = userFacingMessage(for: error)
            }
        }
        #else
        errorMessage = "Apple Sign-In is unavailable in this build."
        #endif
    }

    private func firebaseConfigurationStatusMessage() -> String? {
        if FirebaseBootstrapper.isReady {
            #if canImport(FirebaseAuth)
            return nil
            #endif
        }

        if let statusMessage = FirebaseBootstrapper.statusMessage {
            return statusMessage
        }

        #if canImport(FirebaseAuth)
        return "Firebase has not been configured yet."
        #else
        return "FirebaseAuth is not linked yet, so authentication is unavailable."
        #endif
    }

    #if canImport(FirebaseAuth)
    private func signInToFirebase(with credential: AuthCredential) async throws {
        let authResult: AuthDataResult? = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<AuthDataResult?, Error>) in
            Auth.auth().signIn(with: credential) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
        let signedInUser = authResult?.user
        if let uid = signedInUser?.uid {
            // Every interactive sign-in runs the scan flow again, even for a returning account.
            PostSignInActivationProgressStore.requireScanFlowAfterSignIn(for: uid)
        }
        let method = credential.provider.replacingOccurrences(of: ".com", with: "")
        if authResult?.additionalUserInfo?.isNewUser == true {
            Self.logAuthEvent(.signupCompleted, method: method)
            AnalyticsManager.trackSignUp(method: method)
        } else {
            Self.logAuthEvent(.authCompleted, method: method)
            AnalyticsManager.trackLogin(method: method)
        }

        guard let signedInUser, let pendingCredential = pendingLinkCredential else { return }
        let expectedEmail = pendingLinkEmail
        pendingLinkCredential = nil
        pendingLinkEmail = nil
        // Only link into the account that owns the colliding email, never whoever signs in next.
        guard let expectedEmail,
              signedInUser.email?.lowercased() == expectedEmail
        else { return }
        do {
            _ = try await signedInUser.link(with: pendingCredential)
            AnalyticsManager.logRaw("auth_provider_linked", parameters: ["app_area": "auth"])
        } catch {
            // Linking is best effort: the user is signed into their original account either way.
            #if DEBUG
            print("AIscend provider linking failed:", error.localizedDescription)
            #endif
        }
    }

    #endif

    private static func logAuthEvent(_ event: AnalyticsEventName, method: String) {
        AnalyticsManager.log(event, parameters: [
            AnalyticsPropertyKey.method.rawValue: method,
            AnalyticsPropertyKey.appArea.rawValue: "auth"
        ])
    }

    /// Reports the error domain and code only; messages can contain the user's email.
    private static func logAuthFailed(_ error: Error) {
        let nsError = error as NSError
        AnalyticsManager.log(.authFailed, parameters: [
            AnalyticsPropertyKey.errorCode.rawValue: "\(nsError.domain)_\(nsError.code)",
            AnalyticsPropertyKey.appArea.rawValue: "auth"
        ])
    }

    #if canImport(FirebaseAuth)
    /// Stores the colliding credential so it can be linked into the existing account.
    private func capturePendingLink(from error: Error) -> Bool {
        let nsError = error as NSError
        guard !isAutoLinking,
              nsError.domain == AuthErrors.domain,
              AuthErrorCode(rawValue: nsError.code) == .accountExistsWithDifferentCredential,
              let credential = nsError.userInfo[AuthErrors.userInfoUpdatedCredentialKey] as? AuthCredential,
              let email = (nsError.userInfo[AuthErrors.userInfoEmailKey] as? String)?.lowercased()
        else {
            return false
        }

        pendingLinkCredential = credential
        pendingLinkEmail = email
        return true
    }

    /// The email already belongs to an account on the other provider, so sign in with that
    /// provider right away; `signInToFirebase` then links the new method automatically.
    private func continueWithOriginalProvider() async {
        guard let pendingCredential = pendingLinkCredential else { return }
        isAutoLinking = true
        defer { isAutoLinking = false }
        errorMessage = nil

        if pendingCredential.provider == "google.com" {
            await signInWithAppleForAccountLink()
        } else {
            await signInWithGoogle()
        }

        if Auth.auth().currentUser == nil {
            pendingLinkCredential = nil
            pendingLinkEmail = nil
        }
    }

    private func signInWithAppleForAccountLink() async {
        let nonce = Self.randomNonceString()
        currentNonce = nonce
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)

        let result = await AppleAuthorizationRunner.perform(request)
        await completeAppleSignIn(result)
    }

    private func commitProfileChanges(_ request: UserProfileChangeRequest) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            request.commitChanges { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func reload(firebaseUser: User) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            firebaseUser.reload { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func delete(firebaseUser: User) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            firebaseUser.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func deleteRatingsBackendData(firebaseUser: User) async throws {
        guard let baseURL = AIscendChatConfiguration.live.apiBaseURL else {
            return
        }
        var base = baseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        if base.hasSuffix("/api/face_scan") { base = String(base.dropLast("/face_scan".count)) }
        if !base.hasSuffix("/api") { base += "/api" }
        guard let url = URL(string: base + "/ratings/me") else {
            throw NSError(domain: "AIscendRatingsDeletion", code: -1, userInfo: [NSLocalizedDescriptionKey: "The ratings deletion endpoint is invalid."])
        }

        let idToken = try await firebaseUser.getIDToken(forcingRefresh: true)
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        #if canImport(FirebaseAppCheck)
        let appCheckToken = try await ratingsAppCheckToken()
        request.setValue(appCheckToken, forHTTPHeaderField: "X-Firebase-AppCheck")
        #endif
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw NSError(domain: "AIscendRatingsDeletion", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "Ratings data could not be deleted from the backend."])
        }
    }

    #if canImport(FirebaseAppCheck)
    private func ratingsAppCheckToken() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            AppCheck.appCheck().token(forcingRefresh: false) { token, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let token {
                    continuation.resume(returning: token.token)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendAppCheck", code: -1))
                }
            }
        }
    }
    #endif
    #endif

    #if canImport(FirebaseFirestore)
    private func syncAuthenticatedUserDocument(_ sessionUser: SessionUser) async {
        guard sessionUser.id != "ui-test-user" else {
            return
        }

        // Once the Users doc is known to exist and this device's pre-sign-in preview
        // has been handled, every later launch would re-read it (and the preview docs)
        // for nothing. A new pre-sign-in upload starts a new attempt ID, which re-arms it.
        let syncedKey = "aiscend.userDocSynced.\(sessionUser.id)"
        let attemptID = PreauthImageUploadStore.activeUploadAttemptID()
        if UserDefaults.standard.string(forKey: syncedKey) == attemptID {
            return
        }

        let firestore = Firestore.firestore()
        let userReference = firestore.collection("Users").document(sessionUser.id)
        let snapshot: DocumentSnapshot?

        do {
            snapshot = try await getDocument(userReference)
        } catch {
            #if DEBUG
            print("AIscend user document lookup failed:", error.localizedDescription)
            #endif
            return
        }

        let preview = await bestVersionPreviewForCurrentDevice()

        do {
            if snapshot?.exists == true {
                if let preview {
                    try await updateData(
                        [
                            "bestVersionPreview": preview.userDocumentPayload,
                            "bestVersionPreviewUpdatedAt": FieldValue.serverTimestamp(),
                            "updatedAt": FieldValue.serverTimestamp()
                        ],
                        on: userReference
                    )
                    try? await PreauthImageUploadStore.markMigrated(
                        deviceID: preview.deviceID,
                        userID: sessionUser.id
                    )
                }
                UserDefaults.standard.set(attemptID, forKey: syncedKey)
                return
            }

            guard let email = sessionUser.email?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else {
                return
            }

            var createData: [String: Any] = [
                "uid": sessionUser.id,
                "ownerUid": sessionUser.id,
                "email": email,
                "email_lower": email.lowercased(),
                "subscription": "Free",
                "plan": "free",
                "tier": "free",
                "createdAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ]

            if let displayName = sessionUser.displayName.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                createData["displayName"] = displayName
            }

            if let photoURL = sessionUser.photoURL?.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                createData["photoURL"] = photoURL
            }

            if let preview {
                createData["bestVersionPreview"] = preview.userDocumentPayload
                createData["bestVersionPreviewUpdatedAt"] = FieldValue.serverTimestamp()
            }

            try await setData(createData, on: userReference, merge: false)
            UserDefaults.standard.set(attemptID, forKey: syncedKey)

            if let preview {
                try? await PreauthImageUploadStore.markMigrated(
                    deviceID: preview.deviceID,
                    userID: sessionUser.id
                )
            }
        } catch {
            #if DEBUG
            print("AIscend user document sync failed:", error.localizedDescription)
            #endif
        }
    }

    private func bestVersionPreviewForCurrentDevice() async -> PreauthBestVersionPreview? {
        if let cachedPreview = PreauthImageUploadStore.cachedPreview() {
            return cachedPreview
        }

        let uploadAttemptID = PreauthImageUploadStore.activeUploadAttemptID()

        do {
            if let preview = try await PreauthImageUploadStore.remotePreview(deviceID: uploadAttemptID) {
                return preview
            }

            // Fall back to the stable device document written by older builds.
            let legacyDeviceID = PreauthImageUploadStore.currentDeviceID()
            guard legacyDeviceID != uploadAttemptID else {
                return nil
            }
            return try await PreauthImageUploadStore.remotePreview(deviceID: legacyDeviceID)
        } catch {
            #if DEBUG
            print("AIscend preauth preview lookup failed:", error.localizedDescription)
            #endif
            return nil
        }
    }

    private func deleteKnownFirestoreData(userID: String, email: String?) async {
        let firestore = Firestore.firestore()
        let normalizedEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let configuration = AIscendChatConfiguration.live
        let collectionNames = [
            "Users",
            "Routines",
            ScanPersistenceSchema.collectionName,
            MogBattlePersistenceSchema.collectionName
        ] + configuration.chatCollectionCandidates + configuration.quotaCollectionCandidates

        var referencesByPath: [String: DocumentReference] = [:]

        func collect(_ reference: DocumentReference) {
            referencesByPath[reference.path] = reference
        }

        collect(firestore.collection("Users").document(userID))
        collect(firestore.collection("Routines").document(userID))
        AccountBackup.documents(uid: userID).forEach(collect)

        if let normalizedEmail, !normalizedEmail.isEmpty {
            collect(firestore.collection("Users").document(normalizedEmail))
            collect(firestore.collection("Routines").document(normalizedEmail))
        }

        var growthOwnerIDs: Set<String> = [userID]
        if let normalizedEmail, !normalizedEmail.isEmpty {
            growthOwnerIDs.insert(normalizedEmail)
        }
        for ownerID in growthOwnerIDs {
            let userReference = firestore.collection(GrowthFirestoreSchema.users).document(ownerID)
            collect(
                userReference
                    .collection(GrowthFirestoreSchema.profile)
                    .document(GrowthFirestoreSchema.profileDocument)
            )
            for subcollection in GrowthFirestoreSchema.userSubcollections {
                if let snapshot = try? await getDocuments(userReference.collection(subcollection)) {
                    snapshot.documents.forEach { collect($0.reference) }
                }
            }
        }

        for collectionName in Set(collectionNames) {
            let collection = firestore.collection(collectionName)

            collect(collection.document(userID))

            if let normalizedEmail, !normalizedEmail.isEmpty {
                collect(collection.document(normalizedEmail))
            }

            for field in ["ownerUid", "ownerUID", "uid", "userID", "userId"] {
                if let snapshot = try? await getDocuments(collection.whereField(field, isEqualTo: userID)) {
                    snapshot.documents.forEach { collect($0.reference) }
                }
            }

            guard let normalizedEmail, !normalizedEmail.isEmpty else {
                continue
            }

            for field in ["email", "email_lower", "emailLower", "ownerEmail", "emailLowercased"] {
                if let snapshot = try? await getDocuments(collection.whereField(field, isEqualTo: normalizedEmail)) {
                    snapshot.documents.forEach { collect($0.reference) }
                }
            }
        }

        for reference in referencesByPath.values {
            try? await delete(reference)
        }
    }

    private func recordAccountDeletionRequest(userID: String, email: String?) async throws {
        var request: [String: Any] = [
            "userId": userID,
            "status": "pending",
            "source": "ios_profile",
            "requestedAt": FieldValue.serverTimestamp(),
            "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        ]
        if let email = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !email.isEmpty {
            request["email"] = email
        }
        try await setData(
            request,
            on: Firestore.firestore().collection("accountDeletionRequests").document(userID),
            merge: true
        )
    }

    /// Takes the public Ratings photo out of voting immediately, before the
    /// server worker deletes the profile.
    private func withdrawRatingsProfile(userID: String) async {
        try? await updateData(
            [
                "eligibleForRatings": false,
                "isActive": false,
                "updatedAt": FieldValue.serverTimestamp()
            ],
            on: Firestore.firestore().collection("ratingsProfiles").document(userID)
        )
    }

    private func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DocumentSnapshot, Error>) in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendFirestore", code: -1))
                }
            }
        }
    }

    private func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func updateData(_ data: [String: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.updateData(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<QuerySnapshot, Error>) in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "AIscendFirestore", code: -1))
                }
            }
        }
    }

    private func delete(_ reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
    #else
    private func deleteKnownFirestoreData(userID: String, email: String?) async {
        let _ = userID
        let _ = email
    }

    private func recordAccountDeletionRequest(userID: String, email: String?) async throws {}

    private func withdrawRatingsProfile(userID: String) async {}
    #endif

    private func userFacingMessage(for error: Error) -> String? {
        if let sessionError = error as? SessionError {
            return sessionError.errorDescription
        }

        let nsError = error as NSError

        if nsError.domain == ASAuthorizationError.errorDomain,
           nsError.code == ASAuthorizationError.canceled.rawValue
        {
            return nil
        }

        #if canImport(GoogleSignIn)
        if nsError.domain == kGIDSignInErrorDomain,
           nsError.code == -5
        {
            return nil
        }
        #endif

        return nsError.localizedDescription
    }

    private func accountDeletionMessage(for error: Error) -> String {
        let nsError = error as NSError

        #if canImport(FirebaseAuth)
        switch AuthErrorCode(rawValue: nsError.code) {
        case .requiresRecentLogin, .userTokenExpired, .invalidUserToken, .userMismatch:
            return "For security, sign in again and then return to Profile to delete the account."
        case .networkError:
            return "You're offline. Connect to the internet and try deleting the account again."
        default:
            break
        }
        #endif

        // Never surface raw Firebase/NSError descriptions here; they read like a log dump.
        return "Account deletion could not be completed right now. Please try again."
    }

    private static func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        return hashedData.compactMap {
            String(format: "%02x", $0)
        }.joined()
    }

    private static func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length

        while remainingLength > 0 {
            let randoms: [UInt8] = (0..<16).map { _ in
                var random: UInt8 = 0
                let errorCode = SecRandomCopyBytes(kSecRandomDefault, 1, &random)
                if errorCode != errSecSuccess {
                    random = UInt8.random(in: 0...UInt8.max)
                }
                return random
            }

            randoms.forEach { random in
                if remainingLength == 0 {
                    return
                }

                if random < charset.count {
                    result.append(charset[Int(random)])
                    remainingLength -= 1
                }
            }
        }

        return result
    }
}

#if canImport(FirebaseAuth)
private extension SessionUser {
    init(firebaseUser: User) {
        let providerLabels = firebaseUser.providerData
            .map(\.providerID)
            .compactMap(Self.providerLabel(for:))

        let fallbackName = firebaseUser.email ?? "Climber"
        let trimmedDisplayName = firebaseUser.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        self.init(
            id: firebaseUser.uid,
            displayName: trimmedDisplayName.isEmpty ? fallbackName : trimmedDisplayName,
            email: firebaseUser.email,
            providerLabels: providerLabels.isEmpty ? ["Firebase"] : providerLabels,
            photoURL: firebaseUser.photoURL
        )
    }

    private static func providerLabel(for providerID: String) -> String? {
        switch providerID {
        case "google.com":
            "Google"
        case "apple.com":
            "Apple"
        case "password":
            "Email"
        default:
            nil
        }
    }
}
#endif

/// Runs a Sign in with Apple request without a button, for automatic account linking.
private final class AppleAuthorizationRunner: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<Result<ASAuthorization, Error>, Never>?
    private var retainedSelf: AppleAuthorizationRunner?

    @MainActor
    static func perform(_ request: ASAuthorizationAppleIDRequest) async -> Result<ASAuthorization, Error> {
        let runner = AppleAuthorizationRunner()
        return await withCheckedContinuation { continuation in
            runner.continuation = continuation
            runner.retainedSelf = runner
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = runner
            controller.presentationContextProvider = runner
            controller.performRequests()
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        finish(.success(authorization))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        finish(.failure(error))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.aiscendTopViewController?.view.window ?? ASPresentationAnchor()
        }
    }

    private func finish(_ result: Result<ASAuthorization, Error>) {
        continuation?.resume(returning: result)
        continuation = nil
        retainedSelf = nil
    }
}

private extension UIApplication {
    var aiscendTopViewController: UIViewController? {
        connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController?
            .aiscendTopViewController
    }
}

private extension UIViewController {
    var aiscendTopViewController: UIViewController {
        if let presentedViewController {
            return presentedViewController.aiscendTopViewController
        }

        if let navigationController = self as? UINavigationController {
            return navigationController.visibleViewController?.aiscendTopViewController ?? navigationController
        }

        if let tabBarController = self as? UITabBarController {
            return tabBarController.selectedViewController?.aiscendTopViewController ?? tabBarController
        }

        return self
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
