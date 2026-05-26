//
//  ResultsLockedRow.swift
//  AIscend
//

import SwiftUI

struct ResultsLockedRow: View {
    let label: String
    var value: String = "Premium insight"
    var detail: String = "Unlock the full analytical read."
    var pillTitle: String = "Unlock"
    var onTap: (() -> Void)?

    var body: some View {
        Button {
            AIscendHaptics.softImpact()
            onTap?()
        } label: {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                lockGlyph

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(label)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)

                        Text("Premium")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.14))
                            )
                    }

                    Text(detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.xSmall)

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(pillTitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.74)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .padding(.horizontal, AIscendTheme.Spacing.small)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AIscendTheme.Spacing.medium)
            .background(rowBackground)
            .clipShape(rowShape)
            .overlay(rowShape.stroke(borderGradient, lineWidth: 1))
            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.10), radius: 18, x: 0, y: 0)
        }
        .buttonStyle(.plain)
        .disabled(onTap == nil)
    }

    private var lockGlyph: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(0.24),
                            AIscendTheme.Colors.accentPrimary.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 44, height: 44)

            Image(systemName: "lock.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .overlay(
            Circle()
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.24), lineWidth: 1)
        )
    }

    private var rowShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
    }

    private var rowBackground: some View {
        ZStack {
            rowShape
                .fill(Color.white.opacity(0.04))
                .background(.ultraThinMaterial, in: rowShape)

            LinearGradient(
                colors: [
                    AIscendTheme.Colors.accentGlow.opacity(0.10),
                    Color(hex: "E858FF").opacity(0.05),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(rowShape)
        }
    }

    private var borderGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.12),
                AIscendTheme.Colors.accentGlow.opacity(0.22),
                Color.white.opacity(0.06)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
