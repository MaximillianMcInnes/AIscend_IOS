//
//  EntryCompoundUseOnboardingPage.swift
//  AIscend
//

import SwiftUI

enum EntryCompoundUse: String, CaseIterable, Codable, Identifiable {
    case peptides
    case prescribedHormones
    case steroidsOrPEDs
    case supplements
    case noneOrPreferNotToSay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .peptides:
            "Peptides"
        case .prescribedHormones:
            "Prescribed hormones / TRT"
        case .steroidsOrPEDs:
            "Anabolic steroids / PEDs"
        case .supplements:
            "Supplements"
        case .noneOrPreferNotToSay:
            "None / prefer not to say"
        }
    }

    var detail: String {
        switch self {
        case .peptides:
            "Compounds you already use or track"
        case .prescribedHormones:
            "Clinician-prescribed hormone therapy"
        case .steroidsOrPEDs:
            "Performance-enhancing compounds you already use"
        case .supplements:
            "Vitamins, creatine, and other supplements"
        case .noneOrPreferNotToSay:
            "Keep this part of your experience generic"
        }
    }

    var symbol: String {
        switch self {
        case .peptides:
            "drop.fill"
        case .prescribedHormones:
            "cross.case.fill"
        case .steroidsOrPEDs:
            "bolt.heart.fill"
        case .supplements:
            "pills.fill"
        case .noneOrPreferNotToSay:
            "hand.raised.fill"
        }
    }
}

enum EntryCompoundUsePreferenceStore {
    private static let pendingKey = "aiscend.onboarding.pendingCompoundUses"
    private static let userKeyPrefix = "aiscend.onboarding.compoundUses."

    static func savePending(_ selections: Set<EntryCompoundUse>, defaults: UserDefaults = .standard) {
        defaults.set(selections.map(\.rawValue).sorted(), forKey: pendingKey)
    }

    static func claimPending(for userID: String, defaults: UserDefaults = .standard) {
        guard !userID.isEmpty, let rawSelections = defaults.stringArray(forKey: pendingKey) else {
            return
        }

        defaults.set(rawSelections, forKey: userKeyPrefix + userID)
        defaults.removeObject(forKey: pendingKey)
    }
}

struct EntryCompoundUseOnboardingPage: View {
    @Binding var draft: EntryOnboardingDraft
    @State private var revealRows = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Do any of these apply to you?",
            subtitle: "Optional. This helps AIscend understand which tracking tools may be relevant—you can skip it.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                ForEach(Array(EntryCompoundUse.allCases.enumerated()), id: \.element.id) { index, option in
                    optionRow(option)
                        .opacity(revealRows ? 1 : 0)
                        .offset(y: revealRows ? 0 : 18)
                        .animation(
                            .smooth(duration: 0.32).delay(Double(index) * 0.05),
                            value: revealRows
                        )
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                    Text("AIscend does not recommend, prescribe, or validate compound use. For medical decisions, speak with a qualified clinician.")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1)
                )
                .padding(.top, 4)
            }
            .padding(.top, 8)
            .onAppear {
                revealRows = false
                withAnimation(.smooth(duration: 0.12)) {
                    revealRows = true
                }
            }
        }
    }

    private func optionRow(_ option: EntryCompoundUse) -> some View {
        let isSelected = draft.compoundUses.contains(option)

        return Button {
            EntryOnboardingHaptics.selection()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                toggle(option)
            }
        } label: {
            HStack(spacing: 15) {
                Image(systemName: option.symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(isSelected ? .white : EntryOnboardingStyle.purpleSoft)
                    .frame(width: 42, height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isSelected ? EntryOnboardingStyle.purple : Color.white.opacity(0.07))
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(option.title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(option.detail)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.54))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.30))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isSelected ? EntryOnboardingStyle.purple.opacity(0.17) : EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        isSelected ? EntryOnboardingStyle.purpleSoft.opacity(0.70) : Color.white.opacity(0.06),
                        lineWidth: 1.2
                    )
            )
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel(option.title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(option.detail)
    }

    private func toggle(_ option: EntryCompoundUse) {
        if option == .noneOrPreferNotToSay {
            draft.compoundUses = draft.compoundUses == [option] ? [] : [option]
            return
        }

        draft.compoundUses.remove(.noneOrPreferNotToSay)
        if draft.compoundUses.contains(option) {
            draft.compoundUses.remove(option)
        } else {
            draft.compoundUses.insert(option)
        }
    }
}

#Preview {
    EntryCompoundUseOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}
