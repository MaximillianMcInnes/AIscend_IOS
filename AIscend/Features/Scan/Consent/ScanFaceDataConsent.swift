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
    static let requiredDisclosure = "AIscend uses the front and side facial photos you choose to upload to generate your scan, save scan history where enabled, keep the service reliable, and meet legal obligations. The scan may create landmarks, ratios, symmetry, placement, harmony, classifications, metadata, timestamps, and analysis outputs."
    static let storageDisclosure = "Scan photos and scan outputs may be stored in Firebase Storage/Firestore and processed by AIscend backend services on Google Cloud infrastructure. Service providers process data only as needed to operate the service."
    static let limitsDisclosure = "AIscend does not use face data for identity verification, authentication, surveillance, advertising, or matching users against external databases. AIscend does not sell face data."
    static let deletionDisclosure = "Face data is retained only as long as needed for scan history, app functionality, security, debugging, legal compliance, or until deletion is requested. You can request deletion in-app or by emailing maxmcinnes08@gmail.com."
    static let consentLabel = "I consent to my front and side facial photos and related scan data being processed for this scan."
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
                    Text("Face scan consent")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Text("Required before upload.")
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
                Text(ScanFaceDataConsentCopy.requiredDisclosure)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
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
                AIscendButtonLabel(title: "Cancel", leadingSymbol: "xmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .disabled(isWorking)
            .accessibilityIdentifier("scan-face-data-consent-cancel")

            Button(action: onAgree) {
                AIscendButtonLabel(
                    title: isWorking ? "Saving" : "I Consent",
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
        let reservedHeight: CGFloat = 204
        return min(220, max(112, availableHeight - reservedHeight))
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
