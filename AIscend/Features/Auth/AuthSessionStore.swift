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
    #endif

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        FirebaseBootstrapper.configure()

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
            errorMessage = userFacingMessage(for: error)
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
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
            currentNonce = nil
            errorMessage = nil
        } catch {
            errorMessage = userFacingMessage(for: error)
        }
        #else
        errorMessage = "FirebaseAuth is unavailable in this build."
        #endif
    }

    func deleteAccount() async -> Bool {
        refreshAvailability()

        if let configurationMessage {
            errorMessage = configurationMessage
            return false
        }

        #if canImport(FirebaseAuth)
        if user?.id == "ui-test-user", Auth.auth().currentUser == nil {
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

        let userID = firebaseUser.uid
        let email = firebaseUser.email

        isPerformingAuthAction = true
        defer { isPerformingAuthAction = false }

        do {
            try await deleteRatingsBackendData(firebaseUser: firebaseUser)
            await deleteKnownFirestoreData(userID: userID, email: email)
            try await delete(firebaseUser: firebaseUser)
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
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
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, firebaseUser in
            guard let self else {
                return
            }

            Task { @MainActor in
                let sessionUser = firebaseUser.map(SessionUser.init(firebaseUser:))
                self.user = sessionUser
                self.phase = firebaseUser == nil ? .signedOut : .signedIn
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
                if let sessionUser {
                    await self.syncAuthenticatedUserDocument(sessionUser)
                }
                await EntitlementManager.shared.refreshEntitlementFromFirestore(userID: firebaseUser?.uid)
                await RetentionAnalyticsManager.shared.mirrorSummaryToFirestore(userID: firebaseUser?.uid)
            }
        }
        #else
        phase = .signedOut
        #endif
    }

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
            errorMessage = userFacingMessage(for: error)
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
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Auth.auth().signIn(with: credential) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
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

        let firestore = Firestore.firestore()
        let userReference = firestore.collection("Users").document(sessionUser.id)
        let snapshot: DocumentSnapshot?

        do {
            snapshot = try await getDocument(userReference)
        } catch {
            #if DEBUG
            print("AIScend user document lookup failed:", error.localizedDescription)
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

            if let preview {
                try? await PreauthImageUploadStore.markMigrated(
                    deviceID: preview.deviceID,
                    userID: sessionUser.id
                )
            }
        } catch {
            #if DEBUG
            print("AIScend user document sync failed:", error.localizedDescription)
            #endif
        }
    }

    private func bestVersionPreviewForCurrentDevice() async -> PreauthBestVersionPreview? {
        let deviceID = PreauthImageUploadStore.currentDeviceID()

        if let cachedPreview = PreauthImageUploadStore.cachedPreview(deviceID: deviceID) {
            return cachedPreview
        }

        do {
            return try await PreauthImageUploadStore.remotePreview(deviceID: deviceID)
        } catch {
            #if DEBUG
            print("AIScend preauth preview lookup failed:", error.localizedDescription)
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

        if let normalizedEmail, !normalizedEmail.isEmpty {
            collect(firestore.collection("Users").document(normalizedEmail))
            collect(firestore.collection("Routines").document(normalizedEmail))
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
        if AuthErrorCode(rawValue: nsError.code) == .requiresRecentLogin {
            return "For security, sign in again and then return to Profile to delete the account."
        }
        #endif

        return userFacingMessage(for: error) ?? "Account deletion could not be completed right now."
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
