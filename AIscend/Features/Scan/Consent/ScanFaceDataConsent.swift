//
//  ScanFaceDataConsent.swift
//  AIscend
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

enum ScanFaceDataConsentStore {
    // Bumped when the disclosure changes so everyone sees the new text once.
    static let consentVersion = "ai-photo-openai-consent-2026-10-28"
    private static let globalConsentKey = "aiscend.scan.faceDataConsent.global"
    private static let globalConsentVersionKey = "aiscend.scan.faceDataConsent.global.version"

    static func hasValidConsent(for user: SessionUser?) -> Bool {
        let defaults = UserDefaults.standard

        if defaults.string(forKey: globalConsentVersionKey) == consentVersion {
            return true
        }

        return defaults.string(forKey: versionKey(for: user)) == consentVersion
    }

    static func recordConsent(for user: SessionUser?) async {
        let date = Date()
        UserDefaults.standard.set(date, forKey: key(for: user))
        UserDefaults.standard.set(consentVersion, forKey: versionKey(for: user))
        UserDefaults.standard.set(date, forKey: globalConsentKey)
        UserDefaults.standard.set(consentVersion, forKey: globalConsentVersionKey)

        await persistConsentIfAvailable(for: user, at: date)
    }

    static func clearLocalConsent(for user: SessionUser?) {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: key(for: user))
        defaults.removeObject(forKey: versionKey(for: user))
        defaults.removeObject(forKey: globalConsentKey)
        defaults.removeObject(forKey: globalConsentVersionKey)
    }

    /// Withdraws photo-sharing consent for every account on this device, so the
    /// consent sheet is shown again before the next upload.
    static func withdrawConsent() {
        let defaults = UserDefaults.standard
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix("aiscend.scan.faceDataConsent.") }
            .forEach(defaults.removeObject(forKey:))

        #if canImport(FirebaseFirestore) && canImport(FirebaseAuth)
        if let uid = Auth.auth().currentUser?.uid, !uid.isEmpty {
            Firestore.firestore().collection("Users").document(uid)
                .setData(["faceDataConsentWithdrawnAt": Timestamp(date: Date())], merge: true)
        }
        #endif
    }

    private static func key(for user: SessionUser?) -> String {
        "aiscend.scan.faceDataConsent.\(identityKey(for: user))"
    }

    private static func versionKey(for user: SessionUser?) -> String {
        "\(key(for: user)).version"
    }

    private static func identityKey(for user: SessionUser?) -> String {
        if let id = user?.id.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return id
        }

        return "local"
    }

    private static func persistConsentIfAvailable(for user: SessionUser?, at date: Date) async {
        #if canImport(FirebaseFirestore)
        // Flows without a session object (Skin Labs, Mog Battle) still record
        // consent against the signed-in Firebase account.
        var fallbackUserID: String?
        #if canImport(FirebaseAuth)
        fallbackUserID = Auth.auth().currentUser?.uid
        #endif
        guard let userID = (user?.id ?? fallbackUserID)?.trimmingCharacters(in: .whitespacesAndNewlines), !userID.isEmpty, userID != "ui-test-user" else {
            return
        }

        let payload: [String: Any] = [
            "faceDataConsentAt": Timestamp(date: date),
            "faceDataConsentVersion": consentVersion,
            "faceDataConsentSource": "ios_scan_capture"
        ]

        do {
            try await setData(payload, on: Firestore.firestore().collection("Users").document(userID))
        } catch {
            #if DEBUG
            print("AIscend face data consent Firestore write failed:", error.localizedDescription)
            #endif
        }
        #else
        _ = user
        _ = date
        #endif
    }

    #if canImport(FirebaseFirestore)
    private static func setData(_ data: [String: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    #endif
}

enum ScanLocalAccountDataStore {
    static func clear(user: SessionUser?) {
        let defaults = UserDefaults.standard
        [
            "aiscend.latestScanResult",
            "aiscend.archivedScanResults",
            "aiscend.savedScanIDs",
            "aiscend.scanResults.localArchive.v1",
            "aiscend.scanResults.localLatest.v1"
        ].forEach(defaults.removeObject(forKey:))

        let cacheNamespace = user.map { "user.\($0.id)" } ?? "signed-out"
        defaults.removeObject(forKey: "aiscend.scanResults.localArchive.v2.\(cacheNamespace)")
        defaults.removeObject(forKey: "aiscend.scanResults.localLatest.v2.\(cacheNamespace)")

        ScanFaceDataConsentStore.clearLocalConsent(for: user)
        deleteScanCaptureDirectory()
        SkinMapStore.clearStoredData(userID: user?.id)
    }

    private static func deleteScanCaptureDirectory() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let directories = [
            root.appendingPathComponent("ScanCaptures", isDirectory: true),
            // Face scan photo kept for the Skin Labs handoff.
            root.appendingPathComponent("SkinLabsHandoff", isDirectory: true),
            // Downsampled scan photos from AIscendImageLoader.
            caches?.appendingPathComponent("AIscendImageCache", isDirectory: true)
        ].compactMap { $0 }
        // A scan history can hold many photos; removing them on the main thread
        // stalls the sign-out transition.
        Task.detached(priority: .utility) {
            for directory in directories {
                try? FileManager.default.removeItem(at: directory)
            }
        }
    }
}

