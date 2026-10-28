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
            // The badge sits under the title and the unlock affordance is a compact
            // circle, so long labels ("Facial thirds") never squeeze into broken wraps.
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                lockGlyph

                VStack(alignment: .leading, spacing: 6) {
                    Text(label)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Label("PREMIUM", systemImage: "crown.fill")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .labelStyle(.titleAndIcon)
                            .fixedSize()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))

                        // A blurred stand-in value hints that a real number is waiting here.
                        Text("00.0 · ideal")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.8))
                            .blur(radius: 4.5)
                            .accessibilityHidden(true)
                    }

                    Text(detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.20)))
                    .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.36), lineWidth: 1))
                    .accessibilityLabel(pillTitle)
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
