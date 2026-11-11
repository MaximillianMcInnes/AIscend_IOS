//
//  EntryCelebrityPreferenceOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryCelebrityPreferenceOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Which look is closest to your goal?",
            subtitle: "Optional. Pick references you like, or skip this and let your scan guide the plan.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(EntryCelebrityPreference.allCases) { preference in
                        celebrityTile(preference)
                    }
                }

                noneTile
            }
            .padding(.top, 12)
        }
    }

    private func celebrityTile(_ preference: EntryCelebrityPreference) -> some View {
        let isSelected = draft.celebrityPreferences.contains(preference)

        return Button {
            EntryOnboardingHaptics.selection()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                draft.skippedCelebrityPreferences = false

                if isSelected {
                    draft.celebrityPreferences.remove(preference)
                } else {
                    draft.celebrityPreferences.insert(preference)
                }
            }
        } label: {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

            VStack(spacing: 0) {
                portrait(for: preference)
                    .overlay(alignment: .topTrailing) {
                        selectionBadge(isSelected: isSelected)
                            .padding(10)
                    }

                // The name always sits on its own strip, so no photo can hide it.
                Text(preference.title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(isSelected ? EntryOnboardingStyle.purple.opacity(0.3) : EntryOnboardingStyle.panelStrong)
            }
            .clipShape(shape)
            .overlay(
                shape.stroke(
                    isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.10),
                    lineWidth: isSelected ? 2.5 : 1
                )
            )
            .shadow(color: EntryOnboardingStyle.purple.opacity(isSelected ? 0.45 : 0), radius: 16)
            .scaleEffect(isSelected ? 0.97 : 1)
            .contentShape(shape)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel(preference.title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectionBadge(isSelected: Bool) -> some View {
        ZStack {
            Circle().fill(isSelected ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient) : AnyShapeStyle(Color.black.opacity(0.4)))
            Circle().stroke(Color.white.opacity(isSelected ? 0 : 0.7), lineWidth: 1.5)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(.white)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .frame(width: 28, height: 28)
    }

    /// A fixed 4:5 frame sized only by the column; the photo fills it top-anchored so faces stay in.
    private func portrait(for preference: EntryCelebrityPreference) -> some View {
        Rectangle()
            .fill(LinearGradient(colors: [EntryOnboardingStyle.purple.opacity(0.36), Color.white.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .aspectRatio(4.0 / 5.0, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    AsyncImage(url: preference.portraitURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        case .empty:
                            SwiftUI.ProgressView()
                                .tint(.white)
                                .frame(width: geo.size.width, height: geo.size.height)
                        default:
                            fallbackPortrait(for: preference)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
            }
            .overlay {
                LinearGradient(colors: [.clear, .clear, Color.black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
    }

    private func fallbackPortrait(for preference: EntryCelebrityPreference) -> some View {
        Text(preference.initials)
            .font(.system(size: 27, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noneTile: some View {
        Button {
            EntryOnboardingHaptics.tap()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                draft.celebrityPreferences.removeAll()
                draft.skippedCelebrityPreferences = true
            }
        } label: {
            HStack(spacing: 16) {
                Image(systemName: draft.skippedCelebrityPreferences ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23, weight: .bold))
                    .foregroundStyle(draft.skippedCelebrityPreferences ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.36))

                Text("None of these")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                Spacer()
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .frame(height: 68)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(draft.skippedCelebrityPreferences ? EntryOnboardingStyle.purple.opacity(0.16) : Color.white.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(draft.skippedCelebrityPreferences ? EntryOnboardingStyle.purpleSoft.opacity(0.72) : Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
    }
}

#Preview {
    EntryCelebrityPreferenceOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
