//
//  FocusShieldEntryCard.swift
//  AIscend
//

import SwiftUI

struct FocusShieldEntryCard: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "shield.checkerboard", accent: .sky, size: 44)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Focus Shield")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Text("Lock in for one task with a distraction shield.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(.standard)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    FocusShieldEntryCard(action: {})
        .padding()
        .background(Color.black)
}
