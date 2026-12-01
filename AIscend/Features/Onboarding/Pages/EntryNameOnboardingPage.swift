//
//  EntryNameOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryNameOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft
    @FocusState private var isNameFocused: Bool

    private var filteredName: Binding<String> {
        Binding(
            get: { draft.name },
            set: { newValue in
                let filteredValue = EntryOnboardingNameValidator.filtered(newValue)
                guard filteredValue != draft.name else {
                    return
                }

                draft.name = filteredValue
            }
        )
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What should we call you?",
            subtitle: "Your first name personalises the plan and stays private inside AIscend.",
            usesTypewriterSubtitle: false
        ) {
            VStack(alignment: .leading, spacing: 14) {
                TextField("First name", text: filteredName)
                    .aiscendReplayMask()
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .tint(EntryOnboardingStyle.purpleSoft)
                    .textInputAutocapitalization(.words)
                    // Autocorrect stays on: turning it off hides the QuickType bar the Apple name autofill lives in.
                    .textContentType(.givenName)
                    .submitLabel(.next)
                    .focused($isNameFocused)
                    .onSubmit {
                        draft.name = EntryOnboardingNameValidator.normalized(draft.name)
                    }
                    .padding(.horizontal, 20)
                    .frame(height: 64)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(EntryOnboardingStyle.panelStrong)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                isNameFocused ? EntryOnboardingStyle.selectedStroke : EntryOnboardingStyle.panelStroke,
                                lineWidth: 1
                            )
                    )

                Text("Letters, spaces, hyphens, and apostrophes only.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .padding(.horizontal, 4)
            }
            .padding(.top, 18)
        }
    }
}

#Preview {
    EntryNameOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
