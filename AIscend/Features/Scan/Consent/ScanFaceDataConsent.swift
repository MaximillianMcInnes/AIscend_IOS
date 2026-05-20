//
//  ScanFaceDataConsent.swift
//  AIscend
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum ScanFaceDataConsentStore {
    static let consentVersion = "facial-data-scan-policy-2026-05-19"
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
        guard let userID = user?.id.trimmingCharacters(in: .whitespacesAndNewlines), !userID.isEmpty, userID != "ui-test-user" else {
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
            print("AIScend face data consent Firestore write failed:", error.localizedDescription)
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
            "aiscend.savedScanIDs"
        ].forEach(defaults.removeObject(forKey:))

        ScanFaceDataConsentStore.clearLocalConsent(for: user)
        deleteScanCaptureDirectory()
    }

    private static func deleteScanCaptureDirectory() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = root.appendingPathComponent("ScanCaptures", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
    }
}

enum ScanFaceDataConsentCopy {
    static let requiredDisclosure = "AIscend processes front and side facial photos only when you voluntarily upload or capture them for scan analysis. AIScend may generate facial landmark data, facial ratios, symmetry metrics, placement and harmony metrics, feature classifications, scan metadata, timestamps, and analysis outputs. This is used to provide the scan result, show scan history, operate the app, protect security, debug issues, and meet legal obligations."
    static let storageDisclosure = "Facial scan analysis is handled by AIScend's own backend infrastructure. Facial scan photos are not sent to OpenAI for facial scan analysis. OpenAI is only used for chat responses when you choose to use the chat feature. Face data may be stored in Firebase Storage and Firebase Firestore, and processed through Google Cloud Run / Google Cloud infrastructure. Service providers only process data as needed to operate the service and must protect data appropriately."
    static let limitsDisclosure = "AIscend does not use face data for identity verification, authentication, surveillance, advertising, or matching users against external databases. AIScend does not sell face data."
    static let deletionDisclosure = "Face data is retained only as long as necessary to provide scan history, app functionality, security, debugging, legal compliance, or until deletion is requested. You can request deletion through the in-app account deletion flow or by emailing maxmcinnes08@gmail.com."
    static let consentLabel = "I consent to my front and side facial photos and related scan data being processed for this scan."
}

struct ScanFaceDataConsentView: View {
    let isWorking: Bool
    let onAgree: () -> Void
    let onCancel: () -> Void

    private let privacyPolicyURL = URL(string: "https://aiscend.co.uk/privacy")
    private let termsURL = URL(string: "https://aiscend.co.uk/privacy/terms")

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                header
                consentCopy
                actionButtons
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.large)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "faceid", accent: .mint, size: 46)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Face scan consent")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                Text("Required before scan upload or processing.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var consentCopy: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text(ScanFaceDataConsentCopy.requiredDisclosure)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(ScanFaceDataConsentCopy.storageDisclosure)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(ScanFaceDataConsentCopy.limitsDisclosure)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(ScanFaceDataConsentCopy.deletionDisclosure)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                ConsentBullet(text: "Collected: voluntary front and side facial photos plus scan metadata.")
                ConsentBullet(text: "Generated: landmarks, ratios, symmetry, placement, harmony, classifications, timestamps, and analysis outputs.")
                ConsentBullet(text: "Stored/processed: Firebase Storage, Firebase Firestore, and Google Cloud Run / Google Cloud infrastructure.")
                ConsentBullet(text: "Deletion: use in-app account deletion or email maxmcinnes08@gmail.com.")
            }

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
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.standard)
    }

    private var actionButtons: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onAgree) {
                AIscendButtonLabel(
                    title: isWorking ? "Saving Consent" : "I Consent",
                    leadingSymbol: isWorking ? "clock.fill" : "checkmark.shield.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isWorking)
            .accessibilityIdentifier("scan-face-data-consent-confirm")

            Button(action: onCancel) {
                AIscendButtonLabel(title: "Cancel", leadingSymbol: "xmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .disabled(isWorking)
        }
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
