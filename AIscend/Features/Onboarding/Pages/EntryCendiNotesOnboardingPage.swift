//
//  EntryCendiNotesOnboardingPage.swift
//  AIscend
//
//  Optional free-text notes for Cendi, asked right before the plan is built:
//  allergies, constraints, goals, anything. Kept on this phone in UserDefaults
//  (`EntryCendiNotesStore`), beside the onboarding draft's own key.
//

import SwiftUI

/// The user's notes for Cendi. Local only: not sent to the chat backend yet
/// (that would change what AI Coach sends, so it needs the consent copy updated first).
enum EntryCendiNotesStore {
    static let key = "aiscend.entryOnboarding.cendiNotes.v1"
    static let maxLength = 500

    static func load(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: key) ?? ""
    }

    static func save(_ notes: String, defaults: UserDefaults = .standard) {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: key)
        } else {
            defaults.set(String(trimmed.prefix(maxLength)), forKey: key)
        }
    }
}

struct EntryCendiNotesOnboardingPage: View {
    @State private var notes = EntryCendiNotesStore.load()
    @FocusState private var isFocused: Bool

    private static let starters = [
        "Sensitive skin", "Allergic to ", "Short on time", "I have a beard", "I wear glasses", "Bad sleep"
    ]

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Anything I should know?",
            subtitle: nil
        ) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom, spacing: 10) {
                    CendiCharacter(size: 64, cue: CendiCue(.handToChest, then: .listening, id: "cendi-notes"), showsHalo: false)
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    EntryCendiMessageBubble(text: "Allergies, injuries, a product you swear by, a goal I missed. Tell me and I’ll keep it in mind. Totally optional.")
                }

                ZStack(alignment: .topLeading) {
                    if notes.isEmpty {
                        Text("e.g. Allergic to fragrance, I train at 6pm, want a sharper jawline for a wedding in June")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.32))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $notes)
                        .aiscendReplayMask()
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(.white)
                        .tint(EntryOnboardingStyle.purpleSoft)
                        .scrollContentBackground(.hidden)
                        .focused($isFocused)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .accessibilityLabel("Notes for Cendi")
                        .accessibilityIdentifier("entry-cendi-notes-field")
                }
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(isFocused ? EntryOnboardingStyle.selectedStroke : EntryOnboardingStyle.panelStroke, lineWidth: 1)
                )
                .overlay(alignment: .bottomTrailing) {
                    Text("\(notes.count)/\(EntryCendiNotesStore.maxLength)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.35))
                        .monospacedDigit()
                        .padding(10)
                        .accessibilityHidden(true)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.starters, id: \.self) { starter in
                            Button {
                                EntryOnboardingHaptics.selection()
                                add(starter)
                            } label: {
                                Label(starter.trimmingCharacters(in: .whitespaces), systemImage: "plus")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                                    .background(Capsule().fill(EntryOnboardingStyle.panelStrong))
                                    .overlay(Capsule().stroke(EntryOnboardingStyle.purpleSoft.opacity(0.25), lineWidth: 1))
                            }
                            .buttonStyle(EntryOnboardingTactileButtonStyle())
                        }
                    }
                }
                .scrollClipDisabled()

                Label("Stays on this phone. Skip it if nothing comes to mind.", systemImage: "lock.fill")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .accessibilityIdentifier("entry-onboarding-cendi-notes")
        .onChange(of: notes) { _, value in
            if value.count > EntryCendiNotesStore.maxLength {
                notes = String(value.prefix(EntryCendiNotesStore.maxLength))
                return
            }
            EntryCendiNotesStore.save(value)
        }
        .onDisappear { isFocused = false }
    }

    private func add(_ starter: String) {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = trimmed.isEmpty ? starter : trimmed + (trimmed.hasSuffix(".") || trimmed.hasSuffix(",") ? " " : ", ") + starter
        // "Allergic to " ends open, so the cursor lands where the allergy goes.
        isFocused = true
    }
}

#Preview {
    EntryCendiNotesOnboardingPage()
        .background(EntryOnboardingBackdrop())
}