enum ScanFaceDataConsentCopy {
    static let requiredDisclosure = "AIscend uploads the photos you choose for a face scan, Skin Labs, Best Version or a Mog Battle to generate your results, save history where enabled, keep the service reliable, and meet legal obligations. Analysis may create landmarks, ratios, symmetry, placement, harmony, skin and style classifications, metadata, timestamps, and other outputs. Only upload photos of yourself, or of people who have agreed to it."
    static let thirdPartyAIDisclosure = "Two kinds of photo are sent to OpenAI, a third-party AI provider, which processes them on AIscend's behalf: face scan photos, only to check that each photo is real and not AI-generated or spam, and your Best Version photo with the goals you pick, to generate your Best Version image. OpenAI does not score your face. Skin Labs and Mog Battle photos are not sent to OpenAI. Results are estimates of appearance, not medical advice."
    static let storageDisclosure = "Scan photos and scan outputs may be stored in Firebase Storage/Firestore and processed by AIscend backend services on Google Cloud infrastructure. Service providers process data only as needed to operate the service."
    static let limitsDisclosure = "AIscend does not use face data for identity verification, authentication, surveillance, advertising, or matching users against external databases. AIscend does not sell face data."
    static let deletionDisclosure = "Face data is retained only as long as needed for scan history, app functionality, security, debugging, legal compliance, or until deletion is requested. You can request deletion in-app or by emailing maxmcinnes08@gmail.com."
    static let consentLabel = "I agree to AIscend processing my photos and scan data to produce my results, including the OpenAI check on face scan photos and OpenAI generating my Best Version image."
    static let promptTitle = "Allow AIscend to analyse your photos?"
    static let whatIsSent = "The photos you choose for a face scan, Skin Labs, Best Version or a Mog Battle, the measurements taken from them (landmarks, ratios, symmetry, skin and style signals), and for Best Version the goals and improvements you pick."
    static let whoReceivesIt = "AIscend's own servers on Google Cloud process and store them. Face scan photos are also sent to OpenAI, a third-party AI provider, only to check they are real and not AI-generated or spam. Your Best Version photo and chosen goals are sent to OpenAI to generate your Best Version image. Skin Labs and Mog Battle photos are not sent to OpenAI."
    static let whyItIsSent = "Only to create the results you ask for and keep your scan history. Never sold, and never used for advertising or identity checks."
    static let declineNote = "If you choose Don't Allow, no photo is uploaded. You can change this any time in Profile › Privacy & reset › AI data sharing."
}

struct ScanFaceDataConsentView: View {
    let isWorking: Bool
    let onAgree: () -> Void
    let onCancel: () -> Void

    private let privacyPolicyURL = URL(string: "https://aiscend.co.uk/privacy")
    private let termsURL = URL(string: "https://aiscend.co.uk/privacy/terms")

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                AIscendBackdrop()

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    header
                    consentCopy(maxHeight: consentCopyHeight(for: proxy.size.height))
                    actionButtons
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.mediumLarge)
                .padding(.bottom, AIscendTheme.Spacing.medium)
                .frame(maxWidth: 540, maxHeight: .infinity, alignment: .top)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                AIscendIconOrb(symbol: "faceid", accent: .mint, size: 36)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(ScanFaceDataConsentCopy.promptTitle)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Permission needed before any photo is uploaded.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.82))
                    )
                    .overlay(
                        Circle()
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: AIscendTheme.Stroke.thin)
                    )
            }
            .buttonStyle(PressableScaleButtonStyle())
            .disabled(isWorking)
            .accessibilityLabel("Close face scan consent")
            .accessibilityIdentifier("scan-face-data-consent-close")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func consentCopy(maxHeight: CGFloat) -> some View {
        ScrollView(showsIndicators: true) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                AIDataConsentRow(symbol: "paperplane.fill", title: "What is sent", text: ScanFaceDataConsentCopy.whatIsSent)
                AIDataConsentRow(symbol: "building.2.fill", title: "Who receives it", text: ScanFaceDataConsentCopy.whoReceivesIt)
                AIDataConsentRow(symbol: "target", title: "Why", text: ScanFaceDataConsentCopy.whyItIsSent)

                Text(ScanFaceDataConsentCopy.declineNote)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    ConsentBullet(text: ScanFaceDataConsentCopy.storageDisclosure)
                    ConsentBullet(text: ScanFaceDataConsentCopy.limitsDisclosure)
                    ConsentBullet(text: ScanFaceDataConsentCopy.deletionDisclosure)
                }

                links
            }
            .padding(AIscendTheme.Spacing.medium)
        }
        .frame(maxHeight: maxHeight)
        .aiscendPanel(.standard)
    }

    private var actionButtons: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onCancel) {
                AIscendButtonLabel(title: "Don't Allow", leadingSymbol: "xmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .disabled(isWorking)
            .accessibilityIdentifier("scan-face-data-consent-cancel")

            Button(action: onAgree) {
                AIscendButtonLabel(
                    title: isWorking ? "Saving" : "Allow",
                    leadingSymbol: isWorking ? "clock.fill" : "checkmark.shield.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isWorking)
            .accessibilityIdentifier("scan-face-data-consent-confirm")
        }
    }

    private var links: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            if let privacyPolicyURL {
                Link("Privacy Policy", destination: privacyPolicyURL)
            }

            if let termsURL {
                Link("Terms", destination: termsURL)
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(AIscendTheme.Colors.accentGlow)
    }

    private func consentCopyHeight(for availableHeight: CGFloat) -> CGFloat {
        let reservedHeight: CGFloat = 220
        return min(420, max(160, availableHeight - reservedHeight))
    }
}

private struct ConsentBullet: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .padding(.top, 2)

            Text(text)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
