//
//  AIscendChatDataConsent.swift
//  AIscend
//
//  Permission asked before any chat message leaves the device for AIscend's servers
//  (App Store guidelines 5.1.1(i) / 5.1.2(i)).
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

enum AIscendChatDataConsentStore {
    // Bump when the disclosure changes so everyone is asked again.
    static let consentVersion = "ai-chat-openai-2026-10-12"
    private static let versionKey = "aiscend.chat.aiDataConsent.version"
    private static let dateKey = "aiscend.chat.aiDataConsent.date"

    static var hasValidConsent: Bool {
        UserDefaults.standard.string(forKey: versionKey) == consentVersion
    }

    static func recordConsent() {
        let date = Date()
        UserDefaults.standard.set(consentVersion, forKey: versionKey)
        UserDefaults.standard.set(date, forKey: dateKey)
        persist(["aiChatConsentAt": date])
    }

    static func withdrawConsent() {
        UserDefaults.standard.removeObject(forKey: versionKey)
        UserDefaults.standard.removeObject(forKey: dateKey)
        persist(["aiChatConsentWithdrawnAt": Date()])
    }

    private static func persist(_ values: [String: Date]) {
        #if canImport(FirebaseFirestore) && canImport(FirebaseAuth)
        guard let uid = Auth.auth().currentUser?.uid, !uid.isEmpty else { return }
        var payload: [String: Any] = values.mapValues { Timestamp(date: $0) }
        if values["aiChatConsentAt"] != nil {
            payload["aiChatConsentVersion"] = consentVersion
        }
        Firestore.firestore().collection("Users").document(uid).setData(payload, merge: true)
        #endif
    }
}

enum AIscendChatDataConsentCopy {
    static let title = "Allow AI Coach to use your data?"
    static let whatIsSent = "The messages you type, plus the scan results, goals and routine details AIscend adds so answers fit you."
    static let whoReceivesIt = "AIscend's servers, which use it to write each answer. Chat messages are not sent to OpenAI."
    static let whatIsNotSent = "Chat does not send your photos or payment details."
    static let declineNote = "If you choose Don't Allow, nothing is sent and AI Coach stays off. You can change this any time in Profile › Privacy & reset › AI data sharing."
}

struct AIscendChatDataConsentView: View {
    let onAllow: () -> Void
    let onDecline: () -> Void

    private let privacyPolicyURL = URL(string: "https://aiscend.co.uk/privacy")

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendIconOrb(symbol: "bubble.left.and.text.bubble.right.fill", accent: .mint, size: 40)
                    Text("Permission needed")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }

                Text(AIscendChatDataConsentCopy.title)
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                ScrollView(showsIndicators: true) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        AIDataConsentRow(symbol: "paperplane.fill", title: "What is sent", text: AIscendChatDataConsentCopy.whatIsSent)
                        AIDataConsentRow(symbol: "building.2.fill", title: "Who receives it", text: AIscendChatDataConsentCopy.whoReceivesIt)
                        AIDataConsentRow(symbol: "hand.raised.fill", title: "Not sent", text: AIscendChatDataConsentCopy.whatIsNotSent)
                        Text(AIscendChatDataConsentCopy.declineNote)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let privacyPolicyURL {
                            Link("Read the Privacy Policy", destination: privacyPolicyURL)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        }
                    }
                    .padding(AIscendTheme.Spacing.medium)
                }
                .aiscendPanel(.standard)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onDecline) {
                        AIscendButtonLabel(title: "Don't Allow", leadingSymbol: "xmark.circle.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .accessibilityIdentifier("chat-ai-consent-decline")

                    Button(action: onAllow) {
                        AIscendButtonLabel(title: "Allow", leadingSymbol: "checkmark.shield.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("chat-ai-consent-allow")
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Spacing.medium)
            .frame(maxWidth: 540)
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
    }
}

/// One "what / who / why" row on the AI data-sharing consent screens.
struct AIDataConsentRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 20)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(text)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
