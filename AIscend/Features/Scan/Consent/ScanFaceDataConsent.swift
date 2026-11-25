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
    /// "Who receives it", one recipient per line so it scans. Together these say exactly what the
    /// old paragraph said: AIscend on Google Cloud, OpenAI's two uses, and what OpenAI never gets.
    static let whoReceivesIt: [(symbol: String, title: String, text: String)] = [
        ("server.rack", "AIscend, on Google Cloud", "AIscend's own servers on Google Cloud process and store them."),
        ("checkmark.seal", "OpenAI · face scan photos", "OpenAI is a third-party AI provider. Face scan photos are sent to it only to check they are real and not AI-generated or spam."),
        ("wand.and.stars", "OpenAI · Best Version", "Your Best Version photo and chosen goals are sent to OpenAI to generate your Best Version image."),
        ("nosign", "Never sent to OpenAI", "Skin Labs and Mog Battle photos are not sent to OpenAI.")
    ]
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
        ZStack {
            AIscendBackdrop()

            // The whole page scrolls and the buttons stay pinned, so no copy is ever clipped.
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    header
                    promises
                    ConsentSection(symbol: "paperplane.fill", title: "What is sent") {
                        ConsentBody(text: ScanFaceDataConsentCopy.whatIsSent)
                    }
                    ConsentSection(symbol: "person.2.fill", title: "Who receives it") {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(ScanFaceDataConsentCopy.whoReceivesIt, id: \.title) { item in
                                ConsentRecipientRow(symbol: item.symbol, title: item.title, text: item.text)
                            }
                        }
                    }
                    ConsentSection(symbol: "target", title: "Why") {
                        ConsentBody(text: ScanFaceDataConsentCopy.whyItIsSent)
                    }
                    declineCallout
                    ConsentSection(symbol: "doc.text.magnifyingglass", title: "Storage, limits and deletion") {
                        VStack(alignment: .leading, spacing: 10) {
                            ConsentBullet(symbol: "externaldrive.fill", text: ScanFaceDataConsentCopy.storageDisclosure)
                            ConsentBullet(symbol: "hand.raised.fill", text: ScanFaceDataConsentCopy.limitsDisclosure)
                            ConsentBullet(symbol: "trash.fill", text: ScanFaceDataConsentCopy.deletionDisclosure)
                        }
                    }
                    links
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.medium)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                actionButtons
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top) {
                CendiView(mood: .curious, size: 64, isInteractive: false)
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)

                Spacer(minLength: 0)

                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceGlass.opacity(0.82)))
                        .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: AIscendTheme.Stroke.thin))
                }
                .buttonStyle(PressableScaleButtonStyle())
                .disabled(isWorking)
                .accessibilityLabel("Close face scan consent")
                .accessibilityIdentifier("scan-face-data-consent-close")
            }

            Text(ScanFaceDataConsentCopy.promptTitle)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text("Permission needed before any photo is uploaded.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
    }

    /// The three promises people look for first, pulled from the disclosures below.
    private var promises: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ConsentPromiseChip(symbol: "tag.slash.fill", text: "Never sold")
            ConsentPromiseChip(symbol: "megaphone.fill", text: "No ads")
            ConsentPromiseChip(symbol: "trash.fill", text: "Delete on request")
        }
    }

    private var declineCallout: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "xmark.shield.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
                .frame(width: 22)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text("Your choice")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                ConsentBody(text: ScanFaceDataConsentCopy.declineNote)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(AIscendTheme.Colors.accentMint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AIscendTheme.Colors.accentMint.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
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
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.large)
        .padding(.bottom, AIscendTheme.Spacing.small)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            // Fades the scrolling copy out under the buttons instead of cutting it.
            LinearGradient(
                stops: [
                    .init(color: AIscendTheme.Colors.appBackground.opacity(0), location: 0),
                    .init(color: AIscendTheme.Colors.appBackground.opacity(0.94), location: 0.35),
                    .init(color: AIscendTheme.Colors.appBackground, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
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
        .padding(.horizontal, 4)
    }
}

private struct ConsentSection<Content: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.22)))
                Text(title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aiscendPanel(.standard)
    }
}

private struct ConsentBody: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .regular))
            .lineSpacing(2)
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ConsentRecipientRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(width: 22)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                ConsentBody(text: text)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ConsentPromiseChip: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
            Text(text)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(Capsule().fill(AIscendTheme.Colors.accentMint.opacity(0.1)))
        .overlay(Capsule().stroke(AIscendTheme.Colors.accentMint.opacity(0.28), lineWidth: 1))
    }
}

private struct ConsentBullet: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 22)
                .padding(.top, 2)

            ConsentBody(text: text)
        }
    }
}
