//
//  AIscendLabSharedComponents.swift
//  AIscend
//
//  Created by Codex on 7/4/26.
//

import SwiftUI

struct AIscendLabCloseButton: View {
    @Environment(\.dismiss) private var dismiss

    let label: String

    var body: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)

            Spacer(minLength: 0)
        }
    }
}

struct AIscendLabStatusCard: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    var isLoading = false
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 44)

                if isLoading {
                    SwiftUI.ProgressView()
                        .tint(AIscendTheme.Colors.textPrimary)
                        .scaleEffect(0.72)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let actionTitle, let action {
                    Button(action: action) {
                        AIscendButtonLabel(title: actionTitle, leadingSymbol: "camera.aperture", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .padding(.top, AIscendTheme.Spacing.xSmall)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.68))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.18), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}
