//
//  PremiumChecklistCard.swift
//  AIscend
//

import SwiftUI

/// Home card that walks a new subscriber through trying each premium pillar.
struct PremiumChecklistCard: View {
    @ObservedObject var store: PremiumWelcomeStore
    let onOpen: (PremiumPillar) -> Void

    private var pillars: [PremiumPillar] { PremiumPillar.allCases }
    private var completedCount: Int { store.completedPillars.count }
    private var progress: Double { Double(completedCount) / Double(max(pillars.count, 1)) }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            header

            VStack(spacing: 2) {
                ForEach(pillars) { pillar in
                    row(for: pillar)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
        )
        .accessibilityIdentifier("premium-checklist-card")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AIscendTheme.Colors.accentMint,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Image(systemName: "crown.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .frame(width: 46, height: 46)
            .animation(.easeOut(duration: 0.3), value: progress)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Your Premium checklist")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("\(completedCount) of \(pillars.count) explored")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)

            Button {
                AIscendHaptics.lightTap()
                store.dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide Premium checklist")
            .accessibilityIdentifier("premium-checklist-dismiss")
        }
    }

    private func row(for pillar: PremiumPillar) -> some View {
        let isDone = store.completedPillars.contains(pillar)
        return Button {
            AIscendHaptics.selection()
            onOpen(pillar)
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isDone ? "checkmark.circle.fill" : pillar.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isDone ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(pillar.questTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isDone ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.textPrimary)
                        .strikethrough(isDone, color: AIscendTheme.Colors.textSecondary)
                    Text(pillar.title)
                        .font(.caption)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)

                if !isDone {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isDone ? "Done" : "Not started")
        .accessibilityIdentifier("premium-checklist-\(pillar.rawValue)")
    }
}
